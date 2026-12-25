import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_charts.dart';
import 'package:maintenance/features/accounts/accounting_pdf.dart';
import 'package:maintenance/features/accounts/accounting_report_engine.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/balance_sheet_screen.dart';
import 'package:maintenance/features/accounts/branch_comparison_screen.dart';
import 'package:maintenance/features/accounts/income_statement_screen.dart';
import 'package:maintenance/features/accounts/ledger_screen.dart';
import 'package:maintenance/features/accounts/trial_balance_screen.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== مركز التقارير والتحليلات ====================
/// [إضافة مركز التقارير والتحليلات] — الشاشة الجديدة للنظام المحاسبي:
///
/// - مؤشرات فورية (إيرادات/مصروفات/صافي الربح/الهامش) لفترة قابلة
///   للاختيار (هذا الشهر، الربع، السنة، مخصص...).
/// - رسوم بيانية تفاعلية: أعمدة الإيرادات مقابل المصروفات، خط اتجاه
///   صافي الربح، دائري توزيع المصروفات، وترتيب أكبر حسابات الإيرادات —
///   كلها بدون أي حزمة خارجية جديدة.
/// - تصدير **تقرير PDF شامل** يلتقط الرسوم البيانية نفسها وضمّنها
///   مع المؤشرات والجداول بنفس هوية تقارير التطبيق.
/// - روابط سريعة للتقارير التفصيلية الموجودة (ميزان المراجعة...).
class ReportsCenterScreen extends StatefulWidget {
  final String groupId;
  final String workspaceName;

  const ReportsCenterScreen({
    super.key,
    required this.groupId,
    this.workspaceName = '',
  });

  @override
  State<ReportsCenterScreen> createState() => _ReportsCenterScreenState();
}

/// الفترات الجاهزة للاختيار
enum _Preset { thisMonth, lastMonth, thisQuarter, thisYear, lastYear, all, custom }

class _ReportsCenterScreenState extends State<ReportsCenterScreen> {
  static const Color _accent = Color(0xFF1E88E5);

  // لوحة الألوان المتوافقة مع هوية التطبيق
  static const Color _cRevenue = Color(0xFF10B981);
  static const Color _cExpense = Color(0xFFEF4444);
  static const Color _cNet = Color(0xFF2563EB);
  static const Color _cMargin = Color(0xFF7C3AED);
  static const Color _cCash = Color(0xFF0F9D91);
  static const Color _cBank = Color(0xFF1D4ED8);

