import 'package:flutter/material.dart';
import 'package:maintenance/features/accounts/audit_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== شاشة سجل التدقيق ====================
/// [إصلاح خطة 8 — الحوكمة والأمان]
///
/// سجل دائم لكل العمليات المحاسبية الحساسة: تعديل الحسابات، حذف
/// الفواتير غير المرحّلة، إلغاء الفواتير المرحّلة، التسويات، الإقفالات
/// وعكسها، استعادة النسخ الاحتياطية، وحذف القيود/السندات.
///
/// السجل "غير قابل للحذف": قواعد Firestore تمنع update/delete على
/// مجموعة auditLog، وكل حذف قيد يتيم يُسجَّل هو نفسه كحدث تدقيق.
class AuditLogScreen extends StatefulWidget {
  final String groupId;
  const AuditLogScreen({super.key, required this.groupId});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  bool _loading = false;
  List<Map<String, dynamic>> _events = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final events = await AuditService.listAuditEvents(widget.groupId,
          limit: 200);
      if (!mounted) return;
      setState(() {
        _events = events;
        _error = null;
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

  IconData _actionIcon(String action) {
    switch (action) {
      case AuditService.accountAdded:
        return Icons.add_circle_outline_rounded;
      case AuditService.accountRenamed:
      case AuditService.accountToggled:
        return Icons.edit_rounded;
      case AuditService.accountDeleted:
        return Icons.remove_circle_outline_rounded;
      case AuditService.invoiceDeleted:
      case AuditService.invoiceCancelled:
        return Icons.receipt_long_rounded;
      case AuditService.reconciliation:
        return Icons.balance_rounded;
      case AuditService.periodClosed:
        return Icons.lock_clock_rounded;
      case AuditService.closingReversed:
        return Icons.lock_open_rounded;
      case AuditService.backupRestored:
      case AuditService.backupCreated:
        return Icons.backup_rounded;
      case AuditService.entryDeleted:
      case AuditService.voucherDeleted:
        return Icons.delete_outline_rounded;
      case AuditService.storeOrderFulfilled:
        return Icons.storefront_rounded;
      default:
        return Icons.shield_outlined;
    }
  }

  Color _actionColor(String action) {
    switch (action) {
      case AuditService.invoiceCancelled:
      case AuditService.closingReversed:
      case AuditService.backupRestored:
        return const Color(0xFFDC2626);
      case AuditService.periodClosed:
      case AuditService.reconciliation:
        return const Color(0xFFD97706);
      default:
        return const Color(0xFF1D4ED8);
    }
  }

  String _actionLabel(String action) {
    const labels = {
      AuditService.accountAdded: 'إضافة حساب',
      AuditService.accountRenamed: 'تعديل حساب',
      AuditService.accountToggled: 'تغيير حالة حساب',
      AuditService.accountDeleted: 'حذف حساب',
      AuditService.invoiceDeleted: 'حذف فاتورة',
      AuditService.invoiceCancelled: 'إلغاء فاتورة',
      AuditService.reconciliation: 'تسوية',
      AuditService.periodClosed: 'إقفال فترة',
      AuditService.closingReversed: 'عكس إقفال',
      AuditService.backupRestored: 'استعادة نسخة',
      AuditService.backupCreated: 'إنشاء نسخة',
      AuditService.entryDeleted: 'حذف قيد',
      AuditService.voucherDeleted: 'حذف سند',
      AuditService.storeOrderFulfilled: 'تنفيذ طلب متجر',
      'locked_entry_rejected': 'رفض قيد على فترة مقفلة',
    };
    return tr(labels[action] ?? action);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('سجل التدقيق')),
        backgroundColor: const Color(0xFF334155),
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
              : _events.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.shield_outlined,
                              size: 64, color: Colors.grey.shade300),
                          const SizedBox(height: 12),
                          Text(tr('لا توجد أحداث تدقيق بعد'),
                              style: TextStyle(color: Colors.grey.shade600)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _events.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final e = _events[index];
                          final action = (e['action'] ?? '').toString();
                          final at = e['at'];
                          final atLabel = at == null
                              ? ''
                              : (at is DateTime
                                  ? at.toLocal().toString().substring(0, 16)
                                  : at.toString().substring(0, 16));
                          return Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: _actionColor(action)
                                    .withValues(alpha: 0.12),
                                child: Icon(_actionIcon(action),
                                    color: _actionColor(action), size: 22),
                              ),
                              title: Text(
                                _actionLabel(action),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 13.5),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (e['details'] ?? '').toString(),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${(e['performedByName'] ?? '').toString()}'
                                    '${atLabel.isEmpty ? '' : ' — $atLabel'}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                              isThreeLine: true,
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
