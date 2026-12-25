import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_permissions.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/audit_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';
import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== خدمة العمليات المالية ====================
/// السندات (قبض/صرف/تحويل) — تحصيل الأقساط — الشيكات —
/// القيود المتكررة — تسوية الصندوق والبنوك — إقفال الفترات.
///
/// هيكل البيانات في Firestore:
///   accounting/{groupId}/vouchers/{id}   ← السندات
///   accounting/{groupId}/checks/{id}     ← الشيكات
///   accounting/{groupId}/recurring/{id}  ← القيود المتكررة
///   accounting/{groupId}/closings/{id}   ← سجل إقفال الفترات
class PaymentService {
  static CollectionReference<Map<String, dynamic>> vouchersRef(
          String groupId) =>
      AccountingService.rootRef(groupId).collection('vouchers');

  static CollectionReference<Map<String, dynamic>> checksRef(
          String groupId) =>
      AccountingService.rootRef(groupId).collection('checks');

  static CollectionReference<Map<String, dynamic>> recurringRef(
          String groupId) =>
      AccountingService.rootRef(groupId).collection('recurring');

  static CollectionReference<Map<String, dynamic>> closingsRef(
          String groupId) =>
      AccountingService.rootRef(groupId).collection('closings');

  static String get _userName {
    final user = FirebaseAuth.instance.currentUser;
    return user?.displayName ?? user?.email ?? '';
  }

  static JournalLineModel _debit(String code, String name, double amount) =>
      JournalLineModel(code: code, name: name, debit: amount, credit: 0);

  static JournalLineModel _credit(String code, String name, double amount) =>
      JournalLineModel(code: code, name: name, debit: 0, credit: amount);

  // ==================================================================
  //                            السندات
  // ==================================================================

  /// إنشاء سند (قبض/صرف/تحويل) مع قيده المحاسبي التلقائي:
  /// - قبض من عميل:  مدين صندوق/بنك — دائن العملاء
  /// - قبض من مورد:  مدين صندوق/بنك — دائن الموردون (استرداد)
  /// - صرف لمورد:    مدين الموردون — دائن صندوق/بنك
  /// - صرف لعميل:    مدين العملاء — دائن صندوق/بنك (رد للعميل)
  /// - صرف لحساب آخر: مدين الحساب المختار — دائن صندوق/بنك
  /// - تحويل:        مدين الحساب المحوَّل إليه — دائن الحساب المحوَّل منه
  ///
  /// [إصلاح P1-4 مرافق] السند وقيده ورقمه يُكتبون في **معاملة واحدة** —
  /// لم يبق مسار ينشئ قيداً يتيم السند أو سنداً بلا قيد.
  /// يُرجع معرف السند.
  ///
  /// [إصلاح L2/M4 — تقرير المراجعة الثالثة]
  ///  - فحص الفترة المقفلة انتقل **داخل المعاملة** (كان خارجها فيسبق
  ///    الإقفال بقيد في سباق ضيق).
  ///  - معامل [idempotencyKey] اختياري: عند تمريره يُبنى معرف السند
  ///    والقيد ثابتاً منه، فالنقر المزدوج أو التشغيل من جهازين ينشئ
  ///    سنداً واحداً فقط (الثاني يُرفض لأن المعرّف موجود) — نفس نمط
  ///    حماية الأقساط.
  static Future<String> createVoucher(
    String groupId, {
    required String type, // VoucherType
    required DateTime date,
    String partyName = '',
    String partyId = '',
    String partyType = '', // 'customer' | 'supplier' | 'other' | ''
    required double amount,
    String method = VoucherMethod.cash,
    String cashAccountCode = AccCodes.cash,
    String counterAccountCode = '', // للتحويل: الحساب المقابل
    String invoiceId = '',
    String installmentNote = '',
    String notes = '',
    String createdByName = '',
    String idempotencyKey = '',
  }) async {
    amount = AccountingService.round2(amount);
    if (amount <= 0) {
      throw StateError(tr('قيمة السند يجب أن تكون أكبر من صفر.'));
    }
    await AccountingService.ensureSystemAccounts(groupId);

    final built = _buildVoucherLines(
      type: type,
      amount: amount,
      cashAccountCode: cashAccountCode,
      counterAccountCode: counterAccountCode,
      partyType: partyType,
      partyName: partyName,
      installmentNote: installmentNote,
      notes: notes,
    );
    if (built == null) {
      throw StateError(tr('نوع سند غير معروف.'));
    }

    // حماية: لا تقييد على فترة مالية مقفلة — الفحص الفعلي داخل
    // المعاملة أدناه (المعاينة هنا للفشل المبكر فقط)
    await AccountingService.assertDateNotLocked(groupId, date);

    final firestore = FirebaseFirestore.instance;
    // [إصلاح L2] معرفات ثابتة من مفتاح منع التكرار عند تمريره —
    // وإلا معرفات عشوائية كما السابق (للمكالمات القديمة)
    final voucherDocRef = idempotencyKey.trim().isEmpty
        ? vouchersRef(groupId).doc()
        : vouchersRef(groupId).doc('voucher_$idempotencyKey');
    final entryDocRef = idempotencyKey.trim().isEmpty
        ? AccountingService.entriesRef(groupId).doc()
        : AccountingService.entriesRef(groupId)
            .doc('entry_voucher_$idempotencyKey');
    await firestore.runTransaction((transaction) async {
      // [إصلاح L2] فحص القفل داخل المعاملة نفسها
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, date);

      // [إصلاح L2] منع التكرار: مفتاح ثابت موجود مسبقاً يُرفض
      if (idempotencyKey.trim().isNotEmpty) {
        final existing = await transaction.get(voucherDocRef);
        if (existing.exists) {
          throw StateError(trParams('سبق تسجيل هذا السند (رقم {v}).',
              {'v': (existing.data()?['voucherNumber'] ?? '').toString()}));
        }
      }

      final rootSnapshot =
          await transaction.get(AccountingService.rootRef(groupId));
      final lastVoucherNumber =
          (rootSnapshot.data()?['lastVoucherNumber'] as num?)?.toInt() ?? 0;
      final lastEntryNumber =
          (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;

      final voucher = VoucherModel(
        id: voucherDocRef.id,
        voucherNumber: 'V-${lastVoucherNumber + 1}',
        type: type,
        date: date,
        partyName: partyName,
        partyId: partyId,
        partyType: partyType,
        amount: amount,
        method: method,
        cashAccountCode: cashAccountCode,
        counterAccountCode: counterAccountCode,
        invoiceId: invoiceId,
        installmentNote: installmentNote,
        notes: notes,
        entryId: entryDocRef.id,
        createdByName: createdByName,
      );

      transaction
          .set(AccountingService.rootRef(groupId), {
        'lastVoucherNumber': lastVoucherNumber + 1,
        'lastEntryNumber': lastEntryNumber + 1,
      }, SetOptions(merge: true))
          .set(voucherDocRef, voucher.toMap())
          .set(
              entryDocRef,
              _entryMapForVoucher(
                entryNumber: lastEntryNumber + 1,
                date: date,
                description: built.description,
                lines: built.lines,
                voucherId: voucherDocRef.id,
                invoiceId: invoiceId,
                createdByName: createdByName,
              ));
      // [إصلاح M7] المجاميع الشهرية داخل المعاملة نفسها
      await MonthlyTotalsService.applyLinesInTransaction(
          transaction, groupId, date, built.lines);
    });
    return voucherDocRef.id;
  }

  /// بناء سطور القيد ووصف السند (منطق مشترك بين السند المستقل
  /// وتحصيل القسط الذري) — يُرجع null لنوع سند غير معروف.
  static ({List<JournalLineModel> lines, String description})? _buildVoucherLines({
    required String type,
    required double amount,
    required String cashAccountCode,
    required String counterAccountCode,
    required String partyType,
    required String partyName,
    required String installmentNote,
    required String notes,
  }) {
    final cashName = AccCodes.name(cashAccountCode);
    final lines = <JournalLineModel>[];
    String description;

    if (type == VoucherType.transfer) {
      if (counterAccountCode.isEmpty || counterAccountCode == cashAccountCode) {
        throw StateError(
            tr('اختر حسابين مختلفين للتحويل (من/إلى).'));
      }
      final toName = AccCodes.name(counterAccountCode);
      lines.add(_debit(counterAccountCode, toName, amount));
      lines.add(_credit(cashAccountCode, cashName, amount));
      description =
          '${tr('سند تحويل')} — ${tr('من')} $cashName ${tr('إلى')} $toName';
    } else if (type == VoucherType.receipt) {
      lines.add(_debit(cashAccountCode, cashName, amount));
      final creditCode = partyType == 'supplier'
          ? AccCodes.payables
          : (counterAccountCode.isNotEmpty && partyType == 'other')
              ? counterAccountCode
              : AccCodes.receivables;
      lines.add(_credit(creditCode, AccCodes.name(creditCode), amount));
      description =
          '${tr('سند قبض')} — $partyName${installmentNote.isNotEmpty ? ' ($installmentNote)' : ''}';
    } else if (type == VoucherType.payment) {
      final debitCode = partyType == 'supplier'
          ? AccCodes.payables
          : partyType == 'customer'
              ? AccCodes.receivables
              : (counterAccountCode.isNotEmpty
                  ? counterAccountCode
                  : AccCodes.generalExpense);
      lines.add(_debit(debitCode, AccCodes.name(debitCode), amount));
      lines.add(_credit(cashAccountCode, cashName, amount));
      description =
          '${tr('سند صرف')} — $partyName${installmentNote.isNotEmpty ? ' ($installmentNote)' : ''}';
    } else {
      return null;
    }
    if (notes.isNotEmpty) {
      description = '$description — $notes';
    }
    return (lines: lines, description: description);
  }

