import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_pdf.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/branch_service.dart';
import 'package:maintenance/features/accounts/report_models.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة قائمة الدخل (الأرباح والخسائر):
/// - إيرادات النشاط، تكلفة النشاط، مجمل الربح، المصروفات، صافي الربح وهامشه.
/// - تعمل على مستوى الفرع الواحد، أو موحدة (المجموعة الرئيسية + كل فروعها)
///   إذا كان المستخدم مسؤول المجموعة الرئيسية وتوجد فروع مرتبطة.
class IncomeStatementScreen extends StatefulWidget {
  final String groupId;

  const IncomeStatementScreen({super.key, required this.groupId});

  @override
  State<IncomeStatementScreen> createState() => _IncomeStatementScreenState();
}

class _IncomeStatementScreenState extends State<IncomeStatementScreen> {
  static const Color _accent = Color(0xFF059669);

  bool _loading = true;
  bool _consolidated = false; // عرض موحد (رئيسية + فروع)؟
  DateTime? _startDate;
  DateTime? _endDate;

  LinkageContext? _linkage;
  IncomeStatementData? _data;
  String _scopeLabel = '';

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
      // الوضع الموحد مسموح فقط لمسؤول المجموعة الرئيسية وعند وجود فروع
      final canConsolidate = linkage.canConsolidate;

      late IncomeStatementData data;
      String scopeLabel;

      if (_consolidated && canConsolidate) {
        final groupsData = await AccountingService.loadConsolidatedData(
          linkage.consolidatedIds,
          start: _startDate,
          end: _endDate,
        );
        final allEntries = <JournalEntryModel>[];
        for (final g in groupsData.values) {
          allEntries.addAll(g.entries);
        }
        final mergedAccounts =
            mergeAccountLists(groupsData.values.map((g) => g.accounts));
        // [إصلاح H1] استبعاد قيود الإقفال وعكسها من قائمة الدخل —
        // حتى لا تتصفر الفترة التي تشمل يوم الإقفال.
        data = buildIncomeStatement(
          mergedAccounts,
          buildCodeTotals(allEntries, excludeClosingEffects: true),
        );
        scopeLabel =
            'موحد: ${linkage.mainGroupName} + ${linkage.branches.length} فرع';
      } else {
        final accounts = await AccountingService.getAllAccounts(_groupId);
        final entries = await AccountingService.getAllEntries(
          _groupId,
          start: _startDate,
          end: _endDate,
        );
        data = buildIncomeStatement(
          accounts,
          buildCodeTotals(entries, excludeClosingEffects: true),
        );
        scopeLabel = linkage.groupName;
      }

