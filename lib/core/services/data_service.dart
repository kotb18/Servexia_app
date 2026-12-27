import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/audit_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';
import 'package:maintenance/core/models/shared_models.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// خدمة Firebase للتعامل مع الفواتير مع دعم Pagination
class InvoiceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const int pageSize = 5; // عدد الفواتير في كل صفحة

  /// الحصول على جميع الفواتير مع Pagination
  Stream<List<Invoice>> getInvoicesWithPagination(
    String groupId, {
    int pageSize = InvoiceService.pageSize,
  }) {
    return _firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .orderBy('createdAt', descending: true)
        .limit(pageSize)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => Invoice.fromFirestore(doc))
              .toList();
        });
  }

  /// الحصول على الفواتير بشكل متدرج (Pagination)
  Future<List<Invoice>> getNextPage(
    String groupId,
    DocumentSnapshot? lastDocument, {
    int pageSize = InvoiceService.pageSize,
  }) async {
    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .limit(pageSize);

      if (lastDocument != null) {
        query = query.startAfterDocument(lastDocument);
      }

      final snapshot = await query.get();
      return snapshot.docs.map((doc) => Invoice.fromFirestore(doc)).toList();
    } catch (e) {
      AppLog.d('خطأ في جلب الصفحة التالية: $e');
      return [];
    }
  }

  /// الحصول على جميع الفواتير من مجموعة معينة
  Query<Map<String, dynamic>> getInvoicesQuery(
    String groupId, {
    String? customerId, // لفلترة فواتير عميل محدد
    String? type, // 'بيع', 'شراء', 'صيانة', 'مرتجع', 'عرض سعر'
    String? paymentMethod, // 'كاش', 'شيك', 'تحويل بنكي'...
    String? installmentStatus, // 'مدفوع', 'معلق', 'متأخر'
    DateTime? fromDate,
    DateTime? toDate,
    String? searchText, // يتطلب حقل clientNameLower في Firestore
    bool excludeReturns = false,
    bool excludeMaintenance = false,
    bool excludeQuotes = false,
  }) {
    Query<Map<String, dynamic>> query = _firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .orderBy('createdAt', descending: true);

    // فلترة العميل (للشاشة القادمة من شاشة العملاء)
    if (customerId != null && customerId.isNotEmpty) {
      query = query.where('customer.id', isEqualTo: customerId);
    }

    // فلترة النوع
    if (type != null && type.isNotEmpty && type != 'الكل') {
      query = query.where('type', isEqualTo: type);
    }

    // فلترة طريقة الدفع
    if (paymentMethod != null &&
        paymentMethod.isNotEmpty &&
        paymentMethod != 'الكل') {
      query = query.where('paymentMethod', isEqualTo: paymentMethod);
    }

    // فلترة الأقساط (يفترض وجود هذه الحقول في Firestore)
    if (installmentStatus != null &&
        installmentStatus.isNotEmpty &&
        installmentStatus != 'الكل') {
      if (installmentStatus == 'مدفوع') {
        query = query.where('isPaid', isEqualTo: true);
      } else if (installmentStatus == 'معلق') {
        query = query.where('isPending', isEqualTo: true);
      } else if (installmentStatus == 'متأخر') {
        query = query.where('isDelayed', isEqualTo: true);
      }
    }

    // فلترة التاريخ (createdAt يجب أن يكون Timestamp)
    if (fromDate != null) {
      query = query.where(
        'createdAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(
          DateTime(fromDate.year, fromDate.month, fromDate.day),
        ),
      );
    }
    if (toDate != null) {
      query = query.where(
        'createdAt',
        isLessThanOrEqualTo: Timestamp.fromDate(
          DateTime(toDate.year, toDate.month, toDate.day + 1),
        ),
      );
    }

    // Firestore permits only one != filter in a query. Combine all types that
    // must be hidden into one not-in filter instead of chaining != filters.
    // [إصلاح P0-1 — مراجعة Servexia] نوع المرتجع المحفوظ فعلياً هو
    // "مرتجع بيع"/"مرتجع شراء" (يُركّب عند الحفظ) وليس "مرتجع" —
    // كان الاستبعاد يفشل فتظهر المرتجعات في منتقي الفواتير الأصلية
    // ويمكن إصدار "مرتجع مرتجع" بلا قيد محاسبي.
    final excludedTypes = <String>[
      if (excludeReturns) ...['مرتجع', 'مرتجع بيع', 'مرتجع شراء'],
      if (excludeMaintenance) 'صيانة',
      if (excludeQuotes) 'عرض سعر',
    ];
    if (excludedTypes.isNotEmpty) {
      query = query.where('type', whereNotIn: excludedTypes);
    }

    return query;
  }

  /// 🔍 Query منفصل للبحث النصي (اسم العميل أو رقم الفاتورة)
  Query<Map<String, dynamic>> searchInvoicesQuery(
    String groupId,
    String searchText,
  ) {
    final search = searchText.trim().toLowerCase();

    final isInvoiceNumber = RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(search);

    Query<Map<String, dynamic>> query = _firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .orderBy('createdAt', descending: true);

    if (isInvoiceNumber) {
      // البحث برقم الفاتورة
      query = query
          .where('invoiceNumber', isGreaterThanOrEqualTo: search)
          .where('invoiceNumber', isLessThanOrEqualTo: '$search\uf8ff');
    } else {
      // البحث باسم العميل
      query = query
          .where('customer.name', isGreaterThanOrEqualTo: search)
          .where('customer.name', isLessThanOrEqualTo: '$search\uf8ff');
    }

    return query;
  }

  /// جلب الفواتير للبحث المحلي بدون الاعتماد على حقل لاحقة جديد في Firestore.
  Future<List<Invoice>> getInvoicesForLocalSearch(String groupId) async {
    final snapshot = await _firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .get();

    final invoices = snapshot.docs
        .map((doc) => Invoice.fromFirestore(doc))
        .toList();
    invoices.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return invoices;
  }

  /// الحصول على فاتورة واحدة بناءً على معرفها
  Future<Invoice?> getInvoice(String groupId, String invoiceId) async {
    try {
      final doc = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .doc(invoiceId)
          .get();

      if (doc.exists) {
        return Invoice.fromFirestore(doc);
      }
      return null;
    } catch (e) {
      AppLog.d('خطأ في جلب الفاتورة: $e');
      return null;
    }
  }

  /// إضافة فاتورة جديدة
  Future<String?> addInvoice(String groupId, Invoice invoice) async {
    try {
      final docRef = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .add(invoice.toJson());
      return docRef.id;
    } catch (e) {
      AppLog.d('خطأ في إضافة الفاتورة: $e');
      return null;
    }
  }

  /// تحديث فاتورة موجودة
  Future<bool> updateInvoice(
    String groupId,
    String invoiceId,
    Invoice invoice,
  ) async {
    try {
      await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .doc(invoiceId)
          .update(invoice.toJson());
      return true;
    } catch (e) {
      AppLog.d('خطأ في تحديث الفاتورة: $e');
      return false;
    }
  }

  /// حذف فاتورة + حذف قيدها المحاسبي التلقائي المرتبط بها.
  ///
  /// [إصلاح P0-2 — منع حذف الفواتير المرحّلة]
  /// الفاتورة التي لها قيد محاسبي مُرحّل (auto_{invoiceId}) لا تُحذف —
  /// لأن الحذف السابق كان يمسح المستند ويحاول حذف القيد بطريقة
  /// best-effort بدون عكس حركة المخزون ولا الأقساط، فيتلف التاريخ
  /// المحاسبي والمخزني.
  ///
  /// المسار الصحيح للفاتورة المرحّلة هو [cancelInvoice] (قيد عكسي +
  /// إعادة المخزون + سجل سبب واسم المنفذ) أو إصدار مرتجع.
  ///
  /// يبقى الحذف المباشر مسموحاً فقط للفواتير غير المرحّلة (عروض
  /// الأسعار والفواتير الصفرية والفواتير قبل تفعيل النظام المحاسبي).
  Future<bool> deleteInvoice(String groupId, String invoiceId) async {
    try {
      // (1) قراءة الفاتورة والتحقق من حالتها
      final invoiceDoc = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .doc(invoiceId)
          .get();
      if (!invoiceDoc.exists) return false;
      final invoiceData = invoiceDoc.data()!;
      if (invoiceData['isCancelled'] == true) {
        throw StateError(
            'الفاتورة ملغاة — سجلها محفوظ في الدفاتر ولا يمكن حذفه.');
      }

      // (2) منع حذف أي فاتورة مُرحّلة إلى النظام المحاسبي
      final accountingActive =
          await AccountingService.isInitializedSafe(groupId);
      if (accountingActive) {
        final entryDoc = await AccountingService.entriesRef(groupId)
            .doc('auto_$invoiceId')
            .get();
        if (entryDoc.exists) {
          throw StateError(
              'لا يمكن حذف فاتورة مُرحّلة إلى النظام المحاسبي '
              '(لها قيد في دفتر اليومية). '
              'المسار الصحيح: إلغاء الفاتورة بقيد عكسي أو إصدار مرتجع.');
        }
      }

      // (3) فاتورة غير مرحّلة: الحذف آمن (عرض سعر/صفرية/قبل التفعيل)
      // [مراجعة ثانية] لا محاولة حذف قيد: القواعد تمنع حذف القيود
      // نهائياً (التاريخ المالي دائم)، وحذف مستند غير موجود يرفضه
      // Firebase أيضاً — الفحص في (2) ضمن أن لا قيد لهذه الفاتورة.
      // الحالات التاريخية النادرة (قيد بلا فاتورة) تُعالج بالإبطال
      // الموثق من شاشة فحص الاتساق لا بالحذف.
      if (accountingActive) {
        final recheck = await AccountingService.entriesRef(groupId)
            .doc('auto_$invoiceId')
            .get();
        if (recheck.exists) {
          throw StateError(
              'ظهر قيد للفاتورة أثناء الحذف — استخدم الإلغاء بقيد عكسي بدل الحذف.');
        }
      }
      await invoiceDoc.reference.delete();
      // [إصلاح خطة 8] سجل تدقيق لحذف فاتورة غير مرحّلة
      await AuditService.log(groupId,
          action: AuditService.invoiceDeleted,
          details: 'حذف فاتورة غير مرحّلة '
              '"${(invoiceData['invoiceNumber'] ?? '').toString()}" '
              '(${(invoiceData['type'] ?? '').toString()})',
          affectedIds: {'invoice': invoiceId});
      return true;
    } on StateError {
      rethrow; // رسائل الحماية تصل للمستخدم كما هي
    } catch (e) {
      AppLog.d('خطأ في حذف الفاتورة: $e');
      return false;
    }
  }

  /// [إصلاح P0-2 + خطة 1-2] إلغاء فاتورة مرحّلة بمسار محاسبي سليم:
  ///  1. قيد عكسي (cancel_{invoiceId}) يعكس كل سطور قيد الفاتورة الأصلي.
  ///  2. عكس حركة المخزون: إعادة الكميات المباعة وخصم المشتراة
  ///     مع تسجيل حركة مخزنية موثّقة باسم الملغي.
  ///  3. عكس أثر المرتجع على الفاتورة الأصل إن كانت الفاتورة مرتجعاً.
  ///  4. وسم الفاتورة (isCancelled) مع السبب واسم المنفذ والوقت —
  ///     لا حذف فيُحفظ التاريخ المحاسبي كاملاً.
  ///  5. توثيق العملية في سجل التدقيق.
  Future<bool> cancelInvoice(
    String groupId,
    String invoiceId, {
    required String reason,
  }) async {
    try {
      if (reason.trim().isEmpty) {
        throw StateError('سبب إلغاء الفاتورة مطلوب للتدقيق.');
      }
      final user = FirebaseAuth.instance.currentUser;
      final performedByName =
          user?.displayName ?? user?.email ?? user?.uid ?? '';

      final invoiceRef = _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .doc(invoiceId);
      final invoiceDoc = await invoiceRef.get();
      if (!invoiceDoc.exists) {
        throw StateError('الفاتورة غير موجودة.');
      }
      final invoiceData = invoiceDoc.data()!;
      if (invoiceData['isCancelled'] == true) {
        throw StateError('الفاتورة ملغاة بالفعل.');
      }

      final firestore = _firestore;
      await firestore.runTransaction((transaction) async {
        // (0) [إصلاح L1 — تقرير المراجعة الثالثة] حمايات قبل التنفيذ
        // (أ) لا إلغاء فاتورة عليها أقساط محصّلة أو سندات متحصّلة —
        //     كان الإلغاء يزيل الدين من الدفاتر ويترك النقد المحصل
        //     بلا عكس — عجز سري وغير موثق. يجب أولاً عكس سندات
        //     التحصيل (إلغاء السند) ثم إلغاء الفاتورة.
        final collectedInstallments =
            ((invoiceData['installments'] as List<dynamic>? ?? [])
                    .whereType<Map>()
                    .where((i) => (i['status'] ?? '').toString() == 'تم')
                    .length);
        if (collectedInstallments > 0) {
          throw StateError(
              'لا يمكن إلغاء فاتورة عليها {n} قسطاً محصّلاً — عكس سندات التحصيل أولاً (إلغاء السند) ثم أعد إلغاء الفاتورة، '
                  'حتى لا يزول الدين من الدفاتر ويبقى النقد المحصل بلا عكس.'
                  .replaceAll('{n}', '$collectedInstallments'));
        }

        // ============ [إصلاح N2 — تقرير v3 Update] ============
        // كل قراءات المعاملة أولاً ثم كل كتاباتها: كانت قراءات المخزون
        // (خطوة 3) والفاتورة الأصلية للمرتجع (خطوة 4) تحدث **بعد**
        // كتابة قيد الإلغاء (خطوة 2)، وقراءة أي مستند بعد كتابة داخل
        // معاملة Firestore تُرفض على نسخة الويب — فيفشل إلغاء الفاتورة
        // كله. أُعيد ترتيب المراحل: القيود (القيد الأصلي، المخزون،
        // الفاتورة الأصلية) ثم الكتابات (القيد العكسي والمخزون والوسوم).

        // (1) قراءة القيد الأصلي داخل المعاملة
        final entryRef =
            AccountingService.entriesRef(groupId).doc('auto_$invoiceId');
        final entrySnap = await transaction.get(entryRef);

        // (2) بناء قيد عكسي إن وُجد قيد أصلي (بناء فقط — الكتابة بعد
        //     اكتمال كل القراءات في خطوة 2-ب أدناه)
        Map<String, dynamic>? cancelData;
        if (entrySnap.exists) {
          cancelData = AccountingService.buildCancellationEntryData(
            invoiceId: invoiceId,
            originalEntryData: entrySnap.data()!,
            reason: reason,
            performedByName: performedByName,
          );
        }

        // (3-أ) عكس حركة المخزون: حساب الدلتا لكل صنف وقراءة المخزون
        //      للأصناف التي ستُرد منها كمية — **قبل أي كتابة** [إصلاح N2]
        final type = (invoiceData['type'] ?? '').toString();
        final items = (invoiceData['items'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .toList();
        final stockRefs =
            <String, DocumentReference<Map<String, dynamic>>>{};
        final stockItems = <Map<String, dynamic>>[];
        final deltas = <double>[];
        for (final raw in items) {
          final item = Map<String, dynamic>.from(raw);
          final itemId = (item['itemId'] ?? '').toString();
          final qty = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
          if (itemId.isEmpty || qty <= 0) continue;
          final stockRef = firestore
              .collection('inventory')
              .doc(groupId)
              .collection('items')
              .doc(itemId);

          double delta = 0; // انعكاس الكمية حسب نوع الفاتورة/المرتجع
          if (type == 'بيع') {
            delta = qty; // إعادة ما صُرف للبيع
          } else if (type == 'شراء') {
            delta = -qty; // رد ما أُضيف بالشراء
          } else if (type == 'مرتجع بيع') {
            delta = -qty; // عكس إعادة البضاعة
          } else if (type == 'مرتجع شراء') {
            delta = qty; // عكس رد البضاعة للمورد
          } else {
            continue;
          }

          // [إصلاح L1 — تقرير المراجعة الثالثة] فحص الكمية السالبة
          // **داخل المعاملة** وليس بعدها: إلغاء شراء (أو مرتجع بيع)
          // قد يجعل المخزون سالباً إذا صُرفت البضاعة بعد قيدها —
          // الفحص كان بعد المعاملة فيُرفض الإلغاء بعد تنفيذ جزء منه.
          if (delta < 0) {
            final stockSnap = await transaction.get(stockRef);
            final available =
                (stockSnap.data()?['quantity'] as num?)?.toDouble() ?? 0;
            if (available < qty) {
              throw StateError(
                  'لا يمكن إلغاء الفاتورة — الكمية المتاحة من '
                  '${(item['name'] ?? itemId).toString()} في المخزون '
                  '(${available.toStringAsFixed(2)}) أقل من الكمية '
                  'المراد ردها (${qty.toStringAsFixed(2)}) — صُرفت بضاعة أحدث، '
                  'راجع حركات المخزون أولاً.');
            }
          }

          stockRefs[itemId] = stockRef;
          stockItems.add(item);
          deltas.add(delta);
        }

        // (4-أ) قراءة الفاتورة الأصلية للمرتجع وحساب الكميات المحدثة —
        //      **قبل أي كتابة** [إصلاح N2]
        final originalInvoiceId =
            (invoiceData['originalInvoiceId'] ?? '').toString();
        final isReturn = type.startsWith('مرتجع');
        DocumentReference<Map<String, dynamic>>? originalRef;
        Map<String, dynamic>? updatedReturned;
        if (isReturn && originalInvoiceId.isNotEmpty) {
          originalRef = firestore
              .collection('invoices')
              .doc(groupId)
              .collection('items')
              .doc(originalInvoiceId);
          final originalSnap = await transaction.get(originalRef);
          if (originalSnap.exists) {
            final originalData = originalSnap.data()!;
            final returnedQty =
                (originalData['returnedQuantities'] as Map<String, dynamic>? ?? {});
            final updated = Map<String, dynamic>.from(returnedQty);
            for (final raw in items) {
              final item = Map<String, dynamic>.from(raw);
              final itemId = (item['itemId'] ?? '').toString();
              final qty = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
              if (itemId.isEmpty) continue;
              final prev = (updated[itemId] as num?)?.toDouble() ?? 0;
              final remaining = (prev - qty).clamp(0, double.infinity);
              if (remaining <= 0) {
                updated.remove(itemId);
              } else {
                updated[itemId] = remaining;
              }
            }
            updatedReturned = updated;
          }
        }

        // ===== الكتابات — بعد اكتمال كل القراءات =====

        // (2-ب) كتابة القيد العكسي (فاتورة مرحّلة) + المجاميع الشهرية
        if (cancelData != null) {
          transaction.set(
              AccountingService.entriesRef(groupId).doc('cancel_$invoiceId'),
              cancelData);
          // [إصلاح M7] المجاميع الشهرية — قيد الإلغاء قيد حقيقي
          final cancelLines =
              (cancelData['lines'] as List<dynamic>? ?? [])
                  .whereType<Map>()
                  .map((l) =>
                      JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
                  .toList();
          final cancelDate = DateTime.tryParse(
                  (cancelData['date'] ?? '').toString()) ??
              DateTime.now();
          await MonthlyTotalsService.applyLinesInTransaction(
              transaction, groupId, cancelDate, cancelLines);
        }

        // (3-ب) خصم/إعادة كميات المخزون + سجل حركة معكوس لكل صنف
        for (var i = 0; i < stockItems.length; i++) {
          final item = stockItems[i];
          final itemId = (item['itemId'] ?? '').toString();
          final qty = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
          final delta = deltas[i];
          final stockRef = stockRefs[itemId]!;
          transaction.update(stockRef, {
            'quantity': FieldValue.increment(delta),
          });
          transaction.set(stockRef.collection('movements').doc(), {
            'type': delta > 0 ? 'in' : 'out',
            'qty': qty,
            'unit': (item['unit'] ?? 'unit').toString(),
            'note': 'عكس حركة إلغاء الفاتورة '
                '${(invoiceData['invoiceNumber'] ?? '').toString()} — $reason',
            'createdBy': performedByName,
            'createdAt': FieldValue.serverTimestamp(),
            'invoiceId': invoiceId,
          });
        }

        // (4-ب) عكس أثر المرتجع على الفاتورة الأصلية
        if (originalRef != null && updatedReturned != null) {
          transaction.update(originalRef, {
            'returnedQuantities': updatedReturned,
            'returnIds': FieldValue.arrayRemove([invoiceId]),
          });
        }

        // (5) وسم الفاتورة كملغاة (بدون حذف — حفاظاً على التاريخ)
        transaction.update(invoiceRef, {
          'isCancelled': true,
          'cancelledAt': FieldValue.serverTimestamp(),
          'cancelledBy': performedByName,
          'cancelReason': reason.trim(),
        });
      });

      // (6) سجل التدقيق
      await AuditService.log(
        groupId,
        action: AuditService.invoiceCancelled,
        details: 'إلغاء الفاتورة '
            '"${(invoiceData['invoiceNumber'] ?? '').toString()}" '
            '(${(invoiceData['type'] ?? '').toString()}) — السبب: $reason'
            '${performedByName.isEmpty ? '' : ' — بواسطة: $performedByName'}',
        affectedIds: {'invoice': invoiceId},
      );
      return true;
    } on StateError {
      rethrow;
    } catch (e) {
      AppLog.d('خطأ في إلغاء الفاتورة: $e');
      return false;
    }
  }

  /// تحديث حالة القسط
  ///
  /// [إصلاح P0-5 — مراجعة Servexia] حماية النزاهة المحاسبية: يُمنع
  /// ضبط الحالة "تم" (مدفوع) من هنا — كان هذا المسار يعلّم القسط
  /// مدفوعاً بلا سند قبض ولا قيد محاسبي ولا حركة نقدية، فتقول
  /// الفاتورة "مدفوعة" بينما مديونية العميل (1103) قائمة في الدفاتر.
  /// التحصيل الفعلي يتم حصراً عبر PaymentService.collectInstallment
  /// (سند + قيد + تحديث الحالة في معاملة واحدة). الأعلام التشخيصية
  /// (معلق/متأخر) مسموح بها لأنها لا تدّعي حركة نقدية.
  Future<bool> updateInstallmentStatus(
    String groupId,
    String invoiceId,
    int installmentNumber,
    String newStatus,
  ) async {
    if (newStatus == 'تم') {
      throw StateError(
        'تحصيل القسط يتم من شاشة التحصيل فقط (سند قبض + قيد محاسبي) — '
        'لا يمكن تعليمه مدفوعاً يدوياً.',
      );
    }
    try {
      final invoice = await getInvoice(groupId, invoiceId);
      if (invoice != null) {
        final updatedInstallments = invoice.installments.map((inst) {
          if (inst.number == installmentNumber) {
            return inst.copyWith(status: newStatus);
          }
          return inst;
        }).toList();

        final updatedInvoice = invoice.copyWith(
          installments: updatedInstallments,
        );
        return await updateInvoice(groupId, invoiceId, updatedInvoice);
      }
      return false;
    } catch (e) {
      AppLog.d('خطأ في تحديث حالة القسط: $e');
      return false;
    }
  }

  /// الحصول على إحصائيات الفواتير
  Future<InvoiceStatistics> getStatistics(String groupId) async {
    try {
      // ─── [تحسين تكلفة Firestore] ───
      // كانت هذه الدالة تقرأ كل فواتير المجموعة كاملة لحساب الإحصائيات.
      // الآن تُحسب الإجماليات والعدّادات عبر استعلامات التجميع
      // count()/sum() التي تُنفَّذ على السيرفر وتُنقل النتيجة فقط —
      // نفس الأرقام تماماً بدون نقل أي مستند فاتورة كامل.
      final items = _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items');

      final totalInvoices = (await items.count().get()).count ?? 0;

      final salesAgg = await items
          .where('type', isEqualTo: 'بيع')
          .aggregate(count(), sum('summary.total'))
          .get();
      final salesCount = salesAgg.count ?? 0;
      final totalSales = salesAgg.getSum('summary.total') ?? 0.0;

      final purchasesAgg = await items
          .where('type', isEqualTo: 'شراء')
          .aggregate(count(), sum('summary.total'))
          .get();
      final purchasesCount = purchasesAgg.count ?? 0;
      final totalPurchases = purchasesAgg.getSum('summary.total') ?? 0.0;

      // ─── إحصائيات الأقساط ───
      // تفاصيل الأقساط (قيمة/مدفوع/متأخر) مخزّنة داخل مستند الفاتورة
      // (payment1..N) فلا يمكن تجميعها في السيرفر؛ لذلك تُقرأ الفواتير
      // ذات الأقساط فقط — الفلترة عبر payment1.number مطابقة تماماً
      // لشرط invoice.hasInstallments،
      // والحساب المحلي كما كان تماماً.
      double totalInstallments = 0;
      int invoicesWithInstallments = 0;
      int paidInstallmentsCount = 0;
      int overdueInstallmentsCount = 0;

      // بدون orderBy حتى لا تُستبعد فواتير ينقصها createdAt.
      final installmentsSnap = await items
          .where('payment1.number', isGreaterThanOrEqualTo: 0)
          .get();
      for (final doc in installmentsSnap.docs) {
        final invoice = Invoice.fromFirestore(doc);
        if (!invoice.hasInstallments) continue;
        invoicesWithInstallments++;
        totalInstallments += invoice.installments.fold(
          0.0,
          (sum, inst) => sum + inst.value,
        );
        paidInstallmentsCount += invoice.installments
            .where((inst) => inst.isPaid)
            .length;
        overdueInstallmentsCount += invoice.overdueInstallmentsCount;
      }

      return InvoiceStatistics(
        totalSales: totalSales,
        totalPurchases: totalPurchases,
        salesCount: salesCount,
        purchasesCount: purchasesCount,
        totalInvoices: totalInvoices,
        averageSaleAmount: salesCount > 0 ? totalSales / salesCount : 0,
        averagePurchaseAmount: purchasesCount > 0
            ? totalPurchases / purchasesCount
            : 0,
        totalInstallments: totalInstallments,
        invoicesWithInstallments: invoicesWithInstallments,
        paidInstallmentsCount: paidInstallmentsCount,
        overdueInstallmentsCount: overdueInstallmentsCount,
      );
    } catch (e) {
      AppLog.d('خطأ في جلب الإحصائيات: $e');
      return InvoiceStatistics();
    }
  }

  /// البحث عن فواتير بناءً على الفلتر
  ///
  /// فلاتر المساواة تُطبَّق في السيرفر لتقليل القراءات، وباقي الفلاتر
  /// محلية. بدون orderBy أو حدود: نفس المستندات ونفس الترتيب الأصلي.
  Future<List<Invoice>> searchInvoices(
    String groupId,
    InvoiceFilter filter,
  ) async {
    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items');
      if (filter.type != null && filter.type!.isNotEmpty) {
        query = query.where('type', isEqualTo: filter.type);
      }
      // «كاش» هي القيمة الافتراضية للمستندات القديمة التي ينقصها الحقل،
      // فلا تُفلتر في السيرفر حتى لا تُستبعد.
      if (filter.paymentMethod != null &&
          filter.paymentMethod!.isNotEmpty &&
          filter.paymentMethod != tr('كاش')) {
        query = query.where('paymentMethod', isEqualTo: filter.paymentMethod);
      }

      final snapshot = await query.get();
      final results = snapshot.docs
          .map((doc) => Invoice.fromFirestore(doc))
          .where(filter.matches)
          .toList();

      return results;
    } catch (e) {
      AppLog.d('خطأ في البحث عن الفواتير: $e');
      return [];
    }
  }

  /// الحصول على الفواتير حسب النوع
  Future<List<Invoice>> getInvoicesByType(String groupId, String type) async {
    try {
      final snapshot = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .where('type', isEqualTo: type)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs.map((doc) => Invoice.fromFirestore(doc)).toList();
    } catch (e) {
      AppLog.d('خطأ في جلب الفواتير حسب النوع: $e');
      return [];
    }
  }

  /// الحصول على الفواتير في نطاق تاريخي معين
  Future<List<Invoice>> getInvoicesByDateRange(
    String groupId,
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final snapshot = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .where('date', isGreaterThanOrEqualTo: startDate.toIso8601String())
          .where('date', isLessThanOrEqualTo: endDate.toIso8601String())
          .orderBy('date', descending: true)
          .get();

      return snapshot.docs.map((doc) => Invoice.fromFirestore(doc)).toList();
    } catch (e) {
      AppLog.d('خطأ في جلب الفواتير حسب التاريخ: $e');
      return [];
    }
  }

  /// الحصول على الفواتير حسب طريقة الدفع
  Future<List<Invoice>> getInvoicesByPaymentMethod(
    String groupId,
    String paymentMethod,
  ) async {
    try {
      final snapshot = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .where('paymentMethod', isEqualTo: paymentMethod)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs.map((doc) => Invoice.fromFirestore(doc)).toList();
    } catch (e) {
      AppLog.d('خطأ في جلب الفواتير حسب طريقة الدفع: $e');
      return [];
    }
  }

  /// الحصول على الفواتير التي تحتوي على أقساط
  Future<List<Invoice>> getInvoicesWithInstallments(String groupId) async {
    try {
      final snapshot = await _firestore
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map((doc) => Invoice.fromFirestore(doc))
          .where((invoice) => invoice.hasInstallments)
          .toList();
    } catch (e) {
      AppLog.d('خطأ في جلب الفواتير التي تحتوي على أقساط: $e');
      return [];
    }
  }

  /// الحصول على الأقساط المتأخرة
  Future<List<Map<String, dynamic>>> getOverdueInstallments(
    String groupId,
  ) async {
    try {
      final invoices = await getInvoicesWithInstallments(groupId);
      final overdueInstallments = <Map<String, dynamic>>[];

      for (final invoice in invoices) {
        for (final installment in invoice.installments) {
          if (installment.isOverdue) {
            overdueInstallments.add({
              'invoiceNumber': invoice.invoiceNumber,
              'customerName': invoice.customerName,
              'installment': installment,
              'invoiceId': invoice.id,
            });
          }
        }
      }

      return overdueInstallments;
    } catch (e) {
      AppLog.d('خطأ في جلب الأقساط المتأخرة: $e');
      return [];
    }
  }
}

