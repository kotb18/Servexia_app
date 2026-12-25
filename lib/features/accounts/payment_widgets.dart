import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// عناصر واجهة مشتركة لشاشات العمليات المالية (سندات/شيكات/متكرر/تسوية).

/// قائمة منسدلة لاختيار حساب من دليل الحسابات (الأوراق الفعالة فقط)
class AccountPickerDropdown extends StatelessWidget {
  final String label;
  final String value;
  final List<AccountModel> accounts;
  final ValueChanged<String?> onChanged;
  final String? Function(String?)? validator;

  const AccountPickerDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.accounts,
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final leafs =
        accounts.where((a) => a.isLeaf && a.isActive).toList();
    return DropdownButtonFormField<String>(
      value: leafs.any((a) => a.code == value) ? value : null,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      items: leafs
          .map((a) => DropdownMenuItem(
                value: a.code,
                child: Text(
                  '${a.code} — ${a.name}',
                  overflow: TextOverflow.ellipsis,
                ),
              ))
          .toList(),
      onChanged: onChanged,
      validator: validator ??
          (v) =>
              (v == null || v.isEmpty) ? tr('اختر حساباً') : null,
    );
  }
}

/// حقل مبلغ مالي مع تحقق
class AmountTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;

  const AmountTextField({
    super.key,
    required this.label,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType:
          const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      validator: (v) {
        final value = double.tryParse(v?.trim() ?? '');
        if (value == null || value <= 0) {
          return tr('أدخل مبلغاً أكبر من صفر');
        }
        return null;
      },
    );
  }
}

/// اختيار طريقة الدفع (نقدي/بنكي) والحساب المرتبط بها (صندوق/بنك)
class CashAccountSelector extends StatelessWidget {
  final String method; // VoucherMethod
  final String accountCode;
  final ValueChanged<String> onMethodChanged;
  final ValueChanged<String> onAccountChanged;

  const CashAccountSelector({
    super.key,
    required this.method,
    required this.accountCode,
    required this.onMethodChanged,
    required this.onAccountChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isBank = method == 'bank';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text(tr('نقداً')),
              selected: !isBank,
              onSelected: (_) {
                onMethodChanged('cash');
                onAccountChanged(AccCodes.cash);
              },
            ),
            ChoiceChip(
              label: Text(tr('تحويل بنكي')),
              selected: isBank,
              onSelected: (_) {
                onMethodChanged('bank');
                onAccountChanged(AccCodes.bank);
              },
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          isBank
              ? '${tr('الحساب')}: ${AccCodes.bank} — ${AccCodes.name(AccCodes.bank)}'
              : '${tr('الحساب')}: ${AccCodes.cash} — ${AccCodes.name(AccCodes.cash)}',
          style: TextStyle(fontSize: 13, color: Colors.grey[600]),
        ),
      ],
    );
  }
}

/// بطاقة معلومة صغيرة (عنوان + قيمة)
class InfoTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const InfoTile({super.key, required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (color ?? const Color(0xFF2563EB)).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (color ?? const Color(0xFF2563EB)).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: color ?? const Color(0xFF2563EB),
              )),
        ],
      ),
    );
  }
}

/// تنسيق التاريخ لعرضه في الشاشات
String formatDateDisplay(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// جلب أسماء الأطراف (عملاء/موردين) من مجموعة المجموعة الحالية
Future<List<PartyOption>> loadParties(
    String groupId, String partyType) async {
  final snap = await FirebaseFirestore.instance
      .collection('customersSuppliers')
      .doc(groupId)
      .collection('persons')
      .where('type', isEqualTo: partyType == 'supplier' ? 'supplier' : 'customer')
      .get();
  final list = snap.docs
      .map((d) => PartyOption(
            id: d.id,
            name: (d.data()['name'] ?? '').toString(),
          ))
      .toList();
  list.sort((a, b) => a.name.compareTo(b.name));
  return list;
}

class PartyOption {
  final String id;
  final String name;
  const PartyOption({required this.id, required this.name});
}

/// رسالة نجاح/خطأ موحدة
void showAppSnackBar(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? const Color(0xFFDC2626) : const Color(0xFF10B981),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
