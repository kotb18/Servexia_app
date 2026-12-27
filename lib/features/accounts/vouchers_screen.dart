import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_pagination/firebase_pagination.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة السندات: قبض من العملاء، صرف للموردين، وتحويل بين
/// الخزائن والحسابات البنكية — كل سند ينشئ قيده المحاسبي تلقائياً.
class VouchersScreen extends StatefulWidget {
  final String groupId;

  const VouchersScreen({super.key, required this.groupId});

  @override
  State<VouchersScreen> createState() => _VouchersScreenState();
}

class _VouchersScreenState extends State<VouchersScreen> {
  String _filterType = '';

  /// عدّاد لإعادة بناء قائمة الترقيم عند طلب التحديث اليدوي من الزر.
  int _refreshTick = 0;

  /// [تحسين تكلفة Firestore] استعلام السندات للعرض بالترقيم:
  /// 20 سنداً لكل دفعة (تمرير تلقائي عند نهاية القائمة) + فلتر النوع
  /// نُزّل إلى السيرفر بدل تحميل كل السندات ثم فلترتها محلياً —
  /// نفس النتائج تماماً بقراءات أقل بكثير، والتحديث فوري (isLive).
  Query<Map<String, dynamic>> get _vouchersQuery {
    Query<Map<String, dynamic>> query =
        PaymentService.vouchersRef(widget.groupId)
            .orderBy('date', descending: true);
    if (_filterType.isNotEmpty) {
      query = query.where('type', isEqualTo: _filterType);
    }
    return query;
  }

