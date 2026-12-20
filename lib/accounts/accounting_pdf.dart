import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:maintenance/l10n/locale_controller.dart';

/// مولّد تقارير PDF بنفس تنسيق تقارير التطبيق (Cairo + RTL + A4 عرضي).
/// يستخدمه دفتر الأستاذ وميزان المراجعة.
Future<void> generateAccountingTablePdf({
  required String title,
  required String subtitle,
  required List<String> headers,
  required List<List<String>> rows,
  required List<String> totalsRow,
  String fileName = 'accounting_report',
  bool showTotalsRow = true,
}) async {
  final pdf = pw.Document();

  // تحميل الخطوط العربية (نفس نمط تقرير الحضور والانصراف)
  final arabicFont = await PdfGoogleFonts.cairoRegular();
  final arabicFontBold = await PdfGoogleFonts.cairoBold();

  pw.Widget cell(String text,
      {bool isHeader = false,
      bool isTotal = false,
      pw.TextAlign align = pw.TextAlign.right}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: isHeader || isTotal ? 12 : 11,
          fontWeight:
              isHeader || isTotal ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isTotal ? PdfColors.blue900 : PdfColors.black,
        ),
      ),
    );
  }

  // أعداد الأعمدة: نص لليمين، مبالغ في المنتصف
  final aligns = List.generate(
    headers.length,
    (i) => i == 0 || i == headers.length - 1
        ? pw.TextAlign.right
        : pw.TextAlign.center,
  );

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFontBold),
      build: (context) => [
        pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // الهيدر
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        title,
                        style: pw.TextStyle(
                          fontSize: 22,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900,
                        ),
                      ),
                      pw.SizedBox(height: 5),
                      pw.Text(
                        subtitle,
                        style: pw.TextStyle(
                          fontSize: 14,
                          color: PdfColors.blueGrey900,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        '${tr('تاريخ الطباعة:')} ${DateFormat('yyyy/MM/dd — HH:mm').format(DateTime.now())}',
                        style: const pw.TextStyle(
                            fontSize: 11, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 16),
              // الجدول
              pw.Table(
                border: pw.TableBorder.all(
                    color: PdfColors.blueGrey200, width: 0.7),
                columnWidths: {
                  for (var i = 0; i < headers.length; i++)
                    i: i == headers.length - 1
                        ? const pw.FlexColumnWidth(3)
                        : const pw.FlexColumnWidth(2),
                },
                children: [
                  // رأس الجدول
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.blue50,
                    ),
                    children: [
                      for (var i = 0; i < headers.length; i++)
                        cell(headers[i], isHeader: true, align: aligns[i]),
                    ],
                  ),
                  // الصفوف
                  ...rows.map((row) => pw.TableRow(
                        children: [
                          for (var i = 0; i < row.length; i++)
                            cell(row[i], align: aligns[i]),
                        ],
                      )),
                  // صف الإجماليات
                  if (showTotalsRow && totalsRow.isNotEmpty)
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.grey100,
                      ),
                      children: [
                        for (var i = 0; i < totalsRow.length; i++)
                          cell(totalsRow[i],
                              isTotal: true, align: aligns[i]),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
      footer: (context) => pw.Directionality(
        textDirection: pw.TextDirection.rtl,
        child: pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            '${tr('صفحة')} ${context.pageNumber} من ${context.pagesCount}',
            style:
                const pw.TextStyle(fontSize: 12, color: PdfColors.grey600),
          ),
        ),
      ),
    ),
  );

  await Printing.layoutPdf(
    onLayout: (PdfPageFormat format) async => pdf.save(),
    name: fileName,
  );
  await Printing.sharePdf(
      bytes: await pdf.save(), filename: fileName);
}
