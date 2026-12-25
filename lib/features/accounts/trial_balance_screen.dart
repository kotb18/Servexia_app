import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_pdf.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ميزان المراجعة — أرصدة كل الحسابات في فترة محددة مع التحقق من التوازن وتصدير PDF.
class TrialBalanceScreen extends StatefulWidget {
  final String groupId;

  const TrialBalanceScreen({super.key, required this.groupId});

  @override
  State<TrialBalanceScreen> createState() => _TrialBalanceScreenState();
}

class _TrialBalanceScreenState extends State<TrialBalanceScreen> {
  bool _loading = true;
  bool _showZeroAccounts = false;
  DateTime? _startDate;
  DateTime? _endDate;
  List<TrialBalanceRow> _rows = [];
  List<AccountModel> _accounts = [];
  double _grandDebit = 0;
  double _grandCredit = 0;

  @override
  void initState() {
    super.initState();
    _loadTrialBalance();
  }

  Future<void> _loadTrialBalance() async {
    setState(() => _loading = true);
    try {
      final accounts =
          await AccountingService.getAllAccounts(widget.groupId);

      // [إصلاح M7 — تقرير المراجعة الثالثة] المجاميع تُقرأ من مستندات
      // الأشهر (استعلام واحد) بدل جلب كل القيود إلى الجهاز وتجميعها —
      // مع رجوع آمن تلقائي إلى القيود عند غياب المجاميع.
      final Map<String, Map<String, double>> totalsByCode;
      if (_startDate == null && _endDate == null) {
        totalsByCode = await MonthlyTotalsService.allAccountTotals(
          widget.groupId,
        );
      } else {
        totalsByCode = await MonthlyTotalsService.allAccountTotals(
          widget.groupId,
          from: _startDate,
          to: _endDate,
        );
      }

      final accountNames = <String, String>{};
      for (final account in accounts) {
        accountNames[account.code] = account.name;
      }

      final rows = <TrialBalanceRow>[];
      double grandDebit = 0;
      double grandCredit = 0;

      for (final account in accounts.where((a) => a.isLeaf)) {
        final totals = totalsByCode[account.code];
        final debit = AccountingService.round2(totals?['debit'] ?? 0);
        final credit = AccountingService.round2(totals?['credit'] ?? 0);
        if (!_showZeroAccounts && debit == 0 && credit == 0) continue;
        rows.add(TrialBalanceRow(
          code: account.code,
          name: tr(account.name),
          totalDebit: debit,
          totalCredit: credit,
        ));
        grandDebit += debit;
        grandCredit += credit;
      }

      // حسابات ظهرت في القيود لكنها غير موجودة في الدليل (حماية)
      for (final code in totalsByCode.keys) {
        if (!accountNames.containsKey(code)) {
          final totals = totalsByCode[code]!;
          rows.add(TrialBalanceRow(
            code: code,
            name: 'حساب غير معرف',
            totalDebit: AccountingService.round2(totals['debit'] ?? 0),
            totalCredit: AccountingService.round2(totals['credit'] ?? 0),
          ));
        }
      }

      rows.sort((a, b) => a.code.compareTo(b.code));

      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _rows = rows;
        _grandDebit = AccountingService.round2(grandDebit);
        _grandCredit = AccountingService.round2(grandCredit);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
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
      _loadTrialBalance();
    }
  }

  String get _dateRangeLabel {
    final fmt = DateFormat('yyyy/MM/dd');
    final start = _startDate == null ? 'البداية' : fmt.format(_startDate!);
    final end = _endDate == null ? 'اليوم' : fmt.format(_endDate!);
    return '$start ← $end';
  }

  /// [إصلاح N3 — تقرير v3 Update] هل الفترة المختارة جزئية (تواريخ داخل
  /// الشهور وليس حدود شهور كاملة)؟ المجاميع الشهرية لا تحصر يوماً داخل
  /// شهر، فتُحسب الفترة الجزئية من القيود مباشرة — أرقام مطابقة للفترة
  /// المطلوبة (كانت تعرض شهوراً كاملة فيضلل القارئ).
  bool get _isPartialMonthRange =>
      !MonthlyTotalsService.isWholeMonthRange(_startDate, _endDate);