  Future<void> _openNewVoucher() async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NewVoucherSheet(groupId: widget.groupId),
    );
    // [تحسين تكلفة Firestore] لا حاجة لإعادة تحميل يدوية — القائمة
    // تُحدّث تلقائياً عبر البث المباشر للقائمة المترقمة.
  }

  /// [إصلاح 5.2 — تقرير المراجعة الثانية] حذف/إلغاء السند:
  /// السند المرحّل (وله قيد محاسبي) لا يُحذف أبداً — يُلغى بقيد عكسي
  /// موثق (cancelVoucher) بسبب إلزامي. السند غير المرحّل فقط يُحذف.
  Future<void> _delete(VoucherModel voucher) async {
    if (voucher.entryId.isNotEmpty) {
      await _cancel(voucher);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('حذف سند غير مرحّل')),
        content: Text(
            '${tr('سيتم حذف السند غير المرحّل (لا قيد محاسبي له).')}\n${voucher.voucherNumber} — ${voucher.partyName}'),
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
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await PaymentService.deleteVoucher(widget.groupId, voucher.id);
      showAppSnackBar(context, tr('تم حذف السند غير المرحّل.'));
      // [تحسين تكلفة Firestore] التحديث يصل تلقائياً عبر بث القائمة المترقمة.
    } catch (e) {
      showAppSnackBar(context, '${tr('تعذر الحذف:')} $e', error: true);
    }
  }

  /// إلغاء سند مرحّل بقيد عكسي موثق — السجل المالي دائم.
  Future<void> _cancel(VoucherModel voucher) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('إلغاء سند مرحّل')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                '${tr('السندات المرحّلة لا تُحذف (سجل مالي دائم). سيُنشأ قيد عكسي موثق يلغي أثره المالي، ويُوسم السند كملغى مع السبب.')}\n${voucher.voucherNumber} — ${voucher.partyName}'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: tr('سبب الإلغاء (إلزامي)'),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('تراجع')),
          ),
          FilledButton.icon(
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
                    content: Text(tr('يرجى إدخال السبب ليُسجل في سجل التدقيق.'))));
                return;
              }
              Navigator.pop(dialogContext, true);
            },
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(tr('إلغاء بقيد عكسي')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true) return;
    try {
      final user = FirebaseAuth.instance.currentUser;
      await PaymentService.cancelVoucher(
        widget.groupId,
        voucher.id,
        reason: reason,
        cancelledByName: user?.displayName ?? user?.email ?? '',
      );
      showAppSnackBar(context, tr('تم إلغاء السند بقيد عكسي موثق.'));
      // [تحسين تكلفة Firestore] التحديث يصل تلقائياً عبر بث القائمة المترقمة.
    } catch (e) {
      showAppSnackBar(context, '${tr('تعذر الإلغاء:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('سندات القبض والصرف')),
        backgroundColor: const Color(0xFF0F9D91),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: () => setState(() => _refreshTick++),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('تحديث'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewVoucher,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('سند جديد')),
        backgroundColor: const Color(0xFF0F9D91),
        foregroundColor: Colors.white,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    return Column(
      children: [
        // فلاتر النوع
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Wrap(
            spacing: 8,
            children: [
              for (final entry in <String, String>{
                '': tr('الكل'),
                VoucherType.receipt: tr('قبض'),
                VoucherType.payment: tr('صرف'),
                VoucherType.transfer: tr('تحويل'),
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _filterType == entry.key,
                  onSelected: (_) {
                    setState(() => _filterType = entry.key);
                  },
                ),
            ],
          ),
        ),
        // [تحسين تكلفة Firestore] قائمة السندات مترقمة (FirestorePagination):
        // 20 سنداً لكل دفعة مع تمرير تلقائي، بدل ListView بكل السندات.
        Expanded(
          child: FirestorePagination(
            key: ValueKey('$_filterType-$_refreshTick'),
            query: _vouchersQuery,
            limit: 20,
            viewType: ViewType.list,
            isLive: true,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
            initialLoader: const Center(child: CircularProgressIndicator()),
            bottomLoader: const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
            onEmpty: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.receipt_long_rounded,
                      size: 70, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  Text(tr('لا توجد سندات بعد'),
                      style: TextStyle(color: Colors.grey[500])),
                  const SizedBox(height: 4),
                  Text(tr('اضغط "سند جديد" لإنشاء أول سند'),
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey[400])),
                ],
              ),
            ),
            itemBuilder: (context, docs, index) =>
                _buildCard(VoucherModel.fromFirestore(docs[index])),
          ),
        ),
      ],
    );
  }

  Widget _buildCard(VoucherModel v) {
    final isReceipt = v.type == VoucherType.receipt;
    final isTransfer = v.type == VoucherType.transfer;
    final color = isReceipt
        ? const Color(0xFF10B981)
        : isTransfer
            ? const Color(0xFF7C3AED)
            : const Color(0xFFEA580C);
    final icon = isReceipt
        ? Icons.south_west_rounded
        : isTransfer
            ? Icons.swap_horiz_rounded
            : Icons.north_east_rounded;
    final title = isTransfer
        ? '${tr('من')} ${AccCodes.name(v.cashAccountCode)} ${tr('إلى')} ${AccCodes.name(v.counterAccountCode)}'
        : v.partyName.isEmpty
            ? VoucherType.label(v.type)
            : v.partyName;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${v.voucherNumber} • ${formatDateDisplay(v.date)}'
          '${v.installmentNote.isNotEmpty ? ' • ${v.installmentNote}' : ''}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  v.amount.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: color,
                  ),
                ),
                Text(
                  VoucherMethod.label(v.method),
                  style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                ),
              ],
            ),
            IconButton(
              onPressed: () => _delete(v),
              icon: Icon(Icons.delete_outline_rounded,
                  size: 20, color: Colors.grey[400]),
              tooltip: tr('حذف'),
            ),
          ],
        ),
      ),
    );
  }
}

// ====================================================================
//                    نموذج إنشاء سند جديد
// ====================================================================

class _NewVoucherSheet extends StatefulWidget {
  final String groupId;

  const _NewVoucherSheet({required this.groupId});

  @override
  State<_NewVoucherSheet> createState() => _NewVoucherSheetState();
}

