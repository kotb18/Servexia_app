import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_pdf.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// دفتر الأستاذ — حركة حساب معين بالتفصيل مع الرصيد الجاري وتصدير PDF.
class LedgerScreen extends StatefulWidget {
  final String groupId;

  const LedgerScreen({super.key, required this.groupId});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  AccountModel? _selectedAccount;
  List<AccountModel> _leafAccounts = [];
  bool _loading = true;
  bool _loadingRows = false;
  DateTime? _startDate;
  DateTime? _endDate;
  double _openingBalance = 0;
  double _totalDebit = 0;
  double _totalCredit = 0;
  List<LedgerRow> _rows = [];

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await AccountingService.getAllAccounts(widget.groupId);
      if (!mounted) return;
      setState(() {
        _leafAccounts = accounts.where((a) => a.isLeaf).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _loadLedger() async {
    if (_selectedAccount == null) return;
    setState(() => _loadingRows = true);
    try {
      final allEntries =
          await AccountingService.getAllEntries(widget.groupId);
      final code = _selectedAccount!.code;
      final isDebitNature = _selectedAccount!.isDebitNature;

      // الرصيد الافتتاحي: كل الحركة قبل تاريخ البداية
      double opening = 0;
      final rows = <LedgerRow>[];

      for (final entry in allEntries) {
        for (final line in entry.lines) {
          if (line.code != code) continue;
          final movement =
              isDebitNature ? line.debit - line.credit : line.credit - line.debit;
          final inRange = (_startDate == null ||
                  !entry.date.isBefore(
                      DateTime(_startDate!.year, _startDate!.month, _startDate!.day))) &&
              (_endDate == null ||
                  !entry.date.isAfter(DateTime(
                      _endDate!.year, _endDate!.month, _endDate!.day, 23, 59, 59)));
          if (inRange) {
            rows.add(LedgerRow(
              date: entry.date,
              description: tr(entry.description),
              debit: line.debit,
              credit: line.credit,
            ));
          } else if (_startDate != null &&
              entry.date.isBefore(DateTime(
                  _startDate!.year, _startDate!.month, _startDate!.day))) {
            opening += movement;
          }
        }
      }

      double totalDebit = 0;
      double totalCredit = 0;
      for (final row in rows) {
        totalDebit += row.debit;
        totalCredit += row.credit;
      }

      if (!mounted) return;
      setState(() {
        _openingBalance = AccountingService.round2(opening);
        _totalDebit = AccountingService.round2(totalDebit);
        _totalCredit = AccountingService.round2(totalCredit);
        _rows = rows;
        _loadingRows = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingRows = false);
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
      _loadLedger();
    }
  }

  String get _dateRangeLabel {
    final fmt = DateFormat('yyyy/MM/dd');
    final start = _startDate == null ? 'البداية' : fmt.format(_startDate!);
    final end = _endDate == null ? 'اليوم' : fmt.format(_endDate!);
    return '$start ← $end';
  }

  Future<void> _exportPdf() async {
    if (_selectedAccount == null || _rows.isEmpty) {
      _showError(tr('لا توجد بيانات للتصدير.'));
      return;
    }
    final format = NumberFormat('#,##0.00', 'en_US');
    double running = _openingBalance;
    final rowsData = _rows.map((row) {
      running = AccountingService.round2(running +
          (_selectedAccount!.isDebitNature
              ? row.debit - row.credit
              : row.credit - row.debit));
      return [
        DateFormat('yyyy/MM/dd').format(row.date),
        tr(row.description),
        row.debit > 0 ? format.format(row.debit) : '—',
        row.credit > 0 ? format.format(row.credit) : '—',
        format.format(running),
      ];
    }).toList();

    await generateAccountingTablePdf(
      title: '${tr('دفتر الأستاذ —')} ${_selectedAccount!.name}',
      subtitle: '${tr('الكود:')} ${_selectedAccount!.code} | الفترة: $_dateRangeLabel | '
          'رصيد ما قبل الفترة: ${format.format(_openingBalance)}',
      headers: [tr('التاريخ'), tr('البيان'), tr('مدين'), tr('دائن'), tr('الرصيد')],
      rows: rowsData,
      totalsRow: [
        'الإجمالي',
        '',
        format.format(_totalDebit),
        format.format(_totalCredit),
        format.format(running),
      ],
      fileName:
          'دفتر_أستاذ_${_selectedAccount!.code}_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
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
    double running = _openingBalance;

    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF7C3AED),
          title:  Text(tr('دفتر الأستاذ')),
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
                  // اختيار الحساب
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        InkWell(
                          onTap: _pickAccount,
                          borderRadius: BorderRadius.circular(12),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: tr('اختر الحساب'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              suffixIcon: const Icon(
                                  Icons.account_tree_rounded,
                                  size: 20),
                            ),
                            child: Text(
                              _selectedAccount == null
                                  ? tr('اضغط لاختيار حساب')
                                  : '${_selectedAccount!.code} — ${_selectedAccount!.name}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _selectedAccount == null
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF172033),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _pickDate(isStart: true),
                                icon: const Icon(Icons.calendar_month_rounded,
                                    size: 17),
                                label: Text(
                                  _startDate == null
                                      ? tr('من تاريخ')
                                      : DateFormat('yyyy/MM/dd')
                                          .format(_startDate!),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF7C3AED),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _pickDate(isStart: false),
                                icon: const Icon(Icons.calendar_month_rounded,
                                    size: 17),
                                label: Text(
                                  _endDate == null
                                      ? tr('إلى تاريخ')
                                      : DateFormat('yyyy/MM/dd')
                                          .format(_endDate!),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF7C3AED),
                                ),
                              ),
                            ),
                            if (_startDate != null || _endDate != null) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: tr('مسح الفلترة'),
                                onPressed: () {
                                  setState(() {
                                    _startDate = null;
                                    _endDate = null;
                                  });
                                  _loadLedger();
                                },
                                icon: const Icon(Icons.clear_rounded,
                                    size: 20, color: Color(0xFFDC2626)),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_selectedAccount != null) ...[
                    if (_loadingRows)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                            child:
                                CircularProgressIndicator(strokeWidth: 3)),
                      )
                    else if (_rows.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(30),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border:
                              Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.menu_book_rounded,
                                size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 10),
                            Text(
                              tr('لا توجد حركة على هذا الحساب'),
                              style: TextStyle(
                                  color: Colors.grey.shade600, fontSize: 14),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      _buildSummaryCards(format),
                      const SizedBox(height: 12),
                      _buildTable(format, running),
                    ],
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildSummaryCards(NumberFormat format) {
    final net = AccountingService.round2(
        _selectedAccount!.isDebitNature
            ? _openingBalance + _totalDebit - _totalCredit
            : _openingBalance + _totalCredit - _totalDebit);
    return Row(
      children: [
        Expanded(
          child: _summaryCard(tr('رصيد ما قبل الفترة'), format.format(_openingBalance),
              const Color(0xFF64748B)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _summaryCard(tr('إجمالي حركة الفترة'),
              format.format(_totalDebit + _totalCredit), const Color(0xFF7C3AED)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _summaryCard(tr('الرصيد الحالي'), format.format(net),
              net >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626)),
        ),
      ],
    );
  }

  Widget _summaryCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTable(NumberFormat format, double running) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F3FF),
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Text(
              '${tr('حركة حساب:')} ${_selectedAccount!.name} ($_dateRangeLabel)',
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF6D28D9)),
            ),
          ),
          // رأس الجدول
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            color: const Color(0xFFF1F5F9),
            child:  Row(
              children: [
                Expanded(
                    flex: 2,
                    child: Text(tr('التاريخ'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(
                    flex: 4,
                    child: Text(tr('البيان'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(
                    flex: 2,
                    child: Text(tr('مدين'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(
                    flex: 2,
                    child: Text(tr('دائن'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
                Expanded(
                    flex: 2,
                    child: Text(tr('الرصيد'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
              ],
            ),
          ),
          // صف الرصيد الافتتاحي
          if (_openingBalance != 0)
            Container(
              padding:
                  const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
              decoration: const BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: Color(0xFFF1F5F9)))),
              child: Row(
                children: [
                   Expanded(
                      flex: 10,
                      child: Text(tr('رصيد ما قبل الفترة'),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B)))),
                  Expanded(
                    flex: 2,
                    child: Text(
                      format.format(_openingBalance),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ..._rows.map((row) {
            running = AccountingService.round2(running +
                (_selectedAccount!.isDebitNature
                    ? row.debit - row.credit
                    : row.credit - row.debit));
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
              decoration: const BoxDecoration(
                  border:
                      Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(DateFormat('yyyy/MM/dd').format(row.date),
                        style: const TextStyle(fontSize: 11.5)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(
                      tr(row.description),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      row.debit > 0 ? format.format(row.debit) : '—',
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
                      row.credit > 0 ? format.format(row.credit) : '—',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFDC2626)),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      format.format(running),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          }),
          // صف الإجمالي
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
                    child: Text(tr('إجمالي حركة الفترة'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5))),
                Expanded(
                  flex: 2,
                  child: Text(
                    format.format(_totalDebit),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF059669)),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    format.format(_totalCredit),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFDC2626)),
                  ),
                ),
                const Expanded(flex: 2, child: SizedBox()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAccount() async {
    final result = await showModalBottomSheet<AccountModel>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (context, scrollController) =>
            ListView.builder(
          controller: scrollController,
          itemCount: _leafAccounts.length,
          itemBuilder: (context, index) {
            final account = _leafAccounts[index];
            return ListTile(
              dense: true,
              title: Text(tr(account.name),
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: Text(account.typeLabel,
                  style: const TextStyle(fontSize: 11)),
              leading: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  account.code,
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF7C3AED)),
                ),
              ),
              onTap: () => Navigator.pop(sheetContext, account),
            );
          },
        ),
      ),
    );
    if (result != null) {
      setState(() => _selectedAccount = result);
      _loadLedger();
    }
  }
}
