// [L2 — تقرير المراجعة الشاملة] جزء من مكتبة my_invoices_screen.dart — نفس المكتبة (part of) بلا أي تغيير سلوكي.
// المحتوى منقول حرفياً من الملف الأصلي.
part of 'my_invoices_screen.dart';

/// بطاقة الفاتورة (محدثة مع عرض الأقساط)
class InvoiceCard extends StatelessWidget {
  final Invoice invoice;
  final VoidCallback onTap;
  final bool isSelectionMode;
  final String groupId;

  const InvoiceCard({
    super.key,
    required this.invoice,
    required this.onTap,
    required this.isSelectionMode,
    this.onEdit,
    this.onDelete,
    this.onPrint,
    this.onShare,
    this.onCopy,
    required this.groupId,
  });

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onPrint;
  final VoidCallback? onShare;
  final VoidCallback? onCopy;

  Widget _actionButton({
    required String text,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: text,
      child: Semantics(
        button: true,
        label: text,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: color.withValues(alpha: 0.22),
                  width: 1,
                ),
              ),
              child: Center(child: Icon(icon, color: color, size: 21)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final InvoiceService invoiceService = InvoiceService();
    AppLog.d('lllllllllllllllllllllllllllll${invoice.thereIsReturn}');
    Color typeColor;
    String typeLabel;
    typeLabel = invoice.type == 'مرتجع' ? invoice.returnType : invoice.type;
    typeColor = invoice.type == 'بيع'
        ? const Color(0xFF10B981)
        : invoice.type == 'شراء'
        ? Colors.blue
        : invoice.type == 'صيانة'
        ? const Color.fromARGB(255, 222, 157, 18)
        : invoice.type == 'مرتجع'
        ? Colors.red
        : const Color(0xFF8B5CF6);
    return GestureDetector(
      onTap: onTap,
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // الصف الأول: رقم الفاتورة والنوع
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.invoiceNumber,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('dd MMMM yyyy', 'ar').format(invoice.date),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      typeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: typeColor,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // الخط الفاصل
              Container(height: 1, color: const Color(0xFFE5E7EB)),

              const SizedBox(height: 12),

              // الصف الثاني: اسم العميل والمبلغ
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('العميل'),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          invoice.customerName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1F2937),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        tr('الإجمالي'),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[500],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${invoice.summary.total.toStringAsFixed(2)} ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: typeColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // الصف الثالث: معلومات إضافية
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // عدد الأصناف
                  Row(
                    children: [
                      Icon(
                        Icons.shopping_bag_outlined,
                        size: 16,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(width: 8),
                      Text(
                        trParams('{p1} صنف', {'p1': invoice.items.length}),
                        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                      ),
                    ],
                  ),

                  // طريقة الدفع
                  Row(
                    children: [
                      Icon(Icons.payment, size: 16, color: Colors.grey[400]),
                      const SizedBox(width: 8),
                      Text(
                        invoice.paymentMethod,
                        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ],
              ),

              // عرض معلومات الأقساط إذا كانت موجودة
              if (invoice.hasInstallments) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            tr('الأقساط'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey[700],
                            ),
                          ),
                          Text(
                            trParams('{p1} أقساط', {
                              'p1': invoice.installments.length - 1,
                            }),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            trParams('مدفوع: {p1} ', {
                              'p1': invoice.totalPaidInstallments
                                  .toStringAsFixed(2),
                            }),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF10B981),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            trParams('معلق: {p1} ', {
                              'p1': invoice.totalPendingInstallments
                                  .toStringAsFixed(2),
                            }),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFF59E0B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      if (invoice.overdueInstallmentsCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            trParams('متأخر: {p1} أقساط', {
                              'p1': invoice.overdueInstallmentsCount,
                            }),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFEF4444),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (invoice.thereIsReturn)
                TextButton(
                  onPressed: () async {
                    final returnedInvoice = await invoiceService.getInvoice(
                      groupId,
                      invoice.reInvoiceId,
                    );

                    if (returnedInvoice == null) return;

                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => InvoiceDetailPage(
                          invoice: returnedInvoice,
                          groupId: groupId,
                        ),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.all(8),
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: Color.fromARGB(
                      255,
                      139,
                      26,
                      156,
                    ).withValues(alpha: 0.1),
                  ),
                  child: Text(
                    tr('هذه الفاتورة مرتبطة بفاتورة مرتجعة'),
                    style: TextStyle(
                      color: Color.fromARGB(255, 141, 26, 156),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              if (invoice.type == 'مرتجع')
                TextButton(
                  onPressed: () async {
                    final originalInvoiceId = await invoiceService.getInvoice(
                      groupId,
                      invoice.originalInvoiceId,
                    );

                    if (originalInvoiceId == null) return;

                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => InvoiceDetailPage(
                          invoice: originalInvoiceId,
                          groupId: groupId,
                        ),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.all(8),
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: Color.fromARGB(
                      255,
                      17,
                      220,
                      48,
                    ).withValues(alpha: 0.1),
                  ),
                  child: Text(
                    tr('الفاتورة الأصليــــة'),
                    style: TextStyle(
                      color: Color.fromARGB(255, 141, 26, 156),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              if (!isSelectionMode)
                Container(
                  //  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const actionButtonWidth = 46.0;
                      final availableActions = <Widget>[
                        /*  if (onEdit != null && invoice.type != 'مرتجع')
                        _actionButton(
                          text: tr('تعديل'),
                          icon: Icons.edit_rounded,
                          color: Colors.blue,
                          onTap: onEdit!,
                        ), */
                        if (onCopy != null)
                          _actionButton(
                            text: tr('نسخ'),
                            icon: Icons.copy_rounded,
                            color: const Color(0xFF2563EB),
                            onTap: onCopy!,
                          ),
                        if (onPrint != null)
                          _actionButton(
                            text: tr('طباعة'),
                            icon: Icons.print_rounded,
                            color: Colors.deepPurple,
                            onTap: onPrint!,
                          ),
                        if (onShare != null)
                          _actionButton(
                            text: tr('مشاركة'),
                            icon: Icons.share_rounded,
                            color: const Color(0xFF0F766E),
                            onTap: onShare!,
                          ),
                        if (onDelete != null && invoice.type != 'مرتجع')
                          _actionButton(
                            text: tr('مسح'),
                            icon: Icons.delete_rounded,
                            color: const Color.fromARGB(255, 122, 24, 17),
                            onTap: onDelete!,
                          )
                        else
                          SizedBox.shrink(),
                      ];

                      final visibleActions = availableActions
                          .where((widget) => widget is! SizedBox)
                          .toList();
                      final minWidthForRow =
                          visibleActions.length * actionButtonWidth;

                      if (constraints.maxWidth >= minWidthForRow) {
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: visibleActions,
                        );
                      }

                      return Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: visibleActions,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// لوحة الفلترة (محدثة)
class FilterPanel extends StatefulWidget {
  final String selectedType;
  final String selectedPaymentMethod;
  final String selectedInstallmentStatus;
  final DateTime? startDate;
  final DateTime? endDate;
  final Function(String, String, String, DateTime?, DateTime?) onApply;
  final VoidCallback onReset;

  const FilterPanel({
    super.key,
    required this.selectedType,
    required this.selectedPaymentMethod,
    required this.selectedInstallmentStatus,
    required this.startDate,
    required this.endDate,
    required this.onApply,
    required this.onReset,
  });

  @override
  State<FilterPanel> createState() => _FilterPanelState();
}

class _FilterPanelState extends State<FilterPanel> {
  late String _selectedType;
  late String _selectedPaymentMethod;
  late String _selectedInstallmentStatus;
  late DateTime? _startDate;
  late DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.selectedType;
    _selectedPaymentMethod = widget.selectedPaymentMethod;
    _selectedInstallmentStatus = widget.selectedInstallmentStatus;
    _startDate = widget.startDate;
    _endDate = widget.endDate;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // العنوان
            Text(
              tr('تصفية الفواتير'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1F2937),
              ),
            ),

            const SizedBox(height: 24),

            // فلترة النوع
            Text(
              tr('نوع الفاتورة'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(child: _buildTypeButton(tr('الكل'))),
                const SizedBox(width: 8),
                Expanded(child: _buildTypeButton(tr('بيع'))),
                const SizedBox(width: 8),
                Expanded(child: _buildTypeButton(tr('شراء'))),
              ],
            ),

            const SizedBox(height: 24),

            // فلترة طريقة الدفع
            Text(
              tr('طريقة الدفع'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),

            const SizedBox(height: 12),

            DropdownButton<String>(
              value: _selectedPaymentMethod,
              isExpanded: true,
              items: [
                DropdownMenuItem(value: 'الكل', child: Text(tr('الكل'))),
                DropdownMenuItem(value: tr('كاش'), child: Text(tr('كاش'))),
                DropdownMenuItem(value: tr('آجل'), child: Text(tr('آجل'))),
                DropdownMenuItem(value: tr('تقسيط'), child: Text(tr('تقسيط'))),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedPaymentMethod = value ?? tr('الكل');
                });
              },
            ),

            const SizedBox(height: 24),

            // فلترة حالة الأقساط
            Text(
              tr('حالة الأقساط'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),

            const SizedBox(height: 12),

            DropdownButton<String>(
              value: _selectedInstallmentStatus,
              isExpanded: true,
              items: [
                DropdownMenuItem(value: 'الكل', child: Text(tr('الكل'))),
                DropdownMenuItem(value: tr('مدفوع'), child: Text(tr('مدفوع'))),
                DropdownMenuItem(value: tr('معلق'), child: Text(tr('معلق'))),
                DropdownMenuItem(value: tr('متأخر'), child: Text(tr('متأخر'))),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedInstallmentStatus = value ?? tr('الكل');
                });
              },
            ),

            const SizedBox(height: 24),

            // فلترة التاريخ
            Text(
              tr('نطاق التاريخ'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),

            const SizedBox(height: 12),

            GestureDetector(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _startDate ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                  // locale: const Locale('ar', 'SA'),
                );
                if (date != null) {
                  setState(() {
                    _startDate = date;
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _startDate != null
                          ? DateFormat('dd/MM/yyyy', 'ar').format(_startDate!)
                          : tr('من تاريخ'),
                      style: TextStyle(
                        fontSize: 14,
                        color: _startDate != null
                            ? const Color(0xFF1F2937)
                            : Colors.grey[500],
                      ),
                    ),
                    const Icon(
                      Icons.calendar_today,
                      size: 18,
                      color: Color(0xFF1E3A8A),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            GestureDetector(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _endDate ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                  //  locale: const Locale('ar', 'SA'),
                );
                if (date != null) {
                  setState(() {
                    _endDate = date;
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _endDate != null
                          ? DateFormat('dd/MM/yyyy', 'ar').format(_endDate!)
                          : tr('إلى تاريخ'),
                      style: TextStyle(
                        fontSize: 14,
                        color: _endDate != null
                            ? const Color(0xFF1F2937)
                            : Colors.grey[500],
                      ),
                    ),
                    const Icon(
                      Icons.calendar_today,
                      size: 18,
                      color: Color(0xFF1E3A8A),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // الأزرار
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      widget.onReset();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF3F4F6),
                      foregroundColor: const Color(0xFF1F2937),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      tr('إعادة تعيين'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      widget.onApply(
                        _selectedType,
                        _selectedPaymentMethod,
                        _selectedInstallmentStatus,
                        _startDate,
                        _endDate,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E3A8A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      tr('تطبيق'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 60),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeButton(String type) {
    final isSelected = _selectedType == type;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedType = type;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1E3A8A) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            type,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected ? Colors.white : const Color(0xFF1F2937),
            ),
          ),
        ),
      ),
    );
  }
}

/// صفحة تفاصيل الفاتورة (محدثة مع عرض الأقساط)

class InvoiceDetailPage extends StatefulWidget {
  final Invoice invoice;
  final String groupId;

  const InvoiceDetailPage({
    super.key,
    required this.invoice,
    required this.groupId,
  });

  @override
  State<InvoiceDetailPage> createState() => _InvoiceDetailPageState();
}

class _InvoiceDetailPageState extends State<InvoiceDetailPage> {
  final InvoiceService _invoiceService = InvoiceService();
  late Invoice _currentInvoice;

  @override
  void initState() {
    super.initState();
    _currentInvoice = widget.invoice;
  }

  /// تحديث حالة القسط (معلق/متأخر فقط — علامات تشخيصية بلا أثر مالي)
  Future<void> _updateInstallmentStatus(
    int installmentNumber,
    String newStatus,
  ) async {
    final success = await _invoiceService.updateInstallmentStatus(
      widget.groupId,
      _currentInvoice.id!,
      installmentNumber,
      newStatus,
    );

    if (success) {
      final updatedInstallments = _currentInvoice.installments.map((inst) {
        if (inst.number == installmentNumber) {
          return inst.copyWith(status: newStatus);
        }
        return inst;
      }).toList();

      setState(() {
        _currentInvoice = _currentInvoice.copyWith(
          installments: updatedInstallments,
        );
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('تم تحديث حالة القسط بنجاح')),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: const Color(0xFF1E3A8A),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  /// [إصلاح P0-5 — مراجعة Servexia] تحصيل القسط بالمسار المحاسبي
  /// الصحيح: اختيار الصندوق/البنك ثم PaymentService.collectInstallment
  /// التي تنشئ سند القبض/الصرف + القيد المحاسبي + تحديث حالة القسط
  /// داخل معاملة واحدة ذرّية. كان الزر "مدفوع" القديم يعلّم القسط
  /// يدوياً بلا سند ولا قيد ولا حركة نقدية — فساد صامت للدفاتر.
  Future<void> _collectInstallment(Installment installment) async {
    final isPurchase = _currentInvoice.type == 'شراء';
    final method = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _InstallmentCollectSheet(
        title: isPurchase ? tr('سداد قسط لمورد') : tr('تحصيل قسط من عميل'),
        partyName: _currentInvoice.customerName,
        amount: installment.value,
        installmentNumber: installment.number,
      ),
    );
    if (method == null || !mounted) return;
    try {
      final user = FirebaseAuth.instance.currentUser;
      await PaymentService.collectInstallment(
        widget.groupId,
        invoiceId: _currentInvoice.id!,
        installmentNumber: installment.number,
        amount: installment.value,
        method: method,
        cashAccountCode:
            method == VoucherMethod.bank ? AccCodes.bank : AccCodes.cash,
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      // إعادة تحميل الفاتورة بعد التحصيل لتحديث حالة القسط والأعلام
      final refreshed = await _invoiceService.getInvoice(
        widget.groupId,
        _currentInvoice.id!,
      );
      if (refreshed != null && mounted) {
        setState(() => _currentInvoice = refreshed);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isPurchase
                ? tr('تم تسجيل سداد القسط وقيده بنجاح.')
                : tr('تم تسجيل تحصيل القسط وقيده بنجاح.'),
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr("تعذر تسجيل التحصيل:")} $e'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  Color _getTypeColor(String type) {
    switch (type) {
      case 'بيع':
        return const Color(0xFF10B981);
      case 'شراء':
        return const Color(0xFF3B82F6);
      case 'صيانة':
        return const Color(0xFFF59E0B);
      case 'مرتجع':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF8B5CF6);
    }
  }

  IconData _getTypeIcon(String type) {
    switch (type) {
      case 'بيع':
        return Icons.shopping_cart_outlined;
      case 'شراء':
        return Icons.shopping_bag_outlined;
      case 'صيانة':
        return Icons.build_outlined;
      case 'مرتجع':
        return Icons.assignment_return_outlined;
      default:
        return Icons.receipt_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final typeColor = _getTypeColor(_currentInvoice.type);
    final typeLabel = _currentInvoice.type == 'مرتجع'
        ? _currentInvoice.returnType
        : _currentInvoice.type;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: CustomScrollView(
        slivers: [
          // AppBar متدرج مع تأثير زجاجي
          SliverAppBar(
            expandedHeight: 140,
            floating: false,
            pinned: true,
            backgroundColor: const Color(0xFF1E3A8A),
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [const Color(0xFF1E3A8A), const Color(0xFF2563EB)],
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentInvoice.invoiceNumber,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat(
                            'EEEE, dd MMMM yyyy',
                            'ar',
                          ).format(_currentInvoice.date),
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              title: Text(
                tr('تفاصيل الفاتورة'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              centerTitle: true,
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined, color: Colors.white),
                onPressed: () {},
              ),
            ],
          ),

          // المحتوى الرئيسي
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // شريط الحالة العلوي
                  _buildStatusHeader(typeLabel, typeColor),

                  const SizedBox(height: 20),

                  // بطاقة المعلومات الأساسية
                  _buildAnimatedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionTitle(
                          tr('المعلومات الأساسية'),
                          Icons.info_outline,
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow(
                          icon: Icons.calendar_today_outlined,
                          label: tr('التاريخ'),
                          value: DateFormat(
                            'dd/MM/yyyy',
                            'ar',
                          ).format(_currentInvoice.date),
                        ),
                        const SizedBox(height: 12),
                        _buildInfoRow(
                          icon: Icons.payment_outlined,
                          label: tr('طريقة الدفع'),
                          value: _currentInvoice.paymentMethod,
                        ),
                        const SizedBox(height: 12),
                        _buildInfoRow(
                          icon: _getTypeIcon(_currentInvoice.type),
                          label: tr('نوع الفاتورة'),
                          value: typeLabel,
                          valueColor: typeColor,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // بطاقة بيانات العميل
                  _buildAnimatedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionTitle(
                          tr('بيانات العميل'),
                          Icons.person_outline,
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow(
                          icon: Icons.person,
                          label: tr('الاسم'),
                          value: _currentInvoice.customerName,
                        ),
                        const SizedBox(height: 12),
                        _buildInfoRow(
                          icon: Icons.phone_outlined,
                          label: tr('الهاتف'),
                          value: _currentInvoice.customerPhone,
                        ),
                        const SizedBox(height: 12),
                        _buildInfoRow(
                          icon: Icons.location_on_outlined,
                          label: tr('العنوان'),
                          value: _currentInvoice.customerAddress,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // بطاقة الأصناف
                  _buildAnimatedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionTitle(
                          tr('الأصناف'),
                          Icons.shopping_basket_outlined,
                        ),
                        const SizedBox(height: 16),
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _currentInvoice.items.length,
                          separatorBuilder: (_, _) => const Divider(height: 24),
                          itemBuilder: (context, index) {
                            final item = _currentInvoice.items[index];
                            return _buildItemRow(item);
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // بطاقة الملخص المالي
                  _buildAnimatedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionTitle(
                          _currentInvoice.type == 'مرتجع'
                              ? tr('الملخص المالي للمرتجع')
                              : tr('الملخص المالي'),
                          Icons.account_balance_wallet_outlined,
                        ),
                        const SizedBox(height: 16),
                        _buildSummaryRow(
                          label: tr('الإجمالي الفرعي'),
                          value: _currentInvoice.summary.subTotal
                              .toStringAsFixed(2),
                        ),
                        if (_currentInvoice.summary.discountValue > 0) ...[
                          const SizedBox(height: 8),
                          _buildSummaryRow(
                            label: trParams('الخصم ({p1}%)', {
                              'p1': _currentInvoice.summary.discountPercent
                                  .toStringAsFixed(1),
                            }),
                            value:
                                '-${_currentInvoice.summary.discountValue.toStringAsFixed(2)}',
                            isDiscount: true,
                          ),
                        ],
                        if (_currentInvoice.summary.taxValue > 0) ...[
                          const SizedBox(height: 8),
                          _buildSummaryRow(
                            label: trParams('الضريبة ({p1}%)', {
                              'p1': _currentInvoice.summary.taxPercent
                                  .toStringAsFixed(1),
                            }),
                            value: _currentInvoice.summary.taxValue
                                .toStringAsFixed(2),
                          ),
                        ],
                        if (_currentInvoice.paymentMethod == 'آجل' ||
                            _currentInvoice.paymentMethod == 'تقسيط') ...[
                          const SizedBox(height: 8),
                          _buildSummaryRow(
                            label: tr('الإجمالي الأساسي'),
                            value: _currentInvoice.baseTotal.toStringAsFixed(2),
                          ),
                          if (_currentInvoice.installmentRate > 0) ...[
                            const SizedBox(height: 8),
                            _buildSummaryRow(
                              label: tr('نسبة الزيادة'),
                              value:
                                  '${_currentInvoice.installmentRate.toStringAsFixed(2)}%',
                            ),
                          ],
                          if (_currentInvoice.installmentFee > 0) ...[
                            const SizedBox(height: 8),
                            _buildSummaryRow(
                              label: tr('قيمة الزيادة'),
                              value: _currentInvoice.installmentFee
                                  .toStringAsFixed(2),
                            ),
                          ],
                          if (_currentInvoice.downPaymentAmount > 0) ...[
                            const SizedBox(height: 8),
                            _buildSummaryRow(
                              label: tr('الدفعة المقدمة'),
                              value: _currentInvoice.downPaymentAmount
                                  .toStringAsFixed(2),
                            ),
                          ],
                          if (_currentInvoice.remainingAmount > 0 &&
                              _currentInvoice.paymentMethod == 'تقسيط') ...[
                            const SizedBox(height: 8),
                            _buildSummaryRow(
                              label: tr('المتبقي للتقسيط'),
                              value: _currentInvoice.remainingAmount
                                  .toStringAsFixed(2),
                            ),
                          ],
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Divider(height: 1),
                        ),
                        _buildTotalRow(
                          label:
                              (_currentInvoice.paymentMethod == 'آجل' ||
                                  _currentInvoice.paymentMethod == 'تقسيط')
                              ? tr('الإجمالي النهائي')
                              : tr('الإجمالي'),
                          value:
                              ((_currentInvoice.finalTotal > 0
                                      ? _currentInvoice.finalTotal
                                      : _currentInvoice.summary.total))
                                  .toStringAsFixed(2),
                          color: typeColor,
                        ),
                      ],
                    ),
                  ),

                  // جدول المرتجع
                  if (_currentInvoice.type == 'مرتجع') ...[
                    const SizedBox(height: 16),
                    _buildAnimatedCard(child: _buildReturnTable()),
                  ],

                  // الأقساط
                  if (_currentInvoice.hasInstallments) ...[
                    const SizedBox(height: 16),
                    _buildAnimatedCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _buildSectionTitle(
                                tr('الأقساط'),
                                Icons.payments_outlined,
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _currentInvoice.allInstallmentsPaid
                                      ? const Color(
                                          0xFF10B981,
                                        ).withValues(alpha: 0.1)
                                      : const Color(
                                          0xFFF59E0B,
                                        ).withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _currentInvoice.allInstallmentsPaid
                                      ? tr('مدفوع بالكامل')
                                      : tr('جزئي'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _currentInvoice.allInstallmentsPaid
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFFF59E0B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // شريط التقدم
                          if (_currentInvoice.installments.isNotEmpty)
                            _buildInstallmentsProgress(),

                          const SizedBox(height: 16),

                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _currentInvoice.installments.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final installment =
                                  _currentInvoice.installments[index];
                              return _buildInstallmentCard(installment);
                            },
                          ),

                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Divider(height: 1),
                          ),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('إجمالي الأقساط'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _currentInvoice.installments
                                        .fold<double>(
                                          0,
                                          (sum, inst) => sum + inst.value,
                                        )
                                        .toStringAsFixed(2),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E3A8A),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],

                  // الملاحظات
                  if (_currentInvoice.notes != null &&
                      _currentInvoice.notes!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildAnimatedCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSectionTitle(
                            tr('ملاحظات'),
                            Icons.notes_outlined,
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              _currentInvoice.notes!,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[700],
                                height: 1.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusHeader(String typeLabel, Color typeColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: typeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _getTypeIcon(_currentInvoice.type),
              color: typeColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('نوع الفاتورة'),
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
                const SizedBox(height: 2),
                Text(
                  typeLabel,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: typeColor,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: typeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _currentInvoice.invoiceNumber,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: typeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedCard({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: const Color(0xFF1E3A8A)),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2937),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: Colors.grey[500]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: Colors.grey[500]),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? const Color(0xFF1F2937),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildItemRow(dynamic item) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Center(
            child: Icon(
              Icons.inventory_2_outlined,
              size: 20,
              color: Color(0xFF1E3A8A),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.quantity} × ${item.price.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 12, color: Colors.grey[500]),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${item.total.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E3A8A),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow({
    required String label,
    required String value,
    bool isDiscount = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 14, color: Colors.grey[600])),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isDiscount
                ? const Color(0xFFEF4444)
                : const Color(0xFF1F2937),
          ),
        ),
      ],
    );
  }

  Widget _buildTotalRow({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInstallmentsProgress() {
    final total = _currentInvoice.installments.length;
    final paid = _currentInvoice.installments.where((i) => i.isPaid).length;
    final progress = total > 0 ? paid / total : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              tr('التقدم'),
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
            Text(
              '$paid / $total',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E3A8A),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation<Color>(
              progress == 1.0
                  ? const Color(0xFF10B981)
                  : const Color(0xFF1E3A8A),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInstallmentCard(Installment installment) {
    final statusColor = installment.isPaid
        ? const Color(0xFF10B981)
        : installment.isOverdue
        ? const Color(0xFFEF4444)
        : const Color(0xFFF59E0B);

    final statusIcon = installment.isPaid
        ? Icons.check_circle
        : installment.isOverdue
        ? Icons.warning
        : Icons.schedule;

    return GestureDetector(
      onTap: () {
        if (!installment.isPaid) {
          _showInstallmentStatusDialog(installment);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: statusColor.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(statusIcon, color: statusColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    installment.type,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    installment.value.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd MMMM yyyy', 'ar').format(installment.date),
                    style: TextStyle(fontSize: 12, color: Colors.grey[400]),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                installment.statusLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInstallmentStatusDialog(Installment installment) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.update,
                  size: 32,
                  color: Color(0xFF1E3A8A),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                trParams('تحديث حالة القسط {p1}', {'p1': installment.number}),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('اختر الحالة الجديدة للقسط'),
                style: TextStyle(fontSize: 14, color: Colors.grey[500]),
              ),
              const SizedBox(height: 24),
              // [إصلاح P0-5 — مراجعة Servexia] خيار "مدفوع" أصبح
              // تحصيلاً حقيقياً: سند قبض/صرف + قيد محاسبي + حركة على
              // الصندوق/البنك الذي يختاره المستخدم — داخل معاملة واحدة.
              _buildStatusOption(
                context: context,
                label: tr('مدفوع (تحصيل بسند وقيد)'),
                color: const Color(0xFF10B981),
                icon: Icons.payments_rounded,
                onTap: () async {
                  Navigator.pop(context);
                  await _collectInstallment(installment);
                },
              ),
              const SizedBox(height: 8),
              _buildStatusOption(
                context: context,
                label: tr('معلق'),
                color: const Color(0xFFF59E0B),
                icon: Icons.schedule,
                onTap: () async {
                  await _updateInstallmentStatus(installment.number, '!');
                  final hasLateInstallment = _currentInvoice.installments.any(
                    // ignore: unrelated_type_equality_checks
                    (installmentMap) => installmentMap.isOverdue == true,
                  );
                  FirebaseFirestore.instance
                      .collection('invoices')
                      .doc(widget.groupId)
                      .collection('items')
                      .doc(_currentInvoice.id)
                      .update({
                        'isPending': true,
                        'isDelayed': !hasLateInstallment ? false : true,
                      });
                  Navigator.pop(context);
                },
              ),
              const SizedBox(height: 8),
              _buildStatusOption(
                context: context,
                label: tr('متأخر'),
                color: const Color(0xFFEF4444),
                icon: Icons.warning,
                onTap: () async {
                  await _updateInstallmentStatus(
                    installment.number,
                    tr('متأخر'),
                  );
                  final hasPendingInstallment = _currentInvoice.installments
                      .any(
                        // ignore: unrelated_type_equality_checks
                        (installmentMap) => installmentMap.isPending == true,
                      );
                  FirebaseFirestore.instance
                      .collection('invoices')
                      .doc(widget.groupId)
                      .collection('items')
                      .doc(_currentInvoice.id)
                      .update({
                        'isPending': !hasPendingInstallment ? false : true,
                        'isDelayed': true,
                      });
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusOption({
    required BuildContext context,
    required String label,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: color.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReturnTable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(
          tr('تفاصيل المرتجع'),
          Icons.assignment_return_outlined,
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Table(
              columnWidths: const {
                0: FlexColumnWidth(2),
                1: FlexColumnWidth(1.5),
              },
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFF1E3A8A)),
                  children: [
                    _tableCell(tr('البيان'), isHeader: true),
                    _tableCell(tr('القيمة'), isHeader: true),
                  ],
                ),
                _buildTableRow(
                  tr('إجمالي الفاتورة الأصلية'),
                  '${_currentInvoice.returnSummary!.totalBeforeReturn}',
                  valueColor: const Color(0xFF10B981),
                ),
                _buildTableRow(
                  tr('إجمالي المدفوع في الفاتورة الأصلية'),
                  '${_currentInvoice.returnSummary!.totalPaidInstallments}',
                  valueColor: const Color(0xFFEF4444),
                ),
                _buildTableRow(
                  tr('إجمالي المرتجع'),
                  '${_currentInvoice.returnSummary!.total}',
                  valueColor: const Color(0xFFEF4444),
                ),
                TableRow(
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                  ),
                  children: [
                    _tableCell(tr('الصافي بعد المرتجع'), isBold: true),
                    _tableCell(
                      '${_currentInvoice.returnSummary!.netTotal}',
                      isBold: true,
                      color: _currentInvoice.returnSummary!.netTotal < 0.0
                          ? const Color.fromARGB(255, 175, 28, 112)
                          : const Color.fromARGB(255, 6, 88, 9),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  TableRow _buildTableRow(String label, String value, {Color? valueColor}) {
    return TableRow(
      children: [
        _tableCell(label),
        _tableCell(value, color: valueColor),
      ],
    );
  }

  Widget _tableCell(
    String text, {
    bool isHeader = false,
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isHeader ? 14 : 13,
          fontWeight: isHeader || isBold ? FontWeight.bold : FontWeight.w500,
          color: isHeader ? Colors.white : (color ?? const Color(0xFF1F2937)),
        ),
      ),
    );
  }
}
