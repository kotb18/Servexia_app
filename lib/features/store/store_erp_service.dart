import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:maintenance/features/store/store_order_model.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/audit_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== تكامل طلبات المتجر مع ERP ====================
/// [إصلاح P1-5 + خطة 1-4] ثم [مراجعة ثانية — P0/P1]
///
/// كان إنشاء طلب المتجر يترك تعليقاً: "TODO: Cloud Function يخصم الكمية
/// من المخزون وينشئ فاتورة في ERP". نُفذ التكامل داخل التطبيق بمعاملة
/// ذرية واحدة لكل طلب. ملاحظات المراجعة الثانية (20 ديسمبر 2026)
/// عالجت ثلاث ثغرات في التنفيذ الأول:
///
///  1. [P0] **قيم العميل لا تدخل الدفاتر**: الأسعار والإجماليات تُعاد
///     حسابها من بيانات المنتج الرسمية (storePrice ?? price من المخزون)
///     **داخل المعاملة نفسها** — لا يُثمَن بسعر أرسله العميل، والخصم
///     والشحن من العميل لا يدخلان قيد الإيراد (التقرير 5.1.3).
///     قيم العميل تُحفظ كـ claimed* للمقارنة والمراجعة فقط، وتُكتب
///     القيم المعتمدة على الطلب.
///
///  2. [P1] **حالة الطلب وERP ذريان معاً**: تحديث حالة الطلب يمر داخل
///     نفس معاملة التنفيذ — إما تتحول الحالة ويُخصم المخزون وتُنشأ
///     الفاتورة والقيد معاً، أو لا شيء. لا يظهر الطلب "منفذاً" دون
///     مخزون أو إيراد (التقرير 5.1: مخاطرة P1).
///
///  3. [P1] **فشل ERP حالة صريحة**: عند فشل التنفيذ يوسم الطلب
///     erpStatus = 'failed' مع آخر خطأ ووقته — ويظهر في شاشة فحص
///     الاتساق مع زر إعادة معالجة. لا يُطبع الفشل بصمت (التقرير 5.1.5).
///
/// الحماية من التكرار (Idempotency) كما هي:
///   - معرف الفاتورة ثابت: `storeOrder_{orderId}` — أي تنفيذ ثانٍ لنفس
///     الطلب يُتجاهل فوراً (لا تُخصم الكمية مرتين ولا يُنشأ إيراد مرتين).
///   - علم `erpFulfilledAt` يمنع إعادة المعالجة.
class StoreErpService {
  static FirebaseFirestore get _firestore =>
      FirebaseFirestore.instance;

  /// هل وصل الطلب لحالة تستوجب تنفيذ ERP؟
  /// [حالة قبول 7] "طلب متجر مدفوع أو مؤكد" — أي:
  ///  - مدفوع (paymentStatus = paid): يُنفذ فوراً لحجز المخزون،
  ///    حتى لو لم تُغيّر حالته بعد عن pending.
  ///  - أو مؤكد/قيد التجهيز/مشحون/مُسلَّم (الدفع عند الاستلام).
  /// الملغي والمسترد لا يُنفذان أبداً.
  static bool shouldFulfill(StoreOrderModel order) {
    if (order.isCancelled) return false;
    if (order.isPaid) return true;
    return order.isConfirmed || order.isDelivered;
  }

  /// [إصلاح P1] هل يستوجب الطلب تنفيذ ERP عند تحول حالته إلى
  /// [newStatus]؟ (فحص الحالة المرتقبة قبل كتابتها — حتى لا تتحول
  /// الحالة إلى "مؤكد/مسلّم" قبل نجاح تنفيذ ERP)
  static bool wouldFulfill(StoreOrderModel order, OrderStatus newStatus) {
    if (order.isCancelled) return false;
    final prospective = StoreOrderModel(
      id: order.id,
      storeId: order.storeId,
      customerId: order.customerId,
      orderNumber: order.orderNumber,
      items: order.items,
      customerInfo: order.customerInfo,
      shippingAddress: order.shippingAddress,
      status: newStatus,
      paymentMethod: order.paymentMethod,
      paymentStatus: order.paymentStatus,
      subtotal: order.subtotal,
      shippingFee: order.shippingFee,
      discount: order.discount,
      couponCode: order.couponCode,
      total: order.total,
      notes: order.notes,
      linkedInvoiceId: order.linkedInvoiceId,
      createdAt: order.createdAt,
      erpFulfilledAt: order.erpFulfilledAt,
    );
    return shouldFulfill(prospective);
  }