      if (!mounted) return;
      setState(() {
        _linkage = linkage;
        _data = data;
        _scopeLabel = scopeLabel;
        if (!canConsolidate) _consolidated = false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showError(tr('حدث خطأ في تحميل قائمة الدخل'));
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
    final data = _data;
    if (data == null) {
      _showError(tr('لا توجد بيانات للتصدير.'));
      return;
    }
    final format = NumberFormat('#,##0.00', 'en_US');

    final rows = <List<String>>[
      ['الإيرادات', '', ''],
      ...data.revenueRows
          .map((r) => ['   ${r.name}', r.code, format.format(r.amount)]),
      ['إجمالي الإيرادات', '', format.format(data.totalRevenues)],
      ['تكلفة النشاط', '', ''],
      ...data.costRows
          .map((r) => ['   ${r.name}', r.code, format.format(r.amount)]),
      ['إجمالي التكلفة', '', format.format(data.totalCost)],
      ['مجمل الربح', '', format.format(data.grossProfit)],
      ['المصروفات التشغيلية والإدارية', '', ''],
      ...data.operatingRows
          .map((r) => ['   ${r.name}', r.code, format.format(r.amount)]),
      ['إجمالي المصروفات', '', format.format(data.totalOperating)],
    ];

    await generateAccountingTablePdf(
      title: tr('قائمة الدخل (الأرباح والخسائر)'),
      subtitle: '$_scopeLabel — الفترة: $_dateRangeLabel',
      headers: [tr('البيان'), tr('الكود'), tr('المبلغ')],
      rows: rows,
      totalsRow: [
        'صافي الربح',
        '',
        '${format.format(data.netProfit)} (هامش ${data.netMargin.toStringAsFixed(1)}%)'
      ],
      fileName:
          'قائمة_الدخل_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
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
    final format = NumberFormat('#,##0.00', 'en_US');
    final data = _data;

    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: _accent,
          title:  Text(tr('قائمة الدخل')),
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
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  _buildScopeSelector(),
                  const SizedBox(height: 10),
                  _buildDateBar(),
                  const SizedBox(height: 12),
                  if (data == null || (data.revenueRows.isEmpty && data.costRows.isEmpty && data.operatingRows.isEmpty))
                    _buildEmpty()
                  else ...[
                    _buildSectionCard(
                      title: tr('الإيرادات'),
                      icon: Icons.trending_up_rounded,
                      color: const Color(0xFF059669),
                      rows: data.revenueRows,
                      totalLabel: tr('إجمالي الإيرادات'),
                      total: data.totalRevenues,
                      format: format,
                    ),
                    const SizedBox(height: 12),
                    if (data.costRows.isNotEmpty)
                      _buildSectionCard(
                        title: tr('تكلفة النشاط'),
                        icon: Icons.construction_rounded,
                        color: const Color(0xFFD97706),
                        rows: data.costRows,
                        totalLabel: tr('إجمالي التكلفة'),
                        total: data.totalCost,
                        format: format,
                      ),
                    if (data.costRows.isNotEmpty) const SizedBox(height: 12),
                    _buildSummaryTile(
                      label: tr('مجمل الربح'),
                      value: data.grossProfit,
                      color: const Color(0xFF2563EB),
                      format: format,
                    ),
                    const SizedBox(height: 12),
                    if (data.operatingRows.isNotEmpty)
                      _buildSectionCard(
                        title: tr('المصروفات التشغيلية والإدارية'),
                        icon: Icons.payments_rounded,
                        color: const Color(0xFFDC2626),
                        rows: data.operatingRows,
                        totalLabel: tr('إجمالي المصروفات'),
                        total: data.totalOperating,
                        format: format,
                      ),
                    if (data.operatingRows.isNotEmpty)
                      const SizedBox(height: 12),
                    _buildNetProfitCard(data, format),
                  ],
                ],
              ),
      ),
    );
  }

  // ----------------- عناصر الواجهة -----------------

  Widget _buildScopeSelector() {
    final linkage = _linkage;
    if (linkage == null) return const SizedBox();

    if (linkage.canConsolidate) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            const Icon(Icons.hub_rounded, color: Color(0xFF7C3AED), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _consolidated
                    ? '${tr('عرض موحد:')} ${linkage.mainGroupName} + ${linkage.branches.length} فرع'
                    : 'عرض هذا الفرع فقط: ${linkage.groupName}',
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            ChoiceChip(
              label:  Text(tr('هذا الفرع'), style: TextStyle(fontSize: 11)),
              selected: !_consolidated,
              onSelected: (_) {
                setState(() => _consolidated = false);
                _load();
              },
              selectedColor: const Color(0xFFD1FAE5),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label:  Text(tr('موحد'), style: TextStyle(fontSize: 11)),
              selected: _consolidated,
              onSelected: (_) {
                setState(() => _consolidated = true);
                _load();
              },
              selectedColor: const Color(0xFFEDE9FE),
            ),
          ],
        ),
      );
    }

    // فرع تابع: توضيح أن الموحد متاح من المجموعة الرئيسية
    if (linkage.isBranch) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF93C5FD)),
        ),
        child: Row(
          children: [
            const Icon(Icons.account_tree_rounded,
                color: Color(0xFF2563EB), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${tr('هذا فرع تابع لمجموعة «')} ${linkage.mainGroupName}» — القوائم الموحدة متاحة من شاشة الحسابات بالمجموعة الرئيسية.',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF1E40AF)),
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox();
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
              icon:
                  const Icon(Icons.calendar_month_rounded, size: 17),
              label: Text(
                _startDate == null
                    ? tr('من تاريخ')
                    : DateFormat('yyyy/MM/dd').format(_startDate!),
                style: const TextStyle(fontSize: 12),
              ),
              style:
                  OutlinedButton.styleFrom(foregroundColor: _accent),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickDate(isStart: false),
              icon:
                  const Icon(Icons.calendar_month_rounded, size: 17),
              label: Text(
                _endDate == null
                    ? tr('إلى تاريخ')
                    : DateFormat('yyyy/MM/dd').format(_endDate!),
                style: const TextStyle(fontSize: 12),
              ),
              style:
                  OutlinedButton.styleFrom(foregroundColor: _accent),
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

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(Icons.assessment_rounded,
              size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(tr('لا توجد حركة إيرادات أو مصروفات في الفترة المحددة'),
              style:
                  TextStyle(color: Colors.grey.shade600, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Color color,
    required List<StatementRow> rows,
    required String totalLabel,
    required double total,
    required NumberFormat format,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: color)),
                ),
              ],
            ),
          ),
          ...rows.map((row) => Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                decoration: const BoxDecoration(
                    border:
                        Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(tr(row.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(row.code,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF94A3B8))),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        format.format(row.amount),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 6,
                  child: Text(totalLabel,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12.5)),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    format.format(total),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTile({
    required String label,
    required double value,
    required Color color,
    required NumberFormat format,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.functions_rounded, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          Text(
            format.format(value),
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildNetProfitCard(IncomeStatementData data, NumberFormat format) {
    final profitable = data.netProfit >= 0;
    final color = profitable ? const Color(0xFF059669) : const Color(0xFFDC2626);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.12),
            color.withValues(alpha: 0.04),
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                profitable
                    ? Icons.emoji_events_rounded
                    : Icons.trending_down_rounded,
                color: color,
                size: 26,
              ),
              const SizedBox(width: 10),
               Expanded(
                child: Text(
                  tr('صافي الربح (الخسارة)'),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            format.format(data.netProfit),
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            data.totalRevenues > 0
                ? '${tr('هامش صافي الربح:')} ${data.netMargin.toStringAsFixed(1)}%'
                : 'لا توجد إيرادات في الفترة',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }
}
