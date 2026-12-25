import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_permissions.dart';
import 'package:maintenance/features/accounts/audit_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// ==================== خدمة النظام المحاسبي ====================
/// كل عمليات القراءة والكتابة على مجموعة accounting تمر من هنا.
///
/// هيكل البيانات في Firestore:
///   accounting/{groupId}                          ← المستند الرئيسي (العدادات والإعدادات)
///   accounting/{groupId}/accounts/{code}          ← دليل الحسابات (المعرف = كود الحساب)
///   accounting/{groupId}/journalEntries/{entryId} ← قيود اليومية
///   accounting/{groupId}/backups/{backupId}       ← النسخ الاحتياطية السحابية
class AccountingService {
  static const String rootCollection = 'accounting';

  // ----------------- المراجع -----------------
  static DocumentReference<Map<String, dynamic>> rootRef(String groupId) =>
      FirebaseFirestore.instance.collection(rootCollection).doc(groupId);

  static CollectionReference<Map<String, dynamic>> accountsRef(
    String groupId,
  ) => rootRef(groupId).collection('accounts');

  static CollectionReference<Map<String, dynamic>> entriesRef(String groupId) =>
      rootRef(groupId).collection('journalEntries');

  static CollectionReference<Map<String, dynamic>> backupsRef(String groupId) =>
      rootRef(groupId).collection('backups');

  // ----------------- أدوات مساعدة -----------------
  static double round2(double v) => double.parse(v.toStringAsFixed(2));

  /// تقسيم عمليات الكتابة على دفعات (حد Firestore للدفعة الواحدة 500 عملية)
  static Future<void> commitInChunks(
    FirebaseFirestore firestore,
    List<void Function(WriteBatch batch)> operations,
  ) async {
    const chunkSize = 450;
    for (var i = 0; i < operations.length; i += chunkSize) {
      final batch = firestore.batch();
      final end = (i + chunkSize) > operations.length
          ? operations.length
          : (i + chunkSize);
      for (var j = i; j < end; j++) {
        operations[j](batch);
      }
      await batch.commit();
    }
  }

  // ----------------- التهيئة -----------------
  static Future<bool> isInitialized(String groupId) async {
    final doc = await rootRef(groupId).get();
    return doc.exists && (doc.data()?['initialized'] ?? false) == true;
  }

  /// إنشاء الدليل الافتراضي للحسابات + قيد افتتاحي اختياري.
  /// [openingLines] يجب أن تكون متوازنة (مجموع المدين = مجموع الدائن).
  static Future<void> initializeChart(
    String groupId, {
    List<JournalLineModel> openingLines = const [],
    String createdByUid = '',
    String createdByName = '',
  }) async {
    final firestore = FirebaseFirestore.instance;

    final totalDebit = round2(
      openingLines.fold<double>(0, (sum, l) => sum + l.debit),
    );
    final totalCredit = round2(
      openingLines.fold<double>(0, (sum, l) => sum + l.credit),
    );
    final hasOpening = openingLines.isNotEmpty && totalDebit > 0;
    if (hasOpening && (totalDebit - totalCredit).abs() >= 0.009) {
      throw StateError('الأرصدة الافتتاحية غير متوازنة.');
    }

    final ops = <void Function(WriteBatch batch)>[];
    ops.add(
      (batch) => batch.set(rootRef(groupId), {
        'initialized': true,
        'initializedAt': FieldValue.serverTimestamp(),
        'lastEntryNumber': hasOpening ? 1 : 0,
        'createdAtBy': createdByName,
      }),
    );

    for (final account in defaultChartOfAccounts()) {
      ops.add(
        (batch) =>
            batch.set(accountsRef(groupId).doc(account.code), account.toMap()),
      );
    }

    if (hasOpening) {
      final openingEntry = JournalEntryModel(
        id: '',
        entryNumber: 1,
        reference: '',
        date: DateTime.now(),
        description: tr('قيد الأرصدة الافتتاحية'),
        source: EntrySource.opening,
        lines: openingLines,
        totalDebit: totalDebit,
        totalCredit: totalCredit,
        createdAt: DateTime.now(),
        createdByName: createdByName,
      );
      ops.add(
        (batch) => batch.set(
          entriesRef(groupId).doc('opening_1'),
          openingEntry.toMap(),
        ),
      );
    }

    await commitInChunks(firestore, ops);

    // [مراجعة ثالثة — M7] بناء المجاميع الشهرية فور التفعيل (يشمل
    // القيد الافتتاحي) — القيود اللاحقة تُحدّثها داخل معاملاتها
    try {
      await MonthlyTotalsService.rebuildFromEntries(groupId);
    } catch (_) {
      // البناء التالي تلقائي عند أول قراءة
    }
  }

  // ----------------- الحسابات -----------------
  /// إضافة حساب جديد. إذا كان [parentCode] فارغاً يُضاف كحساب جذري جديد.
  /// يُنشئ الكود تلقائياً: امتداد كود الأب برقمين متسلسلين (مجموعات وحسابات
  /// فرعية تشترك في نفس التسلسل لتجنب أي تعارض).
  static Future<String> addAccount(
    String groupId, {
    required String name,
    required String parentCode,
    required String type,
    bool asGroup = false, // true: حساب رئيسي (غير خلفي) / false: حساب فرعي
  }) async {
    String newCode;

    if (parentCode.isEmpty) {
      // حساب جذري: كود من خانة واحدة متسلسل (1..9)
      final roots = await accountsRef(
        groupId,
      ).where('parentCode', isEqualTo: '').get();
      var next = 1;
      for (final doc in roots.docs) {
        final value = int.tryParse(doc.id);
        if (value != null && value >= next) next = value + 1;
      }
      if (next > 9) {
        throw StateError('وصلت للحد الأقصى من الحسابات الجذرية.');
      }
      newCode = '$next';
    } else {
      final parentDoc = await accountsRef(groupId).doc(parentCode).get();
      if (!parentDoc.exists) {
        throw StateError('الحساب الأب غير موجود.');
      }

      // كل أبناء الأب بصيغة (كود الأب + رقمين) — مجموعات وفرعية معاً
      final suffixPattern = RegExp(
        '^$parentCode'
        r'\d{2}$',
      );
      final siblings = await accountsRef(
        groupId,
      ).where('parentCode', isEqualTo: parentCode).get();
      var nextSuffix = 1;
      for (final doc in siblings.docs) {
        final match = suffixPattern.firstMatch(doc.id);
        if (match != null) {
          final seq = int.tryParse(doc.id.substring(parentCode.length)) ?? 0;
          if (seq >= nextSuffix) nextSuffix = seq + 1;
        }
      }
      if (nextSuffix > 99) {
        throw StateError('وصلت للحد الأقصى من الحسابات تحت هذا المستوى.');
      }
      newCode = '$parentCode${nextSuffix.toString().padLeft(2, '0')}';
    }

    if (await accountsRef(groupId).doc(newCode).get().then((d) => d.exists)) {
      throw StateError('تعارض في كود الحساب، حاول مرة أخرى.');
    }

    final account = AccountModel(
      code: newCode,
      name: name,
      parentCode: parentCode,
      type: type,
      isLeaf: !asGroup,
    );
    await accountsRef(groupId).doc(newCode).set(account.toMap());
    // [إصلاح خطة 8] سجل تدقيق لإضافة حساب
    await AuditService.log(
      groupId,
      action: AuditService.accountAdded,
      details: 'إضافة حساب "$name" بكود $newCode تحت $parentCode',
      affectedIds: {'account': newCode},
    );
    return newCode;
  }

