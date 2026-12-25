import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/report_models.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== محرك مركز التقارير ====================
/// [إضافة مركز التقارير والتحليلات]
///
/// يبني بيانات التقرير المالي الشامل (مؤشرات + سلاسل زمنية + توزيعات
/// + أرصدة نقدية) من دليل الحسابات وقائمة القيود — دوال نقية بدون
/// Firebase حتى تصلح للاختبار وللاستخدام على مستوى الفرع أو الموحد.
///
/// يعاد استخدام نفس منطق قائمة الدخل الموجود في [report_models.dart]
/// (مجاميع مدين/دائن لكل حساب مع استبعاد قيود الإقفال وعكسها) حتى
/// تتطابق أرقام الرسوم البيانية مع أرقام القوائم المالية حرفياً.

/// شريحة توزيع (حساب + قيمة + نسبة)
class ReportSlice {
  final String code;
  final String name;
  final double amount;

  const ReportSlice({
    required this.code,
    required this.name,
    required this.amount,
  });

  double percentOf(double total) =>
      total > 0 ? AccountingService.round2(amount * 100 / total) : 0.0;
}

/// نقطة زمنية في سلسلة الرسم البياني (شهر أو ربع)
class ReportSeriesPoint {
  final DateTime date;
  final String label;
  final double revenue;
  final double expense;

  const ReportSeriesPoint({
    required this.date,
    required this.label,
    required this.revenue,
    required this.expense,
  });

  double get net => AccountingService.round2(revenue - expense);
}

/// بيانات التقرير المالي الشامل لفترة محددة
class AccountingReportData {
  /// بداية الفترة (null = من بداية النشاط)
  final DateTime? start;
  /// نهاية الفترة (null = حتى اليوم)
  final DateTime? end;

  /// عدد قيود الفترة
  final int entriesCount;

  // ===== مؤشرات الفترة (من قائمة الدخل) =====
  final double totalRevenues;
  final double totalCost;
  final double totalOperating;
  final double totalExpenses; // التكلفة + المصروفات التشغيلية
  final double grossProfit;
  final double netProfit;
  final double netMargin;

  /// سلسلة شهرية/ربعية للرسوم (قد تكون أقصر من الفترة عند غياب البيانات)
  final List<ReportSeriesPoint> series;

  /// توزيع المصروفات حسب الحساب (أعلى الحسابات + "أخرى")
  final List<ReportSlice> expenseBreakdown;
  /// توزيع الإيرادات حسب الحساب (أعلى الحسابات + "أخرى")
  final List<ReportSlice> revenueBreakdown;

  /// رصيد النقدية بالصندوق (تراكمي حتى نهاية الفترة)
  final double cashBalance;
  /// رصيد النقدية بالبنك (تراكمي حتى نهاية الفترة)
  final double bankBalance;

  const AccountingReportData({
    required this.start,
    required this.end,
    required this.entriesCount,
    required this.totalRevenues,
    required this.totalCost,
    required this.totalOperating,
    required this.totalExpenses,
    required this.grossProfit,
    required this.netProfit,
    required this.netMargin,
    required this.series,
    required this.expenseBreakdown,
    required this.revenueBreakdown,
    required this.cashBalance,
    required this.bankBalance,
  });

  double get totalCash => AccountingService.round2(cashBalance + bankBalance);

  /// هل توجد حركة محاسبية في الفترة؟
  bool get hasActivity =>
      entriesCount > 0 ||
      totalRevenues != 0 ||
      totalExpenses != 0 ||
      series.any((p) => p.revenue != 0 || p.expense != 0);
}