  Future<void> _exportPdf() async {
    if (_rows.isEmpty) {
      _showError(tr('لا توجد بيانات للتصدير.'));
      return;
    }
    final format = NumberFormat('#,##0.00', 'en_US');
    await generateAccountingTablePdf(
      title: tr('ميزان المراجعة'),
      subtitle: '${tr('الفترة:')} $_dateRangeLabel',
      headers: [tr('الكود'), tr('اسم الحساب'), tr('مدين'), tr('دائن'), tr('الرصيد')],
      rows: _rows
          .map((row) => [
                row.code,
                row.name,
                row.totalDebit > 0 ? format.format(row.totalDebit) : '—',
                row.totalCredit > 0 ? format.format(row.totalCredit) : '—',
                format.format(row.balance.abs()),
              ])
          .toList(),
      totalsRow: [
        '',
        'الإجمالي',
        format.format(_grandDebit),
        format.format(_grandCredit),
        (_grandDebit - _grandCredit).abs() < 0.009
            ? 'متوازن'
            : 'فرق: ${format.format((_grandDebit - _grandCredit).abs())}',
      ],
      fileName:
          'ميزان_المراجعة_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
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
    final isBalanced = (_grandDebit - _grandCredit).abs() < 0.009;

    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFFEA580C),
          title:  Text(tr('ميزان المراجعة')),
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
                  // شريط الفترة
                  Container(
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
                                foregroundColor: const Color(0xFFEA580C)),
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
                                foregroundColor: const Color(0xFFEA580C)),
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
                              _loadTrialBalance();
                            },
                            icon: const Icon(Icons.clear_rounded,
                                size: 20, color: Color(0xFFDC2626)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // [إصلاح N3] تنبيه الفترة الجزئية: الأرقام تُحسب من
                  // القيود مباشرة لتطابق التواريخ المختارة بالضبط
                  if (_isPartialMonthRange)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded,
                              size: 16, color: Color(0xFFB45309)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr('الفترة لا تبدأ وتنتهي بحدود شهر كامل — تُحسب الأرقام من القيود مباشرة لتطابق التواريخ المختارة بالضبط.'),
                              style: const TextStyle(
                                  fontSize: 10.5, color: Color(0xFF92400E)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // مؤشر التوازن
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isBalanced
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isBalanced
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isBalanced
                              ? Icons.verified_rounded
                              : Icons.warning_rounded,
                          color: isBalanced
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isBalanced
                                ? tr('الميزان متوازن — إجمالي المدين = إجمالي الدائن')
                                : '${tr('الميزان غير متوازن — فرق:')} ${format.format((_grandDebit - _grandCredit).abs())}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: isBalanced
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                        Switch(
                          value: _showZeroAccounts,
                          activeColor: const Color(0xFFEA580C),
                          onChanged: (v) {
                            setState(() => _showZeroAccounts = v);
                            _loadTrialBalance();
                          },
                        ),
                         Text(tr('بدون حركة'),
                            style: TextStyle(
                                fontSize: 11.5, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_rows.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(30),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.balance_rounded,
                              size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 10),
                          Text(tr('لا توجد حركة محاسبية في الفترة المحددة'),
                              style: TextStyle(
                                  color: Colors.grey.shade600, fontSize: 14)),
                        ],
                      ),
                    )
                  else ...[
                    _buildTable(format),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildTable(NumberFormat format) {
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
            color: const Color(0xFFFFF7ED),
            child: Row(
              children: [
                 Expanded(
                    flex: 2,
                    child: Text(tr('الكود'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
                 Expanded(
                    flex: 4,
                    child: Text(tr('اسم الحساب'),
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
          ..._rows.map((row) {
            final accountType = _accounts
                .where((a) => a.code == row.code)
                .firstOrNull
                ?.type;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
              decoration: const BoxDecoration(
                  border:
                      Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(row.code,
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(
                      '${row.name}${accountType != null ? ' (${AccountType.label(accountType)})' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      row.totalDebit > 0 ? format.format(row.totalDebit) : '—',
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
                      row.totalCredit > 0
                          ? format.format(row.totalCredit)
                          : '—',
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
                      format.format(row.balance.abs()),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          }),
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
                    child: Text(tr('الإجمالي'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5))),
                Expanded(
                  flex: 2,
                  child: Text(
                    format.format(_grandDebit),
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
                    format.format(_grandCredit),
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
}