  static Future<void> renameAccount(
    String groupId,
    String code,
    String newName,
  ) async {
    final old = await accountsRef(groupId).doc(code).get();
    final oldName = (old.data()?['name'] ?? '').toString();
    await accountsRef(groupId).doc(code).update({
      'name': newName,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // [إصلاح خطة 8] سجل تدقيق لتعديل حساب
    await AuditService.log(
      groupId,
      action: AuditService.accountRenamed,
      details: 'تعديل اسم الحساب $code من "$oldName" إلى "$newName"',
      affectedIds: {'account': code},
    );
  }

  /// إيقاف/تنشيط حساب (لا يُحذف حساب عليه حركة)
  static Future<void> toggleAccountActive(
    String groupId,
    String code,
    bool active,
  ) async {
    await accountsRef(groupId).doc(code).update({
      'isActive': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // [إصلاح خطة 8] سجل تدقيق لتغيير حالة حساب
    await AuditService.log(
      groupId,
      action: AuditService.accountToggled,
      details: active ? 'تنشيط الحساب $code' : 'إيقاف الحساب $code',
      affectedIds: {'account': code},
    );
  }

  /// حذف حساب فرعي ليس عليه حركة وليس نظامياً
  /// (تحقق من عدم وجود حركة عبر [accountHasMovement] قبل الاستدعاء)
  static Future<void> deleteAccount(String groupId, String code) async {
    final doc = await accountsRef(groupId).doc(code).get();
    if (!doc.exists) return;
    final account = AccountModel.fromFirestore(doc);
    if (account.isSystem) {
      throw StateError('لا يمكن حذف حساب نظامي تستخدمه القيود التلقائية.');
    }
    final children = await accountsRef(
      groupId,
    ).where('parentCode', isEqualTo: code).limit(1).get();
    if (children.docs.isNotEmpty) {
      throw StateError('لا يمكن حذف حساب له حسابات فرعية.');
    }
    if (await accountHasMovement(groupId, code)) {
      throw StateError('لا يمكن حذف حساب عليه حركة محاسبية.');
    }
    await accountsRef(groupId).doc(code).delete();
    // [إصلاح خطة 8] سجل تدقيق لحذف حساب
    await AuditService.log(
      groupId,
      action: AuditService.accountDeleted,
      details: 'حذف الحساب $code "${account.name}"',
      affectedIds: {'account': code},
    );
  }

  /// فحص: هل يوجد قيد على حساب معين؟ (يُستخدم قبل الحذف)
  static Future<bool> accountHasMovement(String groupId, String code) async {
    final snapshot = await entriesRef(groupId).get();
    for (final doc in snapshot.docs) {
      final lines = doc.data()['lines'] as List<dynamic>? ?? [];
      for (final line in lines) {
        if (line is Map && line['code'] == code) return true;
      }
    }
    return false;
  }

  // ----------------- القيود التلقائية (تكامل الفواتير) -----------------

  /// تحديد الحساب الصحيح لطريقة الدفع:
  /// - كاش/نقدي ← الصندوق
  /// - آجل/مستحق/تقسيط ← العملاء (في البيع) أو الموردون (في الشراء)
  /// - شيك ← شيكات تحت التحصيل (بيع) / شيكات مستحقة الدفع (شراء)
  /// - بنك/تحويل/بطاقة/فيزا/شبكة/محفظة/أونلاين ← البنك
  static String paymentMethodAccount(String method, {bool isPurchase = false}) {
    final m = method.trim();
    if (m == 'كاش' || m == 'نقدي') return AccCodes.cash;
    if (m == 'آجل' || m == 'مستحق' || m == 'تقسيط') {
      return isPurchase ? AccCodes.payables : AccCodes.receivables;
    }
    if (m.contains('شيك')) {
      return isPurchase ? AccCodes.checksPayable : AccCodes.checks;
    }
    if (m.contains('بنك') ||
        m.contains('تحويل') ||
        m.contains('بطاق') ||
        m.contains('فيزا') ||
        m.contains('شبك') ||
        m.contains('مدى') ||
        m.contains('محفظ') ||
        m.contains('اونلاين') ||
        m.contains('أونلاين') ||
        m.toLowerCase().contains('bank') ||
        m.toLowerCase().contains('card') ||
        m.toLowerCase().contains('online') ||
        m.toLowerCase().contains('visa')) {
      return AccCodes.bank;
    }
    // أي طريقة غير معروفة تُعامل كآجل
    return isPurchase ? AccCodes.payables : AccCodes.receivables;
  }

  /// جلب تكلفة الأصناف من المخزون لحساب تكلفة البضاعة المباعة (COGS).
  /// يُرجع خريطة {itemId: تكلفة الوحدة}.
  ///
  /// [إصلاح P1-7 — حقل التكلفة الرسمي]
  /// - الحقل الرسمي هو `cost`، ويرجع للحقل القديم `coast` (بيانات تاريخية)
  ///   للتوافق مع ما خُزن سابقاً.
  /// - **ممنوع** الرجوع لسعر البيع `price` عند غياب التكلفة — لأن ذلك يجعل
  ///   تكلفة المبيعات تساوي الإيراد بالكامل ويخفي الربحية الحقيقية.
  /// - الصنف الموجود بالمخزون بدون تكلفة صحيحة يُتجاهل من التكلفة ويظهر
  ///   في [ItemCostDetails.missingCostItems] ليتعالج.
  static Future<Map<String, double>> fetchItemCosts(
    String groupId,
    Map<String, dynamic> invoiceData,
  ) async {
    return (await fetchItemCostDetails(groupId, invoiceData)).costs;
  }

  /// جلب تفاصيل التكلفة: التكلفة الرسمية لكل صنف + الأصناف الناقصة.
  /// تُستخدم في شاشة فحص الاتساق وفي تنبيهات حفظ الفاتورة.
  static Future<ItemCostDetails> fetchItemCostDetails(
    String groupId,
    Map<String, dynamic> invoiceData,
  ) async {
    final rawItems = (invoiceData['items'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .toList();
    final ids = rawItems
        .map((raw) => (raw['itemId'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (ids.isEmpty) return ItemCostDetails(const {}, const []);
    final firestore = FirebaseFirestore.instance;
    final costs = <String, double>{};
    final missing = <String>[];
    for (final id in ids) {
      try {
        final snap = await firestore
            .collection('inventory')
            .doc(groupId)
            .collection('items')
            .doc(id)
            .get();
        if (snap.exists) {
          final d = snap.data()!;
          // الحقل الرسمي cost ← ثم الحقل القديم coast ← ثم صفر.
          // لا رجوع لسعر البيع أبداً (منع تضخيم التكلفة).
          final cost =
              (d['cost'] as num?)?.toDouble() ??
              (d['coast'] as num?)?.toDouble() ??
              0.0;
          if (cost > 0) {
            costs[id] = cost;
          } else {
            missing.add('${d['name'] ?? id} ($id)');
          }
        }
      } catch (_) {
        // صنف غير موجود في المخزون (خدمة أو صنف حر): يُتجاهل من COGS
      }
    }
    return ItemCostDetails(costs, missing);
  }

  /// حساب تكلفة البضاعة المباعة من بنود الفاتورة (بيع أو مرتجع بيع).
  ///
  /// [إصلاح M1 — تقرير المراجعة الثالثة] تكلفة الوحدة **تُخزَّن على
  /// سطر الفاتورة وقت البيع** (حقل unitCost) وتُقرأ منه أولاً — فلا
  /// يتغير COGS التاريخي عند تحديث تكلفة الصنف لاحقاً (شراء جديد
  /// بمتوسط مرجح أعلى/أقل، أو تعديل فاتورة قديمة يعيد الترحيل).
  /// الأسطر القديمة (قبل هذا الإصلاح) بلا unitCost ترجع للحقل الرسمي
  /// الحالي كما كان — توافق خلفي كامل.
  static double computeCogs(
    Map<String, dynamic> invoiceData,
    Map<String, double> itemCosts,
  ) {
    final rawItems = (invoiceData['items'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .toList();
    double cogs = 0;
    for (final raw in rawItems) {
      final id = (raw['itemId'] ?? '').toString();
      final qty = ((raw['quantity'] as num?)?.toDouble() ?? 0).abs();
      // أولوية تكلفة سطر الفاتورة (المثبتة وقت البيع) ثم التكلفة الحالية
      final unitCost =
          (raw['unitCost'] as num?)?.toDouble() ?? itemCosts[id] ?? 0;
      if (id.isNotEmpty && qty > 0 && unitCost > 0) {
        cogs += unitCost * qty;
      }
    }
    return round2(cogs);
  }

  /// بناء بيانات القيد التلقائي لفاتورة بيع/شراء/مرتجع.
  /// يُرجع null للعروض (عرض سعر) أو الفواتير صفرية القيمة.
  static Map<String, dynamic>? buildInvoiceEntryData({
    required String invoiceId,
    required Map<String, dynamic> invoiceData,
    Map<String, double> itemCosts = const {},
  }) {
    final type = (invoiceData['type'] ?? '').toString().trim();
    if (type.isEmpty || type == 'عرض سعر' || invoiceData['isQuote'] == true) {
      return null;
    }

    final summary =
        (invoiceData['summary'] as Map<String, dynamic>?) ??
        <String, dynamic>{};
    final tax = round2((summary['taxValue'] as num?)?.toDouble() ?? 0.0);
    final baseTotal = round2(
      (invoiceData['baseTotal'] as num?)?.toDouble() ??
          (summary['total'] as num?)?.toDouble() ??
          0.0,
    );
    final finalTotal = round2(
      (invoiceData['finalTotal'] as num?)?.toDouble() ?? baseTotal,
    );
    final fee = round2(
      (invoiceData['installmentFee'] as num?)?.toDouble() ?? 0.0,
    );
    final downPayment = round2(
      (invoiceData['downPaymentAmount'] as num?)?.toDouble() ?? 0.0,
    );
    final paymentMethod = (invoiceData['paymentMethod'] ?? 'كاش').toString();
    // [إصلاح M1 — تقرير المراجعة الشاملة] الشحن المعتمد من إعدادات
    // المتجر: يُقيّد إيراداً على "إيرادات أخرى 4103" — كان الشحن
    // يُدفع ولا يدخل الفاتورة ولا القيد فكان الإيراد والنقدية أقل
    // من الواقع. الفواتير العادية بلا شحن تتصر كالمعتاد (صفر).
    final shippingFee = round2(
      (invoiceData['shippingFee'] as num?)?.toDouble() ?? 0.0,
    );
    // [إصلاح P0-1 — مراجعة Servexia] ملخص المرتجع: المدفوع فعلياً على
    // الفاتورة الأصلية (دفعة مقدمة + أقساط محصلة) وقت إصدار المرتجع —
    // يعتمد عليه قيد مرتجع البيع الآجل/المقسط لتوزيع الاسترداد بين
    // الصندوق والمديونية.
    final returnSummary =
        (invoiceData['returnSummary'] as Map<String, dynamic>?) ??
        <String, dynamic>{};
    final paidOnOriginal = round2(
      (returnSummary['totalPaidInstallments'] as num?)?.toDouble() ?? 0.0,
    );
    final customerMap = invoiceData['customer'] as Map<String, dynamic>? ?? {};
    final customerName = (customerMap['name'] ?? 'عميل نقدي').toString().isEmpty
        ? 'عميل نقدي'
        : (customerMap['name'] ?? 'عميل نقدي').toString();
    final invoiceNumber = (invoiceData['invoiceNumber'] ?? '').toString();
    final dateStr = (invoiceData['date'] ?? DateTime.now().toIso8601String())
        .toString();

    if (baseTotal <= 0 && finalTotal <= 0) return null;

    final net = round2(baseTotal - tax);
    final lines = <JournalLineModel>[];

    void debit(String code, double amount, String lineName) {
      if (amount > 0) {
        lines.add(
          JournalLineModel(
            code: code,
            name: lineName,
            debit: amount,
            credit: 0,
          ),
        );
      }
    }

    void credit(String code, double amount, String lineName) {
      if (amount > 0) {
        lines.add(
          JournalLineModel(
            code: code,
            name: lineName,
            debit: 0,
            credit: amount,
          ),
        );
      }
    }

    final isSale = type == 'بيع';
    final isPurchase = type == 'شراء';
    final isSaleReturn = type == 'مرتجع بيع';
    final isPurchaseReturn = type == 'مرتجع شراء';

    if (isSale) {
      // مدين: حساب طريقة الدفع (صندوق/بنك/شيكات/عملاء) حسب الطريقة
      if (paymentMethod == 'تقسيط') {
        // الدفعة المقدمة نقداً بالصندوق والباقي مديونية على العميل
        debit(AccCodes.cash, downPayment, AccCodes.name(AccCodes.cash));
        debit(
          AccCodes.receivables,
          round2(finalTotal - downPayment),
          AccCodes.name(AccCodes.receivables),
        );
      } else {
        final payAccount = paymentMethodAccount(paymentMethod);
        // [M1] الدفع النقدي يشمل الشحن المعتمد (baseTotal + shipping)،
        // وغير النقدي يستخدم finalTotal الذي يشمل الشحن أصلاً
        debit(
          payAccount,
          payAccount == AccCodes.cash
              ? round2(baseTotal + shippingFee)
              : finalTotal,
          AccCodes.name(payAccount),
        );
      }
      credit(AccCodes.salesRevenue, net, AccCodes.name(AccCodes.salesRevenue));
      credit(AccCodes.salesTax, tax, AccCodes.name(AccCodes.salesTax));
      credit(
        AccCodes.financeRevenue,
        fee,
        AccCodes.name(AccCodes.financeRevenue),
      );
      // [M1] إيراد الشحن المعتمد — حساب إيرادات أخرى 4103
      credit(
        AccCodes.otherRevenue,
        shippingFee,
        AccCodes.name(AccCodes.otherRevenue),
      );
      // تكلفة البضاعة المباعة من حركة المخزون (COGS)
      final cogs = computeCogs(invoiceData, itemCosts);
      if (cogs > 0) {
        debit(AccCodes.cogs, cogs, AccCodes.name(AccCodes.cogs));
        credit(AccCodes.inventory, cogs, AccCodes.name(AccCodes.inventory));
      }
    } else if (isPurchase) {
      debit(AccCodes.inventory, net, AccCodes.name(AccCodes.inventory));
      debit(AccCodes.purchaseTax, tax, AccCodes.name(AccCodes.purchaseTax));
      debit(
        AccCodes.financeExpense,
        fee,
        AccCodes.name(AccCodes.financeExpense),
      );
      // دائن: حساب طريقة الدفع (صندوق/بنك/شيكات مستحقة/موردون)
      final payAccount = paymentMethodAccount(paymentMethod, isPurchase: true);
      credit(payAccount, finalTotal, AccCodes.name(payAccount));
    } else if (isSaleReturn) {
      // [إصلاح P0-1 — مراجعة Servexia] عكس قيد البيع مع مراعاة طريقة
      // الدفع الأصلية (كان يقيّد دائناً على "العملاء 1103" دائماً):
      //  - كاش/بنك/شيك: الاسترداد من حساب الطريقة نفسه الذي قُبض فيه
      //    (1101/1102/1106) — لا يُترك الصندوق مبالغاً به والمديونية
      //    سالبة.
      //  - آجل/تقسيط: المقبوض فعلاً (دفعة مقدمة + أقساط محصلة) يُرد
      //    نقداً بالصندوق، والباقي يشطَب من مديونية العميل 1103 —
      //    فيتطابق القيد مع الواقع النقدي والدفتيري معاً.
      debit(AccCodes.salesRevenue, net, AccCodes.name(AccCodes.salesRevenue));
      debit(AccCodes.salesTax, tax, AccCodes.name(AccCodes.salesTax));
      if (paymentMethod == 'آجل' ||
          paymentMethod == 'مستحق' ||
          paymentMethod == 'تقسيط') {
        final paid = math.min(
          baseTotal,
          math.max(0, paidOnOriginal),
        ).toDouble();
        final unpaid = round2(baseTotal - paid);
        credit(AccCodes.cash, paid, AccCodes.name(AccCodes.cash));
        credit(
          AccCodes.receivables,
          unpaid,
          AccCodes.name(AccCodes.receivables),
        );
      } else {
        final refundAccount = paymentMethodAccount(paymentMethod);
        credit(
          refundAccount,
          baseTotal,
          AccCodes.name(refundAccount),
        );
      }
      // إرجاع تكلفة البضاعة من المبيعات إلى المخزون
      final cogs = computeCogs(invoiceData, itemCosts);
      if (cogs > 0) {
        debit(AccCodes.inventory, cogs, AccCodes.name(AccCodes.inventory));
        credit(AccCodes.cogs, cogs, AccCodes.name(AccCodes.cogs));
      }
    } else if (isPurchaseReturn) {
      // [إصلاح P0-1 — مراجعة Servexia] عكس قيد الشراء مع مراعاة طريقة
      // الدفع الأصلية (كان يقيّد مديناً على "الموردون 2101" دائماً):
      // استرداد نقدي ← الصندوق 1101، تحويل بنكي ← البنك 1102، شيك ←
      // شيكات مستحقة الدفع 2104، آجل/تقسيط ← تخفيض مديونية المورد 2101.
      final refundAccount = paymentMethodAccount(paymentMethod, isPurchase: true);
      debit(
        refundAccount,
        baseTotal,
        AccCodes.name(refundAccount),
      );
      credit(AccCodes.inventory, net, AccCodes.name(AccCodes.inventory));
      credit(AccCodes.purchaseTax, tax, AccCodes.name(AccCodes.purchaseTax));
    } else {
      return null;
    }

    final nonZero = lines.where((l) => l.debit > 0 || l.credit > 0).toList();
    if (nonZero.isEmpty) return null;

    final totalDebit = round2(
      nonZero.fold<double>(0, (sum, l) => sum + l.debit),
    );
    final totalCredit = round2(
      nonZero.fold<double>(0, (sum, l) => sum + l.credit),
    );

    String description;
    if (isSale) {
      description = 'فاتورة بيع $invoiceNumber — $customerName';
    } else if (isPurchase) {
      description = 'فاتورة شراء $invoiceNumber — $customerName';
    } else if (isSaleReturn) {
      description = 'مرتجع بيع $invoiceNumber — $customerName';
    } else {
      description = 'مرتجع شراء $invoiceNumber — $customerName';
    }

    return {
      'entryNumber': 0,
      'reference': invoiceNumber,
      'date': dateStr,
      'description': description,
      'source': EntrySource.auto,
      'invoiceType': type,
      'invoiceId': invoiceId,
      'isAutoEntry': true,
      'lines': nonZero.map((l) => l.toMap()).toList(),
      'totalDebit': totalDebit,
      'totalCredit': totalCredit,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': '',
    };
  }

  /// [إصلاح P1 — تقرير المراجعة الثانية] التحقق من اكتمال التكاليف:
  /// منع ترحيل فاتورة بيع/مرتجع بيع فيها أصناف مخزنية بتكلفة رسمية
  /// ناقصة (cost وcoast فارغان) — لأن ذلك يفقد قيد COGS دقته ويضخم
  /// الأرباح. الصنف غير المخزني (خدمة/بند حر) لا يُفحص.
  /// ترمي StateError بأسماء الأصناف الناقصة.
  static void assertAllInventoryItemsHaveCosts(
    Map<String, dynamic> invoiceData,
    ItemCostDetails details,
  ) {
    if (details.missingCostItems.isEmpty) return;
    final type = (invoiceData['type'] ?? '').toString().trim();
    if (type != 'بيع' && type != 'مرتجع بيع') return;
    throw StateError(
      'لا يمكن ترحيل فاتورة "$type" فيها أصناف مخزنية بتكلفة رسمية ناقصة: '
      '${details.missingCostItems.take(5).join('، ')}'
      '${details.missingCostItems.length > 5 ? ' وغيرها' : ''}. '
      'سجّل تكلفة الشراء لهذه الأصناف من شاشة المخزون أولاً '
      '(تظهر أيضاً في شاشة فحص الاتساق).',
    );
  }

  /// الترحيل التلقائي: يُستدعى داخل معاملة حفظ الفاتورة
  /// (transaction) لضمان حفظ الفاتورة وقيدها معاً أو فشلهما معاً.
  /// معرف القيد ثابت (auto_{invoiceId}) حتى يعاد كتابته عند تعديل الفاتورة.
  ///
  /// [إصلاح P0-1 — ذرية الفاتورة والقيد]
  /// - لم يبق أي التقاط صامت للاستثناءات: أي فشل في بناء القيد يُفشل
  ///   معاملة الفاتورة كاملة (الفاتورة والقيد وحركة المخزون أو لا شيء).
  /// - يُفحص تاريخ الفاتورة ضد آخر إقفال **داخل المعاملة نفسها** حتى لا
  ///   تُرحّل فاتورة بتاريخ قديم على فترة مقفلة (حالة قبول رقم 6).
  /// - [إصلاح P1 — تقرير المراجعة الثانية] الفترات المعكوسة
  ///   (status == 'reversed') لا تُعد مقفلة، ويُمنع ترحيل بيع فيه
  ///   أصناف بتكلفة ناقصة (enforceCosts).
  /// - الاستثناء الوحيد: عروض الأسعار والفواتير الصفرية تُرجع null
  ///   بشكل طبيعي لأنها لا تحتاج قيداً أصلاً.
  ///
  /// [إصلاح N2 — تقرير v3 Update]: **كل قراءات هذه الدالة تتم قبل أي
  /// كتابة داخلها** (القيد القديم ثم الإقفالات) — ويجب أن تستدعيها
  /// معاملة الفاتورة **قبل أول كتابة لها** حتى لا يحدث أي `get` بعد
  /// `set` فترفض Firestore المعاملة على الويب (تم ضبط الاستدعاء في
  /// invoicePage وstore_erp_service).
  ///
  /// [إصلاح N1 — تقرير v3 Update]: عند **تعديل** فاتورة مرحّلة يُقرأ
  /// القيد القديم (auto_{invoiceId}) قبل الكتابات وتُخصم سطوره من
  /// مجاميع شهره (revert) ثم تُضاف سطور القيد الجديد — فلا يتضاعف أثر
  /// الفاتورة في المجاميع الشهرية (ميزان المراجعة ومطابقة العملاء
  /// والموردين) عند تعديل التاريخ أو الخصم أو طريقة الدفع.
  static Future<void> postInvoiceEntryInTransaction(
    Transaction transaction, {
    required String groupId,
    required String invoiceId,
    required Map<String, dynamic> invoiceData,
    ItemCostDetails? itemCostDetails,
    Map<String, double> itemCosts = const {},
    bool enforceCosts = true,
  }) async {
    // [إصلاح P1] منع ترحيل بضاعة بتكلفة ناقصة (داخل المعاملة نفسها)
    if (enforceCosts && itemCostDetails != null) {
      assertAllInventoryItemsHaveCosts(invoiceData, itemCostDetails);
    }

    final data = buildInvoiceEntryData(
      invoiceId: invoiceId,
      invoiceData: invoiceData,
      itemCosts: itemCosts,
    );

    // ---------- [إصلاح N2] القراءات أولاً — قبل أي كتابة ----------

    // (1) القيد القديم عند التعديل [N1]: يُقرأ قبل الكتابات ليُخصم
    //     أثره من مجاميع شهره. معاملة الإنشاء لا تجد قيداً فتتخطى.
    final existingEntrySnap = await transaction.get(
      entriesRef(groupId).doc('auto_$invoiceId'),
    );
    Map<String, dynamic>? oldEntryData;
    if (existingEntrySnap.exists) {
      oldEntryData = existingEntrySnap.data();
    }

    // (2) فحص الفترة المقفلة داخل المعاملة نفسها (حماية من التقييد
    //     الرجعي) — مع تجاهل الإقفالات المعكوسة (الفترة مفتوحة من جديد)
    final closingsSnap = await rootRef(groupId)
        .collection('closings')
        .orderBy('closeDate', descending: true)
        .limit(10)
        .get();
    for (final closingDoc in closingsSnap.docs) {
      if ((closingDoc.data()['status'] ?? 'closed').toString() == 'reversed') {
        continue; // إقفال معكوس: لا يقفل الفترة
      }
      final v = closingDoc.data()['closeDate'];
      DateTime? latest;
      if (v is Timestamp) latest = v.toDate();
      if (v is String) latest = DateTime.tryParse(v);
      final dateStr = (invoiceData['date'] ?? '').toString();
      final invoiceDate = DateTime.tryParse(dateStr);
      // [قسم 5 — يوم الإقفال نفسه مقفول بالكامل]: الفترة مفتوحة من
      // اليوم **التالي** لتاريخ الإقفال فحسب (isDateWithinLock).
      if (latest != null && invoiceDate != null) {
        if (isDateWithinLock(invoiceDate, latest)) {
          throw StateError(
            'لا يمكن حفظ فاتورة بتاريخ $dateStr — الفترة المالية مقفلة حتى '
            '${latest.year}-${latest.month.toString().padLeft(2, '0')}-${latest.day.toString().padLeft(2, '0')} (شامل هذا اليوم). '
            'استخدم تاريخاً بعد الإقفال أو اطلب عكس الإقفال من المشرف.',
          );
        }
      }
      break; // أول إقفال غير معكوس هو الأحدث
    }

    if (data == null) {
      // عرض سعر / فاتورة صفرية: لا قيد مطلوباً — يبقى القيد القديم
      // (إن وجد) كما هو؛ إزالته الموثقة عبر الإلغاء (قيد عكسي).
      return;
    }

    // ---------- الكتابات — بعد اكتمال كل القراءات ----------

    // (3) [إصلاح N1] خصم سطور القيد القديم من مجاميع شهره القديم —
    //     يعالج تعديل التاريخ (شهر مختلف) وتعديل القيم في نفس الشهر.
    if (oldEntryData != null) {
      final oldDate = DateTime.tryParse(
        (oldEntryData['date'] ?? '').toString(),
      );
      final oldLines = (oldEntryData['lines'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((l) => JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
          .toList();
      if (oldDate != null && oldLines.isNotEmpty) {
        await MonthlyTotalsService.applyLinesInTransaction(
          transaction,
          groupId,
          oldDate,
          oldLines,
          revert: true,
        );
      }
    }

    // (4) كتابة القيد الجديد (نفس المعرّف auto_{invoiceId} عند التعديل)
    //     أي خطأ يُفشل معاملة الفاتورة كاملة (لا التقاط صامت)
    transaction.set(entriesRef(groupId).doc('auto_$invoiceId'), data);

    // (5) [إصلاح M7/N2] إضافة سطور القيد الجديد لمجاميع شهره — كتابة
    //     فقط عبر increment داخل نفس المعاملة
    final invoiceDate =
        DateTime.tryParse((invoiceData['date'] ?? '').toString()) ??
        DateTime.now();
    final entryLines = (data['lines'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((l) => JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
        .toList();
    await MonthlyTotalsService.applyLinesInTransaction(
      transaction,
      groupId,
      invoiceDate,
      entryLines,
    );
  }

  /// [مراجعة ثانية] قيد الفاتورة التلقائي لا يُحذف نهائياً (القواعد
  /// تمنع حذف القيود حفاظاً على التاريخ المالي):
  ///  - الفاتورة غير المرحّلة لا قيد لها أصلاً (لا شيء لهذا المسار).
  ///  - الفاتورة المرحّلة تُعالج بالإلغاء بقيد عكسي عبر cancelInvoice.
  /// أُبقي الدالة للتوثيق ومنع أي استخدام خاطئ مستقبلاً — ترمي دائماً
  /// إن وُجد قيد، وتكتمل بصمت (no-op) إن لم يوجد.
  static Future<void> deleteInvoiceEntry(
    String groupId,
    String invoiceId,
  ) async {
    final doc = await entriesRef(groupId).doc('auto_$invoiceId').get();
    if (!doc.exists) return; // لا قيد لهذه الفاتورة — لا شيء لحذفه
    throw StateError(
      'قيود الفواتير لا تُحذف — استخدم الإلغاء بقيد عكسي (cancelInvoice).',
    );
  }

  /// [إصلاح M3 — تقرير المراجعة الشاملة] هل الفاتورة مرحّلة؟
  /// (لها قيد ترحيل تلقائي auto_{invoiceId} في دفتر اليومية).
  /// تُستخدم في الواجهة لمنع محاولة تعديل فاتورة مرحّلة برسالة واضحة
  /// قبل أن ترفضها القواعد — القواعد هي خط الحماية الفعلي.
  static Future<bool> isInvoicePosted(
    String groupId,
    String invoiceId,
  ) async {
    if (invoiceId.trim().isEmpty) return false;
    try {
      final snap = await entriesRef(groupId).doc('auto_$invoiceId').get();
      return snap.exists;
    } catch (_) {
      // لا صلاحية قراءة القيود — الحماية الفعلية في القواعد
      return false;
    }
  }

  /// [حالة قبول 4 — دالة نقية قابلة للاختبار] التحقق من صحة كميات مرتجع
  /// جزئي: لكل صنف، الكمية المطلوب إرجاعها + المرتجعات السابقة يجب ألا
  /// تتجاوز كمية الفاتورة الأصلية. تُرجع خريطة الكميات المرتجعة المحدثة
  /// أو ترمي StateError باسم الصنف المتجاوز.
  static Map<String, double> validateReturnQuantities({
    required List<Map<String, dynamic>> originalItems,
    required Map<String, double> previouslyReturned,
    required List<Map<String, dynamic>> requestedReturns,
  }) {
    final originalById = <String, double>{};
    for (final item in originalItems) {
      final qty = (item['quantity'] as num?)?.toDouble() ?? 0.0;
      final id = (item['itemId'] ?? '').toString();
      if (id.isEmpty) {
        throw StateError('الفاتورة الأصلية تحتوي على صنف بدون itemId.');
      }
      originalById[id] = (originalById[id] ?? 0) + qty;
    }
    final updated = Map<String, double>.from(previouslyReturned);
    for (final item in requestedReturns) {
      final requested = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
      final id = (item['id'] ?? item['itemId'] ?? '').toString();
      final name = (item['name'] ?? id).toString();
      final originalQty = originalById[id] ?? 0.0;
      final alreadyReturned = updated[id] ?? 0.0;
      final available = originalQty - alreadyReturned;
      if (requested <= 0 || requested > available) {
        throw StateError(
          'كمية المرتجع للصنف $name تتجاوز الكمية المتبقية في الفاتورة الأصلية.',
        );
      }
      updated[id] = alreadyReturned + requested;
    }
    return updated;
  }

  /// بناء قيد عكسي لإلغاء فاتورة مرحّلة: يعكس سطور القيد الأصلي
  /// (مدين ↔ دائن) ويحمل مصدر cancellation ويرتبط بالفاتورة نفسها.
  /// يُرجع null إن لم يكن للفاتورة قيد قابل للعكس.
  static Map<String, dynamic>? buildCancellationEntryData({
    required String invoiceId,
    required Map<String, dynamic> originalEntryData,
    required String reason,
    String performedByName = '',
  }) {
    final rawLines = (originalEntryData['lines'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .toList();
    if (rawLines.isEmpty) return null;
    final reversed = <JournalLineModel>[];
    for (final raw in rawLines) {
      final l = JournalLineModel.fromMap(Map<String, dynamic>.from(raw));
      if (l.debit <= 0 && l.credit <= 0) continue;
      reversed.add(
        JournalLineModel(
          code: l.code,
          name: l.name,
          debit: l.credit, // عكس
          credit: l.debit, // عكس
        ),
      );
    }
    if (reversed.isEmpty) return null;
    final totalDebit = round2(
      reversed.fold<double>(0, (sum, l) => sum + l.debit),
    );
    final totalCredit = round2(
      reversed.fold<double>(0, (sum, l) => sum + l.credit),
    );
    final invoiceNumber = (originalEntryData['reference'] ?? '').toString();
    return {
      'entryNumber': 0,
      'reference': invoiceNumber,
      'date': DateTime.now().toIso8601String(),
      'description':
          'إلغاء فاتورة $invoiceNumber — السبب: $reason'
          '${performedByName.isEmpty ? '' : ' — بواسطة: $performedByName'}',
      'source': EntrySource.cancellation,
      'invoiceType': (originalEntryData['invoiceType'] ?? '').toString(),
      'invoiceId': invoiceId,
      'isAutoEntry': true,
      'lines': reversed.map((l) => l.toMap()).toList(),
      'totalDebit': totalDebit,
      'totalCredit': totalCredit,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': performedByName,
    };
  }

  /// ترحيل الفواتير القديمة: ينشئ قيوداً تلقائية لكل فاتورة
  /// محفوظة قبل تفعيل النظام المحاسبي (والتي ليس لها قيد بعد).
  /// يُرجع عدد القيود التي تم إنشاؤها.
  static Future<int> backfillInvoiceEntries(String groupId) =>
      reprocessMissingEntries(groupId);

  /// [إصلاح P0 — تقرير المراجعة الثانية] بناء قيد عكسي عام لأي قيد:
  /// يعكس سطوره (مدين ↔ دائن) مع مصدر reversal وربط بالقيد الأصلي
  /// (reversalOf). دالة نقية مشتركة لعكس الإقفال، وإبطال القيود
  /// اليتيمة، وعكس قيود ما بعد النسخة عند الاستعادة.
  /// يُرجع null إن كان القيد الأصلي فارغاً أو غير قابل للعكس.
  static Map<String, dynamic>? buildReversalEntryData({
    required String originalId,
    required Map<String, dynamic> originalData,
    required int entryNumber,
    required String reason,
    String reversalLabel = 'عكس قيد',
    String createdByName = '',
  }) {
    final rawLines = (originalData['lines'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .toList();
    if (rawLines.isEmpty) return null;
    final reversed = <JournalLineModel>[];
    for (final raw in rawLines) {
      final l = JournalLineModel.fromMap(Map<String, dynamic>.from(raw));
      if (l.debit <= 0 && l.credit <= 0) continue;
      reversed.add(
        JournalLineModel(
          code: l.code,
          name: l.name,
          debit: l.credit, // عكس
          credit: l.debit, // عكس
        ),
      );
    }
    if (reversed.isEmpty) return null;
    final totalDebit = round2(
      reversed.fold<double>(0, (sum, l) => sum + l.debit),
    );
    final totalCredit = round2(
      reversed.fold<double>(0, (sum, l) => sum + l.credit),
    );
    final originalDate = originalData['date'] is String
        ? (DateTime.tryParse(originalData['date'].toString()) ?? DateTime.now())
        : DateTime.now();
    final description =
        '${originalData['description'] ?? originalId} — $reversalLabel (السبب: $reason)'
        '${createdByName.isEmpty ? '' : ' — بواسطة: $createdByName'}';
    return {
      'entryNumber': entryNumber,
      'reference': (originalData['reference'] ?? '').toString(),
      'date': originalDate.toIso8601String(),
      'description': description,
      'source': EntrySource.reversal,
      'reversalOf': originalId,
      'invoiceType': (originalData['invoiceType'] ?? '').toString(),
      'invoiceId': (originalData['invoiceId'] ?? '').toString(),
      'voucherId': (originalData['voucherId'] ?? '').toString(),
      'isAutoEntry': false,
      'lines': reversed.map((l) => l.toMap()).toList(),
      'totalDebit': totalDebit,
      'totalCredit': totalCredit,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': createdByName,
    };
  }

  /// [إصلاح] اكتشاف الفواتير المحفوظة بلا قيد محاسبي:
  /// تفحص كل فواتير المجموعة وتُرجع بيانات الفواتير التي يجب أن
  /// يكون لها قيد ولا يوجد لها قيد بعد (لتشغيل إعادة المعالجة عليها).
  static Future<List<Map<String, dynamic>>> findInvoicesMissingEntries(
    String groupId,
  ) async {
    final firestore = FirebaseFirestore.instance;
    final invoicesSnap = await firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .get();
    final result = <Map<String, dynamic>>[];
    for (final doc in invoicesSnap.docs) {
      final data = doc.data();
      final entry = buildInvoiceEntryData(invoiceId: doc.id, invoiceData: data);
      if (entry == null) continue; // عرض سعر أو فاتورة صفرية: لا تحتاج قيداً
      final entryDoc = await entriesRef(groupId).doc('auto_${doc.id}').get();
      if (!entryDoc.exists) {
        result.add({
          'invoiceId': doc.id,
          'invoiceNumber': (data['invoiceNumber'] ?? '').toString(),
          'type': (data['type'] ?? '').toString(),
          'total': entry['totalDebit'] as double? ?? 0.0,
        });
      }
    }
    return result;
  }

  /// [إصلاح] إعادة معالجة القيود المفقودة: ينشئ القيود التلقائية
  /// لكل فاتورة ليس لها قيد (بما فيها تكلفة البضاعة المباعة).
  /// يُرجع عدد القيود التي تم إنشاؤها.
  static Future<int> reprocessMissingEntries(String groupId) async {
    final firestore = FirebaseFirestore.instance;
    final invoicesSnap = await firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .get();

    final ops = <void Function(WriteBatch batch)>[];
    for (final doc in invoicesSnap.docs) {
      final entryRef = entriesRef(groupId).doc('auto_${doc.id}');
      final existing = await entryRef.get();
      if (existing.exists) continue;
      final data = doc.data();
      final costs = await fetchItemCosts(groupId, data);
      final entry = buildInvoiceEntryData(
        invoiceId: doc.id,
        invoiceData: data,
        itemCosts: costs,
      );
      if (entry == null) continue;
      ops.add((batch) => batch.set(entryRef, entry));
    }
    if (ops.isNotEmpty) {
      await commitInChunks(firestore, ops);
    }
    // [مراجعة ثالثة — M7] الترحيل الخلفي يضيف قيوداً خارج المعاملات —
    // إعادة بناء المجاميع الشهرية بعده لتبقى صحيحة
    try {
      await MonthlyTotalsService.rebuildFromEntries(groupId);
    } catch (_) {
      // البناء التالي تلقائي عند أول قراءة
    }
    return ops.length;
  }

  /// التأكد من وجود الحسابات النظامية المضافة في التحديثات الحديثة
  /// (مثل شيكات تحت التحصيل وشيكات مستحقة الدفع) للمجموعات التي
  /// فُعّل فيها النظام المحاسبي قبل إضافتها. آمن للتنفيذ المتكرر.
  static Future<void> ensureSystemAccounts(String groupId) async {
    try {
      final snap = await accountsRef(groupId).get();
      final existing = snap.docs.map((d) => d.id).toSet();
      final missing = defaultChartOfAccounts()
          .where((a) => a.isSystem && !existing.contains(a.code))
          .toList();
      if (missing.isEmpty) return;
      final batch = FirebaseFirestore.instance.batch();
      for (final account in missing) {
        batch.set(accountsRef(groupId).doc(account.code), account.toMap());
      }
      await batch.commit();
    } catch (_) {
      // فشل الإضافة لا يعطل بقية العمليات
    }
  }

  // ----------------- القيود التلقائية (تكامل تكاليف الصيانة) -----------------

  /// بناء بيانات القيد التلقائي لعمل صيانة ذي تكلفة:
  /// - صيانة عادية: مدين مصروفات صيانة (5204) — دائن النقدية بالصندوق (1101)
  /// - [إصلاح 4.3] إضافة رأسمالية (isCapitalized): مدين حساب الأصل نفسه
  ///   (مثل 1202 أجهزة ومعدات) بدل مصروف الفترة — لأنها تطيل عمر الأصل.
  /// يُرجع null للأعمال الصفرية التكلفة.
  /// معرّف القيد ثابت (maint_{workId}) حتى لا يتكرر القيد لنفس العمل.
  static Map<String, dynamic>? buildMaintenanceEntryData({
    required Map<String, dynamic> workData,
  }) {
    final cost = round2((workData['cost'] as num?)?.toDouble() ?? 0.0);
    if (cost <= 0) return null;

    final title = (workData['title'] ?? tr('عمل صيانة')).toString();
    final assetName = (workData['assetName'] ?? '').toString();
    final assetNumber = (workData['assetNumber'] ?? '').toString();
    final assetLabel = assetName.isNotEmpty
        ? (assetNumber.isNotEmpty ? '$assetName ($assetNumber)' : assetName)
        : '';

    DateTime date = DateTime.now();
    final rawDate = workData['taskDateTime'] ?? workData['createdAt'];
    if (rawDate is Timestamp) {
      date = rawDate.toDate();
    } else if (rawDate is String) {
      date = DateTime.tryParse(rawDate) ?? date;
    }

    // [إصلاح 4.3] التمييز بين مصروف صيانة وإضافة رأسمالية
    final isCapitalized = workData['isCapitalized'] == true;
    final debitCode = isCapitalized
        ? (workData['depreciationAccountId'] ??
                  workData['assetAccountId'] ??
                  '1202')
              .toString()
        : AccCodes.maintenanceExpense;

    final lines = [
      JournalLineModel(
        code: debitCode,
        name: AccCodes.name(debitCode),
        debit: cost,
        credit: 0,
      ),
      JournalLineModel(
        code: AccCodes.cash,
        name: AccCodes.name(AccCodes.cash),
        debit: 0,
        credit: cost,
      ),
    ];

    return {
      'entryNumber': 0,
      'reference': title,
      'date': date.toIso8601String(),
      'description': assetLabel.isEmpty
          ? (isCapitalized ? 'إضافة رأسمالية — $title' : 'صيانة — $title')
          : (isCapitalized
                ? 'إضافة رأسمالية $assetLabel — $title'
                : 'صيانة $assetLabel — $title'),
      'source': EntrySource.maintenance,
      'invoiceType': '',
      'invoiceId': '',
      'workId': (workData['id'] ?? '').toString(),
      'assetId': (workData['assetId'] ?? '').toString(),
      'isAutoEntry': true,
      'lines': lines.map((l) => l.toMap()).toList(),
      'totalDebit': cost,
      'totalCredit': cost,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': '',
    };
  }

  /// معرّف قيد الصيانة المرتبط بعمل صيانة محدد.
  static DocumentReference<Map<String, dynamic>> maintenanceEntryRef(
    String groupId,
    String workId,
  ) => entriesRef(groupId).doc('maint_$workId');

  /// الترحيل التلقائي لقيد تكلفة صيانة واحدة.
  /// يُستدعى بعد حفظ عمل الصيانة؛ فشل الترحيل لا يمنع حفظ العمل،
  /// ويُكتشف لاحقاً عبر أداة فحص وإصلاح القيود.
  ///
  /// [إصلاح — مراجعة Servexia (تسرب قيد الصيانة من المجاميع)]:
  /// كان القيد يُكتب بـ set عادي خارج أي معاملة وبلا تحديث
  /// monthlyTotals — فيختفي من ميزان المراجعة ورصيد الحسابات حتى
  /// إعادة بناء يدوية، بينما إبطاله (voidEntry) يخصم من المجاميع
  /// انحرافاً صافياً سالباً. الآن: معاملة واحدة تكتب القيد وتطبق
  /// أسطره على مجاميع شهره (نفس نمط بقية مسارات الترحيل).
  static Future<bool> postMaintenanceEntry({
    required String groupId,
    required String workId,
    required Map<String, dynamic> workData,
  }) async {
    try {
      if (!await isInitializedSafe(groupId)) return false;
      // ضمان وجود حساب مصروفات الصيانة (5204) في دليل المجموعة
      // قبل الترحيل حتى يظهر القيد في التقارير (آمن للتنفيذ المتكرر).
      await ensureSystemAccounts(groupId);
      final data = buildMaintenanceEntryData(workData: workData);
      if (data == null) return false;
      final firestore = FirebaseFirestore.instance;
      final entryRef = maintenanceEntryRef(groupId, workId);
      final entryDate =
          DateTime.tryParse((data['date'] ?? '').toString()) ??
          DateTime.now();
      final lines = (data['lines'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((l) =>
              JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
          .toList();
      await firestore.runTransaction((transaction) async {
        transaction.set(entryRef, data);
        await MonthlyTotalsService.applyLinesInTransaction(
          transaction,
          groupId,
          entryDate,
          lines,
        );
      });
      return true;
    } catch (e) {
      // فشل إنشاء القيد لا يجب أن يمنع حفظ عمل الصيانة نفسه
      AppLog.d('AccountingService.postMaintenanceEntry error: $e');
      return false;
    }
  }

  /// حذف قيد عمل صيانة — [مراجعة ثانية]: القيود لا تُحذف نهائياً؛
  /// يُبطل القيد بقيد عكسي موثق (reversal_maint_*) داخل معاملة واحدة
  /// مع وسم الأصل isVoided. إن لم يكن للعمل قيد أصلاً (عمل بلا ترحيل)
  /// تكتمل العملية بصمت.
  static Future<void> deleteMaintenanceEntry(
    String groupId,
    String workId, {
    String reason = 'حذف عمل صيانة — إبطال قيده المحاسبي',
  }) async {
    final ref = maintenanceEntryRef(groupId, workId);
    final doc = await ref.get();
    if (!doc.exists) return; // لا قيد لهذا العمل
    await voidEntry(
      groupId,
      ref.id,
      reason: reason,
      voidContext: 'إبطال قيد صيانة لعمل محذوف',
    );
  }

  /// [إصلاح] اكتشاف أعمال الصيانة المحفوظة بلا قيد محاسبي:
  /// تفحص أعمال الصيانة على كل أصول المجموعة (بتكلفة أكبر من صفر)
  /// وتُرجع الأعمال التي ليس لها قيد بعد.
  static Future<List<Map<String, dynamic>>> findMaintenanceWorksMissingEntries(
    String groupId,
  ) async {
    final firestore = FirebaseFirestore.instance;
    final result = <Map<String, dynamic>>[];

    // جلب معرّفات القيود الموجودة مرة واحدة (بدل قراءة لكل عمل)
    final existingEntryIds = (await entriesRef(
      groupId,
    ).get()).docs.map((d) => d.id).toSet();

    final assetsSnap = await firestore
        .collection('assets')
        .doc(groupId)
        .collection('items')
        .get();

    for (final assetDoc in assetsSnap.docs) {
      final worksSnap = await assetDoc.reference.collection('works').get();
      for (final workDoc in worksSnap.docs) {
        final workData = Map<String, dynamic>.from(workDoc.data());
        final cost = (workData['cost'] as num?)?.toDouble() ?? 0.0;
        if (cost <= 0) continue;
        if (existingEntryIds.contains('maint_${workDoc.id}')) continue;
        result.add({
          'workId': workDoc.id,
          'assetId': assetDoc.id,
          'title': (workData['title'] ?? '').toString(),
          'assetName': (workData['assetName'] ?? assetDoc.data()['name'] ?? '')
              .toString(),
          'total': cost,
        });
      }
    }
    return result;
  }

  /// [إصلاح] إعادة معالجة قيود الصيانة المفقودة: ينشئ القيود التلقائية
  /// لكل عمل صيانة ذي تكلفة ليس له قيد بعد.
  /// يُرجع عدد القيود التي تم إنشاؤها.
  static Future<int> reprocessMissingMaintenanceEntries(String groupId) async {
    final firestore = FirebaseFirestore.instance;
    final missing = await findMaintenanceWorksMissingEntries(groupId);
    if (missing.isEmpty) return 0;

    // ضمان وجود الحسابات النظامية (ومنها مصروفات الصيانة) قبل الترحيل
    await ensureSystemAccounts(groupId);

    final ops = <void Function(WriteBatch batch)>[];
    for (final m in missing) {
      final workDoc = await firestore
          .collection('assets')
          .doc(groupId)
          .collection('items')
          .doc(m['assetId'].toString())
          .collection('works')
          .doc(m['workId'].toString())
          .get();
      if (!workDoc.exists) continue;
      final data = buildMaintenanceEntryData(
        workData: {...workDoc.data()!, 'id': workDoc.id},
      );
      if (data == null) continue;
      final entryRef = maintenanceEntryRef(groupId, workDoc.id);
      ops.add((batch) => batch.set(entryRef, data));
    }
    if (ops.isNotEmpty) {
      await commitInChunks(firestore, ops);
    }
    // [مراجعة ثالثة — M7] إعادة بناء المجاميع بعد ترحيل قيود الصيانة
    try {
      await MonthlyTotalsService.rebuildFromEntries(groupId);
    } catch (_) {
      // البناء التالي تلقائي عند أول قراءة
    }
    return ops.length;
  }

  // ----------------- إقفال الفترات (حماية من التقييد على فترات مقفلة) -----------------

  /// آخر تاريخ إقفال **فعّال** للمجموعة (أو null إن لم يُقفل شيء بعد)
  /// [إصلاح P0 — تقرير المراجعة الثانية]: يُتجاهل الإقفالات المعكوسة
  /// (status == 'reversed') — فالفترة المعكوسة مفتوحة للتقييد من جديد.
  static Future<DateTime?> getLatestClosingDate(String groupId) async {
    try {
      final snap = await rootRef(groupId)
          .collection('closings')
          .orderBy('closeDate', descending: true)
          .limit(10)
          .get();
      for (final doc in snap.docs) {
        if ((doc.data()['status'] ?? 'closed').toString() == 'reversed') {
          continue;
        }
        final v = doc.data()['closeDate'];
        if (v is Timestamp) return v.toDate();
        if (v is String) return DateTime.tryParse(v);
        return null;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// منع التقييد على فترة مالية مقفلة.
  /// يُستدعى قبل أي قيد جديد (يدوي/سند/شيك/متكرر/تسوية).
  /// [إصلاح حالة قبول 6]: عند الرفض يُسجَّل سبب الرفض في سجل التدقيق
  /// (محاولة تقييد على فترة مقفلة) ليبقى أثر تدقيقي لكل محاولة مرفوضة.
  /// [قسم 5 — تقرير v3 Update] هل التاريخ داخل فترة مقفلة؟
  /// **يوم الإقفال نفسه مقفول بالكامل**: كان الفحص القديم
  /// `date.isBefore(يوم الإقفال)` يمرر قيداً بتاريخ يوم الإقفال نفسه
  /// (المقارنة النصية مع lockedUntil المحفوظ يوماً فقط يمرر التاريخ
  /// الكامل بوقته)، فصار القفل من اليوم **التالي** لتاريخ الإقفال فقط —
  /// متسقاً مع قواعد Firestore (validEntryCreation) التي ترفض بادئة
  /// يوم الإقفال. دالة **نقية** قابلة للاختبار (test/v4_update_test.dart).
  static bool isDateWithinLock(DateTime date, DateTime? latestClosingDate) {
    if (latestClosingDate == null) return false;
    final firstOpenDay = DateTime(
      latestClosingDate.year,
      latestClosingDate.month,
      latestClosingDate.day,
    ).add(const Duration(days: 1));
    return date.isBefore(firstOpenDay);
  }

  static Future<void> assertDateNotLocked(String groupId, DateTime date) async {
    final latest = await getLatestClosingDate(groupId);
    if (isDateWithinLock(date, latest)) {
      final ds =
          '${latest!.year}-${latest.month.toString().padLeft(2, '0')}-${latest.day.toString().padLeft(2, '0')}';
      await AuditService.log(
        groupId,
        action: 'locked_entry_rejected',
        details:
            'رفض قيد بتاريخ ${date.toIso8601String()} — الفترة مقفلة حتى $ds (شامل هذا اليوم)',
        affectedIds: {'closingDate': ds},
      );
      throw StateError(
        '${tr('الفترة المالية مقفلة حتى')} $ds (${tr('شامل هذا اليوم')}). ${tr('لا يمكن التقييد على فترة مقفلة.')}',
      );
    }
  }

  // [إصلاح H3 — تقرير المراجعة الثالثة] تاريخ القفل يُخزن في جذر
  // accounting/{gid} باسم lockedUntil بصيغة ISO (يوم فقط) ليستطيع
  // قواعد Firestore منع أي قيد بتاريخ أقدم منه (قرار خادمي لا يعتمد
  // على التطبيق). نص ISO يُقارن معنوياً بشكل صحيح مع تواريخ القيود
  // المخزنة بنفس الصيغة.
  static String lockDateIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// [إصلاح H3/M3 — تقرير المراجعة الثالثة] فحص الفترة المقفلة
  /// **داخل المعاملة نفسها** — دالة موحدة تُستخدم من كل المسارات
  /// (السندات، الشيكات، المتكرر، الأقساط، الإهلاك، الإلغاء) بدل
  /// نسخ مكررة كان بعضها يقرأ آخر سجل بـ limit(1) دون تجاهل
  /// الإقفالات المعكوسة (ملاحظة M3) فيستمر المنع بعد عكس الإقفال.
  /// تتجاهل الإقفالات المعكوسة (status == 'reversed').
  /// ترمي [LockedPeriodException] لتتمكن المسارات المتكررة من تمييز
  /// رفض القفل من أخطاء أخرى دون تحليل نص الرسالة [إصلاح M4].
  static Future<void> assertDateNotLockedInTransaction(
    Transaction transaction,
    String groupId,
    DateTime date,
  ) async {
    final closingsSnap = await rootRef(groupId)
        .collection('closings')
        .orderBy('closeDate', descending: true)
        .limit(10)
        .get();
    for (final doc in closingsSnap.docs) {
      if ((doc.data()['status'] ?? 'closed').toString() == 'reversed') {
        continue; // إقفال معكوس: فترته مفتوحة للتقييد من جديد
      }
      final v = doc.data()['closeDate'];
      DateTime? latest;
      if (v is Timestamp) latest = v.toDate();
      if (v is String) latest = DateTime.tryParse(v);
      // [قسم 5 — تقرير v3 Update] يوم الإقفال نفسه مقفول بالكامل —
      // الفترة مفتوحة من اليوم التالي فقط (نفس منطق القواعد الخادمية)
      if (isDateWithinLock(date, latest)) {
        final ds =
            '${latest!.year}-${latest.month.toString().padLeft(2, '0')}-${latest.day.toString().padLeft(2, '0')}';
        throw LockedPeriodException(
          '${tr('الفترة المالية مقفلة حتى')} $ds (${tr('شامل هذا اليوم')}). ${tr('لا يمكن التقييد على فترة مقفلة.')}',
        );
      }
      break; // أول إقفال غير معكوس هو الأحدث
    }
  }

  /// [إصلاح H3] تحديث lockedUntil في جذر المحاسبة عند الإقفال —
  /// داخل المعاملة نفسها (يستدعيه closePeriod).
  static void applyLockInTransaction(
    Transaction transaction,
    String groupId,
    DateTime closeDate,
  ) {
    transaction.set(rootRef(groupId), {
      'lockedUntil': lockDateIso(closeDate),
    }, SetOptions(merge: true));
  }

  /// [إصلاح H3] إعادة حساب lockedUntil عند عكس إقفال — يُمرر تاريخ
  /// أحدث إقفال فعّال متبقٍ (أو null لإزالة القفل نهائياً).
  /// يُستدعى من reverseClosing داخل المعاملة بعد وسم الإقفال معكوساً.
  static void releaseLockInTransaction(
    Transaction transaction,
    String groupId, {
    DateTime? newLatestClosingDate,
  }) {
    transaction.set(rootRef(groupId), {
      'lockedUntil': newLatestClosingDate == null
          ? '' // لا إقفال فعّال متبقٍ — كل الفترات مفتوحة
          : lockDateIso(newLatestClosingDate),
    }, SetOptions(merge: true));
  }

  /// [إصلاح H3 — ترحيل التركيبات القائمة] مزامنة lockedUntil في جذر
  /// المحاسبة من سجل الإقفالات الموجود — للمجموعات التي أقفلت فترات
  /// قبل نشر هذا الإصدار (القواعد الجديدة تقرأ lockedUntil من الجذر).
  /// تستدعى تلقائياً عند فتح شاشة فحص الاتساق، وآمنة للتنفيذ المتكرر.
  /// تُرجع true إذا حدث تحديث فعلي للجذر.
  static Future<bool> syncLockedUntilFromClosings(String groupId) async {
    try {
      final latest = await getLatestClosingDate(groupId);
      final rootSnap = await rootRef(groupId).get();
      final current = (rootSnap.data()?['lockedUntil'] ?? '').toString();
      final desired = latest == null ? '' : lockDateIso(latest);
      if (current == desired) return false;
      await rootRef(
        groupId,
      ).set({'lockedUntil': desired}, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false; // المزامنة أفضلية — فشلها لا يعطل شيئاً
    }
  }

  // ----------------- القيود اليدوية -----------------
  static Future<String> addManualEntry(
    String groupId, {
    required DateTime date,
    required String description,
    required List<JournalLineModel> lines,
    String source = EntrySource.manual,
    String createdByName = '',
  }) async {
    final firestore = FirebaseFirestore.instance;
    final nonZero = lines.where((l) => l.debit > 0 || l.credit > 0).toList();
    final totalDebit = round2(
      nonZero.fold<double>(0, (sum, l) => sum + l.debit),
    );
    final totalCredit = round2(
      nonZero.fold<double>(0, (sum, l) => sum + l.credit),
    );
    if (nonZero.length < 2) {
      throw StateError('القيد يحتاج سطرين على الأقل.');
    }
    if ((totalDebit - totalCredit).abs() >= 0.009) {
      throw StateError('القيد غير متوازن: المدين لا يساوي الدائن.');
    }
    // حماية: لا تقييد على فترة مالية مقفلة
    await assertDateNotLocked(groupId, date);

    final docRef = entriesRef(groupId).doc();
    await firestore.runTransaction((transaction) async {
      final rootSnapshot = await transaction.get(rootRef(groupId));
      final lastNumber =
          (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;
      final nextNumber = lastNumber + 1;

      final entry = JournalEntryModel(
        id: docRef.id,
        entryNumber: nextNumber,
        reference: '',
        date: date,
        description: description,
        source: source,
        lines: nonZero,
        totalDebit: totalDebit,
        totalCredit: totalCredit,
        createdAt: DateTime.now(),
        createdByName: createdByName,
      );

      transaction.set(rootRef(groupId), {
        'lastEntryNumber': nextNumber,
      }, SetOptions(merge: true));
      transaction.set(docRef, entry.toMap());

      // [إصلاح M7] تحديث المجاميع الشهرية داخل المعاملة نفسها —
      // الأرصدة تُقرأ لاحقاً من مستندات الأشهر بدل جلب كل القيود
      await MonthlyTotalsService.applyLinesInTransaction(
        transaction,
        groupId,
        date,
        nonZero,
      );
    });
    return docRef.id;
  }

  /// [إصلاح P0 — تقرير المراجعة الثانية] إبطال قيد بقيد عكسي موثق:
  /// لا يُحذف القيد أبداً (القواعد تمنع الحذف — والسجل المالي دائم)؛
  /// بدلاً من ذلك:
  ///   1. يُنشأ قيد عكسي كامل بمعرف ثابت (reversal_{entryId}) وبسبب إلزامي.
  ///   2. يُوسم القيد الأصلي isVoided + السبب + المنفذ + معرف القيد العكسي.
  ///   3. يُوثق الإبطال في سجل التدقيق **داخل نفس المعاملة** (fail-closed).
  /// العملية كلها ذرية: القيد العكسي + الوسم + التدقيق أو لا شيء.
  /// يُستخدم لعكس الإقفال ولإبطال القيود اليتيمة (فحص الاتساق).
  static Future<String> voidEntry(
    String groupId,
    String entryId, {
    required String reason,
    String voidedByName = '',
    String voidContext = 'إبطال إداري موثق',
  }) async {
    if (reason.trim().isEmpty) {
      throw StateError('سبب الإبطال مطلوب للتدقيق.');
    }
    final firestore = FirebaseFirestore.instance;
    final entryRef = entriesRef(groupId).doc(entryId);
    final reversalRef = entriesRef(groupId).doc('reversal_$entryId');

    return firestore.runTransaction((transaction) async {
      final entrySnap = await transaction.get(entryRef);
      if (!entrySnap.exists) {
        throw StateError('القيد المطلوب إبطاله غير موجود.');
      }
      final data = entrySnap.data()!;
      if (data['isVoided'] == true) {
        throw StateError('هذا القيد مبطّل مسبقاً.');
      }

      // رقم القيد العكسي من عدّاد المجموعة داخل نفس المعاملة
      final rootSnapshot = await transaction.get(rootRef(groupId));
      final lastNumber =
          (rootSnapshot.data()?['lastEntryNumber'] as num?)?.toInt() ?? 0;
      final nextNumber = lastNumber + 1;

      final reversal = buildReversalEntryData(
        originalId: entryId,
        originalData: Map<String, dynamic>.from(data as Map),
        entryNumber: nextNumber,
        reason: reason,
        reversalLabel: voidContext,
        createdByName: voidedByName,
      );
      if (reversal == null) {
        throw StateError('القيد الأصلي فارغ — لا شيء لعكسه.');
      }

      transaction.set(rootRef(groupId), {
        'lastEntryNumber': nextNumber,
      }, SetOptions(merge: true));
      transaction.set(reversalRef, reversal);
      transaction.update(entryRef, {
        'isVoided': true,
        'voidedAt': FieldValue.serverTimestamp(),
        'voidedBy': voidedByName,
        'voidReason': reason,
        'reversalEntryId': reversalRef.id,
      });

      // [إصلاح M7] القيد العكسي قيد حقيقي بسطوره المعكوسة — يدخل
      // المجاميع الشهرية كسطور عادية (أثره سالب طبيعياً بالعكس)
      final reversalLines = (reversal['lines'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((l) => JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
          .toList();
      final reversalDate =
          DateTime.tryParse((reversal['date'] ?? '').toString()) ??
          DateTime.now();
      await MonthlyTotalsService.applyLinesInTransaction(
        transaction,
        groupId,
        reversalDate,
        reversalLines,
      );

      AuditService.logInTransaction(
        transaction,
        groupId,
        action: 'entry_voided',
        details:
            '$voidContext للقيد $entryId '
            '"${(data['description'] ?? '').toString()}" — السبب: $reason'
            '${voidedByName.isEmpty ? '' : ' — بواسطة: $voidedByName'}',
        affectedIds: {'entry': entryId, 'reversalEntry': reversalRef.id},
      );
      return reversalRef.id;
    });
  }

  /// حذف قيد يدوي — [إصلاح P0 — تقرير المراجعة الثانية]:
  /// القيود لا تُحذف (قواعد Firestore تمنع الحذف نهائياً حفاظاً على
  /// التاريخ المالي). هذا المسار يُبطّل القيد بقيد عكسي موثق بدلاً
  /// من حذفه. الاحتفاظ به لكل من كان يستدعيه من الشاشات القديمة.
  static Future<void> deleteManualEntry(
    String groupId,
    String entryId, {
    String reason = 'حذف إداري من دفتر اليومية',
    String deletedByName = '',
  }) async {
    final doc = await entriesRef(groupId).doc(entryId).get();
    if (doc.exists && (doc.data()?['isAutoEntry'] ?? false) == true) {
      throw StateError(
        'القيود التلقائية تُعالج بحذف فاتورتها أو إبطالها الموثق.',
      );
    }
    await voidEntry(
      groupId,
      entryId,
      reason: reason,
      voidedByName: deletedByName,
      voidContext: 'إبطال قيد يدوي',
    );
  }

  /// [إصلاح خطة 1-4] اكتشاف القيود التلقائية التي فقدت مستندها الأصلي:
  ///  - قيود الفواتير (auto_*) التي حُذفت فاتورتها
  ///  - قيود الصيانة (maint_*) التي حُذف عملها
  ///  - قيود طلبات المتجر (storeOrder_*) التي حُذف طلبها
  /// هذه الحالة أخطر من الفاتورة بلا قيد لأن الدفاتر تعرض حركة
  /// بلا مستند تشغيلي — يجب معالجتها فوراً من شاشة فحص الاتساق.
  static Future<List<Map<String, dynamic>>> findEntriesWithoutDocuments(
    String groupId,
  ) async {
    final firestore = FirebaseFirestore.instance;
    final result = <Map<String, dynamic>>[];

    final autoEntries = await entriesRef(
      groupId,
    ).where('isAutoEntry', isEqualTo: true).get();

    for (final doc in autoEntries.docs) {
      final id = doc.id;
      final data = doc.data();
      final source = (data['source'] ?? '').toString();
      final ref = (data['reference'] ?? '').toString();
      final invoiceId = (data['invoiceId'] ?? '').toString();

      if (id.startsWith('auto_')) {
        final exists = await firestore
            .collection('invoices')
            .doc(groupId)
            .collection('items')
            .doc(id.substring(5))
            .get();
        if (!exists.exists) {
          result.add({
            'entryId': id,
            'kind': 'invoice',
            'source': source,
            'reference': ref,
            'invoiceId': id.substring(5),
            'total': (data['totalDebit'] as num?)?.toDouble() ?? 0,
          });
        }
      } else if (id.startsWith('maint_')) {
        final workId = id.substring(6);
        final assetId = (data['assetId'] ?? '').toString();
        if (assetId.isEmpty) {
          result.add({
            'entryId': id,
            'kind': 'maintenance',
            'source': source,
            'reference': ref,
            'invoiceId': workId,
            'total': (data['totalDebit'] as num?)?.toDouble() ?? 0,
          });
          continue;
        }
        final worksSnap = await firestore
            .collection('assets')
            .doc(groupId)
            .collection('items')
            .doc(assetId)
            .collection('works')
            .limit(500)
            .get();
        if (!worksSnap.docs.any((w) => w.id == workId)) {
          result.add({
            'entryId': id,
            'kind': 'maintenance',
            'source': source,
            'reference': ref,
            'invoiceId': workId,
            'total': (data['totalDebit'] as num?)?.toDouble() ?? 0,
          });
        }
      } else if (id.startsWith('storeOrder_')) {
        final orderId = id.substring(11);
        final exists = await firestore
            .collection('store_orders')
            .doc(groupId)
            .collection('items')
            .doc(orderId)
            .get();
        if (!exists.exists) {
          result.add({
            'entryId': id,
            'kind': 'storeOrder',
            'source': source,
            'reference': ref,
            'invoiceId': orderId,
            'total': (data['totalDebit'] as num?)?.toDouble() ?? 0,
          });
        }
      }
      // قيود بلا معرف ثابت (مثل قيود الإقفال) لا يمكن فحص مستندها هنا
      if (invoiceId.isNotEmpty && !id.startsWith('auto_')) {
        // قيود الفواتير المخزنة بمعرف غير ثابت: نفحص الفاتورة مباشرة
        final exists = await firestore
            .collection('invoices')
            .doc(groupId)
            .collection('items')
            .doc(invoiceId)
            .get();
        if (!exists.exists &&
            !result.any((r) => r['entryId'] == id) &&
            source == EntrySource.auto) {
          result.add({
            'entryId': id,
            'kind': 'invoice',
            'source': source,
            'reference': ref,
            'invoiceId': invoiceId,
            'total': (data['totalDebit'] as num?)?.toDouble() ?? 0,
          });
        }
      }
    }
    return result;
  }

  // ----------------- النسخ الاحتياطي -----------------

  /// إنشاء نسخة احتياطية سحابية كاملة (دليل الحسابات + القيود + الإعدادات)
  static Future<String> createBackup(
    String groupId, {
    String createdByName = '',
  }) async {
    final accountsSnap = await accountsRef(groupId).get();
    final entriesSnap = await entriesRef(groupId).get();
    final rootSnap = await rootRef(groupId).get();

    final data = <String, dynamic>{
      'root': rootSnap.data() ?? {},
      'accounts': accountsSnap.docs.map((d) => d.data()).toList(),
      'entries': entriesSnap.docs
          .map((d) => {...d.data(), 'id': d.id})
          .toList(),
    };

    final backupRef = backupsRef(groupId).doc();
    await backupRef.set({
      'createdAt': FieldValue.serverTimestamp(),
      'createdByName': createdByName,
      'accountsCount': accountsSnap.docs.length,
      'entriesCount': entriesSnap.docs.length,
      'data': data,
      'storageUrl': '',
    });
    return backupRef.id;
  }

  /// استعادة نسخة احتياطية — [إصلاح P0 — تقرير المراجعة الثانية]:
  ///
  /// كانت الاستعادة تحذف القيود الحالية مباشرة — والقواعد تمنع حذف
  /// القيود، فكان المسار يفشل أو يترك حالة جزئية. أُعيد تصميمها كما
  /// أوصى التقرير (5.1.4) كـ **استعادة بإصدار جديد معكوس وسجل دائم**:
  ///
  ///  1. صلاحية "الإقفال والاستعادة" إلزامية (تُفحص في الشاشة).
  ///  2. نسخة أمان تلقائية للوضع الحالي قبل أي تغيير (قابلة للرجوع).
  ///  3. دليل الحسابات: يُستعاد كتابةً (set)، والحسابات الموجودة حالياً
  ///     والغائبة عن النسخة تُعطَّل (isActive=false) بدل حذفها — حفاظاً
  ///     على سلامة الإحالة من القيود القديمة.
  ///  4. القيود: قيود النسخة تُستعاد بمعرفاتها الأصلية (set)، وأي قيد
  ///     حُفظ **بعد** النسخة ولا وجود له فيها يُعكس بقيد عكسي موثق
  ///     (reversal_{id}) — فتظل الدفاتر متسقة مع النسخة مع بقاء كل
  ///     التاريخ المالي دائماً (لا حذف نهائياً).
  ///  5. العدادات: يستمر الترقيم من أعلى رقم بين الحالي والنسخة
  ///     (منع تصادم أرقام القيود).
  ///  6. توثيق كامل في سجل التدقيق (إلزامي — فشله يفشل العملية).
  static Future<Map<String, int>> restoreBackup(
    String groupId,
    String backupId, {
    String restoredByName = '',
    bool autoBackupFirst = true,
  }) async {
    // [إصلاح H3 — تقرير المراجعة الثالثة] الاستعادة عملية إدارية حساسة
    // (تعيد كتابة قيود تاريخية وقد تشمل فترات مقفلة) — تتطلب صلاحية
    // "الإقفال والاستعادة" متسقاً مع قواعد Firestore الجديدة التي تمنح
    // هذه الصلاحية وحدها الكتابة الواسعة على جذر المحاسبة.
    await AccountingPermissions.assertPermission(
      groupId,
      AccountingPermissions.kCloseAndRestore,
      operation: 'استعادة نسخة احتياطية',
    );

    final firestore = FirebaseFirestore.instance;
    final backupDoc = await backupsRef(groupId).doc(backupId).get();
    if (!backupDoc.exists) {
      throw StateError('النسخة الاحتياطية غير موجودة.');
    }

    // 0) نسخة أمان تلقائية للوضع الحالي قبل أي استبدال (قابلة للرجوع)
    String? safetyBackupId;
    if (autoBackupFirst) {
      try {
        safetyBackupId = await createBackup(
          groupId,
          createdByName: 'نسخة أمان تلقائية قبل الاستعادة',
        );
      } catch (_) {
        // تعذر إنشاء نسخة الأمان: نستمر لكن نُوثق ذلك في سجل التدقيق
      }
    }

    final backupData =
        (backupDoc.data()?['data'] as Map<String, dynamic>?) ?? {};

    final accounts = (backupData['accounts'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final entries = (backupData['entries'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final rootData = (backupData['root'] as Map<String, dynamic>?) ?? {};

    // 1) الحسابات: استعادة كتابةً + تعطيل الغائبين (لا حذف)
    final backupAccountCodes = <String>{};
    for (final account in accounts) {
      final code = (account['code'] ?? '').toString();
      if (code.isEmpty) continue;
      backupAccountCodes.add(code);
    }
    final ops = <void Function(WriteBatch batch)>[];
    final currentAccounts = await accountsRef(groupId).get();
    int deactivatedAccounts = 0;
    for (final d in currentAccounts.docs) {
      if (!backupAccountCodes.contains(d.id)) {
        // حساب أُنشئ بعد النسخة: تعطيل موثق بدل الحذف
        ops.add(
          (batch) => batch.update(d.reference, {
            'isActive': false,
            'deactivatedByRestore': true,
            'restoredFromBackupId': backupId,
          }),
        );
        deactivatedAccounts++;
      }
    }
    for (final account in accounts) {
      final code = (account['code'] ?? '').toString();
      if (code.isEmpty) continue;
      ops.add((batch) => batch.set(accountsRef(groupId).doc(code), account));
    }

    // 2) القيود: استعادة قيود النسخة بمعرفاتها + عكس ما بعدها
    final backupEntryIds = <String>{};
    for (final entry in entries) {
      final id = (entry['id'] ?? '').toString();
      if (id.isNotEmpty) backupEntryIds.add(id);
    }
    final currentEntries = await entriesRef(groupId).get();
    final postBackupEntries = <DocumentSnapshot>[];
    for (final d in currentEntries.docs) {
      if (backupEntryIds.contains(d.id)) continue;
      // قيد عكسي أُنشئ للاستعادة نفسها سابقاً: يُتجاهل (لا عكس العكس)
      if ((d.data()?['restoreReversal'] ?? false) == true) continue;
      // قيد مبطّل: أثره منفي أصلاً — لا حاجة لعكسه
      if (d.data()?['isVoided'] == true) continue;
      postBackupEntries.add(d);
    }

    // أرقام القيود العكسية تأتي بعد أعلى رقم حالي (منع التصادم)
    final backupLastNumber =
        (rootData['lastEntryNumber'] as num?)?.toInt() ?? 0;
    int currentMaxNumber = backupLastNumber;
    for (final d in currentEntries.docs) {
      final n = (d.data()?['entryNumber'] as num?)?.toInt() ?? 0;
      if (n > currentMaxNumber) currentMaxNumber = n;
    }

    int nextNumber = currentMaxNumber;
    int reversedEntries = 0;
    for (final d in postBackupEntries) {
      final data = Map<String, dynamic>.from(d.data()! as Map);
      final reversal = buildReversalEntryData(
        originalId: d.id,
        originalData: data,
        entryNumber: ++nextNumber,
        reason: 'استعادة النسخة الاحتياطية $backupId',
        reversalLabel: 'عكس قيد بعد الاستعادة',
        createdByName: restoredByName,
      );
      if (reversal == null) continue;
      reversal['restoreReversal'] = true;
      ops.add(
        (batch) =>
            batch.set(entriesRef(groupId).doc('reversal_${d.id}'), reversal),
      );
      reversedEntries++;
    }

    for (final entry in entries) {
      final id = (entry['id'] ?? '').toString();
      final ref = id.isNotEmpty
          ? entriesRef(groupId).doc(id)
          : entriesRef(groupId).doc();
      final entryData = Map<String, dynamic>.from(entry);
      entryData.remove('id');
      ops.add((batch) => batch.set(ref, entryData));
    }

    // 3) الجذر: بيانات النسخة + استمرار الترقيم من الأعلى + وسم الاستعادة
    ops.add(
      (batch) => batch.set(rootRef(groupId), {
        ...rootData,
        'lastEntryNumber': nextNumber,
        'restoredAt': FieldValue.serverTimestamp(),
        'restoredFromBackupId': backupId,
      }),
    );

    await commitInChunks(firestore, ops);

    // [إصلاح M7] الاستعادة تعيد كتابة القيود — المجاميع الشهرية تُبنى
    // من جديد من القيود الفعلية بعد الاستعادة
    try {
      await MonthlyTotalsService.rebuildFromEntries(groupId);
    } catch (_) {
      // فشل إعادة البناء لا يفشل الاستعادة — البناء التالي تلقائي
    }

    // 4) توثيق الاستعادة — إلزامي (فشله يفشل العملية كلها) [P1]
    await AuditService.logRequired(
      groupId,
      action: AuditService.backupRestored,
      details:
          'استعادة النسخة الاحتياطية $backupId — '
          'استعادة حسابات: ${accounts.length}، '
          'تعطيل حسابات أحدث: $deactivatedAccounts، '
          'استعادة قيود: ${entries.length}، '
          'عكس قيود أحدث موثقاً: $reversedEntries'
          '${restoredByName.isEmpty ? '' : ' — بواسطة: $restoredByName'}'
          '${safetyBackupId == null ? ' (تعذرت نسخة الأمان التلقائية!)' : ' — نسخة أمان تلقائية: $safetyBackupId'}',
      affectedIds: {
        'backup': backupId,
        if (safetyBackupId != null) 'safetyBackup': safetyBackupId,
      },
    );

    return {
      'restoredAccounts': accounts.length,
      'deactivatedAccounts': deactivatedAccounts,
      'restoredEntries': entries.length,
      'reversedEntries': reversedEntries,
    };
  }

  /// رفع نسخة احتياطية كملف JSON على Firebase Storage
  /// وإرجاع رابط التنزيل (نسخة خارجية آمنة).
  static Future<String> exportBackupToStorage(
    String groupId,
    String backupId,
  ) async {
    final backupDoc = await backupsRef(groupId).doc(backupId).get();
    if (!backupDoc.exists) {
      throw StateError('النسخة الاحتياطية غير موجودة.');
    }
    final backupData = backupDoc.data() ?? {};
    final existingUrl = (backupData['storageUrl'] ?? '').toString();
    if (existingUrl.isNotEmpty) return existingUrl;

    final createdAt = backupData['createdAt'] is Timestamp
        ? (backupData['createdAt'] as Timestamp).toDate()
        : DateTime.now();
    final fileName =
        'accounting_backup_${groupId}_${createdAt.millisecondsSinceEpoch}.json';
    final jsonString = const JsonEncoder.withIndent(
      '  ',
    ).convert(_jsonSafe(backupData));
    final bytes = utf8.encode(jsonString);

    final storageRef = FirebaseStorage.instance.ref(
      'accountingBackups/$groupId/$fileName',
    );
    await storageRef.putData(
      bytes,
      SettableMetadata(contentType: 'application/json'),
    );
    final url = await storageRef.getDownloadURL();

    await backupsRef(groupId).doc(backupId).update({'storageUrl': url});
    return url;
  }

  /// تحويل القيم غير القابلة للتسلسل (Timestamp/DateTime) إلى نصوص
  /// حتى يمكن ترميز البيانات كملف JSON.
  static Object? _jsonSafe(Object? value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is DateTime) return value.toIso8601String();
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), _jsonSafe(v)));
    }
    if (value is List) {
      return value.map(_jsonSafe).toList();
    }
    return value;
  }

  /// حذف نسخة احتياطية سحابية
  static Future<void> deleteBackup(String groupId, String backupId) async {
    await backupsRef(groupId).doc(backupId).delete();
  }

  // ----------------- التقارير -----------------

  /// جلب القيود (مرتبة) — تُستخدم في دفتر الأستاذ وميزان المراجعة.
  ///
  /// [إصلاح P2-9 — الأداء]: الفلترة الزمنية تُنفّذ على الخادم بـ
  /// `where('date', ...)` بدل تحميل كل القيود ثم تجميعها محلياً.
  /// التواريخ تُخزن كنص ISO (toIso8601String) والمقارنة النصية
  /// للتنسيق الموحد تعطي ترتيباً زمنياً صحيحاً. يبقى تحقق محلي خفيف
  /// كشبكة أمان لأي صيغ تاريخ شاذة.
  static Future<List<JournalEntryModel>> getAllEntries(
    String groupId, {
    DateTime? start,
    DateTime? end,
    int? limit,
  }) async {
    var query = entriesRef(groupId).orderBy('date');
    if (start != null) {
      query = query.where('date', isGreaterThanOrEqualTo: _dayStartIso(start));
    }
    if (end != null) {
      query = query.where('date', isLessThanOrEqualTo: _dayEndIso(end));
    }
    if (limit != null) {
      query = query.limitToLast(limit);
    }

    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
    try {
      final snapshot = await query.get();
      docs = snapshot.docs;
    } catch (_) {
      // تعذر الفلترة الخادمية (بيانات قديمة بصيغ غير موحدة):
      // رجوع آمن للتحميل الكامل مع الفلترة المحلية.
      final snapshot = await entriesRef(groupId).get();
      docs = snapshot.docs;
    }

    final entries = docs.map((d) => JournalEntryModel.fromFirestore(d)).where((
      e,
    ) {
      if (start != null &&
          e.date.isBefore(DateTime(start.year, start.month, start.day))) {
        return false;
      }
      if (end != null &&
          e.date.isAfter(DateTime(end.year, end.month, end.day, 23, 59, 59))) {
        return false;
      }
      return true;
    }).toList();
    entries.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      if (cmp != 0) return cmp;
      return a.createdAt.compareTo(b.createdAt);
    });
    return entries;
  }

  /// بداية اليوم كنص ISO (للمقارنة الخادمية على حقل date النصي)
  static String _dayStartIso(DateTime d) =>
      DateTime(d.year, d.month, d.day).toIso8601String();

  /// نهاية اليوم كنص ISO
  static String _dayEndIso(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999).toIso8601String();

  // ----------------- صافي الربح المحاسبي [P0-2] -----------------

  /// [إصلاح P0-2 — مراجعة Servexia] صافي الربح المحاسبي الحقيقي محسوباً
  /// من دفتر اليومية (القيود الفعلية): الإيرادات − تكلفة المبيعات −
  /// المصروفات التشغيلية.
  ///
  /// لماذا؟ كان "صافي الربح" في التطبيق يُحسب من مجاميع الفواتير فقط:
  ///   estimatedProfit = صافي المبيعات − صافي المشتريات
  /// وهذا ليس ربحاً محاسبياً بأي معيار:
  ///  (1) المشتريات ليست تكلفة مبيعات (يتجاهل المخزون آخر المدة)
  ///  (2) يتضمن ضريبة القيمة المضافة وزيادة التقسيط داخل الإيراد
  ///  (3) لا مصروفات إطلاقاً (إيجار/رواتب/صيانة/إهلاك...)
  /// الآن تعتمد لوحة الحسابات هذا الرقم عند تفعيل النظام المحاسبي،
  /// مع إبقاء المقياس القديم كـ"هامش نقدي تقديري" بتصنيف صريح.
  ///
  /// يُرجع null إذا لم يكن النظام المحاسبي مفعّلاً لهذه المجموعة.
  /// تُستبعد قيود الإقفال وعكسها حتى لا تُصفَّر أرباح الفترات المقفلة.
  static Future<JournalNetProfit?> computeNetProfitFromJournal(
    String groupId, {
    DateTime? start,
    DateTime? end,
  }) async {
    final initialized = await isInitializedSafe(groupId);
    if (!initialized) return null;
    try {
      final accounts = await getAllAccounts(groupId);
      final entries = await getAllEntries(groupId, start: start, end: end);
      final typeByCode = <String, String>{
        for (final a in accounts) a.code: a.type,
      };
      double revenues = 0, cogs = 0, operating = 0;
      for (final e in entries) {
        // استبعاد أثر الإقفال (تصفير الإيرادات/المصروفات إلى الأرباح
        // المحتجزة) وعكسه — قائمة الدخل تُقاس من حركة النشاط الفعلية.
        if (e.source == EntrySource.closing || e.isReversalOfClosing) {
          continue;
        }
        for (final l in e.lines) {
          final delta = l.debit - l.credit;
          final accountType = typeByCode[l.code];
          if (accountType == AccountType.revenue) {
            revenues -= delta; // الإيراد رصيد دائن
          } else if (accountType == AccountType.expense) {
            // تصنيف تكلفة المبيعات: حسابات 51xx أو اسمه يتضمن "تكلفة"
            // (نفس منطق محرك التقارير buildIncomeStatement للاتساق).
            final isCogs =
                l.code.startsWith('51') || l.name.contains('تكلفة');
            if (isCogs) {
              cogs += delta;
            } else {
              operating += delta;
            }
          }
        }
      }
      return JournalNetProfit(
        totalRevenues: round2(revenues),
        costOfSales: round2(cogs),
        operatingExpenses: round2(operating),
        netProfit: round2(revenues - cogs - operating),
      );
    } catch (_) {
      return null;
    }
  }

  /// جلب كل الحسابات مرتبة بالكود
  static Future<List<AccountModel>> getAllAccounts(String groupId) async {
    final snapshot = await accountsRef(groupId).get();
    final accounts = snapshot.docs
        .map((d) => AccountModel.fromFirestore(d))
        .toList();
    accounts.sort((a, b) => a.code.compareTo(b.code));
    return accounts;
  }

  // ----------------- التقارير الموحدة (مجموعة + فروع) -----------------

  /// فحص التهيئة بدون رمي استثناء (يُستخدم للفروع التي قد لا تكون
  /// مفعّل فيها النظام المحاسبي بعد).
  static Future<bool> isInitializedSafe(String groupId) async {
    try {
      return await isInitialized(groupId);
    } catch (_) {
      return false;
    }
  }

  /// تحميل القيود لعدة مجموعات دفعة واحدة (المجموعة الرئيسية + فروعها).
  /// يُرجع خريطة {groupId: قيود} — أي مجموعة تفشل تُرجع قائمة فارغة
  /// حتى لا يتعطل التقرير الموحد بسبب فرع واحد.
  static Future<Map<String, List<JournalEntryModel>>> getAllEntriesForGroups(
    List<String> groupIds, {
    DateTime? start,
    DateTime? end,
  }) async {
    final result = <String, List<JournalEntryModel>>{};
    for (final id in groupIds) {
      try {
        result[id] = await getAllEntries(id, start: start, end: end);
      } catch (_) {
        result[id] = <JournalEntryModel>[];
      }
    }
    return result;
  }

  /// تحميل شامل للتقارير الموحدة: لكل مجموعة دليلها وقيودها معاً.
  static Future<Map<String, ConsolidatedGroupData>> loadConsolidatedData(
    List<String> groupIds, {
    DateTime? start,
    DateTime? end,
  }) async {
    final result = <String, ConsolidatedGroupData>{};
    for (final id in groupIds) {
      try {
        final initialized = await isInitializedSafe(id);
        if (!initialized) {
          result[id] = ConsolidatedGroupData(
            accounts: const [],
            entries: const [],
            initialized: false,
          );
          continue;
        }
        final accounts = await getAllAccounts(id);
        final entries = await getAllEntries(id, start: start, end: end);
        result[id] = ConsolidatedGroupData(
          accounts: accounts,
          entries: entries,
          initialized: true,
        );
      } catch (_) {
        result[id] = ConsolidatedGroupData(
          accounts: const [],
          entries: const [],
          initialized: false,
        );
      }
    }
    return result;
  }
}

/// نتيجة جلب تكلفة الأصناف من المخزون [إصلاح P1-7]:
/// التكلفة الرسمية لكل صنف + أسماء الأصناف الموجودة بلا تكلفة صحيحة.
class ItemCostDetails {
  /// {itemId: تكلفة الوحدة} — من الحقل الرسمي cost (أو coast التاريخي)
  final Map<String, double> costs;

  /// أصناف موجودة في المخزون بدون تكلفة صحيحة (> 0) — يجب تعبئة حقل
  /// التكلفة لها حتى لا تخرج فواتير بدون تكلفة مبيعات دقيقة.
  final List<String> missingCostItems;

  const ItemCostDetails(this.costs, this.missingCostItems);

  bool get hasMissingCosts => missingCostItems.isNotEmpty;
}

/// بيانات مجموعة واحدة داخل التقرير الموحد
class ConsolidatedGroupData {
  final List<AccountModel> accounts;
  final List<JournalEntryModel> entries;
  final bool initialized; // هل النظام المحاسبي مفعّل فيها؟

  const ConsolidatedGroupData({
    required this.accounts,
    required this.entries,
    required this.initialized,
  });
}

/// صف ميزان المراجعة
class TrialBalanceRow {
  final String code;
  final String name;
  final double totalDebit;
  final double totalCredit;

  TrialBalanceRow({
    required this.code,
    required this.name,
    required this.totalDebit,
    required this.totalCredit,
  });

  double get balance => AccountingService.round2(totalDebit - totalCredit);
}

/// صف دفتر الأستاذ
class LedgerRow {
  final DateTime date;
  final String description;
  final double debit;
  final double credit;

  LedgerRow({
    required this.date,
    required this.description,
    required this.debit,
    required this.credit,
  });
}

/// [إصلاح P0-2 — مراجعة Servexia] صافي الربح المحاسبي من دفتر اليومية:
/// الإيرادات − تكلفة المبيعات − المصروفات التشغيلية (قبل أثر الإقفال).
class JournalNetProfit {
  /// إجمالي الإيرادات (حسابات الإيراد، صافية من الضريبة والمرتجعات)
  final double totalRevenues;

  /// تكلفة المبيعات (حسابات 51xx / "تكلفة")
  final double costOfSales;

  /// المصروفات التشغيلية (بقية حسابات المصروفات)
  final double operatingExpenses;

  /// صافي الربح = الإيرادات − التكلفة − المصروفات التشغيلية
  final double netProfit;

  const JournalNetProfit({
    required this.totalRevenues,
    required this.costOfSales,
    required this.operatingExpenses,
    required this.netProfit,
  });

  /// إجمالي الربح (قبل المصروفات التشغيلية)
  double get grossProfit =>
      AccountingService.round2(totalRevenues - costOfSales);

  /// هامش صافي الربح %
  double get netMargin => totalRevenues > 0
      ? AccountingService.round2(netProfit * 100 / totalRevenues)
      : 0.0;
}

/// [إصلاح M4 — تقرير المراجعة الثالثة] استثناء الفترة المقفلة:
/// استثناء مخصص بدل StateError حتى يتمكن مسار القيود المتكررة
/// (وغيره) من تمييز "رفض بسبب قفل الفترة" من أخطاء فعلية أخرى
/// دون تحليل نص الرسالة المترجمة.
class LockedPeriodException implements Exception {
  final String message;
  LockedPeriodException(this.message);

  @override
  String toString() => message;
}
