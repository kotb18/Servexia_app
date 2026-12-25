import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== محرك القوائم المالية ====================
/// دوال حسابية نقية (بدون Firebase) تبني قائمة الدخل والميزانية العمومية
/// من دليل الحسابات ومجاميع القيود — تُستخدم على مستوى الفرع الواحد
/// أو على المستوى الموحد (مجموعة + كل فروعها).

/// صف في قسم من أقسام القائمة المالية
class StatementRow {
  final String code;
  final String name;
  final double amount; // قيمة موجبة جاهزة للعرض

  StatementRow({
    required this.code,
    required this.name,
    required this.amount,
  });
}

/// بيانات قائمة الدخل (الأرباح والخسائر)
class IncomeStatementData {
  final List<StatementRow> revenueRows; // الإيرادات
  final List<StatementRow> costRows; // تكلفة النشاط
  final List<StatementRow> operatingRows; // المصروفات التشغيلية والإدارية
  final double totalRevenues;
  final double totalCost;
  final double grossProfit; // مجمل الربح = الإيرادات - التكلفة
  final double totalOperating; // المصروفات التشغيلية
  final double netProfit; // صافي الربح
  final double netMargin; // هامش صافي الربح %

  IncomeStatementData({
    required this.revenueRows,
    required this.costRows,
    required this.operatingRows,
    required this.totalRevenues,
    required this.totalCost,
    required this.grossProfit,
    required this.totalOperating,
    required this.netProfit,
    required this.netMargin,
  });
}

/// بيانات الميزانية العمومية (المركز المالي)
class BalanceSheetData {
  final List<StatementRow> assetRows; // الأصول
  final List<StatementRow> liabilityRows; // الخصوم
  final List<StatementRow> equityRows; // حقوق الملكية
  final double totalAssets;
  final double totalLiabilities;
  final double totalEquityBase; // حقوق الملكية المدخلة
  final double accumulatedProfit; // صافي الربح التراكمي (غير مقفل)
  final double totalEquityWithProfit;
  final double difference; // فرق التوازن (يجب أن يكون ~صفر)
  final bool isBalanced;

  BalanceSheetData({
    required this.assetRows,
    required this.liabilityRows,
    required this.equityRows,
    required this.totalAssets,
    required this.totalLiabilities,
    required this.totalEquityBase,
    required this.accumulatedProfit,
    required this.totalEquityWithProfit,
    required this.difference,
    required this.isBalanced,
  });
}

/// ملخص أداء فرع/مجموعة واحدة (لتقرير مقارنة الفروع)
class BranchPerformance {
  final String groupId;
  final String name;
  final bool hasAccounting; // هل فُعّل النظام المحاسبي فيه؟
  final double totalRevenues;
  final double totalCost;
  final double totalExpenses;
  final double netProfit;
  final int entriesCount;

  BranchPerformance({
    required this.groupId,
    required this.name,
    required this.hasAccounting,
    required this.totalRevenues,
    required this.totalCost,
    required this.totalExpenses,
    required this.netProfit,
    required this.entriesCount,
  });

  double get grossProfit => AccountingService.round2(totalRevenues - totalCost);
}

/// مجموعة مجاميع القيود لكل حساب: {code: {debit, credit}}
typedef CodeTotals = Map<String, Map<String, double>>;

/// [إصلاح H1 — تقرير المراجعة الثالثة]
/// هل القيد من قيود الإقفال أو عكس الإقفال؟
/// قيد الإقفال يُدين الإيرادات ويُدائن المصروفات بكامل أرصدتها بتاريخ
/// الإقفال، وعكسه يعيدها — فإذا دخل أحدهما في حساب قائمة الدخل لفترة
/// تشمل يوم الإقفال ظهرت الأرباح أصفاراً (أو مضاعفة عند العكس دون الأصل).
/// قائمة الدخل تعرض أثر الفترة الفعلي، والإقفال مجرد إجراء دفتري
/// يرحّل الصافي إلى الأرباح المحتجزة — لذا يُستبعد مع عكسه.
bool isClosingRelatedEntry(JournalEntryModel entry) {
  if (entry.source == EntrySource.closing) return true;
  return entry.isReversalOfClosing;
}

/// بناء مجاميع المدين/الدائن لكل حساب من قائمة قيود.
///
/// [excludeClosingEffects = true] تُستخدم لقائمة الدخل وتقارير الأداء
/// (ومقارنة الفروع) — تستبعد قيود الإقفال وقيود عكسها فتُظهر الفترة
/// أرقامها الحقيقية حتى لو احتوت يوم الإقفال.
/// الميزانية العمومية تبقيها [false] لأنها تراكمية: قيد الإقفال نقل
/// الصافي إلى 3102، واستبعاده هنا سيزدّج احتساب الربح.
CodeTotals buildCodeTotals(
  List<JournalEntryModel> entries, {
  bool excludeClosingEffects = false,
}) {
  final totals = <String, Map<String, double>>{};
  for (final entry in entries) {
    if (excludeClosingEffects && isClosingRelatedEntry(entry)) {
      continue;
    }
    for (final line in entry.lines) {
      final t =
          totals.putIfAbsent(line.code, () => {'debit': 0, 'credit': 0});
      t['debit'] = t['debit']! + line.debit;
      t['credit'] = t['credit']! + line.credit;
    }
  }
  return totals;
}

