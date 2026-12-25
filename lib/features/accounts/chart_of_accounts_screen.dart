import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة دليل الحسابات — عرض شجري هرمي مع إضافة وتعديل وإيقاف الحسابات.
class ChartOfAccountsScreen extends StatefulWidget {
  final String groupId;

  const ChartOfAccountsScreen({super.key, required this.groupId});

  @override
  State<ChartOfAccountsScreen> createState() => _ChartOfAccountsScreenState();
}

class _ChartOfAccountsScreenState extends State<ChartOfAccountsScreen> {
  final Map<String, bool> _expanded = {};
  final Map<String, double> _balances = {};
  bool _loadingBalances = true;

  @override
  void initState() {
    super.initState();
    _loadBalances();
  }

  Future<void> _loadBalances() async {
    try {
      final entries = await AccountingService.getAllEntries(widget.groupId);
      final balances = <String, double>{};
      for (final entry in entries) {
        for (final line in entry.lines) {
          balances[line.code] =
              AccountingService.round2((balances[line.code] ?? 0) +
                  line.debit -
                  line.credit);
        }
      }
      if (!mounted) return;
      setState(() {
        _balances
          ..clear()
          ..addAll(balances);
        _loadingBalances = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingBalances = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF1E88E5),
          title:  Text(tr('دليل الحسابات')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showAddAccountDialog,
          backgroundColor: const Color(0xFF1E88E5),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded),
          label:  Text(tr('حساب جديد')),
        ),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AccountingService.accountsRef(widget.groupId)
              .orderBy('code')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _buildError(tr('حدث خطأ في تحميل دليل الحسابات'));
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(strokeWidth: 3));
            }
            final accounts = snapshot.data?.docs
                    .map((d) => AccountModel.fromFirestore(d))
                    .toList() ??
                [];
            if (accounts.isEmpty) {
              return _buildError(tr('لا يوجد دليل حسابات بعد'));
            }
            final roots = accounts
                .where((a) => a.parentCode.isEmpty)
                .toList()
              ..sort((a, b) => a.code.compareTo(b.code));
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: roots.length,
              itemBuilder: (context, index) =>
                  _buildAccountTile(roots[index], accounts, 0),
            );
          },
        ),
      ),
    );
  }

  Widget _buildError(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded,
              size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(message,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 15)),
        ],
      ),
    );
  }

  Widget _buildAccountTile(
      AccountModel account, List<AccountModel> allAccounts, int level) {
    final children = allAccounts
        .where((a) => a.parentCode == account.code)
        .toList()
      ..sort((a, b) => a.code.compareTo(b.code));
    final hasChildren = children.isNotEmpty;
    final expanded = _expanded[account.code] ?? level == 0;

    final typeColor = _typeColor(account.type);
    final balance = _balances[account.code] ?? 0.0;

    return Column(
      children: [
        Container(
          margin: EdgeInsets.only(
              right: level * 18.0, bottom: 6, top: level == 0 ? 10 : 0),
          decoration: BoxDecoration(
            color: account.isActive ? Colors.white : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: level == 0
                  ? typeColor.withValues(alpha: 0.5)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Theme(
            data: Theme.of(context)
                .copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: expanded,
              onExpansionChanged: (value) =>
                  setState(() => _expanded[account.code] = value),
              tilePadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              childrenPadding: EdgeInsets.zero,
              iconColor: hasChildren ? typeColor : Colors.transparent,
              collapsedIconColor:
                  hasChildren ? typeColor : Colors.transparent,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      account.code,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: typeColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(account.name),
                      style: TextStyle(
                        fontSize: level == 0 ? 15 : 13.5,
                        fontWeight: level == 0
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: account.isActive
                            ? const Color(0xFF172033)
                            : Colors.grey,
                        decoration:
                            account.isActive ? null : TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                  if (account.isSystem)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: tr('حساب نظامي تستخدمه القيود التلقائية'),
                        child: Icon(Icons.lock_rounded,
                            size: 15, color: Colors.grey.shade400),
                      ),
                    ),
                  if (account.isLeaf && !_loadingBalances && balance != 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        balance.abs().toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: balance > 0
                              ? const Color(0xFF059669)
                              : const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                ],
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                      right: 12, left: 12, bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!account.isLeaf)
                        TextButton.icon(
                          onPressed: () => _showAddAccountDialog(
                              parent: account),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label:  Text(tr('إضافة فرعي'),
                              style: TextStyle(fontSize: 12)),
                          style: TextButton.styleFrom(
                              foregroundColor: typeColor),
                        ),
                      TextButton.icon(
                        onPressed: () => _showRenameDialog(account),
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label:  Text(tr('تعديل الاسم'),
                            style: TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF286EBD)),
                      ),
                      if (account.isLeaf && !account.isSystem)
                        TextButton.icon(
                          onPressed: () =>
                              _toggleActive(account),
                          icon: Icon(
                            account.isActive
                                ? Icons.block_rounded
                                : Icons.check_circle_rounded,
                            size: 17,
                          ),
                          label: Text(
                            account.isActive ? tr('إيقاف') : tr('تنشيط'),
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: account.isActive
                                ? const Color(0xFFEA580C)
                                : const Color(0xFF10B981),
                          ),
                        ),
                      if (account.isLeaf && !account.isSystem)
                        TextButton.icon(
                          onPressed: () => _deleteAccount(account),
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 17),
                          label:  Text(tr('حذف'),
                              style: TextStyle(fontSize: 12)),
                          style: TextButton.styleFrom(
                              foregroundColor:
                                  const Color(0xFFDC2626)),
                        ),
                    ],
                  ),
                ),
                ...children
                    .map((child) =>
                        _buildAccountTile(child, allAccounts, level + 1))
                    ,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Color _typeColor(String type) {
    switch (type) {
      case AccountType.asset:
        return const Color(0xFF2563EB);
      case AccountType.liability:
        return const Color(0xFFDC2626);
      case AccountType.equity:
        return const Color(0xFF7C3AED);
      case AccountType.revenue:
        return const Color(0xFF059669);
      case AccountType.expense:
        return const Color(0xFFEA580C);
      default:
        return const Color(0xFF64748B);
    }
  }

  // ==================== إضافة حساب ====================
  Future<void> _showAddAccountDialog({AccountModel? parent}) async {
    final nameController = TextEditingController();
    bool asGroup = false;
    String selectedType = parent?.type ?? AccountType.asset;

    await showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(parent == null
              ? tr('إضافة حساب رئيسي جذري')
              : '${tr('إضافة حساب تحت:')} ${parent.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textAlign: TextAlign.right,
                decoration:  InputDecoration(
                  labelText: tr('اسم الحساب'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              // نوع الحساب — إلزامي عند الإضافة على مستوى الجذر
              DropdownButtonFormField<String>(
                value: selectedType,
                decoration:  InputDecoration(
                  labelText: tr('نوع الحساب'),
                  border: OutlineInputBorder(),
                ),
                items:  [
                  DropdownMenuItem(
                      value: AccountType.asset, child: Text(tr('أصول'))),
                  DropdownMenuItem(
                      value: AccountType.liability, child: Text(tr('خصوم'))),
                  DropdownMenuItem(
                      value: AccountType.equity, child: Text(tr('حقوق ملكية'))),
                  DropdownMenuItem(
                      value: AccountType.revenue, child: Text(tr('إيرادات'))),
                  DropdownMenuItem(
                      value: AccountType.expense, child: Text(tr('مصروفات'))),
                ],
                onChanged: parent == null
                    ? (v) {
                        if (v != null) {
                          setDialogState(() => selectedType = v);
                        }
                      }
                    : null, // تحت أب موجود يرث نوع الأب
              ),
              if (parent != null) ...[
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  title:  Text(tr('حساب رئيسي (مجموعة فرعية)'),
                      style: TextStyle(fontSize: 13.5)),
                  subtitle:  Text(
                      tr('مثال: "الأصول المتداولة" — أما الحساب العادي فيُقيّد عليه العمليات'),
                      style: TextStyle(fontSize: 11.5)),
                  value: asGroup,
                  activeColor: const Color(0xFF1E88E5),
                  onChanged: (v) => setDialogState(() => asGroup = v),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child:  Text(tr('إلغاء')),
            ),
            FilledButton.icon(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) {
                  _showError(tr('اكتب اسم الحساب أولاً.'));
                  return;
                }
                try {
                  final parentCode = parent?.code ?? '';
                  final type = parent?.type ?? selectedType;
                  await AccountingService.addAccount(
                    widget.groupId,
                    name: name,
                    parentCode: parentCode,
                    type: type,
                    asGroup: parent != null && asGroup,
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  _showSuccess(tr('تمت إضافة الحساب بنجاح.'));
                } catch (e) {
                  _showError('$e'.replaceFirst('StateError: ', ''));
                }
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label:  Text(tr('إضافة')),
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E88E5)),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
  }

  // ==================== تعديل اسم حساب ====================
  Future<void> _showRenameDialog(AccountModel account) async {
    final nameController = TextEditingController(text: account.name);
    await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title:  Text(tr('تعديل اسم الحساب')),
        content: TextField(
          controller: nameController,
          textAlign: TextAlign.right,
          decoration:  InputDecoration(
            labelText: tr('الاسم الجديد'),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child:  Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                _showError(tr('الاسم لا يمكن أن يكون فارغاً.'));
                return;
              }
              try {
                await AccountingService.renameAccount(
                    widget.groupId, account.code, name);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                _showSuccess(tr('تم تعديل الاسم بنجاح.'));
              } catch (e) {
                _showError('${tr('حدث خطأ:')} $e');
              }
            },
            icon: const Icon(Icons.save_rounded, size: 18),
            label:  Text(tr('حفظ')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1E88E5)),
          ),
        ],
      ),
    );
    nameController.dispose();
  }

  // ==================== إيقاف/تنشيط ====================
  Future<void> _toggleActive(AccountModel account) async {
    try {
      await AccountingService.toggleAccountActive(
          widget.groupId, account.code, !account.isActive);
      _showSuccess(
          account.isActive ? tr('تم إيقاف الحساب.') : tr('تم تنشيط الحساب.'));
    } catch (e) {
      _showError('${tr('حدث خطأ:')} $e');
    }
  }

  // ==================== حذف حساب ====================
  Future<void> _deleteAccount(AccountModel account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title:  Text(tr('تأكيد الحذف')),
        content: Text('${tr('هل أنت متأكد من حذف حساب "')} ${account.name}"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child:  Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label:  Text(tr('حذف')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AccountingService.deleteAccount(widget.groupId, account.code);
      _showSuccess(tr('تم حذف الحساب.'));
      _loadBalances();
    } catch (e) {
      _showError('$e'.replaceFirst('StateError: ', ''));
    }
  }

  void _showError(String message) {
    if (!mounted) return;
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

  void _showSuccess(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
