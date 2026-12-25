import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:maintenance/core/models/shared_models.dart';
// [إصلاح P0-2 — مراجعة Servexia] صافي الربح المحاسبي من دفتر اليومية
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// ==================== [إصلاح M6 — تقرير المراجعة الثالثة] ====================
/// نتيجة مطابقة رصيد الحساب الرقابي في دفتر الأستاذ مع المجموع المحسوب
/// من الفواتير.
///
/// يوجد مصدران للأرصدة كانا قد يختلفان:
///  - شاشات الحسابات تحسب رصيد العميل/المورد **من الفواتير** (المتبقي).
///  - الحساب الرقابي (1103 العملاء / 2101 الموردون) في الأستاذ يتحرك
///    بالسندات والشيكات والأقساط — فإذا سُجّل سند قبض عام لم يُربط
///    بفاتورة معينة قد يختلف الرقمان.
/// هذا التقرير يعرض الرقمين والفرق دورياً ليكتشف الانحراف مبكراً.
class LedgerReconciliationRow {
  final String label; // العملاء (1103) أو الموردون (2101)
  final String ledgerCode;
  final double ledgerBalance; // الرصيد من دفتر الأستاذ (بطبيعة الحساب)
  final double invoicesBalance; // المجموع المحسوب من الفواتير

  const LedgerReconciliationRow({
    required this.label,
    required this.ledgerCode,
    required this.ledgerBalance,
    required this.invoicesBalance,
  });

  /// الفرق بين الرصيد الدفتري والمحسوب من الفواتير
  double get difference => ledgerBalance - invoicesBalance;

  /// الفرق الجوهري (>= 0.05) يستوجب المراجعة
  bool get hasMaterialDifference => difference.abs() >= 0.05;
}

/// حساب صف مطابقة واحد (دالة نقية قابلة للاختبار)
LedgerReconciliationRow reconcilePartyLedger({
  required String label,
  required String ledgerCode,
  required double ledgerDebit,
  required double ledgerCredit,
  required double invoicesBalance,
}) {
  // الحسابان الرقابيان أصول بطبيعتها المدينة (1103 العملاء و 2101
  // الموردون في هذا الدليل كلاهما ضمن الأصول/الخصوم — لكن الرصيد
  // المفهوم تجارياً هو صافي المديونية: debit - credit للعميل،
  // credit - debit للمورد). نعرض الأثر كما يظهر في دفتر الأستاذ.
  final isCustomer = ledgerCode == '1103';
  final ledgerBalance = isCustomer
      ? ledgerDebit - ledgerCredit
      : ledgerCredit - ledgerDebit;
  return LedgerReconciliationRow(
    label: label,
    ledgerCode: ledgerCode,
    ledgerBalance: ledgerBalance,
    invoicesBalance: invoicesBalance,
  );
}

/// رصيد جهة تعامل (عميل أو مورد) محسوب من فواتير الفرع.
class PartyBalance {
  final String name;
  final String phone;
  final String address;
  final bool isCustomer;

  /// إجمالي قيمة التعاملات (صافي بعد المرتجعات)
  final double totalDealt;

  /// ما تم تحصيله / دفعه فعلياً
  final double collected;

  /// المتبقي المستحق
  final double remaining;

  /// المتأخر من الأقساط
  final double overdue;

  /// عدد الفواتير
  final int invoicesCount;

  const PartyBalance({
    required this.name,
    required this.phone,
    required this.address,
    required this.isCustomer,
    required this.totalDealt,
    required this.collected,
    required this.remaining,
    required this.overdue,
    required this.invoicesCount,
  });
}

/// ملخص الحسابات المالية لفرع واحد.
class BranchAccounts {
  final String groupId;
  final String branchName;

  /// إجمالي عدد الفواتير (بدون عروض الأسعار)
  final int invoicesCount;

  // ── المبيعات والمشتريات ──
  final double salesTotal;
  final int salesCount;
  final double purchasesTotal;
  final int purchasesCount;
  final double saleReturnsTotal;
  final int saleReturnsCount;
  final double purchaseReturnsTotal;
  final int purchaseReturnsCount;

  // ── طرق الدفع ──
  final double cashTotal;
  final double deferredTotal;
  final double installmentTotal;

  /// المحصل من الفواتير المقسطة (دفعة مقدمة + أقساط مدفوعة)
  final double collectedFromInstallments;

  /// الأقساط المتبقية غير المدفوعة
  final double remainingInstallments;

