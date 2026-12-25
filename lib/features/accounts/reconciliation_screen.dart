import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة تسوية الصندوق والبنوك:
/// مقارنة الرصيد الدفتري (من القيود) بالرصيد الفعلي المعدود،
/// وإنشاء قيد تسوية آلي للعجز (مصروف) أو الزيادة (إيراد).
class ReconciliationScreen extends StatefulWidget {
  final String groupId;

  const ReconciliationScreen({super.key, required this.groupId});

  @override
  State<ReconciliationScreen> createState() => _ReconciliationScreenState();
}

class _ReconciliationScreenState extends State<ReconciliationScreen> {
  final _actualCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _accountCode = AccCodes.cash;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, double>? _balance;

  @override
  void initState() {
    super.initState();
    _loadBalance();
  }

  Future<void> _loadBalance() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final balance =
          await PaymentService.accountBalance(widget.groupId, _accountCode);
      if (!mounted) return;
      setState(() {
        _balance = balance;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final actual = double.tryParse(_actualCtrl.text.trim());
    if (actual == null) {
      showAppSnackBar(context, tr('أدخل الرصيد الفعلي المعدود'), error: true);
      return;
    }
    final recorded = _balance?['balance'] ?? 0.0;
    final diff = AccountingService.round2(actual - recorded);
    if (diff.abs() < 0.009) {
      showAppSnackBar(
          context, tr('لا يوجد فرق بين الرصيد الدفتري والفعلي.'));
      return;
    }
    final isShort = diff < 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('تأكيد قيد التسوية')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${tr('الحساب')}: ${AccCodes.name(_accountCode)}'),
            const SizedBox(height: 6),
            Text('${tr('الرصيد الدفتري')}: ${recorded.toStringAsFixed(2)}'),
            Text('${tr('الرصيد الفعلي')}: ${actual.toStringAsFixed(2)}'),
            const SizedBox(height: 10),
            Text(
              isShort
                  ? '${tr('عجز')}: ${(-diff).toStringAsFixed(2)} → ${tr('سيُقيَّد مصروفاً')}'
                  : '${tr('زيادة')}: ${diff.toStringAsFixed(2)} → ${tr('ستُقيَّد إيراداً آخر')}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isShort ? const Color(0xFFDC2626) : const Color(0xFF059669),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('إلغاء'))),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(tr('إنشاء القيد'))),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _saving = true);
    final user = FirebaseAuth.instance.currentUser;
    try {
      await PaymentService.createReconciliation(
        widget.groupId,
        accountCode: _accountCode,
        actualBalance: actual,
        notes: _notesCtrl.text.trim(),
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _actualCtrl.clear();
        _notesCtrl.clear();
      });
      showAppSnackBar(context, tr('تم إنشاء قيد التسوية بنجاح.'));
      await _loadBalance();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(context, '${tr('تعذر إنشاء القيد:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recorded = _balance?['balance'] ?? 0.0;
    final actual = double.tryParse(_actualCtrl.text.trim());
    final diff = (actual == null) ? null : actual - recorded;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('تسوية الصندوق والبنوك')),
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          size: 60, color: Color(0xFFDC2626)),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: _loadBalance,
                          child: Text(tr('إعادة المحاولة'))),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // اختيار الحساب
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('اختر الحساب المراد تسويته'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                children: [
                                  ChoiceChip(
                                    label: Text(
                                        '${AccCodes.cash} — ${AccCodes.name(AccCodes.cash)}'),
                                    selected: _accountCode == AccCodes.cash,
                                    onSelected: (_) {
                                      setState(
                                          () => _accountCode = AccCodes.cash);
                                      _loadBalance();
                                    },
                                  ),
                                  ChoiceChip(
                                    label: Text(
                                        '${AccCodes.bank} — ${AccCodes.name(AccCodes.bank)}'),
                                    selected: _accountCode == AccCodes.bank,
                                    onSelected: (_) {
                                      setState(
                                          () => _accountCode = AccCodes.bank);
                                      _loadBalance();
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // الرصيد الدفتري
                      InfoTile(
                        label: tr('الرصيد الدفتري (من القيود)'),
                        value: recorded.toStringAsFixed(2),
                        color: const Color(0xFF2563EB),
                      ),
                      const SizedBox(height: 14),
                      // الرصيد الفعلي
                      TextFormField(
                        controller: _actualCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: tr('الرصيد الفعلي (الجرد/كشف البنك)'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 14),
                      // الفرق
                      if (diff != null && diff.abs() >= 0.009)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: (diff < 0
                                    ? const Color(0xFFDC2626)
                                    : const Color(0xFF059669))
                                .withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: (diff < 0
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF059669))
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                diff < 0
                                    ? Icons.trending_down_rounded
                                    : Icons.trending_up_rounded,
                                color: diff < 0
                                    ? const Color(0xFFDC2626)
                                    : const Color(0xFF059669),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  diff < 0
                                      ? '${tr('عجز')}: ${(-diff).toStringAsFixed(2)} — ${tr('سيُقيَّد مصروفاً عمومياً')}'
                                      : '${tr('زيادة')}: ${diff.toStringAsFixed(2)} — ${tr('ستُقيَّد إيراداً آخر')}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _notesCtrl,
                        decoration: InputDecoration(
                          labelText: tr('ملاحظات (اختياري)'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _saving ? null : _submit,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.balance_rounded, size: 20),
                        label: Text(tr('إنشاء قيد التسوية')),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