  /// [إصلاح P0 — التقرير 5.1.3] حساب التسعير المعتمد من بيانات المنتج:
  /// دالة نقية قابلة للاختبار — السعر الرسمي لكل صنف هو
  /// (storePrice ?? price) من مستند المخزون، والإجماليات تُضرب في
  /// الكميات من الطلب. لا مكان هنا لأسعار العميل أو خصمه أو شحنه.
  /// تُرجع بنود الفاتورة المعتمدة + الإجماليات المعتمدة.
  /// [إصلاح M1 — تقرير المراجعة الشاملة] الشحن يُعالج بشكل منفصل
  /// من إعدادات المتجر (stores/{gid}.shippingFee) — انظر fulfillOrder.
  static ({List<Map<String, dynamic>> items, double subtotal, double total})
      computeAuthoritativePricing(
    List<OrderItem> orderItems,
    Map<String, Map<String, dynamic>> productDataById,
  ) {
    final items = <Map<String, dynamic>>[];
    double subtotal = 0;
    for (final item in orderItems) {
      final stockItemId = item.inventoryItemId.isNotEmpty
          ? item.inventoryItemId
          : item.productId;
      final product = productDataById[stockItemId];
      final unitPrice = item.quantity > 0 && product != null
          ? (((product['storePrice'] as num?) ?? (product['price'] as num?))
                  ?.toDouble() ??
              0.0)
          : 0.0;
      final lineTotal =
          double.parse((unitPrice * item.quantity).toStringAsFixed(2));
      subtotal += lineTotal;
      items.add({
        'itemId': stockItemId,
        'id': stockItemId,
        'name': (product?['name'] ?? item.name ?? '').toString(),
        'quantity': item.quantity,
        'price': unitPrice,
        'unit': (product?['unit'] ?? 'unit').toString(),
      });
    }
    subtotal = double.parse(subtotal.toStringAsFixed(2));
    return (
      items: items,
      subtotal: subtotal,
      total: subtotal, // قيمة المنتجات فقط — الشحن يُضاف من إعدادات المتجر
    );
  }

  /// [إصلاح تأكيد الطلب] الحالة المستهدفة من تحديث الحالة المطلوب
  /// (إن وُجد) — تُستخدم لفحص استحقاق ERP **قبل** كتابة الحالة الجديدة.
  static OrderStatus? _targetStatus(Map<String, dynamic>? statusUpdate) {
    final raw = statusUpdate?['status'];
    if (raw is! String) return null;
    for (final status in OrderStatus.values) {
      if (status.name == raw) return status;
    }
    return null;
  }

  /// [إصلاح تأكيد الطلب] هل يحتاج الطلب تنفيذ ERP الآن؟
  ///  - الملغي: لا.
  ///  - فشل تنفيذه سابقاً أو تعطل لنظام المحاسبي غير المفعّل: نعم
  ///    (إعادة معالجة من شاشة فحص الاتساق).
  ///  - الحالة المستهدفة (إن وُجدت) تستوجب التنفيذ: نعم — وهذا هو
  ///    مسار تأكيد الطلب (pending ← confirmed) الذي كان يفشل بصمت.
  ///  - وإلا: حسب الحالة المخزنة (مدفوع/مؤكد/مسلّم).
  static bool needsErp(StoreOrderModel order, OrderStatus? target) {
    if (order.isCancelled) return false;
    if (order.erpStatus == StoreErpStatus.failed ||
        order.erpStatus == StoreErpStatus.pendingAccounting) {
      return true;
    }
    if (target != null) return wouldFulfill(order, target);
    return shouldFulfill(order);
  }

