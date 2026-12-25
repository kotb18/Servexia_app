import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة المصروفات والإيرادات المتكررة:
/// تعريف قيود دورية (إيجار شهري، رواتب، إيرادات عقار...) تُرحَّل
/// تلقائياً في مواعيدها بزر "تشغيل المستحق الآن".
class RecurringScreen extends StatefulWidget {
  final String groupId;

  const RecurringScreen({super.key, required this.groupId});

  @override
  State<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends State<RecurringScreen> {
  bool _loading = true;
  String? _error;
  List<RecurringEntryModel> _items = [];
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await PaymentService.listRecurring(widget.groupId);
      if (!mounted) return;
      setState(() {
        _items = items;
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

  Future<void> _runDue() async {
    setState(() => _running = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      final count = await PaymentService.runDueRecurring(
        widget.groupId,
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      setState(() => _running = false);
      showAppSnackBar(
        context,
        count > 0
            ? trParams('تم ترحيل {n} قيداً متكرراً.', {'n': '$count'})
            : tr('لا توجد قيود متكررة مستحقة الآن.'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _running = false);
      showAppSnackBar(context, '${tr('تعذر التشغيل:')} $e', error: true);
    }
  }

  Future<void> _openNew() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NewRecurringSheet(groupId: widget.groupId),
    );
    if (created == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('المصروفات والإيرادات المتكررة')),
        backgroundColor: const Color(0xFF059669),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('تحديث'),
          ),
        ],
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
                          onPressed: _load, child: Text(tr('إعادة المحاولة'))),
                    ],
                  ),
                )
              : _buildBody(),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.extended(
            heroTag: 'run_due',
            onPressed: _running ? null : _runDue,
            icon: _running
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.play_arrow_rounded),
            label: Text(tr('تشغيل المستحق')),
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'new_recurring',
            onPressed: _openNew,
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('قيد متكرر جديد')),
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.autorenew_rounded, size: 70, color: Colors.grey[300]),
            const SizedBox(height: 12),
            Text(tr('لا توجد قيود متكررة بعد'),
                style: TextStyle(color: Colors.grey[500])),
            const SizedBox(height: 4),
            Text(tr('أضف الإيجار الشهري أو الرواتب لتُرحَّل تلقائياً'),
                style: TextStyle(fontSize: 12, color: Colors.grey[400])),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 160),
      itemCount: _items.length,
      itemBuilder: (_, i) => _buildCard(_items[i]),
    );
  }

  Widget _buildCard(RecurringEntryModel r) {
    final isDue = r.active && r.nextDate.isBefore(DateTime.now());
    final color = r.active
        ? (isDue ? const Color(0xFFEA580C) : const Color(0xFF059669))
        : Colors.grey;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDue ? const Color(0xFFEA580C) : Colors.grey[200]!,
        ),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(
            r.active
                ? Icons.autorenew_rounded
                : Icons.pause_circle_outline_rounded,
            color: color,
          ),
        ),
        title: Text(r.name,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(
          '${RecurringFrequency.label(r.frequency)} • ${r.amount.toStringAsFixed(2)}\n'
          '${tr('المدين')}: ${r.debitCode} — ${tr('الدائن')}: ${r.creditCode}\n'
          '${tr('التنفيذ القادم')}: ${formatDateDisplay(r.nextDate)}'
          '${isDue ? ' • ${tr('مستحق!')}' : ''}',
          style: const TextStyle(fontSize: 11),
        ),
        isThreeLine: true,
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'toggle') {
              await PaymentService.toggleRecurring(
                  widget.groupId, r.id, !r.active);
              _load();
            } else if (v == 'delete') {
              // [إصلاح 5.2 — تقرير المراجعة الثانية] لا حذف لقيد متكرر
              // نُفّذ سابقاً — أوقفه بدلاً من حذفه (تاريخه في قيوده).
              if (r.lastRunAt != null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(
                      'لا يمكن حذف قيداً متكرراً نُفّذ سابقاً (تاريخه محفوظ). أوقفه بزر الإيقاف بدلاً من الحذف.')),
                  backgroundColor: Colors.red.shade600,
                  behavior: SnackBarBehavior.floating,
                ));
                return;
              }
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text(tr('حذف القيد المتكرر')),
                  content: Text(tr(
                      'سيُحذف هذا القيد المتكرر (لم يُنفّذ أبداً — لا قيود مرتبطة به). هل أنت متأكد؟')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: Text(tr('إلغاء'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: Text(tr('حذف'))),
                  ],
                ),
              );
              if (confirmed == true) {
                try {
                  await PaymentService.deleteRecurring(widget.groupId, r.id);
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(trParams('خطأ: {p1}', {'p1': e})),
                    backgroundColor: Colors.red.shade600,
                    behavior: SnackBarBehavior.floating,
                  ));
                }
                _load();
              }
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'toggle',
              child: Row(children: [
                Icon(
                  r.active
                      ? Icons.pause_circle_outline_rounded
                      : Icons.play_circle_outline_rounded,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(r.active ? tr('إيقاف') : tr('تنشيط')),
              ]),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Row(children: [
                const Icon(Icons.delete_outline_rounded,
                    size: 18, color: Color(0xFFDC2626)),
                const SizedBox(width: 8),
                Text(tr('حذف')),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewRecurringSheet extends StatefulWidget {
  final String groupId;

  const _NewRecurringSheet({required this.groupId});

  @override
  State<_NewRecurringSheet> createState() => _NewRecurringSheetState();
}

class _NewRecurringSheetState extends State<_NewRecurringSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _frequency = RecurringFrequency.monthly;
  String _debitCode = '';
  String _creditCode = AccCodes.cash;
  DateTime _nextDate = DateTime.now().add(const Duration(days: 30));
  bool _saving = false;
  bool _loading = true;
  List<AccountModel> _accounts = [];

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
        _accounts = accounts;
        if (_debitCode.isEmpty) {
          _debitCode = accounts
                  .firstWhere(
                    (a) => a.code == AccCodes.generalExpense,
                    orElse: () => accounts.first,
                  )
                  .code;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _nextDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final user = FirebaseAuth.instance.currentUser;
    try {
      await PaymentService.createRecurring(
        widget.groupId,
        name: _nameCtrl.text.trim(),
        frequency: _frequency,
        nextDate: _nextDate,
        amount: double.parse(_amountCtrl.text.trim()),
        debitCode: _debitCode,
        creditCode: _creditCode,
        description: _descCtrl.text.trim(),
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(context, '${tr('تعذر الحفظ:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(tr('قيد متكرر جديد'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _nameCtrl,
                              decoration: InputDecoration(
                                labelText: tr('الاسم (مثال: إيجار المحل الشهري)'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? tr('أدخل الاسم')
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final entry in <String, String>{
                                  RecurringFrequency.daily: tr('يومي'),
                                  RecurringFrequency.weekly: tr('أسبوعي'),
                                  RecurringFrequency.monthly: tr('شهري'),
                                  RecurringFrequency.yearly: tr('سنوي'),
                                }.entries)
                                  ChoiceChip(
                                    label: Text(entry.value),
                                    selected: _frequency == entry.key,
                                    onSelected: (_) => setState(
                                        () => _frequency = entry.key),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            AmountTextField(
                                label: tr('المبلغ'), controller: _amountCtrl),
                            const SizedBox(height: 12),
                            AccountPickerDropdown(
                              label: tr('الحساب المدين (مصروف/أصل)'),
                              value: _debitCode,
                              accounts: _accounts,
                              onChanged: (v) =>
                                  setState(() => _debitCode = v ?? ''),
                              validator: (v) => v == null || v.isEmpty
                                  ? tr('اختر الحساب المدين')
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            AccountPickerDropdown(
                              label: tr('الحساب الدائن (صندوق/بنك/خصوم)'),
                              value: _creditCode,
                              accounts: _accounts,
                              onChanged: (v) =>
                                  setState(() => _creditCode = v ?? ''),
                              validator: (v) => v == null || v.isEmpty
                                  ? tr('اختر الحساب الدائن')
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: _pickDate,
                              borderRadius: BorderRadius.circular(12),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: tr('أول تنفيذ'),
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  suffixIcon: const Icon(
                                      Icons.calendar_month_rounded,
                                      size: 20),
                                ),
                                child: Text(formatDateDisplay(_nextDate)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _descCtrl,
                              decoration: InputDecoration(
                                labelText: tr('وصف القيد (اختياري)'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white),
                                    )
                                  : const Icon(Icons.check_rounded, size: 20),
                              label: Text(tr('حفظ')),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
