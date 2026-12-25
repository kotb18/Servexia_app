import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة إدارة الشيكات:
/// - تسجيل شيك وارد من عميل أو صادر لمورد مع قيد تلقائي.
/// - تتبع الحالات: باليد ← مودع بالبنك ← محصّل / مرتد / ملغى
///   مع قيود تحصيل وارتداد صحيحة.
class ChecksScreen extends StatefulWidget {
  final String groupId;

  const ChecksScreen({super.key, required this.groupId});

  @override
  State<ChecksScreen> createState() => _ChecksScreenState();
}

class _ChecksScreenState extends State<ChecksScreen> {
  bool _loading = true;
  String? _error;
  List<CheckModel> _checks = [];
  String _filterStatus = '';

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
      final checks = await PaymentService.listChecks(
        widget.groupId,
        status: _filterStatus.isEmpty ? null : _filterStatus,
      );
      if (!mounted) return;
      setState(() {
        _checks = checks;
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

  Future<void> _openNewCheck() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NewCheckSheet(groupId: widget.groupId),
    );
    if (created == true) await _load();
  }

  Future<void> _changeStatus(CheckModel check, String newStatus) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      await PaymentService.updateCheckStatus(
        widget.groupId,
        check.id,
        newStatus,
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        '${tr('تم تحديث حالة الشيك إلى')}: ${CheckStatus.label(newStatus)}',
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, '${tr('تعذر تحديث الحالة:')} $e', error: true);
    }
  }

  Future<void> _showStatusMenu(CheckModel check) async {
    final actions = <_StatusAction>[
      if (check.status == CheckStatus.pending)
        _StatusAction(
          CheckStatus.deposited,
          tr('إيداع بالبنك'),
          Icons.account_balance_rounded,
        ),
      if (check.status == CheckStatus.pending ||
          check.status == CheckStatus.deposited) ...[
        _StatusAction(
          CheckStatus.collected,
          tr('تحصيل'),
          Icons.check_circle_rounded,
        ),
        _StatusAction(CheckStatus.bounced, tr('ارتداد'), Icons.error_rounded),
        _StatusAction(CheckStatus.cancelled, tr('إلغاء'), Icons.cancel_rounded),
      ],
    ];
    if (actions.isEmpty) return;

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${tr('شيك رقم')} ${check.checkNumber} — ${check.partyName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              for (final a in actions)
                ListTile(
                  leading: Icon(
                    a.icon,
                    color: a.status == CheckStatus.collected
                        ? const Color(0xFF10B981)
                        : a.status == CheckStatus.bounced
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF2563EB),
                  ),
                  title: Text(a.label),
                  onTap: () => Navigator.pop(context, a.status),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null) {
      await _changeStatus(check, selected);
    }
  }

  Future<void> _delete(CheckModel check) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('حذف الشيك')),
        content: Text(
          '${tr('سيتم حذف الشيك وعكس قيد استلامه.')}\n${check.checkNumber} — ${check.partyName}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(tr('حذف')),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await PaymentService.deleteCheck(widget.groupId, check.id);
      showAppSnackBar(context, tr('تم حذف الشيك وعكس قيده.'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, '${tr('تعذر الحذف:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('إدارة الشيكات')),
        backgroundColor: const Color(0xFF7C3AED),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('تحديث'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewCheck,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('شيك جديد')),
        backgroundColor: const Color(0xFF7C3AED),
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 60,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _load,
                    child: Text(tr('إعادة المحاولة')),
                  ),
                ],
              ),
            )
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Wrap(
            spacing: 8,
            children: [
              for (final entry in <String, String>{
                '': tr('الكل'),
                CheckStatus.pending: tr('باليد'),
                CheckStatus.deposited: tr('مودع بالبنك'),
                CheckStatus.collected: tr('محصّل'),
                CheckStatus.bounced: tr('مرتد'),
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _filterStatus == entry.key,
                  onSelected: (_) {
                    setState(() => _filterStatus = entry.key);
                    _load();
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: _checks.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.receipt_rounded,
                        size: 70,
                        color: Colors.grey[300],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr('لا توجد شيكات بعد'),
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                  itemCount: _checks.length,
                  itemBuilder: (_, i) => _buildCard(_checks[i]),
                ),
        ),
      ],
    );
  }

  Widget _buildCard(CheckModel c) {
    final isReceived = c.direction == CheckDirection.received;
    final color = _statusColor(c.status);
    final duePassed =
        c.dueDate.isBefore(DateTime.now()) && c.status == CheckStatus.pending;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: duePassed ? const Color(0xFFEF4444) : Colors.grey[200]!,
          width: duePassed ? 1.4 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor:
              (isReceived ? const Color(0xFF10B981) : const Color(0xFFEA580C))
                  .withValues(alpha: 0.12),
          child: Icon(
            isReceived ? Icons.south_west_rounded : Icons.north_east_rounded,
            size: 20,
            color: isReceived
                ? const Color(0xFF10B981)
                : const Color(0xFFEA580C),
          ),
        ),
        title: Text(
          '${CheckDirection.label(c.direction)} • ${c.checkNumber}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
        ),
        subtitle: Text(
          '${c.partyName}\n${tr('استحقاق')}: ${formatDateDisplay(c.dueDate)}'
          '${c.bankName.isNotEmpty ? ' • ${c.bankName}' : ''}',
          style: const TextStyle(fontSize: 11.5),
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  c.amount.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: color,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    CheckStatus.label(c.status),
                    style: TextStyle(fontSize: 10, color: color),
                  ),
                ),
              ],
            ),
            if (c.status == CheckStatus.pending ||
                c.status == CheckStatus.deposited)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'status') _showStatusMenu(c);
                  if (v == 'delete') _delete(c);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'status',
                    child: Row(
                      children: [
                        const Icon(Icons.swap_vert_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(tr('تغيير الحالة')),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 8),
                        Text(tr('حذف')),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
        onTap: () => _showStatusMenu(c),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case CheckStatus.collected:
        return const Color(0xFF10B981);
      case CheckStatus.bounced:
        return const Color(0xFFEF4444);
      case CheckStatus.deposited:
        return const Color(0xFF2563EB);
      case CheckStatus.cancelled:
        return Colors.grey;
      default:
        return const Color(0xFFF59E0B);
    }
  }
}