  /// الأقساط المتأخرة (تجاوزت تاريخ الاستحقاق ولم تُدفع)
  final double overdueInstallments;

  /// أعداد الأقساط
  final int installmentsCount;
  final int paidInstallmentsCount;
  final int overdueInstallmentsCount;

  /// [إصلاح P0-2 — مراجعة Servexia] صافي الربح المحاسبي الحقيقي من
  /// دفتر اليومية (إيرادات − تكلفة مبيعات − مصروفات تشغيلية).
  /// null = النظام المحاسبي غير مفعّل لهذا الفرع (تُعرض المقاييس
  /// التقديرية القديمة بدلاً منه بتصنيف صريح).
  final JournalNetProfit? accountingNetProfit;

  // ── أرصدة جهات التعامل ──
  final List<PartyBalance> customerBalances;
  final List<PartyBalance> supplierBalances;

  const BranchAccounts({
    required this.groupId,
    required this.branchName,
    required this.invoicesCount,
    required this.salesTotal,
    required this.salesCount,
    required this.purchasesTotal,
    required this.purchasesCount,
    required this.saleReturnsTotal,
    required this.saleReturnsCount,
    required this.purchaseReturnsTotal,
    required this.purchaseReturnsCount,
    required this.cashTotal,
    required this.deferredTotal,
    required this.installmentTotal,
    required this.collectedFromInstallments,
    required this.remainingInstallments,
    required this.overdueInstallments,
    required this.installmentsCount,
    required this.paidInstallmentsCount,
    required this.overdueInstallmentsCount,
    this.accountingNetProfit,
    required this.customerBalances,
    required this.supplierBalances,
  });

  /// صافي المبيعات بعد خصم مرتجعات البيع
  double get netSales => salesTotal - saleReturnsTotal;

  /// صافي المشتريات بعد خصم مرتجعات الشراء
  double get netPurchases => purchasesTotal - purchaseReturnsTotal;

  /// [إصلاح P0-2 — مراجعة Servexia] "صافي الربح المقدر" هذا ليس ربحاً
  /// محاسبياً: مبيعات ناقص مشتريات بلا مصروفات، يتضمن الضريبة وزيادة
  /// التقسيط، ولا يعتد بالمخزون آخر المدة. يُعرض الآن بوصفه "هامشاً
  /// نقدياً تقديرياً" فقط، والربح المعتمد هو [accountingNetProfit].
  double get estimatedProfit => netSales - netPurchases;

  /// المقياس المعتمد للربح: المحاسبي إن توفر وإلا التقديري.
  double get preferredProfit =>
      accountingNetProfit?.netProfit ?? estimatedProfit;

  /// هل يتوفر رقم ربح محاسبي معتمد لهذا الفرع؟
  bool get hasAccountingProfit => accountingNetProfit != null;

  /// إجمالي ما حُصِّل نقداً (كاش + محصلات التقسيط)
  double get totalCollected => cashTotal + collectedFromInstallments;

  /// إجمالي المستحق (آجل + أقساط متبقية)
  double get totalOutstanding => deferredTotal + remainingInstallments;

  /// إجمالي ما للمنشأة عند العملاء
  double get totalCustomersDebt => customerBalances.fold(
    0.0,
    (sum, b) => sum + b.remaining,
  );

  /// إجمالي ما على المنشأة للموردين
  double get totalSuppliersDebt => supplierBalances.fold(
    0.0,
    (sum, b) => sum + b.remaining,
  );

  /// إجمالي المتأخر عند العملاء
  double get overdueCustomersDebt => customerBalances.fold(
    0.0,
    (sum, b) => sum + b.overdue,
  );

  /// إجمالي المتأخر للموردين
  double get overdueSuppliersDebt => supplierBalances.fold(
    0.0,
    (sum, b) => sum + b.overdue,
  );

  /// فرع فارغ (يُستخدم عند فشل التحميل)
  static BranchAccounts empty(String groupId, String branchName) =>
      BranchAccounts(
        groupId: groupId,
        branchName: branchName,
        invoicesCount: 0,
        salesTotal: 0,
        salesCount: 0,
        purchasesTotal: 0,
        purchasesCount: 0,
        saleReturnsTotal: 0,
        saleReturnsCount: 0,
        purchaseReturnsTotal: 0,
        purchaseReturnsCount: 0,
        cashTotal: 0,
        deferredTotal: 0,
        installmentTotal: 0,
        collectedFromInstallments: 0,
        remainingInstallments: 0,
        overdueInstallments: 0,
        installmentsCount: 0,
        paidInstallmentsCount: 0,
        overdueInstallmentsCount: 0,
        accountingNetProfit: null,
        customerBalances: const [],
        supplierBalances: const [],
      );
}

