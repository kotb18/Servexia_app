import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:maintenance/features/store/store_erp_service.dart';
import 'package:maintenance/features/store/store_order_model.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== [إصلاح C1 + M2 + M5 — تقرير المراجعة الشاملة] ===
/// إنشاء طلبات المتجر صار عبر الدالة السحابية «placeStoreOrder» فقط:
///  - [C1] شاشة الدفع كانت تكتب مستند جذر store_orders/{groupId} بلا
///    أي قاعدة سماح فترفض Firestore الكتابة ويتراجع كل طلب قبل أن
///    يبدأ — أُزيلت تلك الكتابة نهائياً (الطلب يُحفظ في items).
///  - [M2] الدالة السحابية تتحقق من الكميات (أكبر من صفر) وتسعّر من
///    بيانات المنتج الرسمية، ولا تقبل paymentStatus=paid من العميل.
///  - [M5] رقم الطلب يُولّد على عداد خادمي — لا يقفز أي عميل بالأرقام.
class StoreOrderService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  CollectionReference get _orders => _firestore.collection('store_orders');

  // إنشاء طلب جديد — عبر الدالة السحابية حصراً
  Future<StoreOrderModel> createOrder(StoreOrderModel order) async {
    final callable = _functions.httpsCallable(
      'placeStoreOrder',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
    );
    final result = await callable.call<Map<String, dynamic>>({
      'groupId': order.storeId,
      'items': order.items
          .map((item) => {
                'productId': item.inventoryItemId.isNotEmpty
                    ? item.inventoryItemId
                    : item.productId,
                'quantity': item.quantity,
                if (item.selectedColor != null)
                  'selectedColor': item.selectedColor,
                if (item.selectedSize != null)
                  'selectedSize': item.selectedSize,
                if (item.selectedAttributes != null)
                  'selectedAttributes': item.selectedAttributes,
              })
          .toList(),
      'customerInfo': {
        'name': order.customerInfo.name,
        'phone': order.customerInfo.phone,
        if (order.customerInfo.email != null)
          'email': order.customerInfo.email,
        if (order.customerInfo.whatsapp != null)
          'whatsapp': order.customerInfo.whatsapp,
      },
      'shippingAddress': order.shippingAddress.toMap(),
      'paymentMethod': order.paymentMethod.name,
      if (order.notes != null) 'notes': order.notes,
    });

    final data = result.data;
    final serverOrderNumber = (data['orderNumber'] ?? '').toString();

    return order.copyWith(
      id: (data['orderId'] ?? order.id).toString(),
      orderNumber: serverOrderNumber,
      subtotal: (data['subtotal'] as num?)?.toDouble() ?? order.subtotal,
      shippingFee: (data['shippingFee'] as num?)?.toDouble() ?? order.shippingFee,
      total: (data['total'] as num?)?.toDouble() ?? order.total,
      status: OrderStatus.pending,
      paymentStatus: PaymentStatus.pending,
      createdAt: DateTime.now(),
    );
  }

  // جلب طلبات المتجر (للتاجر)
  Query getStoreOrdersQuery(
    String storeId, {
    OrderStatus? status,
    DateTime? fromDate,
    DateTime? toDate,
  }) {
    Query query = _orders
        .doc(storeId)
        .collection('items')
        .orderBy('createdAt', descending: true);

    if (status != null) {
      query = query.where('status', isEqualTo: status.name);
    }

    if (fromDate != null) {
      query = query.where('createdAt', isGreaterThanOrEqualTo: fromDate);
    }

    if (toDate != null) {
      query = query.where('createdAt', isLessThanOrEqualTo: toDate);
    }

    return query;
  }

  // جلب طلبات العميل
  Stream<List<StoreOrderModel>> getCustomerOrders(
    String groupId,
    String customerId,
  ) {
    return _orders
        .doc(groupId)
        .collection('items')
        .where('customerId', isEqualTo: customerId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => StoreOrderModel.fromFirestore(doc))
              .toList(),
        );
  }

  // جلب طلب بالـ ID
  Future<StoreOrderModel?> getOrderById(String storeId, String orderId) async {
    final doc = await _orders
        .doc(storeId)
        .collection('items')
        .doc(orderId)
        .get();
    if (!doc.exists) return null;
    return StoreOrderModel.fromFirestore(doc);
  }

  // تحديث حالة الطلب
  // [إصلاح P1 — تقرير المراجعة الثانية]: كان تحديث الحالة يسبق تنفيذ
  // ERP، فإذا فشل التكامل ظهر الطلب "منفذاً" بلا مخزون أو إيراد،
  // وكان الفشل مجرد print. الآن:
  //  - إذا كانت الحالة الجديدة تستوجب تنفيذ ERP: التنفيذ (خصم المخزون
  //    + الفاتورة + القيد) **وتحديث الحالة معاً** داخل معاملة واحدة —
  //    أو لا شيء. عند الفشل: لا تتحول الحالة، ويُوسم الطلب erpStatus
  //    = failed مع آخر خطأ (يظهر في شاشة فحص الاتساق مع زر إعادة معالجة).
  Future<void> updateOrderStatus(
    String storeId,
    String orderId,
    OrderStatus newStatus, {
    String? note,
    String? updatedBy,
    StoreOrderModel? order,
    bool notifyCustomer = true,
    bool? takeOrder,
  }) async {
    if (takeOrder == false) {
      order = await getOrderById(storeId, orderId);
    }

    if (order == null) return;

    // [إصلاح] لا تُحيي حالة طلب أُلغِي (كان التحديث المباشر يسمح بذلك
    // لو كان الطلب مُلغى في نسخة القائمة).
    if (order.isCancelled && newStatus != OrderStatus.cancelled) {
      throw StateError(tr('لا يمكن تحديث الطلب: تم إلغاؤه.'));
    }

    final statusUpdate = OrderStatusUpdate(
      status: newStatus,
      note: note,
      timestamp: DateTime.now(),
      updatedBy: updatedBy ?? FirebaseAuth.instance.currentUser?.uid,
    );

    final updates = <String, dynamic>{
      'status': newStatus.name,
      'statusHistory': FieldValue.arrayUnion([statusUpdate.toMap()]),
    };

    // تحديث التواريخ المحددة
    switch (newStatus) {
      case OrderStatus.confirmed:
        updates['confirmedAt'] = Timestamp.fromDate(DateTime.now());
        break;
      case OrderStatus.shipped:
        updates['shippedAt'] = Timestamp.fromDate(DateTime.now());
        break;
      case OrderStatus.delivered:
        updates['deliveredAt'] = Timestamp.fromDate(DateTime.now());
        break;
      // [إصلاح C5] طابع الإلغاء — يُقبل ضمن حقول إلغاء العميل في القواعد
      case OrderStatus.cancelled:
        updates['cancelledAt'] = Timestamp.fromDate(DateTime.now());
        break;
      default:
        break;
    }

    // هل تستوجب الحالة الجديدة تنفيذ ERP محاسبي؟
    final willFulfill = (order.linkedInvoiceId ?? '').isEmpty &&
        StoreErpService.wouldFulfill(order, newStatus);

    if (!willFulfill) {
      // تغيير حالة عادي لا يمس الدفاتر
      await _orders.doc(storeId).collection('items').doc(orderId).update(updates);
      return;
    }

    // [إصلاح P1] تنفيذ ERP وتحديث الحالة داخل معاملة واحدة —
    // النجاح: الحالة + المخزون + الفاتورة + القيد + التدقيق معاً.
    try {
      await StoreErpService.fulfillOrder(
        groupId: storeId,
        order: order,
        statusUpdate: updates,
      );
      // [إصلاح] تحقق دفاعي: لا تُظهر رسالة نجاح والحالة لم تتغير فعلاً
      // (كان هذا هو سبب بقاء الطلب «قيد الانتظار» بعد التأكيد).
      final after = await getOrderById(storeId, orderId);
      if (after != null && after.status != newStatus) {
        throw StateError(
          after.isCancelled
              ? tr('لا يمكن تحديث الطلب: تم إلغاؤه.')
              : tr('لم يكتمل تحديث حالة الطلب — حاول مرة أخرى.'),
        );
      }
    } catch (e) {
      // الفشل: الحالة لم تتغير، والطلب موسم صراحة بفشل التنفيذ
      // (erpStatus = failed) مع آخر خطأ — يُعالج من شاشة فحص الاتساق.
      await StoreErpService.markErpFailed(storeId, orderId, e);
      rethrow;
    }
  }

  // [إصلاح C5 — تقرير المراجعة الشاملة] إلغاء العميل لطلبه المعلق:
  // تحديث مقيّد بالقواعد على طلبه هو فقط (pending ← cancelled وبحقول
  // محددة) — كان يستعمل مسار إدارة المتجر فيُرفض دائماً.
  Future<void> cancelMyOrder(
    String storeId,
    String orderId, {
    String? reason,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError(tr('يرجى تسجيل الدخول أولاً'));
    }
    final statusUpdate = OrderStatusUpdate(
      status: OrderStatus.cancelled,
      note: (reason != null && reason.trim().isNotEmpty)
          ? trParams('إلغاء من العميل: {p1}', {'p1': reason})
          : tr('تم الإلغاء بواسطة العميل'),
      timestamp: DateTime.now(),
      updatedBy: user.uid,
    );
    await _orders.doc(storeId).collection('items').doc(orderId).update({
      'status': OrderStatus.cancelled.name,
      'statusHistory': FieldValue.arrayUnion([statusUpdate.toMap()]),
      'cancelledAt': Timestamp.fromDate(DateTime.now()),
      if (reason != null && reason.trim().isNotEmpty)
        'cancelReason': reason.trim(),
    });
  }
}
