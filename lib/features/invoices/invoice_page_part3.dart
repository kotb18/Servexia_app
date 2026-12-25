// [L2 — تقرير المراجعة الشاملة] جزء من مكتبة invoice_page.dart — نفس المكتبة (part of) بلا أي تغيير سلوكي.
// المحتوى منقول حرفياً من الملف الأصلي.
part of 'invoice_page.dart';

class ThermalPrinterService {
  // ═══════════════════════════════════════════════════
  // Generate thermal PDF - FIXED
  // ═══════════════════════════════════════════════════
  static Future<Uint8List> generateThermalPdf({
    required String invoiceType,
    required String invoiceNumber,
    required DateTime invoiceDate,
    required String clientName,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discount,
    required double tax,
    required double total,
    double installmentRate = 0.0,
    double installmentFee = 0.0,
    double downPaymentAmount = 0.0,
    String? companyName,
    String? notes,
    bool isQuote = false,
  }) async {
    final pdf = pw.Document();

    // ═══ FIXED: 80mm thermal roll width ═══
    // 80mm = 226.77 points (72 dpi)
    final rollWidth = 80.0 * 72.0 / 25.4;

    // ═══ FIXED: Load Arabic font with fallback ═══
    final arabicFont = await PdfGoogleFonts.cairoRegular();
    final arabicFontBold = await PdfGoogleFonts.cairoBold();

    final formattedDate =
        '${invoiceDate.year}-${invoiceDate.month.toString().padLeft(2, '0')}-${invoiceDate.day.toString().padLeft(2, '0')}';

    String paymentStatus = isQuote ? tr('عرض سعر') : tr('مدفوع');

    // Helper for text style
    pw.TextStyle style({
      double fontSize = 10,
      PdfColor color = PdfColors.black,
      pw.FontWeight weight = pw.FontWeight.normal,
    }) {
      return pw.TextStyle(
        font: arabicFont,
        fontBold: arabicFontBold,
        fontSize: fontSize,
        color: color,
        fontWeight: weight,
      );
    }

    pdf.addPage(
      pw.Page(
        // ═══ FIXED: Roll paper format ═══
        pageFormat: PdfPageFormat(rollWidth, double.infinity),
        margin: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        build: (context) {
          // ═══ FIXED: RTL Directionality ═══
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              // ═══ FIXED: Cross axis start (right alignment) ═══
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // ═══ HEADER ═══
                pw.Center(
                  child: pw.Text(
                    companyName ?? tr('اسم الشركة'),
                    style: style(fontSize: 16, weight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Center(
                  child: pw.Text(
                    '$invoiceType - $paymentStatus',
                    style: style(fontSize: 12, weight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    trParams('رقم: {p1}', {'p1': invoiceNumber}),
                    style: style(fontSize: 9),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    trParams('التاريخ: {p1}', {'p1': formattedDate}),
                    style: style(fontSize: 9),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Divider(thickness: 1),
                pw.SizedBox(height: 4),

                // ═══ CLIENT - FIXED: Right aligned ═══
                if (clientName.isNotEmpty) ...[
                  pw.Text(
                    trParams('العميل: {p1}', {'p1': clientName}),
                    style: style(fontSize: 10),
                    textAlign: pw.TextAlign.right,
                  ),
                  pw.SizedBox(height: 8),
                ],

                // ═══ ITEMS TABLE - FIXED: Better layout for thermal ═══
                // بدل Table نستخدم Column عشان التحكم أفضل
                ...items.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final qty = (item['quantity'] ?? 0) as num;
                  final price = (item['price'] ?? 0) as num;
                  final itemTotal = qty * price;
                  final name = item['name']?.toString() ?? '';

                  return pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 4),
                    decoration: pw.BoxDecoration(
                      border: pw.Border(
                        bottom: pw.BorderSide(
                          color: index < items.length - 1
                              ? PdfColors.grey400
                              : PdfColors.black,
                          width: index < items.length - 1 ? 0.5 : 1,
                        ),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        // Name on top
                        pw.Text(
                          name,
                          style: style(fontSize: 10),
                          textAlign: pw.TextAlign.right,
                        ),
                        pw.SizedBox(height: 2),
                        // Qty, Price, Total in row
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              '${qty.toString()} × ${price.toStringAsFixed(2)}',
                              style: style(
                                fontSize: 9,
                                color: PdfColors.grey700,
                              ),
                            ),
                            pw.Text(
                              itemTotal.toStringAsFixed(2),
                              style: style(
                                fontSize: 10,
                                weight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),

                pw.Divider(thickness: 1),
                pw.SizedBox(height: 4),

                // ═══ SUMMARY - FIXED: Right aligned ═══
                _summaryRow(tr('المجموع الأساسي:'), subtotal, style),
                if (discount > 0)
                  _summaryRow(
                    tr('الخصم:'),
                    -discount,
                    style,
                    color: PdfColors.red,
                  ),
                if (tax > 0) _summaryRow(tr('الضريبة:'), tax, style),
                if (installmentFee > 0)
                  _summaryRow(tr('زيادة التقسيط:'), installmentFee, style),
                if (downPaymentAmount > 0)
                  _summaryRow(tr('الدفعة المقدمة:'), downPaymentAmount, style),

                pw.Divider(thickness: 1),
                pw.SizedBox(height: 4),

                // Total bold
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      tr('الإجمالي النهائي:'),
                      style: style(fontSize: 12, weight: pw.FontWeight.bold),
                    ),
                    pw.Text(
                      total.toStringAsFixed(2),
                      style: style(fontSize: 12, weight: pw.FontWeight.bold),
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),

                // ═══ NOTES ═══
                if (notes != null && notes.isNotEmpty) ...[
                  pw.Divider(thickness: 0.5),
                  pw.Text(
                    tr('ملاحظات:'),
                    style: style(fontSize: 9, weight: pw.FontWeight.bold),
                  ),
                  pw.Text(notes, style: style(fontSize: 8)),
                  pw.SizedBox(height: 8),
                ],

                // ═══ FOOTER ═══
                pw.Divider(thickness: 1),
                pw.Center(
                  child: pw.Text(
                    tr('شكراً لتعاملكم معنا'),
                    style: style(fontSize: 11, weight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                /*    pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: invoiceNumber,
                    width: 50,
                    height: 50,
                  ),
                ), */
                // ═══ FIXED: Feed for cutting ═══
                pw.SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );

    return await pdf.save();
  }

  // ═══ FIXED: Summary row with proper RTL ═══
  static pw.Widget _summaryRow(
    String label,
    double value,
    pw.TextStyle Function({
      double fontSize,
      PdfColor color,
      pw.FontWeight weight,
    })
    style, {
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          // Label first (right side in RTL)
          pw.Text(label, style: style(fontSize: 10)),
          // Value second (left side in RTL)
          pw.Text(
            value.abs().toStringAsFixed(2),
            style: style(fontSize: 10, color: color ?? PdfColors.black),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════
  // Print Methods
  // ═══════════════════════════════════════════════════

  static Future<void> printThermalPdf(Uint8List pdfBytes) async {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: 'thermal_invoice.pdf',
    );
  }

  static Future<void> directPrintThermal({
    required Uint8List pdfBytes,
    String? printerUrl,
  }) async {
    Printer? selectedPrinter;

    if (printerUrl != null) {
      final printers = await Printing.listPrinters();
      selectedPrinter = printers.firstWhere(
        (p) => p.url == printerUrl,
        orElse: () => throw Exception('Printer not found: $printerUrl'),
      );
    }

    if (selectedPrinter == null) {
      throw StateError('لم يتم اختيار طابعة حرارية.');
    }
    await Printing.directPrintPdf(
      printer: selectedPrinter,
      onLayout: (PdfPageFormat format) async => pdfBytes,
      format: PdfPageFormat(80 * 72 / 25.4, double.infinity),
    );
  }

  static Future<void> shareToThermalPrinter(
    Uint8List pdfBytes,
    String fileName,
  ) async {
    await Printing.sharePdf(bytes: pdfBytes, filename: '$fileName.pdf');
  }
}