class _NewVoucherSheetState extends State<_NewVoucherSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _type = VoucherType.receipt;
  String _partyType = 'customer';
  String _method = VoucherMethod.cash;
  String _cashAccount = AccCodes.cash;
  String _counterAccount = '';
  String? _partyId;
  String _partyName = '';
  bool _saving = false;
  bool _loadingLookups = true;

  // [إصلاح L2 — تقرير المراجعة الثالثة] مفتاح منع التكرار يُولَّد مرة
  // واحدة عند فتح النافذة — كل محاولات الحفظ من هذه النافذة تحمل نفس
  // المفتاح فلا ينشئ النقر المزدوج سندّين، وإعادة المحاولة بعد انقطاع
  // شبكة تُرفض إذا سبق تسجيل السند.
  final String _idempotencyKey =
      '${DateTime.now().microsecondsSinceEpoch}'
      '-${UniqueKey().toString().hashCode.abs()}';

  List<AccountModel> _accounts = [];
  List<PartyOption> _parties = [];

  @override
  void initState() {
    super.initState();
    _loadLookups();
  }

  Future<void> _loadLookups() async {
    try {
      final accounts = await AccountingService.getAllAccounts(widget.groupId);
      final parties = await loadParties(
          widget.groupId, _partyType == 'supplier' ? 'supplier' : 'customer');
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _parties = parties;
        _loadingLookups = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingLookups = false);
      showAppSnackBar(context, '${tr('تعذر تحميل البيانات:')} $e', error: true);
    }
  }

  Future<void> _reloadParties() async {
    setState(() => _loadingLookups = true);
    final parties = await loadParties(
        widget.groupId, _partyType == 'supplier' ? 'supplier' : 'customer');
    if (!mounted) return;
    setState(() {
      _parties = parties;
      _partyId = null;
      _partyName = '';
      _loadingLookups = false;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_type != VoucherType.transfer &&
        _partyType != 'other' &&
        _partyId == null) {
      showAppSnackBar(context, tr('اختر الطرف (عميل/مورد)'), error: true);
      return;
    }
    if (_type == VoucherType.transfer && _counterAccount.isEmpty) {
      showAppSnackBar(context, tr('اختر الحساب المحوَّل إليه'), error: true);
      return;
    }
    if (_type != VoucherType.transfer &&
        _partyType == 'other' &&
        _counterAccount.isEmpty) {
      showAppSnackBar(context, tr('اختر الحساب المقابل'), error: true);
      return;
    }

    setState(() => _saving = true);
    final user = FirebaseAuth.instance.currentUser;
    final userName = user?.displayName ?? user?.email ?? '';
    try {
      await PaymentService.createVoucher(
        widget.groupId,
        type: _type,
        date: DateTime.now(),
        partyName: _type == VoucherType.transfer
            ? ''
            : (_partyName.isEmpty ? tr('عميل نقدي') : _partyName),
        partyId: _partyId ?? '',
        partyType: _type == VoucherType.transfer ? '' : _partyType,
        amount: double.parse(_amountCtrl.text.trim()),
        method: _method,
        cashAccountCode: _cashAccount,
        counterAccountCode: _counterAccount,
        notes: _notesCtrl.text.trim(),
        createdByName: userName,
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(context, '${tr('تعذر حفظ السند:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTransfer = _type == VoucherType.transfer;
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
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // مقبض السحب + العنوان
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
                tr('سند جديد'),
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.bold),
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
                      // نوع السند
                      _buildTypeSelector(),
                      const SizedBox(height: 14),
                      if (!isTransfer) ...[
                        // نوع الطرف
                        _buildPartyTypeSelector(),
                        const SizedBox(height: 12),
                        if (_partyType != 'other')
                          _loadingLookups
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(12),
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              : _buildPartyDropdown(),
                        if (_partyType == 'other') _buildCounterAccountPicker(),
                        const SizedBox(height: 12),
                      ] else ...[
                        // من حساب
                        AccountPickerDropdown(
                          label: tr('من حساب'),
                          value: _cashAccount,
                          accounts: _accounts,
                          onChanged: (v) =>
                              setState(() => _cashAccount = v ?? ''),
                          validator: (v) =>
                              v == null || v.isEmpty ? tr('اختر الحساب') : null,
                        ),
                        const SizedBox(height: 12),
                        // إلى حساب
                        AccountPickerDropdown(
                          label: tr('إلى حساب'),
                          value: _counterAccount,
                          accounts: _accounts,
                          onChanged: (v) =>
                              setState(() => _counterAccount = v ?? ''),
                          validator: (v) => v == null || v.isEmpty
                              ? tr('اختر الحساب المحوَّل إليه')
                              : null,
                        ),
                        const SizedBox(height: 12),
                      ],
                      AmountTextField(
                          label: tr('المبلغ'), controller: _amountCtrl),
                      const SizedBox(height: 14),
                      if (!isTransfer)
                        CashAccountSelector(
                          method: _method,
                          accountCode: _cashAccount,
                          onMethodChanged: (m) => setState(() {
                            _method = m;
                            _cashAccount =
                                m == VoucherMethod.bank ? AccCodes.bank : AccCodes.cash;
                          }),
                          onAccountChanged: (a) =>
                              setState(() => _cashAccount = a),
                        ),
                      const SizedBox(height: 12),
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
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_rounded, size: 20),
                        label: Text(tr('حفظ السند وترحيل القيد')),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0F9D91),
                          padding: const EdgeInsets.symmetric(vertical: 14),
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

  Widget _buildTypeSelector() {
    Widget typeChip(String value, String label, IconData icon) {
      final selected = _type == value;
      return ChoiceChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16,
                color: selected ? Colors.white : Colors.grey[600]),
            const SizedBox(width: 4),
            Text(label),
          ],
        ),
        selected: selected,
        onSelected: (_) => setState(() {
          _type = value;
          if (value == VoucherType.receipt) _partyType = 'customer';
          if (value == VoucherType.payment) _partyType = 'supplier';
        }),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        typeChip(VoucherType.receipt, tr('قبض'), Icons.south_west_rounded),
        typeChip(VoucherType.payment, tr('صرف'), Icons.north_east_rounded),
        typeChip(VoucherType.transfer, tr('تحويل'), Icons.swap_horiz_rounded),
      ],
    );
  }

  Widget _buildPartyTypeSelector() {
    final options = <String, String>{
      'customer': _type == VoucherType.receipt ? tr('عميل') : tr('عميل (رد له)'),
      'supplier': _type == VoucherType.receipt ? tr('مورد (استرداد منه)') : tr('مورد'),
      'other': tr('حساب آخر'),
    };
    return Wrap(
      spacing: 8,
      children: [
        for (final entry in options.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: _partyType == entry.key,
            onSelected: (_) {
              setState(() => _partyType = entry.key);
              if (entry.key != 'other') _reloadParties();
            },
          ),
      ],
    );
  }

  Widget _buildPartyDropdown() {
    return DropdownButtonFormField<String>(
      value: _partyId,
      decoration: InputDecoration(
        labelText: _partyType == 'supplier' ? tr('المورد') : tr('العميل'),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items: _parties
          .map((p) => DropdownMenuItem(
                value: p.id,
                child: Text(p.name, overflow: TextOverflow.ellipsis),
              ))
          .toList(),
      onChanged: (v) {
        final party = _parties.firstWhere((p) => p.id == v);
        setState(() {
          _partyId = v;
          _partyName = party.name;
        });
      },
      validator: (v) => v == null ? tr('اختر الطرف') : null,
    );
  }

  Widget _buildCounterAccountPicker() {
    return AccountPickerDropdown(
      label: tr('الحساب المقابل'),
      value: _counterAccount,
      accounts: _accounts,
      onChanged: (v) => setState(() => _counterAccount = v ?? ''),
      validator: (v) => v == null || v.isEmpty ? tr('اختر الحساب') : null,
    );
  }
}