/// دمج دلائل حسابات عدة مجموعات (رئيسية + فروع) في دليل موحد واحد:
/// اتحاد بالكود — أول مجموعة تملك الكود تمنح الاسم والنوع.
/// يُستخدم في التقارير الموحدة لأن الفروع تشترك في الدليل النظامي.
List<AccountModel> mergeAccountLists(Iterable<List<AccountModel>> lists) {
  final byCode = <String, AccountModel>{};
  for (final accounts in lists) {
    for (final account in accounts) {
      byCode.putIfAbsent(account.code, () => account);
    }
  }
  final merged = byCode.values.toList()
    ..sort((a, b) => a.code.compareTo(b.code));
  return merged;
}

/// رصيد حساب حسب طبيعته:
/// الأصول والمصروفات = مدين - دائن / الخصوم وحقوق الملكية والإيرادات = دائن - مدين
double _natureBalance(AccountModel account, CodeTotals totals) {
  final t = totals[account.code];
  final debit = t?['debit'] ?? 0;
  final credit = t?['credit'] ?? 0;
  final raw = account.isDebitNature ? debit - credit : credit - debit;
  return AccountingService.round2(raw);
}

/// هل الحساب ضمن مجموعة التكلفة (كود يبدأ بـ 51 أو اسمه تكلفة)؟
bool _isCostAccount(AccountModel account) {
  if (account.type != AccountType.expense) return false;
  if (account.code.startsWith('51')) return true;
  // دليل مخصص بلا أكواد 51: نعتمد على تسمية الحساب
  final n = account.name;
  return n.contains('تكلفة');
}

/// بناء قائمة الدخل من الدليل + مجاميع القيود لفترة محددة
IncomeStatementData buildIncomeStatement(
    List<AccountModel> accounts, CodeTotals totals) {
  final revenueRows = <StatementRow>[];
  final costRows = <StatementRow>[];
  final operatingRows = <StatementRow>[];

  for (final account in accounts.where((a) => a.isLeaf)) {
    final balance = _natureBalance(account, totals);
    if (balance == 0) continue;

    if (account.type == AccountType.revenue) {
      revenueRows.add(StatementRow(
          code: account.code, name: tr(account.name), amount: balance));
    } else if (account.type == AccountType.expense) {
      if (_isCostAccount(account)) {
        costRows.add(StatementRow(
            code: account.code, name: tr(account.name), amount: balance));
      } else {
        operatingRows.add(StatementRow(
            code: account.code, name: tr(account.name), amount: balance));
      }
    }
  }

  double sum(List<StatementRow> rows) =>
      AccountingService.round2(rows.fold<double>(0, (s, r) => s + r.amount));

  final totalRevenues = sum(revenueRows);
  final totalCost = sum(costRows);
  final totalOperating = sum(operatingRows);
  final grossProfit = AccountingService.round2(totalRevenues - totalCost);
  final netProfit = AccountingService.round2(grossProfit - totalOperating);
  final netMargin = totalRevenues > 0
      ? AccountingService.round2(netProfit * 100 / totalRevenues)
      : 0.0;

  return IncomeStatementData(
    revenueRows: revenueRows,
    costRows: costRows,
    operatingRows: operatingRows,
    totalRevenues: totalRevenues,
    totalCost: totalCost,
    grossProfit: grossProfit,
    totalOperating: totalOperating,
    netProfit: netProfit,
    netMargin: netMargin,
  );
}

/// بناء الميزانية العمومية من الدليل + مجاميع كل القيود حتى تاريخ معين
/// (الميزانية دائماً من بداية النشاط حتى تاريخه — وليست لفترة)
BalanceSheetData buildBalanceSheet(
    List<AccountModel> accounts, CodeTotals totals) {
  final assetRows = <StatementRow>[];
  final liabilityRows = <StatementRow>[];
  final equityRows = <StatementRow>[];
  var revenueTotal = 0.0;
  var expenseTotal = 0.0;

  for (final account in accounts.where((a) => a.isLeaf)) {
    final balance = _natureBalance(account, totals);
    if (balance == 0) continue;

    switch (account.type) {
      case AccountType.asset:
        assetRows.add(StatementRow(
            code: account.code, name: tr(account.name), amount: balance));
        break;
      case AccountType.liability:
        liabilityRows.add(StatementRow(
            code: account.code, name: tr(account.name), amount: balance));
        break;
      case AccountType.equity:
        equityRows.add(StatementRow(
            code: account.code, name: tr(account.name), amount: balance));
        break;
      case AccountType.revenue:
        revenueTotal += balance;
        break;
      case AccountType.expense:
        expenseTotal += balance;
        break;
    }
  }

  double sum(List<StatementRow> rows) =>
      AccountingService.round2(rows.fold<double>(0, (s, r) => s + r.amount));

  final totalAssets = sum(assetRows);
  final totalLiabilities = sum(liabilityRows);
  final totalEquityBase = sum(equityRows);
  // صافي الربح التراكمي منذ بداية النشاط (يظهر كسطر ضمن حقوق الملكية)
  final accumulatedProfit =
      AccountingService.round2(revenueTotal - expenseTotal);
  final totalEquityWithProfit =
      AccountingService.round2(totalEquityBase + accumulatedProfit);

  final difference = AccountingService.round2(
      totalAssets - (totalLiabilities + totalEquityWithProfit));

  return BalanceSheetData(
    assetRows: assetRows,
    liabilityRows: liabilityRows,
    equityRows: equityRows,
    totalAssets: totalAssets,
    totalLiabilities: totalLiabilities,
    totalEquityBase: totalEquityBase,
    accumulatedProfit: accumulatedProfit,
    totalEquityWithProfit: totalEquityWithProfit,
    difference: difference,
    isBalanced: difference.abs() < 0.05,
  );
}