/// نموذج إحصائيات الفواتير (محدث)
class InvoiceStatistics {
  final double totalSales;
  final double totalPurchases;
  final int salesCount;
  final int purchasesCount;
  final int totalInvoices;
  final double averageSaleAmount;
  final double averagePurchaseAmount;
  final double totalInstallments; // إجمالي قيمة الأقساط
  final int invoicesWithInstallments; // عدد الفواتير التي تحتوي على أقساط
  final int paidInstallmentsCount; // عدد الأقساط المدفوعة
  final int overdueInstallmentsCount; // عدد الأقساط المتأخرة

  InvoiceStatistics({
    this.totalSales = 0,
    this.totalPurchases = 0,
    this.salesCount = 0,
    this.purchasesCount = 0,
    this.totalInvoices = 0,
    this.averageSaleAmount = 0,
    this.averagePurchaseAmount = 0,
    this.totalInstallments = 0,
    this.invoicesWithInstallments = 0,
    this.paidInstallmentsCount = 0,
    this.overdueInstallmentsCount = 0,
  });

  /// [إصلاح P0-2 — مراجعة Servexia] هامش نقدي تقديري (مبيعات −
  /// مشتريات) — ليس ربحاً محاسبياً (لا مصروفات، يتضمن الضريبة وزيادة
  /// التقسيط، ولا يعتد بالمخزون آخر المدة). صافي الربح المعتمد
  /// يُحسب من القيود عبر AccountingService.computeNetProfitFromJournal.
  @Deprecated(
    'استخدم هامش cashMargin للعرض أو computeNetProfitFromJournal للربح المحاسبي',
  )
  double get profit => totalSales - totalPurchases;

  /// هامش نقدي تقديري (مبيعات − مشتريات) — بلا دلالة ربح محاسبي
  double get cashMargin => totalSales - totalPurchases;

  /// إجمالي المبلغ (المبيعات + المشتريات)
  double get totalAmount => totalSales + totalPurchases;

  /// نسبة الأقساط المدفوعة
  double get paidInstallmentsPercentage {
    final totalInstallmentsCount =
        paidInstallmentsCount + (totalInstallments > 0 ? 1 : 0);
    if (totalInstallmentsCount == 0) return 0;
    return (paidInstallmentsCount / totalInstallmentsCount) * 100;
  }
}