/// حسابات المالك عبر كل فروعه (الترابط بين الفروع/المجموعات).
class OwnerAccounts {
  /// حسابات كل فرع مملوك للمستخدم (شامل الفرع الحالي)
  final List<BranchAccounts> branches;

  /// حسابات الفرع الحالي
  final BranchAccounts current;

  const OwnerAccounts({required this.branches, required this.current});

  bool get hasMultipleBranches => branches.length > 1;

  /// الأرقام المجمعة لكل الفروع
  BranchAccounts get combined {
    if (branches.length == 1) return current;

    double sales = 0, purchases = 0, sRet = 0, pRet = 0;
    double cash = 0, deferred = 0, install = 0, collected = 0, remaining = 0,
        overdue = 0;
    int invCount = 0, sCount = 0, pCount = 0, sRetCount = 0, pRetCount = 0;
    int instCount = 0, paidInst = 0, overdueInst = 0;
    // [إصلاح P0-2] مجاميع الربح المحاسبي عبر الفروع
    double accRevenue = 0, accCogs = 0, accOpex = 0, accNet = 0;
    bool hasAccountingProfit = false;

    final customers = <String, _PartyAgg>{};
    final suppliers = <String, _PartyAgg>{};

    for (final b in branches) {
      sales += b.salesTotal;
      purchases += b.purchasesTotal;
      sRet += b.saleReturnsTotal;
      pRet += b.purchaseReturnsTotal;
      cash += b.cashTotal;
      deferred += b.deferredTotal;
      install += b.installmentTotal;
      collected += b.collectedFromInstallments;
      remaining += b.remainingInstallments;
      overdue += b.overdueInstallments;
      invCount += b.invoicesCount;
      sCount += b.salesCount;
      pCount += b.purchasesCount;
      sRetCount += b.saleReturnsCount;
      pRetCount += b.purchaseReturnsCount;
      instCount += b.installmentsCount;
      paidInst += b.paidInstallmentsCount;
      overdueInst += b.overdueInstallmentsCount;
      // [إصلاح P0-2] تجميع صافي الربح المحاسبي عبر الفروع (الفروع
      // غير المفعّل فيها النظام المحاسبي تُدخل مجاميعها صفراً؛ يظهر
      // التجميع فقط إذا توفر رقم محاسبي لفرع واحد على الأقل).
      if (b.accountingNetProfit != null) {
        accRevenue += b.accountingNetProfit!.totalRevenues;
        accCogs += b.accountingNetProfit!.costOfSales;
        accOpex += b.accountingNetProfit!.operatingExpenses;
        accNet += b.accountingNetProfit!.netProfit;
        hasAccountingProfit = true;
      }

      for (final c in b.customerBalances) {
        _merge(customers, c);
      }
      for (final s in b.supplierBalances) {
        _merge(suppliers, s);
      }
    }

    return BranchAccounts(
      groupId: '',
      branchName: '',
      invoicesCount: invCount,
      salesTotal: sales,
      salesCount: sCount,
      purchasesTotal: purchases,
      purchasesCount: pCount,
      saleReturnsTotal: sRet,
      saleReturnsCount: sRetCount,
      purchaseReturnsTotal: pRet,
      purchaseReturnsCount: pRetCount,
      cashTotal: cash,
      deferredTotal: deferred,
      installmentTotal: install,
      collectedFromInstallments: collected,
      remainingInstallments: remaining,
      overdueInstallments: overdue,
      installmentsCount: instCount,
      paidInstallmentsCount: paidInst,
      overdueInstallmentsCount: overdueInst,
      accountingNetProfit: hasAccountingProfit
          ? JournalNetProfit(
              totalRevenues: accRevenue,
              costOfSales: accCogs,
              operatingExpenses: accOpex,
              netProfit: accNet,
            )
          : null,
      customerBalances: customers.values.map(_toBalance).toList(),
      supplierBalances: suppliers.values.map(_toBalance).toList(),
    );
  }