/// أسماء الأشهر العربية (نفس مفاتيح الترجمة الموجودة في l10n)
const List<String> _monthNames = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// بناء التقرير المالي الشامل.
///
/// [entries] كل قيود المجموعة (بدون فلترة تواريخ — الأرصدة النقدية
/// تراكمية)، وتُفلتر داخلياً على [start]..[end] (null = مفتوح).
AccountingReportData buildAccountingReport({
  required List<AccountModel> accounts,
  required List<JournalEntryModel> entries,
  required DateTime? start,
  required DateTime? end,
}) {
  final startBound = start ?? DateTime(2000);
  final endBound = end ?? DateTime(2100);

  bool inPeriod(DateTime d) =>
      !d.isBefore(DateTime(startBound.year, startBound.month, startBound.day)) &&
      !d.isAfter(DateTime(
          endBound.year, endBound.month, endBound.day, 23, 59, 59, 999));

  final periodEntries = entries.where((e) => inPeriod(e.date)).toList();

  // ===== قائمة الدخل للفترة (نفس منطق شاشة قائمة الدخل حرفياً) =====
  final periodTotals = buildCodeTotals(
    periodEntries,
    excludeClosingEffects: true,
  );
  final income = buildIncomeStatement(accounts, periodTotals);

  // ===== السلسلة الزمنية (شهرية أو ربعية حسب طول الفترة) =====
  final firstDate = periodEntries
      .map((e) => e.date)
      .fold<DateTime?>(null, (p, d) => p == null || d.isBefore(p) ? d : p);
  final lastDate = periodEntries
      .map((e) => e.date)
      .fold<DateTime?>(null, (p, d) => p == null || d.isAfter(p) ? d : p);

  final seriesStart = _monthFloor(start ?? firstDate);
  final seriesEnd = _monthCeil(end ?? lastDate);
  final series = <ReportSeriesPoint>[];
  if (seriesStart != null && seriesEnd != null &&
      !seriesEnd.isBefore(seriesStart)) {
    series.addAll(_buildSeries(
      accounts: accounts,
      entries: periodEntries,
      from: seriesStart,
      to: seriesEnd,
    ));
  }

  // ===== التوزيعات =====
  final expenseBreakdown = _buildBreakdown(
    accounts: accounts,
    totals: periodTotals,
    type: AccountType.expense,
    top: 6,
  );
  final revenueBreakdown = _buildBreakdown(
    accounts: accounts,
    totals: periodTotals,
    type: AccountType.revenue,
    top: 6,
  );

  // ===== الأرصدة النقدية =====
  // بنود ميزانية تراكمية: من بداية النشاط حتى نهاية الفترة (لا من
  // بداية الفترة نفسها) — وإلا ظهر رصيد الصندوق صفراً في الشهور الجديدة.
  final endOfDay = DateTime(
      endBound.year, endBound.month, endBound.day, 23, 59, 59, 999);
  final balanceTotals = buildCodeTotals(
    entries.where((e) => !e.date.isAfter(endOfDay)).toList(),
  );
  double assetBalance(String code) {
    final t = balanceTotals[code];
    return AccountingService.round2((t?['debit'] ?? 0) - (t?['credit'] ?? 0));
  }

  return AccountingReportData(
    start: start,
    end: end,
    entriesCount: periodEntries.length,
    totalRevenues: income.totalRevenues,
    totalCost: income.totalCost,
    totalOperating: income.totalOperating,
    totalExpenses:
        AccountingService.round2(income.totalCost + income.totalOperating),
    grossProfit: income.grossProfit,
    netProfit: income.netProfit,
    netMargin: income.netMargin,
    series: series,
    expenseBreakdown: expenseBreakdown,
    revenueBreakdown: revenueBreakdown,
    cashBalance: assetBalance(AccCodes.cash),
    bankBalance: assetBalance(AccCodes.bank),
  );
}

DateTime? _monthFloor(DateTime? d) =>
    d == null ? null : DateTime(d.year, d.month, 1);

DateTime? _monthCeil(DateTime? d) =>
    d == null ? null : DateTime(d.year, d.month, 1);