class _StatusAction {
  final String status;
  final String label;
  final IconData icon;
  const _StatusAction(this.status, this.label, this.icon);
}

// ====================================================================
//                    نموذج تسجيل شيك جديد
// ====================================================================

class _NewCheckSheet extends StatefulWidget {
  final String groupId;

  const _NewCheckSheet({required this.groupId});

  @override
  State<_NewCheckSheet> createState() => _NewCheckSheetState();
}

class _NewCheckSheetState extends State<_NewCheckSheet> {
  final _formKey = GlobalKey<FormState>();
  final _numberCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _bankCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _direction = CheckDirection.received;
  String? _partyId;
  String _partyName = '';
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  bool _saving = false;
  bool _loadingParties = true;
  List<PartyOption> _parties = [];

  @override
  void initState() {
    super.initState();
    _loadParties();
  }

  Future<void> _loadParties() async {
    try {
      final parties = await loadParties(
        widget.groupId,
        _direction == CheckDirection.issued ? 'supplier' : 'customer',
      );
      if (!mounted) return;
      setState(() {
        _parties = parties;
        _partyId = null;
        _partyName = '';
        _loadingParties = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingParties = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_partyId == null) {
      showAppSnackBar(
        context,
        _direction == CheckDirection.issued
            ? tr('اختر المورد')
            : tr('اختر العميل'),
        error: true,
      );
      return;
    }
    setState(() => _saving = true);
    final user = FirebaseAuth.instance.currentUser;
    try {
      await PaymentService.recordCheck(
        widget.groupId,
        direction: _direction,
        checkNumber: _numberCtrl.text.trim(),
        partyName: _partyName,
        partyId: _partyId ?? '',
        amount: double.parse(_amountCtrl.text.trim()),
        dueDate: _dueDate,
        bankName: _bankCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(context, '${tr('تعذر حفظ الشيك:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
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
              child: Text(
                tr('تسجيل شيك جديد'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // الاتجاه
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(tr('شيك وارد من عميل')),
                            selected: _direction == CheckDirection.received,
                            onSelected: (_) {
                              setState(
                                () => _direction = CheckDirection.received,
                              );
                              _loadParties();
                            },
                          ),
                          ChoiceChip(
                            label: Text(tr('شيك صادر لمورد')),
                            selected: _direction == CheckDirection.issued,
                            onSelected: (_) {
                              setState(
                                () => _direction = CheckDirection.issued,
                              );
                              _loadParties();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _numberCtrl,
                        decoration: InputDecoration(
                          labelText: tr('رقم الشيك'),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? tr('أدخل رقم الشيك')
                            : null,
                      ),
                      const SizedBox(height: 12),
                      _loadingParties
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          : DropdownButtonFormField<String>(
                              value: _partyId,
                              decoration: InputDecoration(
                                labelText: _direction == CheckDirection.issued
                                    ? tr('المورد')
                                    : tr('العميل'),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: _parties
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p.id,
                                      child: Text(
                                        p.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                final party = _parties.firstWhere(
                                  (p) => p.id == v,
                                );
                                setState(() {
                                  _partyId = v;
                                  _partyName = party.name;
                                });
                              },
                              validator: (v) =>
                                  v == null ? tr('اختر الطرف') : null,
                            ),
                      const SizedBox(height: 12),
                      AmountTextField(
                        label: tr('قيمة الشيك'),
                        controller: _amountCtrl,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _bankCtrl,
                        decoration: InputDecoration(
                          labelText: tr('البنك المسحوب عليه (اختياري)'),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(12),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: tr('تاريخ الاستحقاق'),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            suffixIcon: const Icon(
                              Icons.calendar_month_rounded,
                              size: 20,
                            ),
                          ),
                          child: Text(formatDateDisplay(_dueDate)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _notesCtrl,
                        decoration: InputDecoration(
                          labelText: tr('ملاحظات (اختياري)'),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        maxLines: 2,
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
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 20),
                        label: Text(tr('حفظ الشيك وترحيل القيد')),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF7C3AED),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _direction == CheckDirection.received
                            ? tr('القيد: مدين شيكات تحت التحصيل — دائن العملاء')
                            : tr(
                                'القيد: مدين الموردون — دائن شيكات مستحقة الدفع',
                              ),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: Colors.grey[500]),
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