  static const List<Color> _palette = [
    Color(0xFF2563EB),
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF7C3AED),
    Color(0xFF0F9D91),
    Color(0xFFEC4899),
    Color(0xFF64748B),
  ];

  bool _loading = true;
  bool _exporting = false;
  _Preset _preset = _Preset.thisYear;
  DateTime? _customStart;
  DateTime? _customEnd;
  AccountingReportData? _data;

  // مفاتيح التقاط صور الرسوم لضمّنها في PDF
  final GlobalKey _barChartKey = GlobalKey();
  final GlobalKey _lineChartKey = GlobalKey();
  final GlobalKey _expenseDonutKey = GlobalKey();
  final GlobalKey _revenueHBarKey = GlobalKey();

  String get _groupId => widget.groupId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------------- منطق البيانات ----------------

  (DateTime?, DateTime?) _resolvePreset() {
    final now = DateTime.now();
    switch (_preset) {
      case _Preset.thisMonth:
        return (DateTime(now.year, now.month, 1), now);
      case _Preset.lastMonth:
        final first = DateTime(now.year, now.month, 1);
        final last = first.subtract(const Duration(days: 1));
        return (DateTime(last.year, last.month, 1),
            DateTime(last.year, last.month, last.day, 23, 59, 59));
      case _Preset.thisQuarter:
        final q = (now.month - 1) ~/ 3;
        return (DateTime(now.year, q * 3 + 1, 1), now);
      case _Preset.thisYear:
        return (DateTime(now.year, 1, 1), now);
      case _Preset.lastYear:
        return (DateTime(now.year - 1, 1, 1),
            DateTime(now.year - 1, 12, 31, 23, 59, 59));
      case _Preset.all:
        return (null, null);
      case _Preset.custom:
        return (_customStart, _customEnd);
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final accounts = await AccountingService.getAllAccounts(_groupId);
      final entries = await AccountingService.getAllEntries(_groupId);
      final range = _resolvePreset();
      final data = buildAccountingReport(
        accounts: accounts,
        entries: entries,
        start: range.$1,
        end: range.$2,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showError(tr('حدث خطأ في تحميل التقرير'));
    }
  }

  void _selectPreset(_Preset p) {
    setState(() {
      _preset = p;
      if (p == _Preset.custom) {
        final now = DateTime.now();
        _customStart ??= DateTime(now.year, 1, 1);
        _customEnd ??= now;
      }
    });
    _load();
  }

  Future<void> _pickCustomDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart
          ? (_customStart ?? DateTime.now())
          : (_customEnd ?? DateTime.now()),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('ar', 'AE'),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _customStart = picked;
      } else {
        _customEnd = DateTime(
            picked.year, picked.month, picked.day, 23, 59, 59);
      }
    });
    _load();
  }

  // ---------------- تصدير PDF ----------------

  Future<void> _exportPdf() async {
    final data = _data;
    if (data == null || !data.hasActivity) {
      _showError(tr('لا توجد بيانات للتصدير.'));
      return;
    }
    if (_exporting) return;
    setState(() => _exporting = true);

    try {
      final money = NumberFormat('#,##0.00', 'en_US');
      final dateFmt = DateFormat('yyyy/MM/dd');

      // 1) التقاط صور الرسوم البيانية الظاهرة على الشاشة
      final chartItems = <(GlobalKey, String)>[
        (_barChartKey, tr('الإيرادات مقابل المصروفات شهرياً')),
        (_lineChartKey, tr('اتجاه صافي الربح شهرياً')),
        (_expenseDonutKey, tr('توزيع المصروفات حسب الحساب')),
        (_revenueHBarKey, tr('أكبر حسابات الإيرادات')),
      ];
      final charts = <PdfChartImage>[];
      for (final item in chartItems) {
        final captured = await _captureBoundary(item.$1);
        if (captured != null) {
          charts.add(PdfChartImage(
            bytes: captured.bytes,
            caption: item.$2,
            aspectRatio:
                captured.height > 0 ? captured.height / captured.width : 0.45,
          ));
        }
      }

      // 2) مؤشرات الأداء
      final kpis = <PdfKpi>[
        PdfKpi(
          label: tr('إجمالي الإيرادات'),
          value: money.format(data.totalRevenues),
          color: _cRevenue,
        ),
        PdfKpi(
          label: tr('إجمالي المصروفات'),
          value: money.format(data.totalExpenses),
          color: _cExpense,
        ),
        PdfKpi(
          label: tr('صافي الربح'),
          value: money.format(data.netProfit),
          color: _cNet,
        ),
        PdfKpi(
          label: tr('هامش صافي الربح'),
          value: '${data.netMargin.toStringAsFixed(1)}%',
          color: _cMargin,
        ),
      ];

      // نسب التوزيع من مجموع الشرائح نفسها حتى تساوي 100%
      // حتى لو استُبعدت أرصدة سالبة (مرتجعات) من التوزيع.
      final expenseSliceTotal =
          data.expenseBreakdown.fold<double>(0, (t, s) => t + s.amount);
      final revenueSliceTotal =
          data.revenueBreakdown.fold<double>(0, (t, s) => t + s.amount);

      // 3) الجداول التفصيلية
      final sections = <PdfTableSection>[
        PdfTableSection(
          title: tr('ملخص قائمة الدخل للفترة'),
          headers: [tr('البيان'), tr('المبلغ')],
          rows: [
            [tr('إجمالي الإيرادات'), money.format(data.totalRevenues)],
            [tr('تكلفة النشاط'), money.format(data.totalCost)],
            [tr('مجمل الربح'), money.format(data.grossProfit)],
            [
              tr('المصروفات التشغيلية والإدارية'),
              money.format(data.totalOperating)
            ],
            [
              tr('صافي الربح (الخسارة)'),
              '${money.format(data.netProfit)} (${data.netMargin.toStringAsFixed(1)}%)'
            ],
          ],
        ),
        PdfTableSection(
          title: tr('توزيع المصروفات حسب الحساب'),
          headers: [tr('البيان'), tr('النسبة'), tr('المبلغ')],
          rows: [
            for (final s in data.expenseBreakdown)
              [
                s.name,
                '${s.percentOf(expenseSliceTotal).toStringAsFixed(1)}%',
                money.format(s.amount),
              ],
          ],
        ),
        PdfTableSection(
          title: tr('مصادر الإيرادات'),
          headers: [tr('البيان'), tr('النسبة'), tr('المبلغ')],
          rows: [
            for (final s in data.revenueBreakdown)
              [
                s.name,
                '${s.percentOf(revenueSliceTotal).toStringAsFixed(1)}%',
                money.format(s.amount),
              ],
          ],
        ),
        PdfTableSection(
          title: tr('الأرصدة النقدية'),
          headers: [tr('البيان'), tr('المبلغ')],
          rows: [
            [tr('النقدية بالصندوق'), money.format(data.cashBalance)],
            [tr('النقدية بالبنك'), money.format(data.bankBalance)],
            [tr('إجمالي السيولة النقدية'), money.format(data.totalCash)],
          ],
        ),
      ];

      final scope = widget.workspaceName.isEmpty
          ? tr('مركز التقارير')
          : widget.workspaceName;
      final startLabel = data.start == null
          ? tr('بداية النشاط')
          : dateFmt.format(data.start!);
      final endLabel = data.end == null
          ? tr('اليوم')
          : dateFmt.format(data.end!);

      await generateAccountingReportPdf(
        title: tr('التقرير المالي الشامل'),
        subtitle:
            '$scope — ${tr('الفترة')}: $startLabel ← $endLabel — ${_presetLabel(_preset)}',
        kpis: kpis,
        charts: charts,
        sections: sections,
        fileName:
            'التقرير_المالي_الشامل_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
      );
    } catch (_) {
      if (mounted) _showError(tr('فشل تصدير التقرير PDF'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<_CapturedChart?> _captureBoundary(GlobalKey key) async {
    final ctx = key.currentContext;
    if (ctx == null) return null;
    final object = ctx.findRenderObject();
    if (object is! RenderRepaintBoundary) return null;
    if (object.debugNeedsPaint) {
      // مهلة قصيرة حتى يكتمل الرسم قبل الالتقاط
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    try {
      final image = await object.toImage(pixelRatio: 2.5);
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      return _CapturedChart(
        bytes: byteData.buffer.asUint8List(),
        width: object.size.width,
        height: object.size.height,
      );
    } catch (_) {
      return null;
    }
  }

  // ---------------- عناصر الواجهة ----------------

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  String _presetLabel(_Preset p) {
    switch (p) {
      case _Preset.thisMonth:
        return tr('هذا الشهر');
      case _Preset.lastMonth:
        return tr('الشهر الماضي');
      case _Preset.thisQuarter:
        return tr('هذا الربع');
      case _Preset.thisYear:
        return tr('هذه السنة');
      case _Preset.lastYear:
        return tr('السنة الماضية');
      case _Preset.all:
        return tr('كل الفترات');
      case _Preset.custom:
        return tr('مخصص');
    }
  }

  IconData _presetIcon(_Preset p) {
    switch (p) {
      case _Preset.thisMonth:
        return Icons.calendar_today_rounded;
      case _Preset.lastMonth:
        return Icons.history_rounded;
      case _Preset.thisQuarter:
        return Icons.date_range_rounded;
      case _Preset.thisYear:
        return Icons.event_available_rounded;
      case _Preset.lastYear:
        return Icons.replay_rounded;
      case _Preset.all:
        return Icons.all_inclusive_rounded;
      case _Preset.custom:
        return Icons.edit_calendar_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final money = NumberFormat('#,##0.00', 'en_US');

    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: _accent,
          title: Text(tr('مركز التقارير')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            IconButton(
              tooltip: tr('تحديث'),
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading ? null : _load,
            ),
            IconButton(
              tooltip: tr('تصدير PDF'),
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: Colors.white),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded),
              onPressed: _exporting ? null : _exportPdf,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
            // SingleChildScrollView بدل ListView: يُبنى كل المحتوى فوراً
            // (لا بناء كسول) — شرط أساسي لالتقاط صور كل الرسوم عند
            // تصدير PDF حتى لو لم يمرر المستخدم إليها بعد.
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  _buildPeriodCard(),
                  const SizedBox(height: 14),
                  if (data == null || !data.hasActivity)
                    _buildEmpty()
                  else ...[
                    _buildKpiGrid(data),
                    const SizedBox(height: 14),
                    _buildBarChartCard(data),
                    const SizedBox(height: 14),
                    _buildLineChartCard(data),
                    const SizedBox(height: 14),
                    _buildDistributionCards(data),
                    const SizedBox(height: 14),
                    _buildIncomeSummaryCard(data, money),
                    const SizedBox(height: 14),
                    _buildCashRow(data, money),
                    const SizedBox(height: 18),
                    _buildQuickLinks(),
                  ],
                ],
              ),
              ),
      ),
    );
  }

  /// بطاقة اختيار الفترة + التواريخ المخصصة
  Widget _buildPeriodCard() {
    final dateFmt = DateFormat('yyyy/MM/dd');
    final range = _resolvePreset();
    final startLabel =
        range.$1 == null ? tr('بداية النشاط') : dateFmt.format(range.$1!);
    final endLabel = range.$2 == null ? tr('اليوم') : dateFmt.format(range.$2!);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.13),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.date_range_rounded,
                    color: _accent, size: 17),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  tr('فترة التقرير'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172033),
                  ),
                ),
              ),
              Text(
                '$startLabel ← $endLabel',
                style: const TextStyle(
                    fontSize: 12.5, color: Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in _Preset.values) ...[
                  ChoiceChip(
                    avatar: Icon(
                      _presetIcon(p),
                      size: 15,
                      color: _preset == p ? Colors.white : _accent,
                    ),
                    label: Text(_presetLabel(p)),
                    selected: _preset == p,
                    onSelected: (_) => _selectPreset(p),
                    selectedColor: _accent,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: _preset == p ? Colors.white : const Color(0xFF334155),
                    ),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: _preset == p
                            ? _accent
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                    showCheckmark: false,
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          if (_preset == _Preset.custom) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _dateChip(
                    label: tr('من'),
                    value: _customStart,
                    icon: Icons.arrow_circle_down_rounded,
                    onTap: () => _pickCustomDate(isStart: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dateChip(
                    label: tr('إلى'),
                    value: _customEnd,
                    icon: Icons.arrow_circle_up_rounded,
                    onTap: () => _pickCustomDate(isStart: false),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _dateChip({
    required String label,
    required DateTime? value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final fmt = DateFormat('yyyy/MM/dd');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: _accent.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: _accent),
            const SizedBox(width: 6),
            Text(
              value == null ? label : fmt.format(value),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E88E5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شبكة مؤشرات الأداء
  Widget _buildKpiGrid(AccountingReportData data) {
    final money = NumberFormat('#,##0.00', 'en_US');
    final wide = MediaQuery.of(context).size.width > 700;
    final cards = <Widget>[
      _kpiCard(
        icon: Icons.trending_up_rounded,
        value: money.format(data.totalRevenues),
        label: tr('إجمالي الإيرادات'),
        color: _cRevenue,
      ),
      _kpiCard(
        icon: Icons.trending_down_rounded,
        value: money.format(data.totalExpenses),
        label: tr('إجمالي المصروفات'),
        color: _cExpense,
      ),
      _kpiCard(
        icon: Icons.verified_rounded,
        value: money.format(data.netProfit),
        label: tr('صافي الربح'),
        color: _cNet,
      ),
      _kpiCard(
        icon: Icons.percent_rounded,
        value: '${data.netMargin.toStringAsFixed(1)}%',
        label: tr('هامش صافي الربح'),
        color: _cMargin,
      ),
    ];

    return GridView.count(
      crossAxisCount: wide ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.4,
      children: cards,
    );
  }

  Widget _kpiCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  /// رسم الأعمدة: الإيرادات مقابل المصروفات
  Widget _buildBarChartCard(AccountingReportData data) {
    return RepaintBoundary(
      key: _barChartKey,
      child: ChartCard(
        title: tr('الإيرادات مقابل المصروفات'),
        icon: Icons.bar_chart_rounded,
        color: _cNet,
        child: AccountingBarChart(
          points: [
            for (final p in data.series) ChartPoint(p.label, p.revenue, p.expense),
          ],
          series1Name: tr('الإيرادات'),
          series2Name: tr('المصروفات'),
          color1: _cRevenue,
          color2: _cExpense,
        ),
      ),
    );
  }

  /// رسم الخط: اتجاه صافي الربح
  Widget _buildLineChartCard(AccountingReportData data) {
    return RepaintBoundary(
      key: _lineChartKey,
      child: ChartCard(
        title: tr('اتجاه صافي الربح'),
        icon: Icons.show_chart_rounded,
        color: _cMargin,
        child: AccountingLineChart(
          points: [
            for (final p in data.series) ChartPoint(p.label, p.net),
          ],
          color: _cNet,
          centerLabel: tr('صافي الربح'),
        ),
      ),
    );
  }

  /// التوزيعان: المصروفات (دائري) وأكبر حسابات الإيرادات (شرائط)
  Widget _buildDistributionCards(AccountingReportData data) {
    final donutCard = RepaintBoundary(
      key: _expenseDonutKey,
      child: ChartCard(
        title: tr('توزيع المصروفات حسب الحساب'),
        icon: Icons.donut_large_rounded,
        color: _cExpense,
        child: AccountingDonutChart(
          centerLabel: tr('المصروفات'),
          slices: [
            for (var i = 0; i < data.expenseBreakdown.length; i++)
              ChartSlice(
                data.expenseBreakdown[i].name,
                data.expenseBreakdown[i].amount,
                _palette[i % _palette.length],
              ),
          ],
        ),
      ),
    );

    final hbarCard = RepaintBoundary(
      key: _revenueHBarKey,
      child: ChartCard(
        title: tr('أكبر حسابات الإيرادات'),
        icon: Icons.sort_rounded,
        color: _cCash,
        child: AccountingHBarChart(
          slices: [
            for (var i = 0; i < data.revenueBreakdown.length; i++)
              ChartSlice(
                data.revenueBreakdown[i].name,
                data.revenueBreakdown[i].amount,
                _palette[i % _palette.length],
              ),
          ],
        ),
      ),
    );

    final wide = MediaQuery.of(context).size.width > 720;
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: donutCard),
          const SizedBox(width: 12),
          Expanded(child: hbarCard),
        ],
      );
    }
    return Column(
      children: [
        donutCard,
        const SizedBox(height: 14),
        hbarCard,
      ],
    );
  }

  /// ملخص قائمة الدخل للفترة
  Widget _buildIncomeSummaryCard(
      AccountingReportData data, NumberFormat money) {
    final rows = <(String, String, Color)>[
      (
        tr('إجمالي الإيرادات'),
        money.format(data.totalRevenues),
        _cRevenue
      ),
      (tr('تكلفة النشاط'), money.format(data.totalCost), const Color(0xFF334155)),
      (tr('مجمل الربح'), money.format(data.grossProfit), const Color(0xFF172033)),
      (
        tr('المصروفات التشغيلية والإدارية'),
        money.format(data.totalOperating),
        const Color(0xFF334155)
      ),
      (
        tr('صافي الربح (الخسارة)'),
        '${money.format(data.netProfit)} — ${data.netMargin.toStringAsFixed(1)}%',
        data.netProfit >= 0 ? _cNet : _cExpense
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _cRevenue.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.assessment_rounded,
                      color: _cRevenue, size: 17),
                ),
                const SizedBox(width: 9),
                Text(
                  tr('ملخص قائمة الدخل للفترة'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172033),
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++) ...[
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: const TextStyle(
                          fontSize: 13.5, color: Color(0xFF334155)),
                    ),
                  ),
                  Text(
                    rows[i].$2,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: rows[i].$3,
                    ),
                  ),
                ],
              ),
            ),
            if (i < rows.length - 1)
              Divider(height: 1, color: Colors.grey.shade100),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// الأرصدة النقدية (صندوق + بنك + الإجمالي)
  Widget _buildCashRow(AccountingReportData data, NumberFormat money) {
    Widget card(String label, IconData icon, Color color, String value) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 19),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: card(
              tr('النقدية بالصندوق'), Icons.savings_rounded, _cCash,
              money.format(data.cashBalance)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: card(
              tr('النقدية بالبنك'), Icons.account_balance_rounded, _cBank,
              money.format(data.bankBalance)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: card(
              tr('إجمالي السيولة النقدية'), Icons.water_drop_rounded, _accent,
              money.format(data.totalCash)),
        ),
      ],
    );
  }

  /// روابط سريعة للتقارير التفصيلية الموجودة
  Widget _buildQuickLinks() {
    final links = <_QuickLink>[
      _QuickLink(
        title: tr('ميزان المراجعة'),
        icon: Icons.balance_rounded,
        color: const Color(0xFFEA580C),
        screen: TrialBalanceScreen(groupId: _groupId),
      ),
      _QuickLink(
        title: tr('قائمة الدخل'),
        icon: Icons.assessment_rounded,
        color: const Color(0xFF059669),
        screen: IncomeStatementScreen(groupId: _groupId),
      ),
      _QuickLink(
        title: tr('الميزانية العمومية'),
        icon: Icons.account_balance_rounded,
        color: const Color(0xFF1D4ED8),
        screen: BalanceSheetScreen(groupId: _groupId),
      ),
      _QuickLink(
        title: tr('دفتر الأستاذ'),
        icon: Icons.menu_book_rounded,
        color: const Color(0xFF7C3AED),
        screen: LedgerScreen(groupId: _groupId),
      ),
      _QuickLink(
        title: tr('مقارنة الفروع'),
        icon: Icons.compare_arrows_rounded,
        color: const Color(0xFF2563EB),
        screen: BranchComparisonScreen(groupId: _groupId),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              tr('تقارير تفصيلية'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF286EBD),
              ),
            ),
          ),
        ),
        GridView.count(
          crossAxisCount: MediaQuery.of(context).size.width > 700 ? 3 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.9,
          children: [
            for (final link in links)
              _buildQuickLinkCard(link),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickLinkCard(_QuickLink link) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => link.screen),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: link.color.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(link.icon, color: link.color, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    link.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172033),
                    ),
                  ),
                ),
                const Icon(Icons.chevron_left_rounded,
                    color: Color(0xFF94A3B8)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Icon(Icons.insights_rounded,
              size: 52, color: Colors.grey.shade300),
          const SizedBox(height: 14),
          Text(
            tr('لا توجد حركة محاسبية في الفترة المحددة'),
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
          ),
          const SizedBox(height: 6),
          Text(
            tr('جرّب توسيع الفترة أو إضافة قيود يومية لتظهر المؤشرات والرسوم البيانية'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }
}

class _QuickLink {
  final String title;
  final IconData icon;
  final Color color;
  final Widget screen;

  const _QuickLink({
    required this.title,
    required this.icon,
    required this.color,
    required this.screen,
  });
}

class _CapturedChart {
  final Uint8List bytes;
  final double width;
  final double height;

  const _CapturedChart({
    required this.bytes,
    required this.width,
    required this.height,
  });
}
