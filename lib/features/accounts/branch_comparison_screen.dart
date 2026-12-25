import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_pdf.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/branch_service.dart';
import 'package:maintenance/features/accounts/branches_screen.dart';
import 'package:maintenance/features/accounts/report_models.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// تقرير مقارنة الفروع (الأداء الموحد):
/// جدول يقارن كل فرع (والمجموعة الرئيسية) في:
/// الإيرادات، التكلفة، مجمل الربح، المصروفات، صافي الربح، عدد القيود —
/// مع صف الإجماليات الموحدة وأعمدة بصرية توضح مساهمة كل فرع.
/// متاح لمسؤول المجموعة الرئيسية فقط.
class BranchComparisonScreen extends StatefulWidget {
  final String groupId;

  const BranchComparisonScreen({super.key, required this.groupId});

  @override
  State<BranchComparisonScreen> createState() =>
      _BranchComparisonScreenState();
}

class _BranchComparisonScreenState extends State<BranchComparisonScreen> {
  static const Color _accent = Color(0xFF7C3AED);

  bool _loading = true;
  DateTime? _startDate;
  DateTime? _endDate;

  LinkageContext? _linkage;
  List<BranchPerformance> _rows = [];
  BranchPerformance? _totals;
  double _maxRevenue = 1;

  String get _groupId => widget.groupId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final linkage = await BranchService.getLinkageContext(_groupId, uid);

      final rows = <BranchPerformance>[];
      if (linkage.canConsolidate) {
        final groupsData = await AccountingService.loadConsolidatedData(
          [linkage.mainGroupId, ...linkage.branches.map((b) => b.groupId)],
          start: _startDate,
          end: _endDate,
        );

        // المجموعة الرئيسية أولاً ثم الفروع
        final order = <_OrderedGroup>[
          _OrderedGroup(linkage.mainGroupId, linkage.mainGroupName),
          ...linkage.branches
              .map((b) => _OrderedGroup(b.groupId, b.name)),
        ];

        for (final entry in order) {
          final g = groupsData[entry.id];
          if (g == null || !g.initialized) {
            rows.add(BranchPerformance(
              groupId: entry.id,
              name: entry.name,
              hasAccounting: false,
              totalRevenues: 0,
              totalCost: 0,
              totalExpenses: 0,
              netProfit: 0,
              entriesCount: 0,
            ));
            continue;
          }
          // [إصلاح H1] استبعاد قيود الإقفال وعكسها من تقرير الأداء
          final statement = buildIncomeStatement(
            g.accounts,
            buildCodeTotals(g.entries, excludeClosingEffects: true),
          );
          rows.add(BranchPerformance(
            groupId: entry.id,
            name: entry.name,
            hasAccounting: true,
            totalRevenues: statement.totalRevenues,
            totalCost: statement.totalCost,
            totalExpenses: statement.totalOperating,
            netProfit: statement.netProfit,
            entriesCount: g.entries.length,
          ));
        }

        // الإجماليات الموحدة (على مستوى القيود مجتمعة — وليس جمع الأعمدة فقط)
        final allEntries = <JournalEntryModel>[];
        var entriesCount = 0;
        for (final g in groupsData.values) {
          allEntries.addAll(g.entries);
          entriesCount += g.entries.length;
        }
        final mergedAccounts =
            mergeAccountLists(groupsData.values.map((g) => g.accounts));
        // [إصلاح H1] كذلك في الإجمالي الموحد — استبعاد قيود الإقفال وعكسها
        final consolidated = buildIncomeStatement(
          mergedAccounts,
          buildCodeTotals(allEntries, excludeClosingEffects: true),
        );
        _totals = BranchPerformance(
          groupId: '',
          name: 'الإجمالي الموحد',
          hasAccounting: true,
          totalRevenues: consolidated.totalRevenues,
          totalCost: consolidated.totalCost,
          totalExpenses: consolidated.totalOperating,
          netProfit: consolidated.netProfit,
          entriesCount: entriesCount,
        );
      }

      _maxRevenue = 1;
      for (final r in rows) {
        if (r.totalRevenues > _maxRevenue) _maxRevenue = r.totalRevenues;
      }