/// بناء سلسلة زمنية: شهرية حتى 12 شهراً، وربعية لأي فترة أطول
/// (حتى لا تتكدس تسميات الشهور نفسها مرتين داخل رسم واحد).
List<ReportSeriesPoint> _buildSeries({
  required List<AccountModel> accounts,
  required List<JournalEntryModel> entries,
  required DateTime from,
  required DateTime to,
}) {
  final monthCount =
      (to.year - from.year) * 12 + (to.month - from.month) + 1;
  final quarterly = monthCount > 12;

  // تجميع قيود كل دلو (شهر أو ربع) في قوائم منفصلة
  final buckets = <String, List<JournalEntryModel>>{};
  for (final e in entries) {
    final key = quarterly
        ? '${e.date.year}_q${(e.date.month - 1) ~/ 3 + 1}'
        : '${e.date.year}_${e.date.month}';
    buckets.putIfAbsent(key, () => []).add(e);
  }

  final points = <ReportSeriesPoint>[];
  var cursor = DateTime(from.year, from.month, 1);
  while (!cursor.isAfter(to)) {
    final String key;
    final String label;
    if (quarterly) {
      final q = (cursor.month - 1) ~/ 3 + 1;
      key = '${cursor.year}_q$q';
      label = '${tr('الربع')} $q — ${cursor.year}';
    } else {
      key = '${cursor.year}_${cursor.month}';
      final showYear = cursor.year != DateTime.now().year ||
          from.year != to.year;
      label = showYear
          ? '${tr(_monthNames[cursor.month - 1])} ${cursor.year}'
          : tr(_monthNames[cursor.month - 1]);
    }

    final bucketTotals = buildCodeTotals(
      buckets[key] ?? const [],
      excludeClosingEffects: true,
    );
    final revenue = _leafTypeTotal(accounts, bucketTotals, AccountType.revenue);
    final expense = _leafTypeTotal(accounts, bucketTotals, AccountType.expense);

    points.add(ReportSeriesPoint(
      date: cursor,
      label: label,
      revenue: revenue,
      expense: expense,
    ));

    // الخطوة التالية: شهر في الوضع الشهري، وربع كامل في الوضع الربعي
    // (وإلا تكرر نفس الربع ثلاث مرات في الرسم البياني).
    cursor = DateTime(
        cursor.year, cursor.month + (quarterly ? 3 : 1), 1);
  }

  // قص الأطراف الفارغة حتى لا يمتد الرسم بذيل طويل من الأصفار
  var firstIdx = 0;
  while (firstIdx < points.length - 1 &&
      points[firstIdx].revenue == 0 &&
      points[firstIdx].expense == 0) {
    firstIdx++;
  }
  var lastIdx = points.length - 1;
  while (lastIdx > firstIdx &&
      points[lastIdx].revenue == 0 &&
      points[lastIdx].expense == 0) {
    lastIdx--;
  }
  return points.sublist(firstIdx, lastIdx + 1);
}

/// مجموع أرصدة الحسابات الورقية من نوع معين (بمدينها ودائنها الصافي)
double _leafTypeTotal(
  List<AccountModel> accounts,
  CodeTotals totals,
  String type,
) {
  var sum = 0.0;
  for (final a in accounts.where((x) => x.isLeaf && x.type == type)) {
    final t = totals[a.code];
    final debit = t?['debit'] ?? 0;
    final credit = t?['credit'] ?? 0;
    final bal = a.isDebitNature ? debit - credit : credit - debit;
    sum += bal;
  }
  return AccountingService.round2(sum);
}

/// بناء توزيع حسابات نوع معين: أعلى [top] حسابات + سطر "أخرى" للباقي
List<ReportSlice> _buildBreakdown({
  required List<AccountModel> accounts,
  required CodeTotals totals,
  required String type,
  required int top,
}) {
  final slices = <ReportSlice>[];
  for (final a in accounts.where((x) => x.isLeaf && x.type == type)) {
    final t = totals[a.code];
    final debit = t?['debit'] ?? 0;
    final credit = t?['credit'] ?? 0;
    final bal = a.isDebitNature ? debit - credit : credit - debit;
    if (bal > 0) {
      slices.add(ReportSlice(
        code: a.code,
        name: tr(a.name),
        amount: AccountingService.round2(bal),
      ));
    }
  }
  slices.sort((x, y) => y.amount.compareTo(x.amount));

  final result = slices.take(top).toList();
  final rest = slices.skip(top).fold<double>(0, (s, x) => s + x.amount);
  if (rest > 0) {
    result.add(ReportSlice(
      code: '',
      name: tr('أخرى'),
      amount: AccountingService.round2(rest),
    ));
  }
  return result;
}