  /// تنفيذ تكامل ERP لطلب متجر: خصم مخزون + فاتورة + قيد + تحديث
  /// الحالة — **كله معاملة ذرية واحدة**.
  ///
  /// [statusUpdate]: تحديث حالة الطلب المطلوب تطبيقه مع التنفيذ
  /// (الحالة + سجل الحالة + تواريخ التأكيد/التسليم) — يُكتب فقط داخل
  /// المعاملة بعد نجاح كل شيء. مرِّر null لتنفيذ ERP دون تغيير حالة
  /// (إعادة معالجة طلب فاشل).
  ///
  /// يُرجع معرف الفاتورة المنشأة، أو null إن لم يكن التفعيل مطلوباً
  /// أو كان الطلب منفذاً مسبقاً.
  static Future<String?> fulfillOrder({
    required String groupId,
    required StoreOrderModel order,
    Map<String, dynamic>? statusUpdate,
  }) async {
    final orderRef = _firestore
        .collection('store_orders')
        .doc(groupId)
        .collection('items')
        .doc(order.id);

    // (0) هل يحتاج الطلب تنفيذاً أصلاً؟ (أو إعادة تنفيذ لفاشل/معطّل)
    // [إصلاح تأكيد الطلب] كان الفحص يعتمد على الحالة **المخزنة** فقط،
    // فكان تأكيد طلب pending (الدفع عند الاستلام) لا يستوفي شرط
    // التنفيذ وتعود الدالة null دون تحديث الحالة — فيبقى الطلب معلقاً
    // رغم رسالة «تم تحديث الحالة بنجاح». الآن تُفحص أيضاً الحالة
    // المستهدفة من statusUpdate.
    final targetStatus = _targetStatus(statusUpdate);
    if (!needsErp(order, targetStatus)) {
      // [إصلاح] لا تُحيي حالة طلب أُلغِي
      if (order.isCancelled && targetStatus != OrderStatus.cancelled) {
        throw StateError(tr('لا يمكن تنفيذ الطلب: تم إلغاؤه.'));
      }
      // لا تنفيذ محاسبياً مطلوباً — طبّق تحديث الحالة فقط (إن وُجد)
      if (statusUpdate != null && statusUpdate.isNotEmpty) {
        await orderRef.update(statusUpdate);
      }
      return null;
    }

    // (1) هل نُفذ من قبل؟ (idempotency + فحص سريع قبل المعاملة)
    if ((order.linkedInvoiceId ?? '').isNotEmpty ||
        order.erpFulfilledAt != null) {
      // منفذ مسبقاً: لا تكرار للتنفيذ — تحديث الحالة فقط
      if (statusUpdate != null && statusUpdate.isNotEmpty) {
        await orderRef.update(statusUpdate);
      }
      return (order.linkedInvoiceId ?? '').isNotEmpty
          ? order.linkedInvoiceId
          : null;
    }

    final accountingActive =
        await AccountingService.isInitializedSafe(groupId);
    if (!accountingActive) {
      // النظام المحاسبي غير مفعّل: [إصلاح P1] حالة صريحة مرئية في
      // شاشة فحص الاتساق بدل ضياع الطلب بصمت — ويُطبَّق تحديث الحالة
      // المطلوب مع الوسم في معاملة واحدة حتى لا يعلق الطلب بلا حركة
      // بعد أن ضغط التاجر «تأكيد الطلب».
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(orderRef);
        if (!snap.exists) return;
        final fresh = StoreOrderModel.fromFirestore(snap);
        if (fresh.isCancelled) return;
        tx.set(orderRef, {
          ...?statusUpdate,
          'erpStatus': StoreErpStatus.pendingAccounting,
          'erpLastError': '',
        }, SetOptions(merge: true));
      });
      return null;
    }

    final invoiceId = 'storeOrder_${order.id}';
    final invoiceDocRef = _firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .doc(invoiceId);
    String? createdInvoiceId;

    await _firestore.runTransaction((transaction) async {
      // (2) إعادة قراءة الطلب داخل المعاملة (حماية من السباق)
      final orderSnap = await transaction.get(orderRef);
      if (!orderSnap.exists) return;
      final fresh = StoreOrderModel.fromFirestore(orderSnap);
      // [إصلاح] لا تُحيي حالة طلب أُلغِي أثناء التنفيذ
      final freshTarget = _targetStatus(statusUpdate);
      if (fresh.isCancelled && freshTarget != OrderStatus.cancelled) {
        throw StateError(tr('لا يمكن تنفيذ الطلب: تم إلغاؤه.'));
      }
      final freshNeedsErp = needsErp(fresh, freshTarget);
      if (!freshNeedsErp) {
        // لا تنفيذ مطلوباً الآن — طبّق تحديث الحالة فقط (إن وجد)
        if (statusUpdate != null) {
          transaction.update(orderRef, statusUpdate);
        }
        return;
      }
      if ((fresh.linkedInvoiceId ?? '').isNotEmpty) {
        // نُفذ مسبقاً: طبّق تحديث الحالة فقط (منع التكرار)
        createdInvoiceId = fresh.linkedInvoiceId;
        if (statusUpdate != null) {
          transaction.update(orderRef, statusUpdate);
        }
        return;
      }

      // (3) [P0] قراءة بيانات المنتج الرسمية داخل المعاملة:
      // التسعير والتكلفة والكمية المتاحة من مستند المخزون نفسه —
      // لا من قيم أرسلها العميل.
      final productDataById = <String, Map<String, dynamic>>{};
      final itemCosts = <String, double>{};
      final missingCostItems = <String>[];
      for (final item in fresh.items) {
        final stockItemId = item.inventoryItemId.isNotEmpty
            ? item.inventoryItemId
            : item.productId;
        if (stockItemId.isEmpty) continue;
        if (productDataById.containsKey(stockItemId)) continue;
        final stockRef = _firestore
            .collection('inventory')
            .doc(groupId)
            .collection('items')
            .doc(stockItemId);
        final stockSnap = await transaction.get(stockRef);
        if (!stockSnap.exists) continue; // صنف حر/خدمة: بلا مخزون
        final d = stockSnap.data()!;
        productDataById[stockItemId] = d;
        // التكلفة الرسمية cost ثم coast التاريخي — لا رجوع لسعر البيع
        final cost = (d['cost'] as num?)?.toDouble() ??
            (d['coast'] as num?)?.toDouble() ??
            0.0;
        if (cost > 0) {
          itemCosts[stockItemId] = cost;
        } else {
          missingCostItems.add('${(d['name'] ?? stockItemId).toString()} ($stockItemId)');
        }
      }

      // [P1] منع ترحيل بضاعة بتكلفة ناقصة — فشل واضح قبل أي كتابة
      if (missingCostItems.isNotEmpty) {
        throw StateError(
            'لا يمكن تنفيذ الطلب محاسبياً — أصناف بتكلفة رسمية ناقصة: '
            '${missingCostItems.take(5).join('، ')}. '
            'سجّل تكلفة الشراء لهذه الأصناف من شاشة المخزون أولاً.');
      }

      // (4) [P0] التسعير المعتمد من بيانات المنتج (لا قيم العميل)
      final authoritative =
          computeAuthoritativePricing(fresh.items, productDataById);

      // [M1 — تقرير المراجعة الشاملة] الشحن من إعدادات المتجر الرسمية
      // (stores/{gid}.shippingFee) — العميل يدفع المنتجات والشحن والفاتورة
      // والقيد كانا بالمنتجات فقط فكان الإيراد والنقدية أقل من الواقع.
      // القيمة تُقرأ داخل المعاملة قبل أي كتابة.
      final storeSnap = await transaction.get(
        _firestore.collection('stores').doc(groupId),
      );
      final serverShippingFee =
          ((storeSnap.data()?['shippingFee'] as num?)?.toDouble() ?? 0.0)
              .clamp(0, 100000)
              .toDouble();
      final authoritativeTotal =
          double.parse((authoritative.subtotal + serverShippingFee)
              .toStringAsFixed(2));

      // (5-أ) [إصلاح N2 — تقرير v3 Update] قراءة كميات المخزون كلها
      // **قبل أي كتابة** — كانت الحلقة تقرأ صنفاً وتكتبه ثم تقرأ
      // الصنف التالي (قراءة بعد كتابة ترفضها معاملات Firestore على
      // الويب). التحقق من توفر الكميات هنا (مجمّعة لكل صنف لو تكرر
      // في الطلب)، والخصم والتحركات بعد ذلك.
      final availableByItem = <String, double>{};
      final requestedByItem = <String, double>{};
      for (final item in fresh.items) {
        final stockItemId = item.inventoryItemId.isNotEmpty
            ? item.inventoryItemId
            : item.productId;
        if (stockItemId.isEmpty) continue;
        requestedByItem[stockItemId] =
            (requestedByItem[stockItemId] ?? 0) + item.quantity;
        if (availableByItem.containsKey(stockItemId)) continue;
        final stockRef = _firestore
            .collection('inventory')
            .doc(groupId)
            .collection('items')
            .doc(stockItemId);
        final stockSnap = await transaction.get(stockRef);
        availableByItem[stockItemId] =
            (stockSnap.data()?['quantity'] as num?)?.toDouble() ?? 0;
      }
      requestedByItem.forEach((stockItemId, requested) {
        final available = availableByItem[stockItemId] ?? 0;
        if (available < requested) {
          throw StateError(
              'الكمية المتاحة في المخزون من الصنف $stockItemId ($available) '
              'أقل من كمية الطلب ($requested). '
              'صحّح المخزون أو كمية الطلب قبل تأكيد التنفيذ.');
        }
      });

      // (6) إنشاء بيانات الفاتورة بمعرف ثابت (idempotency) بالتسعير المعتمد
      // [M1] الشحن المعتمد من إعدادات المتجر يدخل الفاتورة والقيد
      final invoiceData = _buildInvoiceData(
        fresh,
        items: authoritative.items,
        subtotal: authoritative.subtotal,
        total: authoritativeTotal,
        shippingFee: serverShippingFee,
      );

      // (7) ترحيل قيد البيع داخل نفس المعاملة [إصلاح P0-1 نفسه]
      //     + فحص التكلفة داخل المعاملة [P1]
      // [إصلاح N2]: يُستدعى **قبل أول كتابة** — الدالة تقرأ القيد
      //     القديم وسجل الإقفالات، وأي قراءة بعد كتابة تُرفض على الويب.
      await AccountingService.postInvoiceEntryInTransaction(
        transaction,
        groupId: groupId,
        invoiceId: invoiceId,
        invoiceData: invoiceData,
        itemCosts: itemCosts,
      );

      // (5-ب) خصم المخزون + تسجيل حركات لكل صنف (بالكميات من الطلب)
      for (final item in fresh.items) {
        final stockItemId = item.inventoryItemId.isNotEmpty
            ? item.inventoryItemId
            : item.productId;
        if (stockItemId.isEmpty) continue;
        final stockRef = _firestore
            .collection('inventory')
            .doc(groupId)
            .collection('items')
            .doc(stockItemId);
        transaction.update(stockRef, {
          'quantity': FieldValue.increment(-item.quantity),
        });
        transaction.set(stockRef.collection('movements').doc(), {
          'type': 'out',
          'qty': item.quantity,
          'unit': 'unit',
          'note': 'طلب متجر إلكتروني رقم ${fresh.orderNumber}',
          'createdBy': 'store-erp',
          'createdAt': FieldValue.serverTimestamp(),
          'orderId': fresh.id,
          'invoiceId': invoiceId,
        });
      }

      // (6-ب) كتابة الفاتورة داخل المعاملة
      transaction.set(invoiceDocRef, invoiceData);

      // (8) [P1] تحديث الطلب + الحالة معاً داخل المعاملة:
      //  - القيم المعتمدة تُكتب على الطلب (وقيم العميل تُحفظ claimed*)
      //  - erpStatus = completed + وقت التنفيذ + ربط الفاتورة
      //  - تحديث الحالة المطلوب (إن وجد) يُطبق هنا فقط
      transaction.update(orderRef, {
        ...(statusUpdate ?? const <String, dynamic>{}),
        'linkedInvoiceId': invoiceId,
        'erpFulfilledAt': FieldValue.serverTimestamp(),
        'erpStatus': StoreErpStatus.completed,
        'erpLastError': '',
        // القيم المعتمدة من بيانات المنتج + شحن المتجر — هي الأساس
        // في الطلب أيضاً، وقيم العميل تُحفظ claimed* للمقارنة
        'subtotal': authoritative.subtotal,
        'shippingFee': serverShippingFee,
        'total': authoritativeTotal,
        'claimedSubtotal': fresh.subtotal,
        'claimedShippingFee': fresh.shippingFee,
        'claimedTotal': fresh.total,
        'erpPricedAt': FieldValue.serverTimestamp(),
      });
      createdInvoiceId = invoiceId;

      // (9) [P1] توثيق التنفيذ داخل نفس المعاملة (fail-closed)
      AuditService.logInTransaction(
        transaction,
        groupId,
        action: AuditService.storeOrderFulfilled,
        details: 'تنفيذ طلب المتجر "${fresh.orderNumber}" محاسبياً: '
            'خصم مخزون + فاتورة $invoiceId + قيد بيع تلقائي بتسعير معتمد '
            '(${authoritativeTotal.toStringAsFixed(2)} منها شحن '
            '${serverShippingFee.toStringAsFixed(2)}) — '
            'قيمة العميل المعلنة كانت ${fresh.total.toStringAsFixed(2)}',
        affectedIds: {
          'order': fresh.id,
          'invoice': invoiceId,
        },
      );
    });

    // [إصلاح] لا يُعاد معرّف فاتورة لم تُنشأ فعلاً — كان يعيد invoiceId
    // حتى في مسار «تحديث الحالة فقط» فتظهر رسالة تنفيذ محاسبي غير صحيحة.
    return createdInvoiceId;
  }

  /// [إصلاح P1 — التقرير 5.1.5] وسم الطلب بفشل تنفيذ ERP صراحة:
  /// يُسجل آخر خطأ ووقته — يظهر الطلب في شاشة فحص الاتساق مع زر
  /// إعادة المعالجة. كتابة آمنة مستقلة (لا ترمي).
  static Future<void> markErpFailed(
    String groupId,
    String orderId,
    Object error,
  ) async {
    try {
      final errorText = error.toString();
      await _firestore
          .collection('store_orders')
          .doc(groupId)
          .collection('items')
          .doc(orderId)
          .set({
        'erpStatus': StoreErpStatus.failed,
        'erpLastError': errorText.length > 400
          ? errorText.substring(0, 400)
          : errorText,
        'erpFailedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // لا شيء: الفشل يُكتشف أيضاً من findUnfulfilledOrders
      // (الطلب بلا linkedInvoiceId رغم حالة تستوجب التنفيذ)
    }
  }

  /// [إصلاح P1 — التقرير 5.1.5] إعادة معالجة طلب فشل تنفيذه أو
  /// تعطل لنظام المحاسبي غير المفعّل — تُستدعى من شاشة فحص الاتساق.
  /// يُرجع معرف الفاتورة أو null.
  static Future<String?> retryFulfillment(
    String groupId,
    String orderId,
  ) async {
    final order = await _firestore
        .collection('store_orders')
        .doc(groupId)
        .collection('items')
        .doc(orderId)
        .get();
    if (!order.exists) {
      throw StateError(tr('الطلب غير موجود.'));
    }
    final model = StoreOrderModel.fromFirestore(order);
    if ((model.linkedInvoiceId ?? '').isNotEmpty) {
      return model.linkedInvoiceId; // منفذ مسبقاً
    }
    // [إصلاح] الطلب المعلق الذي فشل تنفيذه سابقاً (أو كان النظام
    // المحاسبي معطلاً) يُؤكد تلقائياً عند إعادة المعالجة — فالتنفيذ
    // المحاسبي (خصم مخزون + فاتورة) لا يصح على طلب غير مؤكد.
    Map<String, dynamic>? statusUpdate;
    if (model.status == OrderStatus.pending) {
      statusUpdate = {
        'status': OrderStatus.confirmed.name,
        'statusHistory': FieldValue.arrayUnion([
          OrderStatusUpdate(
            status: OrderStatus.confirmed,
            note: tr('تأكيد تلقائي عند إعادة التنفيذ المحاسبي'),
            timestamp: DateTime.now(),
            updatedBy: FirebaseAuth.instance.currentUser?.uid,
          ).toMap(),
        ]),
        'confirmedAt': FieldValue.serverTimestamp(),
      };
    }
    return fulfillOrder(
      groupId: groupId,
      order: model,
      statusUpdate: statusUpdate,
    );
  }

  /// بناء بيانات فاتورة البيع من طلب المتجر (بنفس بنية فواتير
  /// التطبيق حتى تعمل التقارير والقيود التلقائية دون تعديل) —
  /// [P0] ببنود وإجماليات معتمدة من بيانات المنتج فقط، لا قيم العميل.
  /// [M1 — تقرير المراجعة الشاملة] الشحن المعتمد من إعدادات المتجر
  /// يظهر في الفاتورة (summary.total و finalTotal) ويُقيّد إيراداً
  /// على حساب "إيرادات أخرى 4103" في قيد البيع (انظر
  /// AccountingService.buildInvoiceEntryData).
  static Map<String, dynamic> _buildInvoiceData(
    StoreOrderModel order, {
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double total,
    double shippingFee = 0,
  }) {
    return {
      'invoiceNumber': 'STORE-${order.orderNumber}',
      'type': 'بيع',
      'date': (order.createdAt ?? DateTime.now()).toIso8601String(),
      'createdAt': FieldValue.serverTimestamp(),
      'customer': {
        'name': order.customerInfo.name,
        'phone': order.customerInfo.phone,
        'address': order.shippingAddress.formattedAddress,
      },
      'items': items,
      'summary': {
        'subTotal': subtotal,
        'discountValue': 0, // لا خصم من العميل في الدفاتر
        'taxPercent': 0,
        'taxValue': 0.0,
        'total': total, // المنتجات + الشحن المعتمد [M1]
      },
      'baseTotal': subtotal,
      'finalTotal': total,
      'shippingFee': shippingFee, // [M1] شحن معتمد من إعدادات المتجر
      'paymentMethod': order.paymentMethod == PaymentMethod.cashOnDelivery
          ? 'كاش'
          : 'تحويل بنكي',
      'isPaid': order.isPaid,
      'isPending': !order.isPaid,
      'isDelayed': false,
      'thereIsReturn': false,
      'source': 'store_order',
      'sourceOrderId': order.id,
      'sourceOrderNumber': order.orderNumber,
      'erpAuthoritativePricing': true, // وسم التسعير المعتمد
    };
  }

  /// اكتشاف طلبات المتجر المدفوعة/المؤكدة التي لم تُنفذ بعد في ERP —
  /// أو التي فشل تنفيذها [P1] — تُستخدم في شاشة فحص الاتساق.
  static Future<List<Map<String, dynamic>>> findUnfulfilledOrders(
      String groupId) async {
    final snap = await _firestore
        .collection('store_orders')
        .doc(groupId)
        .collection('items')
        .get();
    final result = <Map<String, dynamic>>[];
    for (final doc in snap.docs) {
      final order = StoreOrderModel.fromFirestore(doc);
      if (order.isCancelled) continue; // الملغي لا يُنفذ ولا يُعاد
      final failed = order.erpStatus == StoreErpStatus.failed ||
          order.erpStatus == StoreErpStatus.pendingAccounting;
      if (!shouldFulfill(order) && !failed) continue;
      if ((order.linkedInvoiceId ?? '').isNotEmpty) continue;
      result.add({
        'orderId': doc.id,
        'orderNumber': order.orderNumber,
        'customer': order.customerInfo.name,
        'total': order.total,
        'itemsCount': order.items.length,
        'erpStatus': order.erpStatus,
        'erpLastError': order.erpLastError,
      });
    }
    return result;
  }
}

