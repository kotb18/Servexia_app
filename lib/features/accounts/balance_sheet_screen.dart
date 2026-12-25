import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_pdf.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/branch_service.dart';
import 'package:maintenance/features/accounts/report_models.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة الميزانية العمومية (قائمة المركز المالي):
/// - الأصول = الخصوم + حقوق الملكية (مع صافي الربح التراكمي غير المقفل).
/// - تُبنى دائماً من بداية النشاط حتى تاريخ محدد (وليست لفترة).
/// - تعمل على مستوى الفرع أو موحدة (رئيسية + فروع) لمسؤول المجموعة الرئيسية.
class BalanceSheetScreen extends StatefulWidget {
  final String groupId;

  const BalanceSheetScreen({super.key, required this.groupId});

  @override
  State<BalanceSheetScreen> createState() => _BalanceSheetScreenState();
}

class _BalanceSheetScreenState extends State<BalanceSheetScreen> {
  static const Color _accent = Color(0xFF1D4ED8);

  bool _loading = true;
  bool _consolidated = false;
  DateTime? _asOfDate;

  LinkageContext? _linkage;
  BalanceSheetData? _data;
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
      final canConsolidate = linkage.canConsolidate;

      late BalanceSheetData data;
      String scopeLabel;

      if (_consolidated && canConsolidate) {
        final groupsData = await AccountingService.loadConsolidatedData(
          linkage.consolidatedIds,
          end: _asOfDate,
        );
        final allEntries = <JournalEntryModel>[];
        for (final g in groupsData.values) {
          allEntries.addAll(g.entries);
        }
        final mergedAccounts =
            mergeAccountLists(groupsData.values.map((g) => g.accounts));
        data = buildBalanceSheet(mergedAccounts, buildCodeTotals(allEntries));
        scopeLabel =
            'موحد: ${linkage.mainGroupName} + ${linkage.branches.length} فرع';
      } else {
        final accounts = await AccountingService.getAllAccounts(_groupId);
        final entries = await AccountingService.getAllEntries(
          _groupId,
          end: _asOfDate,
        );
        data = buildBalanceSheet(accounts, buildCodeTotals(entries));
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
      _showError(tr('حدث خطأ في تحميل الميزانية العمومية'));
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _asOfDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('ar', 'AE'),
    );
    if (picked != null) {
      setState(() => _asOfDate = picked);
      _load();
    }
  }

  String get _asOfLabel => _asOfDate == null
      ? 'حتى اليوم'
      : 'حتى ${DateFormat('yyyy/MM/dd').format(_asOfDate!)}';

  Future<void> _exportPdf() async {
    final data = _data;
    if (data == null) {
      _showError(tr('لا توجد بيانات للتصدير.'));
      return;
    }
    final format = NumberFormat('#,##0.00', 'en_US');

    final rows = <List<String>>[
      ['الأصول', '', ''],
      ...data.assetRows
          .map((r) => ['   ${r.name}', r.code, format.format(r.amount)]),
      ['إجمالي الأصول', '', format.format(data.totalAssets)],
      ['الخصوم', '', ''],
      ...data.liabilityRows
          .map((r) => ['   ${r.name}', r.code, format.format(r.amount)]),
      ['إجمالي الخصوم', '', format.format(data.totalLiabilities)],
      ['حقوق الملكية', '', ''],
      ...data.equityRows
          .map((r) => ['   ${r.name}', r.code, format.format(r.amount)]),
      [
        '   صافي الربح التراكمي (غير مقفل)',
        '',
        format.format(data.accumulatedProfit)
      ],
      [
        'إجمالي الخصوم وحقوق الملكية',
        '',
        format.format(data.totalLiabilities + data.totalEquityWithProfit)
      ],
    ];

    await generateAccountingTablePdf(
      title: tr('الميزانية العمومية (المركز المالي)'),
      subtitle: '$_scopeLabel — $_asOfLabel',
      headers: [tr('البيان'), tr('الكود'), tr('المبلغ')],
      rows: rows,
      totalsRow: [
        'فرق التوازن',
        '',
        data.isBalanced
            ? tr('متوازنة')
            : 'فرق: ${format.format(data.difference)}'
      ],
      fileName:
          'الميزانية_العمومية_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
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
          title:  Text(tr('الميزانية العمومية')),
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
                  if (data == null ||
                      (data.assetRows.isEmpty &&
                          data.liabilityRows.isEmpty &&
                          data.equityRows.isEmpty))
                    _buildEmpty()
                  else ...[
                    _buildSectionCard(
                      title: tr('الأصول'),
                      icon: Icons.account_balance_wallet_rounded,
                      color: const Color(0xFF1D4ED8),
                      rows: data.assetRows,
                      totalLabel: tr('إجمالي الأصول'),
                      total: data.totalAssets,
                      format: format,
                    ),
                    const SizedBox(height: 12),
                    _buildSectionCard(
                      title: tr('الخصوم'),
                      icon: Icons.credit_card_rounded,
                      color: const Color(0xFFDC2626),
                      rows: data.liabilityRows,
                      totalLabel: tr('إجمالي الخصوم'),
                      total: data.totalLiabilities,
                      format: format,
                    ),
                    const SizedBox(height: 12),
                    _buildEquityCard(data, format),
                    const SizedBox(height: 12),
                    _buildBalanceCheckCard(data, format),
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
              selectedColor: const Color(0xFFDBEAFE),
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
                '${tr('هذا فرع تابع لمجموعة «')} ${linkage.mainGroupName}» — الميزانية الموحدة متاحة من شاشة الحسابات بالمجموعة الرئيسية.',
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
              onPressed: _pickDate,
              icon: const Icon(Icons.event_available_rounded, size: 17),
              label: Text(
                _asOfLabel,
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(foregroundColor: _accent),
            ),
          ),
          if (_asOfDate != null) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: tr('كل الفترات'),
              onPressed: () {
                setState(() => _asOfDate = null);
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
          Icon(Icons.balance_rounded, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(tr('لا توجد أرصدة لعرضها حتى التاريخ المحدد'),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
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
                              fontSize: 11, color: Color(0xFF94A3B8))),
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

  Widget _buildEquityCard(BalanceSheetData data, NumberFormat format) {
    final rows = [
      ...data.equityRows,
      StatementRow(
          code: '—',
          name: 'صافي الربح التراكمي (غير مقفل)',
          amount: data.accumulatedProfit),
    ];
    return _buildSectionCard(
      title: tr('حقوق الملكية'),
      icon: Icons.savings_rounded,
      color: const Color(0xFF7C3AED),
      rows: rows,
      totalLabel: tr('إجمالي حقوق الملكية'),
      total: data.totalEquityWithProfit,
      format: format,
    );
  }

  Widget _buildBalanceCheckCard(BalanceSheetData data, NumberFormat format) {
    final balanced = data.isBalanced;
    final color =
        balanced ? const Color(0xFF059669) : const Color(0xFFDC2626);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: balanced ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                balanced ? Icons.verified_rounded : Icons.warning_rounded,
                color: color,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  balanced
                      ? tr('الميزانية متوازنة: الأصول = الخصوم + حقوق الملكية')
                      : '${tr('فرق في التوازن:')} ${format.format(data.difference)} — راجع قيود اليومية',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: balanced ? const Color(0xFF059669) : const Color(0xFFDC2626),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                       Text(tr('إجمالي الأصول'),
                          style: TextStyle(
                              fontSize: 11, color: Color(0xFF64748B))),
                      const SizedBox(height: 4),
                      Text(
                        format.format(data.totalAssets),
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1D4ED8)),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.drag_handle_rounded,
                    color: Color(0xFF94A3B8)),
                Expanded(
                  child: Column(
                    children: [
                       Text(tr('الخصوم + حقوق الملكية'),
                          style: TextStyle(
                              fontSize: 11, color: Color(0xFF64748B))),
                      const SizedBox(height: 4),
                      Text(
                        format.format(
                            data.totalLiabilities + data.totalEquityWithProfit),
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF7C3AED)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