      if (!mounted) return;
      setState(() {
        _linkage = linkage;
        _rows = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showError(tr('حدث خطأ في تحميل مقارنة الفروع'));
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart
          ? (_startDate ?? DateTime.now().subtract(const Duration(days: 365)))
          : (_endDate ?? DateTime.now()),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('ar', 'AE'),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
      _load();
    }
  }

  String get _dateRangeLabel {
    final fmt = DateFormat('yyyy/MM/dd');
    final start = _startDate == null ? 'بداية النشاط' : fmt.format(_startDate!);
    final end = _endDate == null ? 'اليوم' : fmt.format(_endDate!);
    return '$start ← $end';
  }

  Future<void> _exportPdf() async {
    if (_rows.isEmpty) {
      _showError(tr('لا توجد بيانات للتصدير.'));
      return;
    }
    final format = NumberFormat('#,##0.00', 'en_US');
    final rows = _rows
        .map((r) => [
              r.name,
              r.hasAccounting ? format.format(r.totalRevenues) : tr('غير مفعّل'),
              r.hasAccounting ? format.format(r.grossProfit) : '—',
              r.hasAccounting ? format.format(r.totalExpenses) : '—',
              r.hasAccounting ? format.format(r.netProfit) : '—',
              '${r.entriesCount}',
            ])
        .toList();

    final t = _totals;
    await generateAccountingTablePdf(
      title: tr('تقرير مقارنة الفروع'),
      subtitle:
          '${_linkage?.mainGroupName ?? ''} ${tr('— الفترة:')} $_dateRangeLabel',
      headers: [
        tr('الفرع / المجموعة'),
        tr('الإيرادات'),
        tr('مجمل الربح'),
        tr('المصروفات'),
        tr('صافي الربح'),
        tr('القيود')
      ],
      rows: rows,
      totalsRow: t == null
          ? []
          : [
              'الإجمالي الموحد',
              format.format(t.totalRevenues),
              format.format(t.grossProfit),
              format.format(t.totalExpenses),
              format.format(t.netProfit),
              '${t.entriesCount}',
            ],
      fileName:
          'مقارنة_الفروع_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
    );
  }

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

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: _accent,
          title:  Text(tr('مقارنة الفروع')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            IconButton(
              tooltip: tr('تصدير PDF'),
              icon: const Icon(Icons.picture_as_pdf_rounded),
              onPressed: _exportPdf,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
            : _linkage == null || !_linkage!.canConsolidate
                ? _buildNoBranches()
                : ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      _buildInfoBanner(),
                      const SizedBox(height: 10),
                      _buildDateBar(),
                      const SizedBox(height: 12),
                      _buildTable(),
                      const SizedBox(height: 12),
                      _buildRevenueBars(),
                    ],
                  ),
      ),
    );
  }

  // ----------------- عناصر الواجهة -----------------

  Widget _buildNoBranches() {
    final linkage = _linkage;
    final isBranchOfOther = linkage != null && linkage.isBranch;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.hub_rounded,
                size: 64, color: Color(0xFF7C3AED)),
            const SizedBox(height: 16),
            Text(
              isBranchOfOther
                  ? '${tr('أنت داخل فرع تابع لمجموعة «')} ${linkage!.mainGroupName}»'
                  : 'لا توجد فروع مرتبطة بهذه المجموعة بعد',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF172033)),
            ),
            const SizedBox(height: 8),
            Text(
              isBranchOfOther
                  ? tr('مقارنة الفروع متاحة من شاشة الحسابات في المجموعة الرئيسية.')
                  : tr('اربط مجموعاتك الأخرى كفروع تابعة لهذه المجموعة لتظهر لك مقارنة موحدة للأداء والقوائم المالية.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 20),
            if (!isBranchOfOther)
              ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        BranchesScreen(groupId: _groupId),
                  ),
                ).then((_) => _load()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.link_rounded),
                label:  Text(tr('ربط الفروع الآن')),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoBanner() {
    final linkage = _linkage!;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFC4B5FD)),
      ),
      child: Row(
        children: [
          const Icon(Icons.insights_rounded,
              color: Color(0xFF7C3AED), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${tr('المقارنة تشمل:')} ${linkage.mainGroupName} (الرئيسية) + ${linkage.branches.length} فرع — $_dateRangeLabel',
              style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF5B21B6),
                  fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickDate(isStart: true),
              icon: const Icon(Icons.calendar_month_rounded, size: 17),
              label: Text(
                _startDate == null
                    ? tr('من تاريخ')
                    : DateFormat('yyyy/MM/dd').format(_startDate!),
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(foregroundColor: _accent),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickDate(isStart: false),
              icon: const Icon(Icons.calendar_month_rounded, size: 17),
              label: Text(
                _endDate == null
                    ? tr('إلى تاريخ')
                    : DateFormat('yyyy/MM/dd').format(_endDate!),
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(foregroundColor: _accent),
            ),
          ),
          if (_startDate != null || _endDate != null) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: tr('مسح الفترة'),
              onPressed: () {
                setState(() {
                  _startDate = null;
                  _endDate = null;
                });
                _load();
              },
              icon: const Icon(Icons.clear_rounded,
                  size: 20, color: Color(0xFFDC2626)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTable() {
    final format = NumberFormat('#,##0.00', 'en_US');
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            color: const Color(0xFFF5F3FF),
            child:  Row(
              children: [
                Expanded(
                    flex: 3,
                    child: Text(tr('الفرع / المجموعة'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 11.5))),
                Expanded(
                    flex: 2,
                    child: Text(tr('الإيرادات'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 11.5))),
                Expanded(
                    flex: 2,
                    child: Text(tr('صافي الربح'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 11.5))),
                Expanded(
                    flex: 2,
                    child: Text(tr('القيود'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 11.5))),
              ],
            ),
          ),
          ..._rows.map((r) => _buildRow(r, format)),
          if (_totals != null) _buildTotalsRow(_totals!, format),
        ],
      ),
    );
  }

  Widget _buildRow(BranchPerformance r, NumberFormat format) {
    final profitable = r.netProfit >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                Icon(
                  r.hasAccounting
                      ? Icons.storefront_rounded
                      : Icons.storefront_outlined,
                  size: 15,
                  color: r.hasAccounting
                      ? const Color(0xFF7C3AED)
                      : Colors.grey.shade400,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              r.hasAccounting ? format.format(r.totalRevenues) : tr('غير مفعّل'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF059669)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              r.hasAccounting ? format.format(r.netProfit) : '—',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: r.hasAccounting
                      ? (profitable ? const Color(0xFF059669) : const Color(0xFFDC2626))
                      : Colors.grey),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${r.entriesCount}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 11.5, color: Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalsRow(BranchPerformance t, NumberFormat format) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: Row(
        children: [
           Expanded(
              flex: 3,
              child: Text(tr('الإجمالي الموحد'),
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 12))),
          Expanded(
            flex: 2,
            child: Text(
              format.format(t.totalRevenues),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF059669)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              format.format(t.netProfit),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: t.netProfit >= 0
                      ? const Color(0xFF059669)
                      : const Color(0xFFDC2626)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${t.entriesCount}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }

  /// أعمدة بصرية: مساهمة كل فرع في إجمالي الإيرادات
  Widget _buildRevenueBars() {
    final format = NumberFormat('#,##0', 'en_US');
    final active = _rows.where((r) => r.hasAccounting).toList();
    if (active.isEmpty) return const SizedBox();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
           Row(
            children: [
              Icon(Icons.bar_chart_rounded,
                  color: Color(0xFF7C3AED), size: 18),
              SizedBox(width: 8),
              Text(tr('مساهمة كل فرع في الإيرادات'),
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Color(0xFF172033))),
            ],
          ),
          const SizedBox(height: 14),
          ...active.map((r) {
            final ratio =
                (r.totalRevenues / _maxRevenue).clamp(0.0, 1.0).toDouble();
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(r.name,
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w600)),
                      Text(format.format(r.totalRevenues),
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B))),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 10,
                      child: Stack(
                        children: [
                          Container(color: const Color(0xFFEDE9FE)),
                          FractionallySizedBox(
                            widthFactor: ratio,
                            child: Container(color: const Color(0xFF7C3AED)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// عنصر ترتيب داخل جدول المقارنة (رئيسية أو فرع)
class _OrderedGroup {
  final String id;
  final String name;

  const _OrderedGroup(this.id, this.name);
}