  static void _merge(Map<String, _PartyAgg> map, PartyBalance b) {
    final key = '${b.name}|${b.phone}';
    final agg = map[key];
    if (agg == null) {
      map[key] = _PartyAgg.from(b);
    } else {
      agg.add(b);
    }
  }

  static PartyBalance _toBalance(_PartyAgg agg) => PartyBalance(
    name: agg.name,
    phone: agg.phone,
    address: agg.address,
    isCustomer: agg.isCustomer,
    totalDealt: agg.totalDealt,
    collected: agg.collected,
    remaining: agg.remaining,
    overdue: agg.overdue,
    invoicesCount: agg.invoicesCount,
  );
}

/// مجمّع داخلي لدمج أرصدة نفس الجهة عبر الفروع
class _PartyAgg {
  final String name;
  final String phone;
  final String address;
  final bool isCustomer;
  double totalDealt;
  double collected;
  double remaining;
  double overdue;
  int invoicesCount;

  _PartyAgg._(
    this.name,
    this.phone,
    this.address,
    this.isCustomer,
    this.totalDealt,
    this.collected,
    this.remaining,
    this.overdue,
    this.invoicesCount,
  );

  factory _PartyAgg.from(PartyBalance b) => _PartyAgg._(
    b.name,
    b.phone,
    b.address,
    b.isCustomer,
    b.totalDealt,
    b.collected,
    b.remaining,
    b.overdue,
    b.invoicesCount,
  );

  void add(PartyBalance b) {
    totalDealt += b.totalDealt;
    collected += b.collected;
    remaining += b.remaining;
    overdue += b.overdue;
    invoicesCount += b.invoicesCount;
  }
}

