// [L2 — تقرير المراجعة الشاملة] جزء من مكتبة my_invoices_screen.dart — نفس المكتبة (part of) بلا أي تغيير سلوكي.
// المحتوى منقول حرفياً من الملف الأصلي.
part of 'my_invoices_screen.dart';

/// [إصلاح P0-5 — مراجعة Servexia] نافذة اختيار وسيلة تحصيل القسط
/// (نقداً بالصندوق / تحويل بنكي) — نفس نمط شاشة الأقساط، تُرجع
/// الوسيلة ليُنفَّذ التحصيل عبر PaymentService.collectInstallment
/// بسند وقيد محاسبي داخل معاملة واحدة.
class _InstallmentCollectSheet extends StatefulWidget {
  final String title;
  final String partyName;
  final double amount;
  final int installmentNumber;

  const _InstallmentCollectSheet({
    required this.title,
    required this.partyName,
    required this.amount,
    required this.installmentNumber,
  });

  @override
  State<_InstallmentCollectSheet> createState() =>
      _InstallmentCollectSheetState();
}

class _InstallmentCollectSheetState extends State<_InstallmentCollectSheet> {
  String _method = VoucherMethod.cash;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.partyName} • ${trParams('قسط {n}', {
                'n': '${widget.installmentNumber}',
              })}',
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF0891B2).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.payments_outlined,
                      color: Color(0xFF0891B2), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    '${tr('قيمة القسط')}: ${widget.amount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('وسيلة الاستلام/الدفع'),
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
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
              onPressed: () => Navigator.pop(context, _method),
              icon: const Icon(Icons.check_rounded, size: 20),
              label: Text(tr('تأكيد التحصيل وترحيل القيد')),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0891B2),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'سيتم إنشاء سند قبض/صرف وقيد محاسبي (نقدي/بنكي مقابل حساب الطرف) وتحديث حالة القسط في معاملة واحدة.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }
}