  /// بيانات قيد السند (مشترك بين الإنشاء المستقل والتحصيل الذري للقسط)
  /// [إصلاح خطة 1-4]: كل قيد سند يُربط بمعرف سنده (voucherId)
  /// ومعرف الفاتورة إن وجد حتى تُكتشف القيود بلا مستند آلياً.
  static Map<String, dynamic> _entryMapForVoucher({
    required int entryNumber,
    required DateTime date,
    required String description,
    required List<JournalLineModel> lines,
    required String voucherId,
    String invoiceId = '',
    String createdByName = '',
  }) {
    final nonZero = lines.where((l) => l.debit > 0 || l.credit > 0).toList();
    final totalDebit =
        AccountingService.round2(nonZero.fold<double>(0, (s, l) => s + l.debit));
    final totalCredit =
        AccountingService.round2(nonZero.fold<double>(0, (s, l) => s + l.credit));
    return {
      'entryNumber': entryNumber,
      'reference': '',
      'date': date.toIso8601String(),
      'description': description,
      'source': EntrySource.voucher,
      'invoiceType': '',
      'invoiceId': invoiceId,
      'voucherId': voucherId,
      'isAutoEntry': false,
      'lines': nonZero.map((l) => l.toMap()).toList(),
      'totalDebit': totalDebit,
      'totalCredit': totalCredit,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': createdByName,
    };
  }

  /// [إصلاح M4] بيانات قيد الشيك (استلام/تحصيل/ارتداد/إلغاء) —
  /// مرتبطة بمعرف الشيك ليُكتشف القيد اليتيم آلياً ويثبّت المعرف
  /// منعًا للتكرار.
  static Map<String, dynamic> _entryMapForCheck({
    required int entryNumber,
    required DateTime date,
    required String description,
    required List<JournalLineModel> lines,
    required String checkId,
    String createdByName = '',
  }) {
    final nonZero = lines.where((l) => l.debit > 0 || l.credit > 0).toList();
    final totalDebit =
        AccountingService.round2(nonZero.fold<double>(0, (s, l) => s + l.debit));
    final totalCredit =
        AccountingService.round2(nonZero.fold<double>(0, (s, l) => s + l.credit));
    return {
      'entryNumber': entryNumber,
      'reference': '',
      'date': date.toIso8601String(),
      'description': description,
      'source': EntrySource.check,
      'invoiceType': '',
      'invoiceId': '',
      'checkId': checkId,
      'isAutoEntry': false,
      'lines': nonZero.map((l) => l.toMap()).toList(),
      'totalDebit': totalDebit,
      'totalCredit': totalCredit,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': createdByName,
    };
  }

  /// قائمة السندات (الأحدث أولاً) مع فلتر اختياري بالنوع
  static Future<List<VoucherModel>> listVouchers(String groupId,
      {String? type}) async {
    var query = vouchersRef(groupId).orderBy('date', descending: true);
    if (type != null && type.isNotEmpty) {
      query = query.where('type', isEqualTo: type);
    }
    final snap = await query.get();
    return snap.docs.map((d) => VoucherModel.fromFirestore(d)).toList();
  }

  /// حذف سند غير مرحّل فقط — [إصلاح 5.2 — تقرير المراجعة الثانية]:
  /// السند الذي له قيد محاسبي لا يُحذف أبداً (سجل مالي دائم)؛
  /// إلغاؤه يكون بقيد عكسي موثق عبر [cancelVoucher].
  static Future<void> deleteVoucher(String groupId, String voucherId) async {
    final doc = await vouchersRef(groupId).doc(voucherId).get();
    if (!doc.exists) return;
    final data = doc.data()!;
    if ((data['isCancelled'] ?? false) == true) {
      throw StateError(tr('لا يمكن حذف سند ملغى — السجل التشغيلي دائم.'));
    }
    final entryId = (data['entryId'] ?? '').toString();
    if (entryId.isNotEmpty) {
      throw StateError(tr(
          'لا يمكن حذف سند مرحّل (له قيد محاسبي). استخدم "إلغاء السند" — يُنشأ قيد عكسي موثق بدل الحذف.'));
    }
    final voucher = VoucherModel.fromFirestore(doc);
    await doc.reference.delete();
    // سجل تدقيق إلزامي — فشله يمنع اعتبار العملية ناجحة [P1]
    await AuditService.logRequired(groupId,
        action: AuditService.voucherDeleted,
        details: 'حذف السند غير المرحّل ${voucher.voucherNumber} '
            '(${voucher.type} — ${voucher.amount.toStringAsFixed(2)} — ${voucher.partyName})',
        affectedIds: {
          'voucher': voucherId,
        });
  }