/// خدمة الحسابات: تجميع الأرقام المالية من الفواتير لكل فرع،
/// ولأكثر من فرع مملوك لنفس المستخدم، مع أرصدة العملاء والموردين.
class AccountsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String get _currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  /// الإجمالي الفعلي للفاتورة (يشمل زيادة التقسيط إن وجدت)
  static double effectiveTotal(Invoice inv) =>
      inv.finalTotal > 0 ? inv.finalTotal : inv.summary.total;

  /// هل الفاتورة عرض سعر؟ (لا تدخل في الحسابات)
  static bool isQuote(Invoice inv) => inv.isQuote || inv.type == 'عرض سعر';

  /// تصنيف الفاتورة حسب النوع المخزن
  static String _categoryOf(Invoice inv) {
    final type = inv.type.trim();
    if (type == 'بيع') return 'sale';
    if (type == 'شراء') return 'purchase';
    if (type.startsWith('مرتجع')) {
      return type.contains('شراء') ? 'purchaseReturn' : 'saleReturn';
    }
    return 'other';
  }

  /// قيمة المرتجع المحاسبية (الصافي)
  static double _returnNet(Invoice inv) {
    final net = inv.returnSummary?.netTotal ?? 0.0;
    if (net > 0) return net;
    return effectiveTotal(inv);
  }

  /// المتبقي غير المدفوع لفاتورة واحدة
  static double remainingOf(Invoice inv) {
    if (isQuote(inv)) return 0;
    final eff = effectiveTotal(inv);
    if (inv.paymentMethod == 'كاش') return 0;
    if (inv.paymentMethod == 'تقسيط') {
      final paid =
          inv.downPaymentAmount +
          inv.installments
              .where((i) => i.isPaid)
              .fold(0.0, (sum, i) => sum + i.value);
      return math.max(0, eff - paid);
    }
    // آجل
    if (inv.remainingAmount > 0) {
      return math.max(0, math.min(eff, inv.remainingAmount));
    }
    return eff;
  }

  /// جلب فواتير فرع واحد
  Future<List<Invoice>> _fetchInvoices(String groupId) async {
    try {
      final snap = await _db
          .collection('invoices')
          .doc(groupId)
          .collection('items')
          .get();
      // [إصلاح L1 — تقرير المراجعة الثالثة] الفواتير الملغاة (بقيد
      // عكسي موثق) لا تدخل في حسابات الأرصدة والإجماليات — كان رصيد
      // العميل يتضمن ديناً أُلغى بالفعل في الدفاتر.
      return snap.docs
          .where((d) => (d.data()['isCancelled'] ?? false) != true)
          .map((d) => Invoice.fromFirestore(d))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// حساب ملخص حسابات فرع واحد من قائمة فواتيره
  BranchAccounts computeBranchAccounts(
    String groupId,
    String branchName,
    List<Invoice> invoices, {
    JournalNetProfit? accountingNetProfit,
  }) {
    double sales = 0, purchases = 0, sRet = 0, pRet = 0;
    int sCount = 0, pCount = 0, sRetCount = 0, pRetCount = 0;
    double cash = 0, deferred = 0, install = 0;
    double collectedInstallments = 0, remainingInstallments = 0,
        overdueInstallments = 0;
    int instCount = 0, paidInst = 0, overdueInst = 0;
    int counted = 0;

    // key → مجمّع لكل جهة تعامل
    final parties = <String, _PartyAgg>{};

    for (final inv in invoices) {
      if (isQuote(inv)) continue;
      counted++;

      final cat = _categoryOf(inv);
      final eff = effectiveTotal(inv);
      final isCustomerSide = (cat == 'sale' || cat == 'saleReturn');

      // ── الإجماليات حسب التصنيف ──
      switch (cat) {
        case 'sale':
          sales += eff;
          sCount++;
        case 'purchase':
          purchases += eff;
          pCount++;
        case 'saleReturn':
          sRet += _returnNet(inv);
          sRetCount++;
        case 'purchaseReturn':
          pRet += _returnNet(inv);
          pRetCount++;
        default:
          break;
      }

      // ── طرق الدفع (للفواتير الأصلية فقط، بدون مرتجعات) ──
      if (cat == 'sale' || cat == 'purchase') {
        switch (inv.paymentMethod) {
          case 'كاش':
            cash += eff;
          case 'آجل':
            deferred += eff;
          case 'تقسيط':
            install += eff;
          default:
            break;
        }
      }

      // ── الأقساط ──
      if (inv.hasInstallments) {
        for (final inst in inv.installments) {
          instCount++;
          if (inst.isPaid) {
            paidInst++;
            collectedInstallments += inst.value;
          } else {
            remainingInstallments += inst.value;
            if (inst.isOverdue) {
              overdueInst++;
              overdueInstallments += inst.value;
            }
          }
        }
        // الدفعة المقدمة تُعد محصلة
        collectedInstallments += inv.downPaymentAmount;
      }

      // ── أرصدة الجهات (بيع → عملاء، شراء → موردون، مع المرتجعات) ──
      if (cat == 'sale' ||
          cat == 'purchase' ||
          cat == 'saleReturn' ||
          cat == 'purchaseReturn') {
        final name = (inv.customer.name ?? tr('غير محدد')).trim();
        final phone = (inv.customer.phone ?? '').trim();
        final key = '$name|$phone';
        var agg = parties[key];
        if (agg == null) {
          agg = _PartyAgg._(
            name,
            phone,
            (inv.customer.address ?? '').trim(),
            isCustomerSide,
            0,
            0,
            0,
            0,
            0,
          );
          parties[key] = agg;
        }

        if (cat == 'saleReturn' || cat == 'purchaseReturn') {
          // المرتجع يخصم من إجمالي التعامل ثم من المتبقي ثم من المحصل
          final net = _returnNet(inv);
          agg.totalDealt -= net;
          final fromRemaining = math.min(agg.remaining, net);
          agg.remaining -= fromRemaining;
          final leftover = net - fromRemaining;
          agg.collected = math.max(0, agg.collected - leftover);
        } else {
          agg.invoicesCount++;
          agg.totalDealt += eff;
          final rem = remainingOf(inv);
          agg.remaining += rem;
          agg.collected += math.max(0, eff - rem);
          // متأخر الأقساط يُنسب للجهة
          for (final inst in inv.installments) {
            if (inst.isOverdue) agg.overdue += inst.value;
          }
        }
      }
    }

    List<PartyBalance> _toList(bool customerSide) {
      final list = parties.values
          .where((a) => a.isCustomer == customerSide)
          .map(
            (a) => PartyBalance(
              name: a.name,
              phone: a.phone,
              address: a.address,
              isCustomer: a.isCustomer,
              totalDealt: a.totalDealt,
              collected: a.collected,
              remaining: math.max(0, a.remaining),
              overdue: a.overdue,
              invoicesCount: a.invoicesCount,
            ),
          )
          .toList();
      // الأعلى متبقياً أولاً
      list.sort((a, b) => b.remaining.compareTo(a.remaining));
      return list;
    }

    return BranchAccounts(
      groupId: groupId,
      branchName: branchName,
      invoicesCount: counted,
      salesTotal: sales,
      salesCount: sCount,
      purchasesTotal: purchases,
      purchasesCount: pCount,
      saleReturnsTotal: sRet,
      saleReturnsCount: sRetCount,
      purchaseReturnsTotal: pRet,
      purchaseReturnsCount: pRetCount,
      cashTotal: cash,
      deferredTotal: deferred,
      installmentTotal: install,
      collectedFromInstallments: collectedInstallments,
      remainingInstallments: remainingInstallments,
      overdueInstallments: overdueInstallments,
      installmentsCount: instCount,
      paidInstallmentsCount: paidInst,
      overdueInstallmentsCount: overdueInst,
      accountingNetProfit: accountingNetProfit,
      customerBalances: _toList(true),
      supplierBalances: _toList(false),
    );
  }

  /// حسابات فرع واحد مباشرة من Firestore
  Future<BranchAccounts> getBranchAccounts(
    String groupId, {
    String branchName = '',
  }) async {
    final invoices = await _fetchInvoices(groupId);
    // [إصلاح P0-2 — مراجعة Servexia] صافي الربح المحاسبي من القيود —
    // يحسب مرة واحدة لكل فرع؛ null إن لم يكن النظام المحاسبي مفعلاً.
    final netProfit = await AccountingService.computeNetProfitFromJournal(
      groupId,
    );
    return computeBranchAccounts(
      groupId,
      branchName,
      invoices,
      accountingNetProfit: netProfit,
    );
  }

  /// [إصلاح M6] تقرير مطابقة أرصدة العملاء والموردين مع الأستاذ:
  /// يقارن رصيد الحساب الرقابي (1103 العملاء / 2101 الموردون) كما يتحرك
  /// في دفتر الأستاذ (بالسندات والشيكات والأقساط) مع المجموع المحسوب
  /// من الفواتير (المتبقي) — ويُرجع صفي المطابقة للعرض في شاشة الأرصدة.
  /// الرصيدان قد يختلفان إذا سُجّل سند قبض/صرف عام غير مرتبط بفاتورة.
  Future<List<LedgerReconciliationRow>> reconcilePartiesWithLedger(
    String groupId,
    BranchAccounts accounts,
  ) async {
    final customersLedger =
        await MonthlyTotalsService.accountTotals(groupId, '1103');
    final suppliersLedger =
        await MonthlyTotalsService.accountTotals(groupId, '2101');
    return [
      reconcilePartyLedger(
        label: tr('العملاء (المدينون) — 1103'),
        ledgerCode: '1103',
        ledgerDebit: customersLedger['debit'] ?? 0,
        ledgerCredit: customersLedger['credit'] ?? 0,
        invoicesBalance: accounts.totalCustomersDebt,
      ),
      reconcilePartyLedger(
        label: tr('الموردون (الدائنون) — 2101'),
        ledgerCode: '2101',
        ledgerDebit: suppliersLedger['debit'] ?? 0,
        ledgerCredit: suppliersLedger['credit'] ?? 0,
        invoicesBalance: accounts.totalSuppliersDebt,
      ),
    ];
  }

  /// حسابات كل الفروع المملوكة للمستخدم الحالي (شاملة الفرع الحالي)،
  /// وهو أساس الترابط بين الفروع/المجموعات في الحسابات.
  Future<OwnerAccounts> getOwnerAccounts(
    String currentGroupId, {
    String currentBranchName = '',
  }) async {
    final branches = <BranchAccounts>[];

    // أسماء الفروع
    final names = <String, String>{};
    try {
      final snap = await _db
          .collection('groups')
          .where('adminId', isEqualTo: _currentUid)
          .get();
      for (final doc in snap.docs) {
        names[doc.id] = (doc.data()['name'] ?? tr('فرع بدون اسم')).toString();
      }
    } catch (e) {
   // [إصلاح L4] لم يُبتلع الفشل بصمت — يُسجل على الأقل
   AppLog.e('silent catch in accounts_service.dart', e);
 }

    final current = await getBranchAccounts(
      currentGroupId,
      branchName: currentBranchName.isNotEmpty
          ? currentBranchName
          : (names[currentGroupId] ?? ''),
    );
    branches.add(current);

    // بقية الفروع المملوكة
    for (final entry in names.entries) {
      if (entry.key == currentGroupId) continue;
      final acc = await getBranchAccounts(
        entry.key,
        branchName: entry.value,
      );
      branches.add(acc);
    }

    return OwnerAccounts(branches: branches, current: current);
  }
}
