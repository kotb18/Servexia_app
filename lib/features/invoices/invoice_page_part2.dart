// [L2 — تقرير المراجعة الشاملة] جزء من مكتبة invoice_page.dart — نفس المكتبة (part of) بلا أي تغيير سلوكي.
// المحتوى منقول حرفياً من الملف الأصلي.
part of 'invoice_page.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 6: PAYMENTS TABLE (Refactored with proper data flow) ════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class CustomPaymentsTable extends StatefulWidget {
  final double total;
  final List<Map<String, dynamic>> paymentScheduleData;
  final List<int> paymentIndexes;
  final String? paymentMethod;
  final VoidCallback onDataChanged;

  const CustomPaymentsTable({
    super.key,
    required this.total,
    required this.paymentScheduleData,
    required this.paymentIndexes,
    required this.paymentMethod,
    required this.onDataChanged,
  });

  @override
  State<CustomPaymentsTable> createState() => _CustomPaymentsTableState();
}

class _CustomPaymentsTableState extends State<CustomPaymentsTable> {
  String formatDate(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  void editValue(int index) {
    final controller = TextEditingController(
      text: widget.paymentScheduleData[index]['value'].toString(),
    );
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          tr('تعديل القيمة'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.right,
            decoration: InputDecoration(labelText: tr('المبلغ')),
            onTap: () {
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            },
            validator: (value) {
              final parsed = double.tryParse(value ?? '0') ?? 0;
              if (parsed < 0) {
                return tr('المبلغ لا يمكن أن يكون سالبًا');
              }
              if (parsed > widget.total) {
                return tr('المبلغ يجب ألا يتجاوز الإجمالي');
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                setState(() {
                  final value = double.tryParse(controller.text) ?? 0;
                  widget.paymentScheduleData[index]['value'] = value;
                  widget.paymentScheduleData[index]['valuePicked'] = true;

                  // Auto-calculate remaining
                  double sum = widget.paymentScheduleData
                      .take(index + 1)
                      .fold(
                        0.0,
                        (sum, item) => sum + (item['value'] as num).toDouble(),
                      );
                  double remaining = widget.total - sum;

                  if (remaining > 0 &&
                      index < widget.paymentScheduleData.length - 1) {
                    for (
                      int i = index + 1;
                      i < widget.paymentScheduleData.length;
                      i++
                    ) {
                      widget.paymentScheduleData[i]['value'] =
                          remaining /
                          (widget.paymentScheduleData.length - index - 1);
                      widget.paymentScheduleData[i]['valuePicked'] = true;
                    }
                  }
                });
                widget.onDataChanged();
                Navigator.pop(context);
              }
            },
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
  }

  Future<void> pickDate(int index) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.paymentScheduleData[index]['date'] as DateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: AppColors.primary),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      setState(() {
        widget.paymentScheduleData[index]['date'] = picked;
        widget.paymentScheduleData[index]['datePicked'] = true;
      });

      if (widget.paymentScheduleData[0]['datePicked'] == true) {
        final otherIndexes = widget.paymentIndexes
            .where((item) => item != 0)
            .toList();
        for (var i in otherIndexes) {
          setState(() {
            widget.paymentScheduleData[i]['datePicked'] = true;
          });
        }
      }
      widget.onDataChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 16,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        tr('النوع'),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        tr('القيمة'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        tr('التاريخ'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        tr('الحالة'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),

              // Rows
              ...List.generate(widget.paymentScheduleData.length, (index) {
                final item = widget.paymentScheduleData[index];
                return Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            item['type'],
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          onTap: () => editValue(index),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            color: item['valuePicked']
                                ? Colors.transparent
                                : AppColors.primary.withValues(alpha: 0.05),
                            child: Text(
                              item['valuePicked']
                                  ? (item['value'] as double).toStringAsFixed(2)
                                  : tr('تعديل'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: item['valuePicked']
                                    ? AppColors.textPrimary
                                    : AppColors.primary,
                                fontWeight: item['valuePicked']
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          onTap: () => pickDate(index),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            color: item['datePicked']
                                ? Colors.transparent
                                : AppColors.primary.withValues(alpha: 0.05),
                            child: Text(
                              item['datePicked']
                                  ? formatDate(item['date'] as DateTime)
                                  : tr('تعديل'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: item['datePicked']
                                    ? AppColors.textPrimary
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          child: Icon(
                            item['status'] == 'تم'
                                ? Icons.check_circle
                                : Icons.pending,
                            color: item['status'] == 'تم'
                                ? AppColors.success
                                : AppColors.warning,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        if (widget.paymentMethod == 'تقسيط')
          TextButton(
            onPressed: () {
              setState(() {
                widget.paymentScheduleData.add({
                  "type": 'قسط ${widget.paymentScheduleData.length}',
                  "value": 0.0,
                  "valuePicked": false,
                  "date": DateTime.now().add(
                    Duration(days: 30 * (widget.paymentScheduleData.length)),
                  ),
                  'datePicked': false,
                  "status": "!",
                });
              });
              widget.paymentIndexes.add(widget.paymentIndexes.length);
              widget.onDataChanged();
            },
            child: Text(tr('إضافة قسط')),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 7: PDF GENERATOR (Corrected & Optimized) ════════════════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class PdfTheme {
  const PdfTheme._();

  static const PdfColor primary = PdfColor.fromInt(0xFF2563EB);
  static const PdfColor primaryDark = PdfColor.fromInt(0xFF1D4ED8);
  static const PdfColor success = PdfColor.fromInt(0xFF10B981);
  static const PdfColor warning = PdfColor.fromInt(0xFFF59E0B);
  static const PdfColor danger = PdfColor.fromInt(0xFFEF4444);
  static const PdfColor info = PdfColor.fromInt(0xFF0EA5E9);
  static const PdfColor textPrimary = PdfColor.fromInt(0xFF1E293B);
  static const PdfColor textSecondary = PdfColor.fromInt(0xFF64748B);
  static const PdfColor background = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor surface = PdfColor.fromInt(0xFFFFFFFF);
  static const PdfColor border = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor headerBg = PdfColor.fromInt(0xFF1E293B);
}

class InvoiceTypeStyle {
  final String titleAr;
  final String titleEn;
  final PdfColor primaryColor;
  final PdfColor lightColor;
  final String badgeText;

  const InvoiceTypeStyle({
    required this.titleAr,
    required this.titleEn,
    required this.primaryColor,
    required this.lightColor,
    required this.badgeText,
  });
}

class InvoiceTypeStyles {
  const InvoiceTypeStyles._();

  static final Map<String, InvoiceTypeStyle> _styles = {
    'بيع': InvoiceTypeStyle(
      titleAr: 'فاتورة بيع',
      titleEn: 'SALE INVOICE',
      primaryColor: PdfTheme.success,
      lightColor: const PdfColor.fromInt(0xFFD1FAE5),
      badgeText: 'SALE',
    ),
    'شراء': InvoiceTypeStyle(
      titleAr: 'فاتورة شراء',
      titleEn: 'PURCHASE INVOICE',
      primaryColor: PdfTheme.primary,
      lightColor: const PdfColor.fromInt(0xFFDBEAFE),
      badgeText: 'PURCHASE',
    ),
    'صيانة': InvoiceTypeStyle(
      titleAr: 'فاتورة صيانة',
      titleEn: 'MAINTENANCE INVOICE',
      primaryColor: PdfTheme.warning,
      lightColor: const PdfColor.fromInt(0xFFFEF3C7),
      badgeText: 'MAINTENANCE',
    ),
    'مرتجع': InvoiceTypeStyle(
      titleAr: 'فاتورة مرتجع',
      titleEn: 'RETURN INVOICE',
      primaryColor: PdfTheme.danger,
      lightColor: const PdfColor.fromInt(0xFFFEE2E2),
      badgeText: 'RETURN',
    ),
    'عرض سعر': InvoiceTypeStyle(
      titleAr: 'عرض سعر',
      titleEn: 'QUOTATION',
      primaryColor: PdfTheme.info,
      lightColor: const PdfColor.fromInt(0xFFE0F2FE),
      badgeText: 'QUOTE',
    ),
  };

  static InvoiceTypeStyle get(String type) {
    return _styles[type] ?? _styles['بيع']!;
  }
}

/* // Helper widget for bullet points
pw.Widget _pdfBullet(PdfColor color, {double size = 8}) {
  return pw.Container(
    width: size,
    height: size,
    decoration: pw.BoxDecoration(
      color: color,
      borderRadius: pw.BorderRadius.circular(size / 2),
    ),
  );
}

// Helper widget for small labels
pw.Widget _pdfIconLabel(String label, PdfColor color, {double fontSize = 8}) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: pw.BoxDecoration(
      color: color,
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Text(
      label,
      style: pw.TextStyle(
        fontSize: fontSize,
        color: PdfColors.white,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );
} */

class InvoiceGenerator {
  const InvoiceGenerator._();

  static Future<Uint8List> generateProfessionalInvoice({
    required String invoiceType,
    required String invoiceNumber,
    required DateTime invoiceDate,
    required String clientName,
    required String clientAddress,
    required String clientPhone,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discount,
    required double tax,
    required double total,
    double installmentRate = 0.0,
    double installmentFee = 0.0,
    double downPaymentAmount = 0.0,
    required bool isDue,
    required bool isInstallment,
    List<Map<String, dynamic>>? dueDates,
    String? notes,
    String? companyName,
    String? companyAddress,
    String? companyPhone,
    String? companyEmail,
    String? companyLogoPath,
    bool? showLogo,
    bool? showAddress,
    bool? showPhone,
    bool? showEmail,
    bool? showNotes,
    bool? showTax,
    bool? showDiscount,
    bool isQuote = false,
    String? originalInvoiceNumber,
    bool shareOnly = false,
  }) async {
    final pdf = pw.Document();

    // Load fonts
    final arabicFont = await PdfGoogleFonts.cairoRegular();
    final arabicFontBold = await PdfGoogleFonts.cairoBold();

    // Load logo
    pw.MemoryImage? logoImage;
    if (companyLogoPath != null && File(companyLogoPath).existsSync()) {
      final bytes = await File(companyLogoPath).readAsBytes();
      logoImage = pw.MemoryImage(bytes);
    }

    // Get invoice style based on type
    final style = InvoiceTypeStyles.get(invoiceType);

    // Pre-calculate values
    final formattedDate =
        '${invoiceDate.year}-${invoiceDate.month.toString().padLeft(2, '0')}-${invoiceDate.day.toString().padLeft(2, '0')}';

    String paymentStatus;
    PdfColor paymentColor;
    if (isQuote) {
      paymentStatus = 'عرض سعر';
      paymentColor = PdfTheme.info;
    } else if (isInstallment) {
      paymentStatus = 'تقسيط';
      paymentColor = PdfTheme.warning;
    } else if (isDue) {
      paymentStatus = 'آجل';
      paymentColor = PdfTheme.warning;
    } else {
      paymentStatus = 'مدفوع';
      paymentColor = PdfTheme.success;
    }

    String clientLabel;
    if (invoiceType == 'شراء') {
      clientLabel = 'المورد';
    } else {
      clientLabel = 'العميل';
    }

    String footerText = '';
    if (isQuote) {
      footerText = 'عرض سعر صالح لمدة 15 يوماً';
    }

    // Table setup
    List<String> headers;
    Map<int, pw.Alignment> cellAlignments;
    List<List<dynamic>> tableData;

    if (invoiceType == 'صيانة') {
      headers = ['الإجمالي', 'السعر', 'البند'];
      cellAlignments = {
        0: pw.Alignment.center,
        1: pw.Alignment.center,
        2: pw.Alignment.centerRight,
      };
    } else {
      headers = ['الإجمالي', 'السعر', 'الكمية', 'الوصف'];
      cellAlignments = {
        0: pw.Alignment.center,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.centerRight,
      };
    }

    tableData = items.map((item) {
      final qty = (item['quantity'] ?? 0) as num;
      final price = (item['price'] ?? 0) as num;
      final itemTotal = qty * price;

      if (invoiceType == 'صيانة') {
        return [
          itemTotal.toStringAsFixed(2),
          price.toStringAsFixed(2),
          item['name']?.toString() ?? '',
        ];
      }
      return [
        itemTotal.toStringAsFixed(2),
        price.toStringAsFixed(2),
        qty.toString(),
        item['name']?.toString() ?? '',
      ];
    }).toList();

    // Helper function for consistent text styling
    pw.TextStyle textStyle({
      double fontSize = 10,
      PdfColor color = PdfTheme.textPrimary,
      pw.FontWeight fontWeight = pw.FontWeight.normal,
    }) {
      return pw.TextStyle(
        font: arabicFont,
        fontBold: arabicFontBold,
        fontSize: fontSize,
        color: color,
        fontWeight: fontWeight,
      );
    }

    pw.Widget summaryRow(
      String label,
      double value, {
      bool isTotal = false,
      bool isDiscount = false,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              label,
              style: textStyle(
                fontSize: isTotal ? 10 : 9,
                color: isTotal ? PdfTheme.textPrimary : PdfTheme.textSecondary,
                fontWeight: isTotal ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
            pw.Text(
              value.toStringAsFixed(2),
              style: textStyle(
                fontSize: isTotal ? 12 : 10,
                color: isDiscount
                    ? PdfTheme.danger
                    : (isTotal ? style.primaryColor : PdfTheme.textPrimary),
                fontWeight: isTotal ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      );
    }

    // ==================== BUILD PDF ====================
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFontBold),
          buildBackground: isQuote
              ? (context) => pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Watermark(
                    angle: 0.5,
                    child: pw.Opacity(
                      opacity: 0.06,
                      child: pw.Text(
                        'QUOTATION',
                        style: pw.TextStyle(
                          fontSize: 70,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfTheme.info,
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        build: (context) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // ═══ HEADER + BADGE + META ═══
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(16),
                  decoration: pw.BoxDecoration(
                    color: PdfTheme.headerBg,
                    borderRadius: const pw.BorderRadius.only(
                      topLeft: pw.Radius.circular(12),
                      topRight: pw.Radius.circular(12),
                    ),
                  ),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Invoice type badge
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: pw.BoxDecoration(
                          color: style.primaryColor,
                          borderRadius: pw.BorderRadius.circular(8),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            pw.Text(
                              style.titleAr,
                              style: textStyle(
                                fontSize: 14,
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.Text(
                              style.titleEn,
                              style: textStyle(
                                fontSize: 8,
                                color: PdfColors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      // Company info
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              companyName ?? tr('اسم الشركة'),
                              style: textStyle(
                                fontSize: 18,
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 6),
                            pw.Wrap(
                              spacing: 12,
                              children: [
                                if (companyPhone != null && showPhone != false)
                                  pw.Text(
                                    companyPhone,
                                    style: textStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey400,
                                    ),
                                  ),
                                if (companyAddress != null &&
                                    showAddress != false)
                                  pw.Text(
                                    companyAddress,
                                    style: textStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey400,
                                    ),
                                  ),
                                if (companyEmail != null && showEmail != false)
                                  pw.Text(
                                    companyEmail,
                                    style: textStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey400,
                                    ),
                                  ),
                              ],
                            ),
                            pw.SizedBox(height: 6),
                            pw.Row(
                              children: [
                                if (!isQuote && invoiceType != 'مرتجع')
                                  pw.Text(
                                    trParams('رقم: {p1}', {
                                      'p1': invoiceNumber,
                                    }),
                                    style: textStyle(
                                      fontSize: 9,
                                      color: PdfColors.white,
                                    ),
                                  ),
                                pw.SizedBox(width: 12),
                                if (!isQuote && invoiceType != 'مرتجع')
                                  pw.Container(
                                    padding: const pw.EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: pw.BoxDecoration(
                                      color: paymentColor,
                                      borderRadius: pw.BorderRadius.circular(4),
                                    ),
                                    child: pw.Text(
                                      paymentStatus,
                                      style: textStyle(
                                        fontSize: 8,
                                        color: PdfColors.white,
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Logo
                      if (logoImage != null && showLogo != false)
                        pw.Column(
                          children: [
                            pw.Container(
                              width: 50,
                              height: 50,
                              decoration: pw.BoxDecoration(
                                color: PdfColors.white,
                                borderRadius: pw.BorderRadius.circular(8),
                                border: pw.Border.all(
                                  color: PdfTheme.border,
                                  width: 0.5,
                                ),
                              ),
                              padding: const pw.EdgeInsets.all(4),
                              child: pw.Image(logoImage, fit: pw.BoxFit.fill),
                            ),
                            pw.Text(
                              trParams('التاريخ: {p1}', {'p1': formattedDate}),
                              style: textStyle(
                                fontSize: 9,
                                color: PdfColors.white,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // ═══ CLIENT SECTION ═══
                if (clientName.isNotEmpty)
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfTheme.border, width: 1),
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Row(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: pw.BoxDecoration(
                            color: style.lightColor,
                            borderRadius: pw.BorderRadius.circular(4),
                          ),
                          child: pw.Text(
                            clientLabel,
                            style: textStyle(
                              fontSize: 9,
                              color: style.primaryColor,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        pw.Text(
                          clientName,
                          style: textStyle(
                            fontSize: 13,
                            color: PdfTheme.textPrimary,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        pw.Expanded(
                          child: pw.Wrap(
                            spacing: 8,
                            children: [
                              if (clientAddress.isNotEmpty)
                                pw.Text(
                                  clientAddress,
                                  style: textStyle(
                                    fontSize: 8,
                                    color: PdfTheme.textSecondary,
                                  ),
                                ),
                              if (clientPhone.isNotEmpty)
                                pw.Text(
                                  clientPhone,
                                  style: textStyle(
                                    fontSize: 8,
                                    color: PdfTheme.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (originalInvoiceNumber != null)
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: pw.BoxDecoration(
                              color: PdfTheme.danger,
                              borderRadius: pw.BorderRadius.circular(4),
                            ),
                            child: pw.Text(
                              trParams('مرتجع من: {p1}', {
                                'p1': originalInvoiceNumber,
                              }),
                              style: textStyle(
                                fontSize: 8,
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                pw.SizedBox(height: 12),

                // ═══ ITEMS TABLE ═══
                pw.TableHelper.fromTextArray(
                  headers: headers,
                  headerStyle: textStyle(
                    fontSize: 10,
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  headerDecoration: pw.BoxDecoration(
                    color: style.primaryColor,
                    borderRadius: const pw.BorderRadius.only(
                      topLeft: pw.Radius.circular(8),
                      topRight: pw.Radius.circular(8),
                    ),
                  ),
                  headerHeight: 28,
                  cellHeight: 32,
                  cellStyle: textStyle(
                    fontSize: 9,
                    color: PdfTheme.textPrimary,
                  ),
                  cellAlignments: cellAlignments,
                  oddRowDecoration: const pw.BoxDecoration(
                    color: PdfTheme.background,
                  ),
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(
                      color: PdfTheme.border,
                      width: 0.5,
                    ),
                  ),
                  data: tableData,
                ),
                pw.SizedBox(height: 12),

                // ═══ SUMMARY ═══
                pw.Align(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Container(
                    width: 220,
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: PdfTheme.background,
                      borderRadius: pw.BorderRadius.circular(8),
                      border: pw.Border.all(color: PdfTheme.border, width: 1),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          tr('الملخص'),
                          style: textStyle(
                            fontSize: 10,
                            color: PdfTheme.textSecondary,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        summaryRow(tr('المجموع الأساسي:'), subtotal),
                        if (showDiscount != false && discount > 0)
                          summaryRow(tr('الخصم:'), discount, isDiscount: true),
                        if (showTax != false && tax > 0)
                          summaryRow(tr('الضريبة:'), tax),
                        if (installmentFee > 0)
                          summaryRow(tr('زيادة التقسيط:'), installmentFee),
                        if (downPaymentAmount > 0)
                          summaryRow(tr('الدفعة المقدمة:'), downPaymentAmount),
                        pw.Divider(
                          color: PdfTheme.border,
                          height: 10,
                          thickness: 0.5,
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(6),
                          decoration: pw.BoxDecoration(
                            color: style.lightColor,
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          child: summaryRow(
                            tr('الإجمالي:'),
                            total,
                            isTotal: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Payment schedule
                if (dueDates != null &&
                    dueDates.isNotEmpty &&
                    (isDue || isInstallment) &&
                    !isQuote)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(height: 12),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: pw.BoxDecoration(
                          color: style.lightColor,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          tr('المدفوعات'),
                          style: textStyle(
                            fontSize: 9,
                            color: style.primaryColor,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.TableHelper.fromTextArray(
                        headers: [
                          tr('الحالة'),
                          tr('التاريخ'),
                          tr('القيمة'),
                          tr('النوع'),
                        ],
                        headerStyle: textStyle(
                          fontSize: 9,
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold,
                        ),
                        headerDecoration: const pw.BoxDecoration(
                          color: PdfTheme.headerBg,
                        ),
                        headerHeight: 24,
                        cellHeight: 26,
                        headerAlignments: {
                          0: pw.Alignment.center,
                          1: pw.Alignment.center,
                          2: pw.Alignment.center,
                          3: pw.Alignment.center,
                        },
                        cellAlignment: pw.Alignment.center,
                        cellStyle: textStyle(
                          fontSize: 8,
                          color: PdfTheme.textPrimary,
                        ),
                        columnWidths: {
                          0: const pw.FlexColumnWidth(0.8),
                          1: const pw.FlexColumnWidth(1.2),
                          2: const pw.FlexColumnWidth(1),
                          3: const pw.FlexColumnWidth(1),
                        },
                        border: pw.TableBorder(
                          horizontalInside: pw.BorderSide(
                            color: PdfTheme.border,
                            width: 0.5,
                          ),
                        ),
                        data: dueDates.map((item) {
                          final date = item['date'] is DateTime
                              ? item['date'] as DateTime
                              : DateTime.parse(item['date'].toString());
                          final status = item['status']?.toString() ?? '';
                          final isPaid = status == 'تم';
                          return [
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: pw.BoxDecoration(
                                color: isPaid
                                    ? PdfTheme.success
                                    : PdfTheme.warning,
                                borderRadius: pw.BorderRadius.circular(4),
                              ),
                              child: pw.Text(
                                status,
                                style: textStyle(
                                  fontSize: 8,
                                  color: PdfColors.white,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ),
                            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                            '${(item['value'] ?? 0.0).toStringAsFixed(2)}',
                            item['type']?.toString() ?? '',
                          ];
                        }).toList(),
                      ),
                    ],
                  ),

                // Notes
                if (notes != null && notes.isNotEmpty && showNotes != false)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(height: 12),
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(10),
                        decoration: pw.BoxDecoration(
                          color: PdfTheme.background,
                          borderRadius: pw.BorderRadius.circular(8),
                          border: pw.Border.all(
                            color: PdfTheme.border,
                            width: 1,
                          ),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              tr('ملاحظات'),
                              style: textStyle(
                                fontSize: 10,
                                color: PdfTheme.textSecondary,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              notes,
                              style: textStyle(
                                fontSize: 9,
                                color: PdfTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                // ═══ FOOTER ═══
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 16),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfTheme.background,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              tr('شكراً لتعاملكم معنا'),
                              style: textStyle(
                                fontSize: 10,
                                color: PdfTheme.textPrimary,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Text(
                              footerText,
                              style: textStyle(
                                fontSize: 7,
                                color: PdfTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      /*  pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: invoiceNumber,
                        width: 40,
                        height: 40,
                      ), */
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final fileName = '${isQuote ? 'عرض_سعر' : 'فاتورة'}_$invoiceNumber.pdf';

    if (shareOnly) {
      // Share the generated A4 PDF without invoking the print dialog.
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    } else {
      // Keep the pre-existing behavior for invoice creation and print flows.
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => bytes,
        name: fileName,
      );
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    }

    return bytes;
  }
}
