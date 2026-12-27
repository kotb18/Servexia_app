import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// شاشة متابعة الأقساط: عرض أقساط العملاء المستحقة (فواتير البيع بالتقسيط)
/// وأقساط/دفعات الموردين المستحقة (فواتير الشراء الآجلة) مع تحصيل أي دفعة
/// بضغطة واحدة: تُنشئ سند قبض/صرف وقيدها فتنخفض مديونية الطرف فوراً.
class InstallmentsScreen extends StatefulWidget {
  final String groupId;

  const InstallmentsScreen({super.key, required this.groupId});

  @override
  State<InstallmentsScreen> createState() => _InstallmentsScreenState();
}

class _InstallmentsScreenState extends State<InstallmentsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _loading = true;
  String? _error;

  /// فواتير البيع بالتقسيط التي بها أقساط غير مدفوعة
  List<_InvoiceWithDues> _customerDues = [];
  /// فواتير الشراء الآجلة/التقسيط التي بها أقساط غير مدفوعة
  List<_InvoiceWithDues> _supplierDues = [];

  double _totalCustomerDue = 0;
  double _totalSupplierDue = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // [تحسين تكلفة Firestore] فلترة النوع على السيرفر (whereIn:
      // بيع/شراء) بدل تحميل كل الفواتير ثم تجاهل غير بيع/شراء محلياً
      // — نفس النتائج تماماً لأن الحلقة كانت تتجاهل الأنواع الأخرى
      // أصلاً، مع قراءات أقل بكثير.
      final snap = await FirebaseFirestore.instance
          .collection('invoices')
          .doc(widget.groupId)
          .collection('items')
          .where('type', whereIn: const ['بيع', 'شراء'])
          .get();

      final customers = <_InvoiceWithDues>[];
      final suppliers = <_InvoiceWithDues>[];
      double totalCustomer = 0;
      double totalSupplier = 0;

      for (final doc in snap.docs) {
        final data = doc.data();
        final type = (data['type'] ?? '').toString();
        if (type != 'بيع' && type != 'شراء') continue;
        final rawInstallments =
            (data['installments'] as List<dynamic>? ?? []);
        if (rawInstallments.isEmpty) continue;

        // الأقساط غير المدفوعة فقط
        final dues = <_DueInstallment>[];
        for (final raw in rawInstallments) {
          if (raw is! Map) continue;
          final status = (raw['status'] ?? '').toString();
          if (status == 'تم') continue;
          final value = ((raw['value'] as num?)?.toDouble() ?? 0);
          if (value <= 0) continue;
          final dateStr = (raw['date'] ?? '').toString();
          final date = DateTime.tryParse(dateStr) ?? DateTime.now();
          final isOverdue = date.isBefore(DateTime.now()) || status == 'متأخر';
          dues.add(_DueInstallment(
            number: (raw['number'] as num?)?.toInt() ?? 0,
            value: value,
            date: date,
            overdue: isOverdue,
          ));
        }
        if (dues.isEmpty) continue;

        final customer =
            (data['customer'] as Map<String, dynamic>?)?['name'] ?? '';
        final partyName = customer.toString().isEmpty
            ? tr('عميل نقدي')
            : customer.toString();
        final invoice = _InvoiceWithDues(
          invoiceId: doc.id,
          invoiceNumber: (data['invoiceNumber'] ?? '').toString(),
          type: type,
          partyName: partyName,
          total: ((data['finalTotal'] as num?)?.toDouble() ??
                  (data['baseTotal'] as num?)?.toDouble() ??
                  0),
          dues: dues,
        );
        final dueSum = dues.fold<double>(0, (s, d) => s + d.value);
        if (type == 'بيع') {
          customers.add(invoice);
          totalCustomer += dueSum;
        } else {
          suppliers.add(invoice);
          totalSupplier += dueSum;
        }
      }

      // الأقدم استحقاقاً أولاً
      customers.sort((a, b) => a.nextDue.compareTo(b.nextDue));
      suppliers.sort((a, b) => a.nextDue.compareTo(b.nextDue));

      if (!mounted) return;
      setState(() {
        _customerDues = customers;
        _supplierDues = suppliers;
        _totalCustomerDue = totalCustomer;
        _totalSupplierDue = totalSupplier;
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

  Future<void> _collect(_InvoiceWithDues invoice, _DueInstallment due) async {
    final isPurchase = invoice.type == 'شراء';
    final title = isPurchase ? tr('سداد دفعة لمورد') : tr('تحصيل دفعة من عميل');
    final method = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _CollectSheet(
        title: title,
        partyName: invoice.partyName,
        amount: due.value,
        installmentNote:
            '${trParams('قسط {n}', {'n': '${due.number}'})} — ${invoice.invoiceNumber}',
      ),
    );
    if (method == null) return;
    try {
      final user = FirebaseAuth.instance.currentUser;
      await PaymentService.collectInstallment(
        widget.groupId,
        invoiceId: invoice.invoiceId,
        installmentNumber: due.number,
        amount: due.value,
        method: method,
        cashAccountCode:
            method == VoucherMethod.bank ? AccCodes.bank : AccCodes.cash,
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        isPurchase
            ? tr('تم تسجيل سداد الدفعة وقيدها بنجاح.')
            : tr('تم تسجيل تحصيل الدفعة وقيدها بنجاح.'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, '${tr('تعذر تسجيل الدفعة:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('أقساط العملاء والموردين')),
        backgroundColor: const Color(0xFF0891B2),
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: tr('مستحق على العملاء')),
            Tab(text: tr('مستحق للموردين')),
          ],
        ),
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
              ? Center(child: Column(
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
                ))
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildList(_customerDues, _totalCustomerDue, false),
                    _buildList(_supplierDues, _totalSupplierDue, true),
                  ],
                ),
    );
  }

  Widget _buildList(
      List<_InvoiceWithDues> invoices, double total, bool isSupplier) {
    if (invoices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.task_alt_rounded, size: 70, color: Colors.grey[300]),
            const SizedBox(height: 12),
            Text(tr('لا توجد أقساط مستحقة'),
                style: TextStyle(color: Colors.grey[500])),
          ],
        ),
      );
    }
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (isSupplier ? const Color(0xFFEA580C) : const Color(0xFF0891B2))
                .withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (isSupplier ? const Color(0xFFEA580C) : const Color(0xFF0891B2))
                  .withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSupplier ? Icons.storefront_rounded : Icons.person_rounded,
                color: isSupplier ? const Color(0xFFEA580C) : const Color(0xFF0891B2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isSupplier
                      ? tr('إجمالي المستحق للموردين')
                      : tr('إجمالي المستحق على العملاء'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                total.toStringAsFixed(2),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color:
                      isSupplier ? const Color(0xFFEA580C) : const Color(0xFF0891B2),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
            itemCount: invoices.length,
            itemBuilder: (_, i) =>
                _buildInvoiceCard(invoices[i], isSupplier),
          ),
        ),
      ],
    );
  }

  Widget _buildInvoiceCard(_InvoiceWithDues invoice, bool isSupplier) {
    final color = isSupplier ? const Color(0xFFEA580C) : const Color(0xFF0891B2);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        children: [
          // رأس الفاتورة
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(
                    isSupplier ? Icons.storefront_rounded : Icons.person_rounded,
                    size: 18,
                    color: color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(invoice.partyName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Text(
                        '${invoice.invoiceNumber} • ${tr('إجمالي الفاتورة')}: ${invoice.total.toStringAsFixed(2)}',
                        style:
                            TextStyle(fontSize: 11, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${invoice.remainingDue.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // الأقساط المستحقة
          for (final due in invoice.dues)
            ListTile(
              dense: true,
              leading: due.overdue
                  ? const Icon(Icons.warning_rounded,
                      color: Color(0xFFEF4444), size: 20)
                  : const Icon(Icons.schedule_rounded,
                      color: Color(0xFFF59E0B), size: 20),
              title: Text(
                trParams('قسط {n}', {'n': '${due.number}'}),
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                '${tr('استحقاق')}: ${formatDateDisplay(due.date)}'
                '${due.overdue ? ' • ${tr('متأخر')}' : ''}',
                style: TextStyle(
                    fontSize: 11,
                    color: due.overdue
                        ? const Color(0xFFEF4444)
                        : Colors.grey[500]),
              ),
              trailing: FilledButton.tonal(
                onPressed: () => _collect(invoice, due),
                style: FilledButton.styleFrom(
                  backgroundColor: color.withValues(alpha: 0.12),
                  foregroundColor: color,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                ),
                child: Text(
                  isSupplier ? tr('سداد') : tr('تحصيل'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// نافذة اختيار وسيلة التحصيل/السداد
class _CollectSheet extends StatefulWidget {
  final String title;
  final String partyName;
  final double amount;
  final String installmentNote;

  const _CollectSheet({
    required this.title,
    required this.partyName,
    required this.amount,
    required this.installmentNote,
  });

  @override
  State<_CollectSheet> createState() => _CollectSheetState();
}

class _CollectSheetState extends State<_CollectSheet> {
  String _method = VoucherMethod.cash;
  bool _saving = false;

  Future<void> _confirm() async {
    setState(() => _saving = true);
    try {
      // محاكاة تأخير بسيط ثم إرجاع الوسيلة للشاشة الأم لتنفيذ العملية
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      Navigator.pop(context, _method);
    } catch (e) {
   // [إصلاح L4] لم يُبتلع الفشل بصمت — يُسجل على الأقل
   AppLog.e('silent catch in installments_screen.dart', e);
 }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(
              '${widget.partyName} • ${widget.installmentNote}',
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
            const SizedBox(height: 14),
            InfoTile(
              label: tr('قيمة الدفعة'),
              value: widget.amount.toStringAsFixed(2),
              color: const Color(0xFF0891B2),
            ),
            const SizedBox(height: 16),
            Text(tr('وسيلة الاستلام/الدفع'),
                style: TextStyle(fontSize: 13, color: Colors.grey[700])),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(tr('نقداً بالصندوق')),
                  selected: _method == VoucherMethod.cash,
                  onSelected: (_) =>
                      setState(() => _method = VoucherMethod.cash),
                ),
                ChoiceChip(
                  label: Text(tr('تحويل بنكي')),
                  selected: _method == VoucherMethod.bank,
                  onSelected: (_) =>
                      setState(() => _method = VoucherMethod.bank),
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _saving ? null : _confirm,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded, size: 20),
              label: Text(tr('تأكيد وترحيل القيد')),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0891B2),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('سيتم إنشاء سند وقيود تلقائية: نقدي/بنكي مقابل حساب الطرف'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }
}

/// فاتورة بها أقساط مستحقة
class _InvoiceWithDues {
  final String invoiceId;
  final String invoiceNumber;
  final String type;
  final String partyName;
  final double total;
  final List<_DueInstallment> dues;

  _InvoiceWithDues({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.type,
    required this.partyName,
    required this.total,
    required this.dues,
  });

  double get remainingDue =>
      AccountingService.round2(dues.fold<double>(0, (s, d) => s + d.value));

  DateTime get nextDue =>
      dues.map((d) => d.date).reduce((a, b) => a.isBefore(b) ? a : b);
}

/// قسط مستحق
class _DueInstallment {
  final int number;
  final double value;
  final DateTime date;
  final bool overdue;

  _DueInstallment({
    required this.number,
    required this.value,
    required this.date,
    required this.overdue,
  });
}