  /// [إصلاح 5.2 — تقرير المراجعة الثانية] إلغاء سند مرحّل بقيد عكسي
  /// موثق بدل الحذف: العملية كلها معاملة واحدة ذرية:
  ///   1. قيد عكسي كامل لقيد السند (reversal_{entryId}) بسبب إلزامي.
  ///   2. وسم قيد السند isVoided + السبب + المنفذ.
  ///   3. وسم السند isCancelled + معرف القيد العكسي (لا حذف).
  ///   4. توثيق في سجل التدقيق داخل نفس المعاملة (fail-closed).
  /// يُمنع الإلغاء على فترة مقفلة (حماية التاريخ المالي).
  /// يُرجع معرف القيد العكسي.
  static Future<String> cancelVoucher(
    String groupId,
    String voucherId, {
    required String reason,
    String cancelledByName = '',
  }) async {
    if (reason.trim().isEmpty) {
      throw StateError(tr('سبب إلغاء السند مطلوب للتدقيق.'));
    }
    final firestore = FirebaseFirestore.instance;
    final voucherDoc = await vouchersRef(groupId).doc(voucherId).get();
    if (!voucherDoc.exists) {
      throw StateError(tr('السند غير موجود.'));
    }
    final voucherData = voucherDoc.data()!;
    if ((voucherData['isCancelled'] ?? false) == true) {
      throw StateError(tr('هذا السند ملغى مسبقاً.'));
    }
    final voucher = VoucherModel.fromFirestore(voucherDoc);
    if (voucher.entryId.isEmpty) {
      throw StateError(tr(
          'سند غير مرحّل — احذفه مباشرة بدل الإلغاء.'));
    }
    final entryRef =
        AccountingService.entriesRef(groupId).doc(voucher.entryId);
    final entryDoc = await entryRef.get();
    if (!entryDoc.exists) {
      throw StateError(tr('قيد السند غير موجود — لا شيء لعكسه.'));
    }
    // حماية: لا إلغاء على فترة مالية مقفلة
    final entryDate = entryDoc.data()!['date'] is String
        ? (DateTime.tryParse(entryDoc.data()!['date'].toString()) ??
            DateTime.now())
        : DateTime.now();
    await AccountingService.assertDateNotLocked(groupId, entryDate);

    final reversalRef = AccountingService.entriesRef(groupId)
        .doc('reversal_${voucher.entryId}');

    await firestore.runTransaction((transaction) async {
      final freshEntry = await transaction.get(entryRef);
      if (!freshEntry.exists) {
        throw StateError(tr('قيد السند غير موجود — لا شيء لعكسه.'));
      }
      if (freshEntry.data()!['isVoided'] == true) {
        throw StateError(tr('قيد السند مبطّل مسبقاً.'));
      }
      final rootSnapshot =
          await transaction.get(AccountingService.rootRef(groupId));
      final lastNumber =
          (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;
      final nextNumber = lastNumber + 1;

      final reversal = AccountingService.buildReversalEntryData(
        originalId: voucher.entryId,
        originalData: freshEntry.data()!,
        entryNumber: nextNumber,
        reason: reason,
        reversalLabel: 'إلغاء سند ${voucher.voucherNumber}',
        createdByName: cancelledByName,
      );
      if (reversal == null) {
        throw StateError(tr('قيد السند فارغ — لا شيء لعكسه.'));
      }

      transaction.set(AccountingService.rootRef(groupId),
          {'lastEntryNumber': nextNumber}, SetOptions(merge: true));
      transaction.set(reversalRef, reversal);
      transaction.update(entryRef, {
        'isVoided': true,
        'voidedAt': FieldValue.serverTimestamp(),
        'voidedBy': cancelledByName,
        'voidReason': reason,
        'reversalEntryId': reversalRef.id,
      });
      transaction.update(vouchersRef(groupId).doc(voucherId), {
        'isCancelled': true,
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': cancelledByName,
        'cancelReason': reason,
        'cancelEntryId': reversalRef.id,
      });

      AuditService.logInTransaction(
        transaction,
        groupId,
        action: AuditService.voucherCancelled,
        details: 'إلغاء السند ${voucher.voucherNumber} '
            '(${voucher.type} — ${voucher.amount.toStringAsFixed(2)} — ${voucher.partyName}) '
            'بقيد عكسي ${reversalRef.id} — السبب: $reason'
            '${cancelledByName.isEmpty ? '' : ' — بواسطة: $cancelledByName'}',
        affectedIds: {
          'voucher': voucherId,
          'entry': voucher.entryId,
          'reversalEntry': reversalRef.id,
        },
      );
    });
    return reversalRef.id;
  }

  // ==================================================================
  //                     تحصيل الأقساط وسداد الموردين
  // ==================================================================

  /// تحصيل دفعة قسط من عميل (فاتورة بيع تقسيط) أو سداد دفعة لمورد
  /// (فاتورة شراء آجل/تقسيط).
  ///
  /// [حالة قبول 3 — دالة نقية قابلة للاختبار] التحقق من حالة قسط:
  /// يرمي StateError إن كان القسط غير موجود أو مدفوعاً مسبقاً
  /// (منع التحصيل المزدوج)، ويرجع القسط المستهدف عند صلاحيته
  /// [إصلاح M3: أصبح يُرجع القسط أيضاً لمطابقة المبلغ المدخل مع قيمته].
  static Map<String, dynamic> assertInstallmentCollectable(
    List<dynamic> rawInstallments,
    int installmentNumber,
  ) {
    final target = rawInstallments.whereType<Map>().firstWhere(
      (m) => (m['number'] as num?)?.toInt() == installmentNumber,
      orElse: () => throw StateError(
          trParams('القسط رقم {n} غير موجود في الفاتورة.',
              {'n': '$installmentNumber'})),
    );
    if ((target['status'] ?? '').toString() == 'تم') {
      throw StateError(
          trParams('القسط رقم {n} مدفوع بالفعل — لا يمكن تحصيله مرتين.',
              {'n': '$installmentNumber'}));
    }
    return Map<String, dynamic>.from(target);
  }

  /// [إصلاح P1-4 + خطة 1-3 — التحصيل الذري مع منع الدفع المزدوج]
  /// كان التحديث السابق يجعل حالة القسط "مدفوع" أولاً ثم ينشئ السند،
  /// فإذا فشل السند بقي القسط مدفوعاً بلا أثر نقدي.
  ///
  /// الآن العملية كلها داخل **معاملة واحدة**:
  ///  1. قراءة الفاتورة والعدادات وأحدث إقفال داخل المعاملة.
  ///  2. منع الدفع المزدوج (idempotency) بطريقتين:
  ///     - حالة القسط داخل بيانات الفاتورة تُقرأ داخل المعاملة؛
  ///       لو أصبحت "تم" تُرفض المحاولة الثانية برسالة واضحة.
  ///     - معرف سند ثابت `installment_{invoiceId}_{n}` يُمنع كتابته مرتين
  ///       (نفس المعرف = نفس الدفعة) — حماية حتى مع ضغط زر مزدوج سريع.
  ///  3. تحديث الفاتورة + إنشاء السند + إنشاء القيد + ترقيم السندات
  ///     والقيود: كلها ترتكب معاً أو تفشل معاً.
  static Future<String> collectInstallment(
    String groupId, {
    required String invoiceId,
    required int installmentNumber,
    required double amount,
    String method = VoucherMethod.cash,
    String cashAccountCode = AccCodes.cash,
    String createdByName = '',
    DateTime? date,
  }) async {
    amount = AccountingService.round2(amount);
    if (amount <= 0) {
      throw StateError(tr('قيمة الدفعة يجب أن تكون أكبر من صفر.'));
    }
    final voucherDate = date ?? DateTime.now();
    await AccountingService.ensureSystemAccounts(groupId);

    final firestore = FirebaseFirestore.instance;
    final invoiceRef = firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .doc(invoiceId);
    // معرف السند الثابت (idempotency key) — دفعة واحدة لكل قسط
    final voucherDocRef = vouchersRef(groupId).doc('installment_${invoiceId}_$installmentNumber');
    final entryDocRef =
        AccountingService.entriesRef(groupId).doc('entry_installment_${invoiceId}_$installmentNumber');

    await firestore.runTransaction((transaction) async {
      // (1) قراءة الفاتورة داخل المعاملة (أحدث نسخة مضمونة)
      final invoiceSnap = await transaction.get(invoiceRef);
      if (!invoiceSnap.exists) {
        throw StateError(tr('الفاتورة غير موجودة.'));
      }
      final data = invoiceSnap.data()!;
      final isPurchase = (data['type'] ?? '').toString() == 'شراء';
      final partyName =
          ((data['customer'] as Map<String, dynamic>?)?['name'] ?? '')
                  .toString()
                  .isEmpty
              ? tr('عميل نقدي')
              : ((data['customer'] as Map<String, dynamic>?)?['name'] ?? '')
                  .toString();
      final invoiceNumber = (data['invoiceNumber'] ?? '').toString();

      // (2) منع الدفع المزدوج: القسط المدفوع مسبقاً يُرفض
      final rawInstallments =
          (data['installments'] as List<dynamic>? ?? []).toList();
      // دالة نقية مشتركة مع الاختبارات (حالة قبول 3)
      final targetInstallment =
          assertInstallmentCollectable(rawInstallments, installmentNumber);

      // [إصلاح M3 — تقرير المراجعة الثالثة] مطابقة المبلغ المدخل مع
      // قيمة القسط: كان أي مبلغ يُقبل ويُعلّم القسط "تم" — فيمكن تحصيل
      // جزء من القسط ويُعدّ مسدداً بالكامل. المبلغ يجب أن يساوي قيمة
      // القسط (ضمن سماحية تقريب 0.01) وإلا رُفض برسالة توضح المطلوب.
      final installmentValue =
          AccountingService.round2(
              (targetInstallment['value'] as num?)?.toDouble() ??
                  (targetInstallment['amount'] as num?)?.toDouble() ??
                  0.0);
      if (installmentValue <= 0) {
        throw StateError(trParams(
            'قيمة القسط رقم {n} غير مسجلة في الفاتورة — صحّح بيانات الفاتورة أولاً.',
            {'n': '$installmentNumber'}));
      }
      if ((amount - installmentValue).abs() >= 0.01) {
        throw StateError(trParams(
            'المبلغ المدخل {a} لا يطابق قيمة القسط رقم {n} المستحقة ({b}). '
            'يجب تحصيل القسط بكامله (الدفع الجزئي غير مدعوم).',
            {
              'a': amount.toStringAsFixed(2),
              'n': '$installmentNumber',
              'b': installmentValue.toStringAsFixed(2),
            }));
      }

      // (3) منع الدفع المزدوج: معرف السند الثابت موجود مسبقاً يُرفض
      final existingVoucher = await transaction.get(voucherDocRef);
      if (existingVoucher.exists) {
        throw StateError(
            trParams('سبق تحصيل القسط رقم {n} (السند {v}).',
                {'n': '$installmentNumber', 'v': '${(existingVoucher.data()?['voucherNumber'] ?? '').toString()}'}));
      }

      // (4) فحص الفترة المقفلة داخل المعاملة — دالة موحدة تتجاهل
      // الإقفالات المعكوسة [إصلاح M3: كان الفحص هنا يقرأ آخر سجل
      // بـ limit(1) دون تجاهل المعكوس فيستمر المنع بعد عكس الإقفال]
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, voucherDate);

      // (5) بناء سطور القيد (قبض من عميل / صرف لمورد)
      final built = _buildVoucherLines(
        type: isPurchase ? VoucherType.payment : VoucherType.receipt,
        amount: amount,
        cashAccountCode: cashAccountCode,
        counterAccountCode: '',
        partyType: isPurchase ? 'supplier' : 'customer',
        partyName: partyName,
        installmentNote:
            '${trParams('قسط {n}', {'n': '$installmentNumber'})} — $invoiceNumber',
        notes: '',
      );
      if (built == null) {
        throw StateError(tr('نوع سند غير معروف.'));
      }

      // (6) العدادات داخل المعاملة (سندات + قيود)
      final rootSnapshot =
          await transaction.get(AccountingService.rootRef(groupId));
      final lastVoucherNumber =
          (rootSnapshot.data()?['lastVoucherNumber'] as num?)?.toInt() ?? 0;
      final lastEntryNumber =
          (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;

      // (7) تحديث حالة القسط في الفاتورة
      var allPaid = rawInstallments.isNotEmpty;
      final updated = <Map<String, dynamic>>[];
      for (final raw in rawInstallments) {
        final m = Map<String, dynamic>.from(raw as Map);
        if ((m['number'] as num?)?.toInt() == installmentNumber) {
          m['status'] = 'تم';
        }
        if ((m['status'] ?? '').toString() != 'تم') allPaid = false;
        updated.add(m);
      }
      final invoiceUpdate = <String, dynamic>{'installments': updated};
      if (allPaid) {
        invoiceUpdate['isPaid'] = true;
        invoiceUpdate['isPending'] = false;
        invoiceUpdate['isDelayed'] = false;
      } else {
        invoiceUpdate['isPending'] = true;
      }
      transaction.update(invoiceRef, invoiceUpdate);

      // (8) السند + القيد داخل نفس المعاملة — كل شيء أو لا شيء
      final voucher = VoucherModel(
        id: voucherDocRef.id,
        voucherNumber: 'V-${lastVoucherNumber + 1}',
        type: isPurchase ? VoucherType.payment : VoucherType.receipt,
        date: voucherDate,
        partyName: partyName,
        partyId: '',
        partyType: isPurchase ? 'supplier' : 'customer',
        amount: amount,
        method: method,
        cashAccountCode: cashAccountCode,
        counterAccountCode: '',
        invoiceId: invoiceId,
        installmentNote:
            '${trParams('قسط {n}', {'n': '$installmentNumber'})} — $invoiceNumber',
        notes: '',
        entryId: entryDocRef.id,
        createdByName: createdByName,
      );
      transaction
          .set(AccountingService.rootRef(groupId), {
        'lastVoucherNumber': lastVoucherNumber + 1,
        'lastEntryNumber': lastEntryNumber + 1,
      }, SetOptions(merge: true))
          .set(voucherDocRef, voucher.toMap())
          .set(
              entryDocRef,
              _entryMapForVoucher(
                entryNumber: lastEntryNumber + 1,
                date: voucherDate,
                description: built.description,
                lines: built.lines,
                voucherId: voucherDocRef.id,
                invoiceId: invoiceId,
                createdByName: createdByName,
              ));
      // [إصلاح M7] المجاميع الشهرية داخل معاملة التحصيل نفسها
      await MonthlyTotalsService.applyLinesInTransaction(
          transaction, groupId, voucherDate, built.lines);
    });
    return voucherDocRef.id;
  }

  /// سداد دفعة لمورد بدون ربط بفاتورة محددة (على الحساب).
  static Future<String> paySupplier(
    String groupId, {
    required String supplierId,
    required String supplierName,
    required double amount,
    String method = VoucherMethod.cash,
    String cashAccountCode = AccCodes.cash,
    String notes = '',
    String createdByName = '',
    DateTime? date,
  }) =>
      createVoucher(
        groupId,
        type: VoucherType.payment,
        date: date ?? DateTime.now(),
        partyName: supplierName,
        partyId: supplierId,
        partyType: 'supplier',
        amount: amount,
        method: method,
        cashAccountCode: cashAccountCode,
        notes: notes,
        createdByName: createdByName,
      );

  // ==================================================================
  //                            الشيكات
  // ==================================================================

  /// تسجيل شيك جديد مع قيده:
  /// - شيك وارد من عميل:  مدين شيكات تحت التحصيل — دائن العملاء
  /// - شيك صادر لمورد:    مدين الموردون — دائن شيكات مستحقة الدفع
  ///
  /// [إصلاح M4 — تقرير المراجعة الثالثة] كان القيد يُكتب بمعاملة ثم
  /// يُكتب مستند الشيك بعملية منفصلة — انقطاع في المنتصف يترك قيداً
  /// يتيم أو شيكاً بلا قيد. الآن كل شيء في **معاملة واحدة** بمعرّف
  /// قيد ثابت (checkEntry_{checkId}) فلا يتكرر القيد مهما تكررت
  /// المحاولة، وفحص القفل داخل المعاملة.
  static Future<String> recordCheck(
    String groupId, {
    required String direction, // CheckDirection
    required String checkNumber,
    required String partyName,
    String partyId = '',
    required double amount,
    required DateTime dueDate,
    String bankName = '',
    String notes = '',
    String createdByName = '',
  }) async {
    amount = AccountingService.round2(amount);
    if (amount <= 0) {
      throw StateError(tr('قيمة الشيك يجب أن تكون أكبر من صفر.'));
    }
    if (checkNumber.trim().isEmpty) {
      throw StateError(tr('رقم الشيك مطلوب.'));
    }
    await AccountingService.ensureSystemAccounts(groupId);

    final isReceived = direction == CheckDirection.received;
    final lines = isReceived
        ? [
            _debit(AccCodes.checks, AccCodes.name(AccCodes.checks), amount),
            _credit(AccCodes.receivables, AccCodes.name(AccCodes.receivables),
                amount),
          ]
        : [
            _debit(AccCodes.payables, AccCodes.name(AccCodes.payables), amount),
            _credit(AccCodes.checksPayable,
                AccCodes.name(AccCodes.checksPayable), amount),
          ];
    final description = isReceived
        ? '${tr('شيك وارد رقم')} $checkNumber — $partyName'
        : '${tr('شيك صادر رقم')} $checkNumber — $partyName';

    final firestore = FirebaseFirestore.instance;
    final checkDocRef = checksRef(groupId).doc();
    // معرف قيد ثابت مشتق من معرف الشيك — idempotency حماية من التكرار
    final entryDocRef = AccountingService.entriesRef(groupId)
        .doc('checkEntry_${checkDocRef.id}');

    await firestore.runTransaction((transaction) async {
      // فحص القفل داخل المعاملة (تاريخ الاستحقاق هو تاريخ القيد)
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, dueDate);

      // منع التكرار: معرف القيد الثابت موجود مسبقاً يُرفض
      final existingEntry = await transaction.get(entryDocRef);
      if (existingEntry.exists) {
        throw StateError(tr('سبق تسجيل هذا الشيك — لا تكرار للقيد.'));
      }

      final rootSnapshot =
          await transaction.get(AccountingService.rootRef(groupId));
      final lastEntryNumber =
          (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;
      final nextNumber = lastEntryNumber + 1;

      transaction.set(AccountingService.rootRef(groupId),
          {'lastEntryNumber': nextNumber}, SetOptions(merge: true));
      transaction.set(entryDocRef, _entryMapForCheck(
        entryNumber: nextNumber,
        date: dueDate,
        description: description,
        lines: lines,
        checkId: checkDocRef.id,
        createdByName: createdByName,
      ));
      // [إصلاح M7] المجاميع الشهرية داخل معاملة تسجيل الشيك
      await MonthlyTotalsService.applyLinesInTransaction(
          transaction, groupId, dueDate, lines);

      final check = CheckModel(
        id: checkDocRef.id,
        checkNumber: checkNumber.trim(),
        direction: direction,
        partyName: partyName,
        partyId: partyId,
        amount: amount,
        dueDate: dueDate,
        bankName: bankName,
        status: CheckStatus.pending,
        notes: notes,
        createdByName: createdByName,
      );
      transaction.set(checkDocRef, check.toMap()
        ..['receiveEntryId'] = entryDocRef.id);
    });
    return checkDocRef.id;
  }

  /// قائمة الشيكات مع فلتر الحالة/الاتجاه
  static Future<List<CheckModel>> listChecks(String groupId,
      {String? status, String? direction}) async {
    var query = checksRef(groupId).orderBy('dueDate', descending: true);
    if (status != null && status.isNotEmpty) {
      query = query.where('status', isEqualTo: status);
    }
    if (direction != null && direction.isNotEmpty) {
      query = query.where('direction', isEqualTo: direction);
    }
    final snap = await query.get();
    return snap.docs.map((d) => CheckModel.fromFirestore(d)).toList();
  }

  /// تحديث حالة الشيك مع القيد المحاسبي المناسب:
  /// - محصّل (وارد): مدين البنك — دائن شيكات تحت التحصيل
  /// - محصّل (صادر): مدين شيكات مستحقة الدفع — دائن البنك
  /// - مرتد (وارد):  مدين العملاء — دائن شيكات تحت التحصيل
  /// - مرتد (صادر):  مدين شيكات مستحقة الدفع — دائن الموردون
  /// - مودع بالبنك / ملغى: تحديث حالة فقط (الإيداع لا يغير القيد،
  ///   والإلغاء يعيد الأثر للعميل/المورد مثل الارتداد).
  ///
  /// [إصلاح M4 — تقرير المراجعة الثالثة] كانت الحالة تُحدّث في عملية
  /// منفصلة عن القيد — ضغط مزدوج أو جهازان ينشئان قيداً مكرراً أو
  /// قيداً يتيم. الآن الحالة والقيد في **معاملة واحدة** ومعرف القيد
  /// ثابت (check_{checkId}_{status}) كما في الأقساط، والتحقق من حالة
  /// الشيك داخل المعاملة، وفحص القفل داخلها أيضاً.
  static Future<void> updateCheckStatus(
    String groupId,
    String checkId,
    String newStatus, {
    String bankAccountCode = AccCodes.bank,
    String createdByName = '',
  }) async {
    final firestore = FirebaseFirestore.instance;
    final docRef = checksRef(groupId).doc(checkId);
    // معرف القيد الثابت لكل حالة — idempotency (لا قيد مكرر لنفس الحالة)
    final entryDocRef = AccountingService.entriesRef(groupId)
        .doc('check_${checkId}_$newStatus');

    await firestore.runTransaction((transaction) async {
      final doc = await transaction.get(docRef);
      if (!doc.exists) {
        throw StateError(tr('الشيك غير موجود.'));
      }
      final check = CheckModel.fromFirestore(doc);
      if (check.status == newStatus) return; // لا شيء يُعمل
      if (check.status == CheckStatus.collected ||
          check.status == CheckStatus.bounced ||
          check.status == CheckStatus.cancelled) {
        throw StateError(
            tr('لا يمكن تغيير حالة شيك مكتمل (محصّل/مرتد/ملغى).'));
      }

      final isReceived = check.direction == CheckDirection.received;
      List<JournalLineModel>? lines;
      String description = '';

      if (newStatus == CheckStatus.collected) {
        lines = isReceived
            ? [
                _debit(bankAccountCode, AccCodes.name(bankAccountCode),
                    check.amount),
                _credit(AccCodes.checks, AccCodes.name(AccCodes.checks),
                    check.amount),
              ]
            : [
                _debit(AccCodes.checksPayable,
                    AccCodes.name(AccCodes.checksPayable), check.amount),
                _credit(bankAccountCode, AccCodes.name(bankAccountCode),
                    check.amount),
              ];
        description =
            '${tr('تحصيل شيك رقم')} ${check.checkNumber} — ${check.partyName}';
      } else if (newStatus == CheckStatus.bounced ||
          newStatus == CheckStatus.cancelled) {
        if (isReceived) {
          // الارتداد والإلغاء لشيك وارد: نفس الأثر — تعود المديونية للعميل
          lines = [
            _debit(AccCodes.receivables, AccCodes.name(AccCodes.receivables),
                check.amount),
            _credit(AccCodes.checks, AccCodes.name(AccCodes.checks),
                check.amount),
          ];
          description = newStatus == CheckStatus.bounced
              ? '${tr('ارتداد شيك رقم')} ${check.checkNumber} — ${check.partyName}'
              : '${tr('إلغاء شيك رقم')} ${check.checkNumber} — ${check.partyName}';
        } else {
          // الارتداد والإلغاء لشيك صادر: تعود المديونية للمورد
          lines = [
            _debit(AccCodes.checksPayable,
                AccCodes.name(AccCodes.checksPayable), check.amount),
            _credit(AccCodes.payables, AccCodes.name(AccCodes.payables),
                check.amount),
          ];
          description = newStatus == CheckStatus.bounced
              ? '${tr('ارتداد شيك صادر رقم')} ${check.checkNumber} — ${check.partyName}'
              : '${tr('إلغاء شيك صادر رقم')} ${check.checkNumber} — ${check.partyName}';
        }
      }

      if (lines == null) {
        // مودع بالبنك: تحديث حالة فقط (لا قيد)
        transaction.update(docRef, {'status': newStatus});
        return;
      }

      // فحص القفل داخل المعاملة (تاريخ القيد = اليوم)
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, DateTime.now());

      // منع التكرار: القيد الثابت موجود مسبقاً — اكتفِ بمزامنة الحالة
      final existingEntry = await transaction.get(entryDocRef);
      if (!existingEntry.exists) {
        final rootSnapshot =
            await transaction.get(AccountingService.rootRef(groupId));
        final lastEntryNumber =
            (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;
        final nextNumber = lastEntryNumber + 1;
        transaction.set(AccountingService.rootRef(groupId),
            {'lastEntryNumber': nextNumber}, SetOptions(merge: true));
        transaction.set(
            entryDocRef,
            _entryMapForCheck(
              entryNumber: nextNumber,
              date: DateTime.now(),
              description: description,
              lines: lines,
              checkId: checkId,
              createdByName: createdByName,
            ));
        // [إصلاح M7] المجاميع الشهرية داخل معاملة تغيير الحالة
        await MonthlyTotalsService.applyLinesInTransaction(
            transaction, groupId, DateTime.now(), lines);
      }
      transaction
          .update(docRef, {'status': newStatus, 'settleEntryId': entryDocRef.id});
    });
  }

  /// حذف شيك ما زال باليد (يعكس قيد الاستلام)
  /// [إصلاح 5.2 — تقرير المراجعة الثانية]: لا حذف إلا لشيك معلق
  /// (لم يُعتمد بعد) — مع توثيق إلزامي في سجل التدقيق.
  static Future<void> deleteCheck(String groupId, String checkId) async {
    final doc = await checksRef(groupId).doc(checkId).get();
    if (!doc.exists) return;
    final data = doc.data()!;
    final status = (data['status'] ?? CheckStatus.pending).toString();
    if (status != CheckStatus.pending) {
      throw StateError(tr('لا يمكن حذف شيك تم التعامل معه.'));
    }
    final receiveEntryId = (data['receiveEntryId'] ?? '').toString();
    if (receiveEntryId.isNotEmpty) {
      final entryDoc = await AccountingService.entriesRef(groupId)
          .doc(receiveEntryId)
          .get();
      if (entryDoc.exists) {
        final d = entryDoc.data()!;
        final date = d['date'] is String
            ? (DateTime.tryParse(d['date'].toString()) ?? DateTime.now())
            : DateTime.now();
        await AccountingService.assertDateNotLocked(groupId, date);
        // [إصلاح P0 — تقرير المراجعة الثانية] قيد الاستلام لا يُحذف —
        // يُبطل بقيد عكسي موثق داخل نفس المعاملة
        await AccountingService.voidEntry(
          groupId,
          receiveEntryId,
          reason: 'حذف شيك باليد رقم ${(data['checkNumber'] ?? '').toString()}',
          voidContext: 'إبطال قيد استلام شيك محذوف',
        );
      }
    }
    await doc.reference.delete();
    await AuditService.logRequired(groupId,
        action: 'check_deleted',
        details: 'حذف شيك باليد رقم ${(data['checkNumber'] ?? '').toString()} '
            '(${(data['partyName'] ?? '').toString()} — ${((data['amount'] as num?) ?? 0).toStringAsFixed(2)})',
        affectedIds: {
          'check': checkId,
          if (receiveEntryId.isNotEmpty) 'entry': receiveEntryId,
        });
  }

  // ==================================================================
  //                    المصروفات والإيرادات المتكررة
  // ==================================================================

  static Future<String> createRecurring(
    String groupId, {
    required String name,
    required String frequency,
    required DateTime nextDate,
    required double amount,
    required String debitCode,
    required String creditCode,
    String description = '',
    String createdByName = '',
  }) async {
    amount = AccountingService.round2(amount);
    if (amount <= 0) {
      throw StateError(tr('قيمة القيد المتكرر يجب أن تكون أكبر من صفر.'));
    }
    final ref = recurringRef(groupId).doc();
    final model = RecurringEntryModel(
      id: ref.id,
      name: name,
      frequency: frequency,
      nextDate: nextDate,
      amount: amount,
      debitCode: debitCode,
      creditCode: creditCode,
      description: description,
      active: true,
      createdByName: createdByName,
    );
    await ref.set(model.toMap());
    return ref.id;
  }

  static Future<List<RecurringEntryModel>> listRecurring(
      String groupId) async {
    final snap = await recurringRef(groupId).orderBy('nextDate').get();
    return snap.docs.map((d) => RecurringEntryModel.fromFirestore(d)).toList();
  }

  static Future<void> toggleRecurring(String groupId, String id, bool active) =>
      recurringRef(groupId).doc(id).update({'active': active});

  /// [إصلاح 5.2 — تقرير المراجعة الثانية] لا حذف لقيد متكرر نُفّذ فعلاً
  /// (تاريخه محفوظ في قيوده المولدة) — أوقفه بتغيير حالته بدلاً من
  /// حذفه. الحذف متاح فقط لقيد متكرر لم يُشغّل أبداً.
  static Future<void> deleteRecurring(String groupId, String id) async {
    final doc = await recurringRef(groupId).doc(id).get();
    if (!doc.exists) return;
    final data = doc.data()!;
    final hasRun = data['lastRunAt'] != null;
    if (hasRun) {
      throw StateError(tr(
          'لا يمكن حذف قيداً متكرراً نُفّذ سابقاً (تاريخه محفوظ). أوقفه بزر التعطيل بدلاً من الحذف.'));
    }
    await recurringRef(groupId).doc(id).delete();
    await AuditService.logRequired(groupId,
        action: 'recurring_deleted',
        details: 'حذف قيد متكرر لم يُنفّذ: "${(data['name'] ?? '').toString()}"',
        affectedIds: {'recurring': id});
  }

  /// تنفيذ كل القيود المتكررة المستحقة حتى اليوم:
  /// ينشئ قيداً لكل دورة مستحقة ويدفّع موعد التشغيل القادم.
  /// يُرجع عدد القيود التي تم إنشاؤها.
  ///
  /// [إصلاح M4 — تقرير المراجعة الثالثة] كان القيد يُكتب بمعاملة ثم
  /// يُحدّث nextDate لاحقاً بعملية منفصلة — الانقطاع أو التشغيل من
  /// جهازين يسبب قيداً مكرراً أو تاريخاً لا يتحرك فيُنفذ نفس الدورة
  /// مراراً. الآن كل دورة في **معاملة واحدة** بمعرّف قيد ثابت
  /// (rec_{recurringId}_{yyyy-mm-dd}) — لا تكرار للدورة نفسها مهما
  /// تكرر التشغيل، وnextDate يتحرك داخل المعاملة نفسها. الدورة التي
  /// تقع في فترة مقفلة تُتخطى (وتتقدم nextDate) بدل تعطيل الدورة
  /// كلها — مع تسجيل عدد المتخطى.
  static Future<int> runDueRecurring(String groupId,
      {String createdByName = ''}) async {
    final snap =
        await recurringRef(groupId).where('active', isEqualTo: true).get();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final accounts = await AccountingService.getAllAccounts(groupId);
    final names = <String, String>{
      for (final a in accounts) a.code: a.name,
    };
    String accName(String code) => names[code] ?? AccCodes.name(code);
    final firestore = FirebaseFirestore.instance;

    var count = 0;
    for (final doc in snap.docs) {
      final r = RecurringEntryModel.fromFirestore(doc);
      var next = r.nextDate;
      var runs = 0;
      var skippedLocked = 0;
      // تنفيذ كل الدورات المستحقة (بحد أقصى 24 دفعة لكل تشغيل)
      while (!next.isAfter(today) && runs < 24) {
        final cycleDate = next;
        // معرف قيد ثابت للدورة: لا تكرار لنفس الدورة أبداً (idempotency)
        final entryDocRef = AccountingService.entriesRef(groupId).doc(
            'rec_${r.id}_${AccountingService.lockDateIso(cycleDate)}');
        try {
          await firestore.runTransaction((transaction) async {
            final existing = await transaction.get(entryDocRef);
            if (existing.exists) {
              return; // الدورة منفذة سابقاً — لا تكرار
            }
            // فحص القفل داخل المعاملة: دورة مقفلة تُتخطى لا تُعطّل الكل
            await AccountingService.assertDateNotLockedInTransaction(
                transaction, groupId, cycleDate);
            final rootSnapshot =
                await transaction.get(AccountingService.rootRef(groupId));
            final lastEntryNumber =
                (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ??
                    0;
            final nextNumber = lastEntryNumber + 1;
            transaction.set(AccountingService.rootRef(groupId),
                {'lastEntryNumber': nextNumber}, SetOptions(merge: true));
            transaction.set(
                entryDocRef,
                _entryMapForCheck(
                  entryNumber: nextNumber,
                  date: cycleDate,
                  description:
                      r.description.isEmpty ? r.name : r.description,
                  lines: [
                    _debit(r.debitCode, accName(r.debitCode), r.amount),
                    _credit(r.creditCode, accName(r.creditCode), r.amount),
                  ],
                  checkId: '',
                  createdByName: createdByName,
                )
                  ..['source'] = EntrySource.recurring);
            // [إصلاح M7] المجاميع الشهرية داخل معاملة الدورة نفسها
            await MonthlyTotalsService.applyLinesInTransaction(
              transaction,
              groupId,
              cycleDate,
              [
                _debit(r.debitCode, accName(r.debitCode), r.amount),
                _credit(r.creditCode, accName(r.creditCode), r.amount),
              ],
            );
          });
          runs++;
          count++;
        } on LockedPeriodException {
          // [إصلاح M4] دورة في فترة مقفلة: تُتخطى وتتقدم الدورة —
          // بدل تعطيل كل الدورات المتبقية كما كان يحدث
          skippedLocked++;
        }
        next = RecurringFrequency.next(next, r.frequency);
      }
      if (runs > 0 || skippedLocked > 0) {
        await doc.reference.update({
          'nextDate': next.toIso8601String(),
          'lastRunAt': now.toIso8601String(),
        });
        if (skippedLocked > 0) {
          await AuditService.log(groupId,
              action: 'recurring_cycles_skipped',
              details: 'تخطي $skippedLocked دورة من "${r.name}" — '
                  'تقع في فترة مالية مقفلة',
              affectedIds: {'recurring': r.id});
        }
      }
    }
    return count;
  }

  // ==================================================================
  //                     تسوية الصندوق والبنوك
  // ==================================================================

  /// رصيد حساب كما هو مسجل دفترياً.
  /// يُرجع {debit, credit, balance} — Balance بطبيعة الحساب
  /// (مدين موجب للأصول والمصروفات، دائن موجب للخصوم والإيرادات وحقوق الملكية).
  ///
  /// [إصلاح M7 — تقرير المراجعة الثالثة] كان الرصيد يُحسب بجلب كل
  /// القيود من بداية النشاط وتجميعها على الجهاز — بطيء ومكلف مع نمو
  /// البيانات. الآن يُقرأ من المجاميع الشهرية (مستند لكل شهر)
  /// مع رجوع آمن إلى القيود عند غيابها.
  static Future<Map<String, double>> accountBalance(
      String groupId, String code) async {
    final totals = await MonthlyTotalsService.accountTotals(groupId, code);
    double debit = totals['debit'] ?? 0;
    double credit = totals['credit'] ?? 0;
    final accounts = await AccountingService.getAllAccounts(groupId);
    final isDebitNature = accounts
            .firstWhere(
              (a) => a.code == code,
              orElse: () => AccountModel(
                code: code,
                name: code,
                parentCode: '',
                type: AccountType.asset,
                isLeaf: true,
              ),
            )
            .isDebitNature;
    final balance = isDebitNature ? debit - credit : credit - debit;
    return {
      'debit': AccountingService.round2(debit),
      'credit': AccountingService.round2(credit),
      'balance': AccountingService.round2(balance),
    };
  }

  /// تسوية فرق الصندوق/البنك: مقارنة الرصيد الدفتري بالفعلي وإنشاء
  /// قيد تسوية آلي:
  /// - عجز: مدين مصروفات عمومية (5206) — دائن الحساب
  /// - زيادة: مدين الحساب — دائن إيرادات أخرى (4103)
  /// يُرجع الفرق (موجب = زيادة، سالب = عجز).
  ///
  /// [إصلاح ملاحظة 3.6 + خطة 9]: التسوية تغيّر نتيجة النشاط، لذا أصبحت
  /// تتطلب صلاحية "التسويات المحاسبية" وتُوثّق في سجل التدقيق.
  static Future<double> createReconciliation(
    String groupId, {
    required String accountCode,
    required double actualBalance,
    String notes = '',
    String createdByName = '',
  }) async {
    // [إصلاح خطة 9] صلاحية خاصة للتسوية (تفصل عن إدخال القيود العادي)
    await AccountingPermissions.assertPermission(
        groupId, AccountingPermissions.kReconcile,
        operation: 'تسوية الصندوق/البنك');
    final recorded =
        (await accountBalance(groupId, accountCode))['balance'] ?? 0.0;
    final diff = AccountingService.round2(actualBalance - recorded);
    if (diff.abs() < 0.009) {
      throw StateError(tr('لا يوجد فرق بين الرصيد الدفتري والفعلي.'));
    }
    final accName = AccCodes.name(accountCode);
    final lines = diff < 0
        ? [
            _debit(AccCodes.generalExpense,
                AccCodes.name(AccCodes.generalExpense), -diff),
            _credit(accountCode, accName, -diff),
          ]
        : [
            _debit(accountCode, accName, diff),
            _credit(AccCodes.otherRevenue,
                AccCodes.name(AccCodes.otherRevenue), diff),
          ];
    final description = diff < 0
        ? '${tr('تسوية عجز')} $accName (${diff.toStringAsFixed(2)})'
        : '${tr('تسوية زيادة')} $accName (+${diff.toStringAsFixed(2)})';
    await AccountingService.addManualEntry(
      groupId,
      date: DateTime.now(),
      description: notes.isEmpty ? description : '$description — $notes',
      lines: lines,
      source: EntrySource.reconciliation,
      createdByName: createdByName,
    );
    // [إصلاح خطة 8 + P1 — تقرير المراجعة الثانية] سجل تدقيق إلزامي
    // للتسوية — فشله يمنع اعتبار العملية ناجحة (fail-closed)
    await AuditService.logRequired(
      groupId,
      action: AuditService.reconciliation,
      details: '$description — الدفتري: ${recorded.toStringAsFixed(2)} / '
          'الفعلي: ${actualBalance.toStringAsFixed(2)}'
          '${createdByName.isEmpty ? '' : ' — بواسطة: $createdByName'}',
      affectedIds: {'account': accountCode},
    );
    return diff;
  }

  // ==================================================================
  //                       إقفال الفترات المالية
  // ==================================================================

  /// بيانات الإقفال المرحلية: إجمالي الإيرادات والمصروفات وصافي الربح
  /// من كل القيود حتى تاريخ معين (قبل التنفيذ الفعلي).
  static Future<Map<String, dynamic>> previewClosing(
      String groupId, DateTime closeDate) async {
    final entries = await AccountingService.getAllEntries(groupId,
        end: closeDate);
    final accounts = await AccountingService.getAllAccounts(groupId);
    final revenueCodes = <String>{};
    final expenseCodes = <String>{};
    for (final a in accounts) {
      if (!a.isLeaf || !a.isActive) continue;
      if (a.type == AccountType.revenue) revenueCodes.add(a.code);
      if (a.type == AccountType.expense) expenseCodes.add(a.code);
    }
    final balances = <String, double>{};
    for (final e in entries) {
      for (final l in e.lines) {
        balances[l.code] =
            (balances[l.code] ?? 0) + (l.debit - l.credit);
      }
    }
    double totalRevenues = 0, totalExpenses = 0;
    for (final code in revenueCodes) {
      // الإيرادات طبيعتها دائنة: الرصيد الدائن = credit - debit
      totalRevenues += -(balances[code] ?? 0);
    }
    for (final code in expenseCodes) {
      // المصروفات طبيعتها مدينة
      totalExpenses += (balances[code] ?? 0);
    }
    return {
      'totalRevenues': AccountingService.round2(totalRevenues),
      'totalExpenses': AccountingService.round2(totalExpenses),
      'netIncome': AccountingService.round2(totalRevenues - totalExpenses),
      'entriesIncluded': entries.length,
    };
  }

  /// [ملاحظة 3.8 — دالة نقية قابلة للاختبار] بناء سطور قيد الإقفال:
  /// يقفل كل حسابات الإيرادات والمصروفات بأرصدتها ويرحّل الصافي إلى
  /// الأرباح المحتجزة. الاختبار يتحقق أن الرصيد بعد الإقفال يصبح صفراً
  /// فلا يُحتسب الربح مرتين (مرة في accumulatedProfit ومرة في 3102).
  static List<JournalLineModel> buildClosingLines({
    required Map<String, double> balances,
    required Set<String> revenueCodes,
    required Set<String> expenseCodes,
    required Map<String, String> names,
    required double netIncome,
  }) {
    final lines = <JournalLineModel>[];
    for (final code in revenueCodes) {
      final creditBalance = -(balances[code] ?? 0); // رصيد دائن
      if (creditBalance.abs() >= 0.009) {
        lines.add(_debit(code, names[code] ?? code, creditBalance));
      }
    }
    for (final code in expenseCodes) {
      final debitBalance = (balances[code] ?? 0); // رصيد مدين
      if (debitBalance.abs() >= 0.009) {
        lines.add(_credit(code, names[code] ?? code, debitBalance));
      }
    }
    // الصافي إلى الأرباح المحتجزة
    if (netIncome.abs() >= 0.009) {
      if (netIncome > 0) {
        lines.add(_credit(AccCodes.retainedEarnings,
            AccCodes.name(AccCodes.retainedEarnings), netIncome));
      } else {
        lines.add(_debit(AccCodes.retainedEarnings,
            AccCodes.name(AccCodes.retainedEarnings), -netIncome));
      }
    }
    return lines;
  }

  /// إقفال الفترة المالية حتى تاريخ معين:
  /// 1) قيد إقفال يقفل كل حسابات الإيرادات والمصروفات بأرصدتها
  ///    ويرحّل الصافي إلى الأرباح المحتجزة (3102).
  /// 2) تسجيل الإقفال في سجل closings لمنع أي تقييد لاحق على الفترة.
  ///
  /// [إصلاح P1-6 — حوكمة الإقفال]:
  ///  - تتطلب صلاحية "الإقفال والاستعادة" (مفصولة عن إدخال القيود).
  ///  - يُخزّن معرف قيد الإقفال (closingEntryId) ليُستخدم في عكس
  ///    الإقفال لاحقاً عبر [reverseClosing].
  ///
  /// [إصلاح 5.2 — تقرير المراجعة الثانية] ذرية كاملة: قيد الإقفال +
  /// سجل الإقفال + حدث التدقيق في **معاملة واحدة** — ترتكب معاً أو
  /// تفشل معاً، ولا يعود الإقفال قابلاً للتجزئة أو بلا أثر تدقيقي.
  /// كما يُعاد التحقق داخل المعاملة من عدم وجود إقفال أحدث (السباق)
  /// مع تجاهل الإقفالات المعكوسة.
  /// يُرجع بيانات الإقفال المنفذ.
  static Future<Map<String, dynamic>> closePeriod(
    String groupId, {
    required String periodName,
    required DateTime closeDate,
    String closedByName = '',
  }) async {
    // [إصلاح P1-6] صلاحية إدارية منفصلة للإقفال
    await AccountingPermissions.assertPermission(
        groupId, AccountingPermissions.kCloseAndRestore,
        operation: 'إقفال فترة مالية');

    final preview = await previewClosing(groupId, closeDate);
    final totalRevenues = preview['totalRevenues'] as double;
    final totalExpenses = preview['totalExpenses'] as double;
    final netIncome = preview['netIncome'] as double;

    final entries = await AccountingService.getAllEntries(groupId,
        end: closeDate);
    final accounts = await AccountingService.getAllAccounts(groupId);
    final revenueCodes = <String>{};
    final expenseCodes = <String>{};
    final names = <String, String>{};
    for (final a in accounts) {
      names[a.code] = a.name;
      if (!a.isLeaf || !a.isActive) continue;
      if (a.type == AccountType.revenue) revenueCodes.add(a.code);
      if (a.type == AccountType.expense) expenseCodes.add(a.code);
    }
    final balances = <String, double>{};
    for (final e in entries) {
      for (final l in e.lines) {
        balances[l.code] = (balances[l.code] ?? 0) + (l.debit - l.credit);
      }
    }

    // بناء قيد الإقفال — دالة نقية مشتركة مع الاختبارات [ملاحظة 3.8]
    final lines = buildClosingLines(
      balances: balances,
      revenueCodes: revenueCodes,
      expenseCodes: expenseCodes,
      names: names,
      netIncome: netIncome,
    );

    final totalDebit =
        AccountingService.round2(lines.fold<double>(0, (sum, l) => sum + l.debit));
    final totalCredit =
        AccountingService.round2(lines.fold<double>(0, (sum, l) => sum + l.credit));

    final firestore = FirebaseFirestore.instance;
    final closingRef = closingsRef(groupId).doc();
    // معرف ثابت لقيد الإقفال: idempotent ومرتبط بسجل الإقفال
    final closingEntryDocId = 'closing_${closingRef.id}';

    await firestore.runTransaction((transaction) async {
      // (1) إعادة التحقق داخل المعاملة: لا إقفال جديد فوق إقفال أحدث
      // فعال — دالة موحدة مشتركة مع كل مسارات التقييد [إصلاح M3]
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, closeDate);

      // (2) رقم قيد الإقفال من عدّاد المجموعة داخل المعاملة
      String closingEntryId = '';
      if (lines.isNotEmpty) {
        final rootSnapshot =
            await transaction.get(AccountingService.rootRef(groupId));
        final lastNumber =
            (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;
        final nextNumber = lastNumber + 1;
        closingEntryId = closingEntryDocId;

        transaction.set(
            AccountingService.rootRef(groupId),
            {'lastEntryNumber': nextNumber},
            SetOptions(merge: true));
        transaction.set(
            AccountingService.entriesRef(groupId).doc(closingEntryId),
            {
              'entryNumber': nextNumber,
              'reference': periodName,
              'date': closeDate.toIso8601String(),
              'description':
                  '${tr('قيد إقفال الفترة')} $periodName — ${tr('صافي الربح')}: ${netIncome.toStringAsFixed(2)}',
              'source': EntrySource.closing,
              'invoiceType': '',
              'invoiceId': '',
              'isAutoEntry': true,
              'lines': lines.map((l) => l.toMap()).toList(),
              'totalDebit': totalDebit,
              'totalCredit': totalCredit,
              'createdAt': FieldValue.serverTimestamp(),
              'createdByName': closedByName,
            });
        // [إصلاح M7] المجاميع الشهرية — قيد الإقفال جزء من التاريخ
        await MonthlyTotalsService.applyLinesInTransaction(
            transaction, groupId, closeDate, lines);
      }

      // (3) سجل الإقفال (يمنع أي تقييد لاحق قبل هذا التاريخ)
      transaction.set(closingRef, {
        'periodName': periodName,
        'closeDate': closeDate.toIso8601String(),
        'totalRevenues': totalRevenues,
        'totalExpenses': totalExpenses,
        'netIncome': netIncome,
        'entriesIncluded': preview['entriesIncluded'] as int,
        'closedByName': closedByName,
        'closedAt': FieldValue.serverTimestamp(),
        'closingEntryId': closingEntryId,
        'status': 'closed',
      });

      // (4) [إصلاح H3 — تقرير المراجعة الثالثة] تحديث lockedUntil في
      // جذر المحاسبة داخل المعاملة نفسها — حتى تُفرض القواعد الخادمية
      // رفض أي قيد بتاريخ أقدم من هذا الإقفال حتى لو جاء من عميل معدّل.
      AccountingService.applyLockInTransaction(
          transaction, groupId, closeDate);

      // (5) [إصلاح 5.2 + P1] حدث التدقيق داخل نفس المعاملة —
      // لا إقفال بلا أثر تدقيبي (fail-closed)
      AuditService.logInTransaction(
        transaction,
        groupId,
        action: AuditService.periodClosed,
        details: 'إقفال الفترة "$periodName" حتى '
            '${closeDate.year}-${closeDate.month.toString().padLeft(2, '0')}-${closeDate.day.toString().padLeft(2, '0')} — '
            'صافي الربح: ${netIncome.toStringAsFixed(2)}'
            '${closedByName.isEmpty ? '' : ' — بواسطة: $closedByName'}',
        affectedIds: {
          'closing': closingRef.id,
          if (closingEntryId.isNotEmpty) 'closingEntry': closingEntryId,
        },
      );
    });

    return {
      'totalRevenues': totalRevenues,
      'totalExpenses': totalExpenses,
      'netIncome': netIncome,
      'entriesIncluded': preview['entriesIncluded'],
      'closingEntryId':
          lines.isNotEmpty ? closingEntryDocId : '',
      'closingId': closingRef.id,
    };
  }

  /// [إصلاح P1-6 + P0 — تقرير المراجعة الثانية] عكس إقفال فترة:
  ///
  /// كان المسار يحذف قيد الإقفال وسجل الإقفال — والقواعد الحالية تمنع
  /// حذف القيود، فكان المسار يفشل أو يترك حالة جزئية (ملاحظة P0 في
  /// التقرير). أُعيد تصميمه (5.1.4) كعكس موثق بسجل حالات دائم:
  ///  1. يُنشأ **قيد عكسي كامل** لقيد الإقفال (مدين ↔ دائن) بمعرف ثابت
  ///     (reversal_{closingEntryId}) وبسبب إلزامي — تعود الإيرادات
  ///     والمصروفات لأرصدتها قبل الإقفال.
  ///  2. سجل الإقفال **لا يُحذف**: يُوسم بحالة 'reversed' مع الوقت
  ///     والمنفذ والسبب ومعرف القيد العكسي — سجل حالات دائم.
  ///  3. الفترة المعكوسة تفتح التقييد من جديد (getLatestClosingDate
  ///     وlockedUntil يتجاهلان الإقفالات المعكوسة).
  ///  4. التوثيق في سجل التدقيق داخل نفس المعاملة (fail-closed).
  /// [إصلاح H3 — تقرير المراجعة الثالثة] يُعاد حساب lockedUntil في
  /// جذر المحاسبة داخل المعاملة نفسها ليستمر فرض القفل خادمياً
  /// على أحدث إقفال فعّال متبقٍ (أو يُفرغ إن لم يبق إقفال).
  /// تتطلب صلاحية "الإقفال والاستعادة" (عملية إدارية حساسة).
  /// يُرجع معرف القيد العكسي ('' إن لم يكن للإقفال قيد).
  static Future<String> reverseClosing(
    String groupId, {
    required String closingId,
    required String reason,
    String reversedByName = '',
  }) async {
    if (reason.trim().isEmpty) {
      throw StateError(tr('سبب عكس الإقفال مطلوب للتدقيق.'));
    }
    await AccountingPermissions.assertPermission(
        groupId, AccountingPermissions.kCloseAndRestore,
        operation: 'عكس إقفال فترة');

    final firestore = FirebaseFirestore.instance;
    final closingDocRef = closingsRef(groupId).doc(closingId);

    final result = await firestore.runTransaction((transaction) async {
      final closingDoc = await transaction.get(closingDocRef);
      if (!closingDoc.exists) {
        throw StateError(tr('سجل الإقفال غير موجود.'));
      }
      final closingData = closingDoc.data()!;
      if ((closingData['status'] ?? 'closed').toString() == 'reversed') {
        throw StateError(tr('هذا الإقفال معكوس مسبقاً.'));
      }
      final closingEntryId =
          (closingData['closingEntryId'] ?? '').toString();

      // (1) قيد عكسي لقيد الإقفال — لا حذف (التاريخ المالي دائم)
      String reversalEntryId = '';
      if (closingEntryId.isNotEmpty) {
        final entryRef =
            AccountingService.entriesRef(groupId).doc(closingEntryId);
        final entrySnap = await transaction.get(entryRef);
        if (entrySnap.exists && entrySnap.data()!['isVoided'] != true) {
          final rootSnapshot =
              await transaction.get(AccountingService.rootRef(groupId));
          final lastNumber =
              (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ??
                  0;
          final nextNumber = lastNumber + 1;
          reversalEntryId = 'reversal_$closingEntryId';

          final reversal = AccountingService.buildReversalEntryData(
            originalId: closingEntryId,
            originalData: entrySnap.data()!,
            entryNumber: nextNumber,
            reason: reason,
            reversalLabel: 'عكس قيد إقفال الفترة "${(closingData['periodName'] ?? '').toString()}"',
            createdByName: reversedByName,
          );
          if (reversal != null) {
            transaction.set(
                AccountingService.rootRef(groupId),
                {'lastEntryNumber': nextNumber},
                SetOptions(merge: true));
            transaction.set(
                AccountingService.entriesRef(groupId).doc(reversalEntryId),
                reversal);
            // [إصلاح M7] المجاميع الشهرية — القيد العكسي قيد حقيقي
            final revLines =
                (reversal['lines'] as List<dynamic>? ?? [])
                    .whereType<Map>()
                    .map((l) =>
                        JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
                    .toList();
            final revDate = DateTime.tryParse(
                    (reversal['date'] ?? '').toString()) ??
                DateTime.now();
            await MonthlyTotalsService.applyLinesInTransaction(
                transaction, groupId, revDate, revLines);
            // وسم قيد الإقفال الأصلي بأنه عُكس (لا حذف)
            transaction.update(entryRef, {
              'isVoided': true,
              'voidedAt': FieldValue.serverTimestamp(),
              'voidedBy': reversedByName,
              'voidReason': 'عكس الإقفال: $reason',
              'reversalEntryId': reversalEntryId,
            });
          } else {
            reversalEntryId = '';
          }
        }
      }

      // (2) سجل الإقفال يبقى دائماً بحالة معكوسة موثقة (لا حذف)
      transaction.update(closingDocRef, {
        'status': 'reversed',
        'reversedAt': FieldValue.serverTimestamp(),
        'reversedBy': reversedByName,
        'reversalReason': reason,
        if (reversalEntryId.isNotEmpty) 'reversalEntryId': reversalEntryId,
      });

      // (2-ب) [إصلاح H3] إعادة حساب lockedUntil داخل المعاملة:
      // أحدث إقفال فعّال متبقٍ (غير معكوس وغير المعكوس حالياً) —
      // أو إفراغ القفل إن لم يبق إقفال فعال.
        final remainingClosings = await closingsRef(groupId)
          .orderBy('closeDate', descending: true)
          .limit(10)
          .get();
      DateTime? newLatest;
      for (final doc in remainingClosings.docs) {
        if (doc.id == closingId) continue; // الإقفال المعكوس حالياً
        if ((doc.data()['status'] ?? 'closed').toString() == 'reversed') {
          continue;
        }
        final v = doc.data()['closeDate'];
        if (v is Timestamp) {
          newLatest = v.toDate();
        } else if (v is String) {
          newLatest = DateTime.tryParse(v);
        }
        break; // أول إقفال غير معكوس (الأحدث) يكفي
      }
      AccountingService.releaseLockInTransaction(
        transaction,
        groupId,
        newLatestClosingDate: newLatest,
      );

      // (3) توثيق العملية داخل نفس المعاملة (fail-closed)
      AuditService.logInTransaction(
        transaction,
        groupId,
        action: AuditService.closingReversed,
        details: 'عكس إقفال الفترة "${(closingData['periodName'] ?? '').toString()}" '
            '(${(closingData['closeDate'] is Timestamp)
                ? (closingData['closeDate'] as Timestamp).toDate().toIso8601String()
                : closingData['closeDate'].toString()}) '
            '— السبب: $reason'
            '${reversalEntryId.isEmpty ? '' : ' — القيد العكسي: $reversalEntryId'}'
            '${reversedByName.isEmpty ? '' : ' — بواسطة: $reversedByName'}',
        affectedIds: {
          'closing': closingId,
          if (closingEntryId.isNotEmpty) 'closingEntry': closingEntryId,
          if (reversalEntryId.isNotEmpty) 'reversalEntry': reversalEntryId,
        },
      );
      return reversalEntryId;
    });
    return result;
  }

  /// سجل الإقفالات (الأحدث أولاً)
  static Future<List<PeriodCloseModel>> listClosings(String groupId) async {
    final snap =
        await closingsRef(groupId).orderBy('closeDate', descending: true).get();
    return snap.docs.map((d) => PeriodCloseModel.fromFirestore(d)).toList();
  }
}
