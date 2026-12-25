import 'dart:typed_data';

import 'package:flutter/material.dart' show Color;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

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

// ===========================================================================
// [إضافة مركز التقارير والتحليلات] التقرير المالي الشامل PDF
// ===========================================================================

/// مؤشر أداء يظهر في صندوق أعلى التقرير
class PdfKpi {
  final String label;
  final String value;
  final Color color;

  const PdfKpi({
    required this.label,
    required this.value,
    required this.color,
  });
}

/// صورة رسم بياني ملتقطة من الشاشة لتضمينها في التقرير
class PdfChartImage {
  final Uint8List bytes;
  final String caption;
  /// النسبة (الارتفاع / العرض) للحفاظ على استقامة الأبعاد
  final double aspectRatio;

  const PdfChartImage({
    required this.bytes,
    required this.caption,
    required this.aspectRatio,
  });
}

/// جدول بعنوان داخل التقرير
class PdfTableSection {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;

  const PdfTableSection({
    required this.title,
    required this.headers,
    required this.rows,
  });
}

/// مولّد التقرير المالي الشامل:
/// صندوق مؤشرات + الرسوم البيانية كصور + جداول تفصيلية —
/// بنفس هوية تقارير التطبيق (Cairo + RTL + A4 عرضي + ترقيم صفحات).
Future<void> generateAccountingReportPdf({
  required String title,
  required String subtitle,
  required List<PdfKpi> kpis,
  required List<PdfChartImage> charts,
  required List<PdfTableSection> sections,
  required String fileName,
}) async {
  final pdf = pw.Document();

  final arabicFont = await PdfGoogleFonts.cairoRegular();
  final arabicFontBold = await PdfGoogleFonts.cairoBold();

  PdfColor solid(Color c) =>
      PdfColor(c.red / 255, c.green / 255, c.blue / 255);

  /// خلفية فاتحة بلون المؤشر (مزج مع الأبيض)
  PdfColor tint(Color c, [double white = 0.88]) => PdfColor(
        c.red / 255 * (1 - white) + white,
        c.green / 255 * (1 - white) + white,
        c.blue / 255 * (1 - white) + white,
      );

  pw.Widget kpiBox(PdfKpi kpi) {
    return pw.Container(
      padding:
          const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: pw.BoxDecoration(
        color: tint(kpi.color),
        borderRadius: pw.BorderRadius.circular(9),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            kpi.label,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey700,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            kpi.value,
            style: pw.TextStyle(
              fontSize: 15,
              fontWeight: pw.FontWeight.bold,
              color: solid(kpi.color),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget kpiGrid() {
    final rows = <pw.Widget>[];
    for (var i = 0; i < kpis.length; i += 4) {
      final chunk = kpis.skip(i).take(4).toList();
      rows.add(
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < chunk.length; j++) ...[
              if (j > 0) pw.SizedBox(width: 8),
              pw.Expanded(child: kpiBox(chunk[j])),
            ],
          ],
        ),
      );
      if (i + 4 < kpis.length) rows.add(pw.SizedBox(height: 8));
    }
    return pw.Column(children: rows);
  }

  pw.Widget chartBlock(PdfChartImage chart) {
    const maxW = 710.0;
    const maxH = 235.0;
    var w = maxW;
    var h = maxW * chart.aspectRatio;
    if (h > maxH) {
      h = maxH;
      w = h / chart.aspectRatio;
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          children: [
            pw.Container(
              width: 5,
              height: 13,
              decoration: const pw.BoxDecoration(color: PdfColors.blue700),
            ),
            pw.SizedBox(width: 6),
            pw.Text(
              chart.caption,
              style: pw.TextStyle(
                fontSize: 13.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey900,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Center(
          child: pw.Image(
            pw.MemoryImage(chart.bytes),
            width: w,
            height: h,
          ),
        ),
      ],
    );
  }

  pw.Widget sectionTitle(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6, bottom: 6),
      child: pw.Row(
        children: [
          pw.Container(
            width: 5,
            height: 14,
            decoration: const pw.BoxDecoration(color: PdfColors.blue700),
          ),
          pw.SizedBox(width: 6),
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blue900,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget sectionTable(PdfTableSection section) {
    final aligns = List.generate(
      section.headers.length,
      (i) => i == 0 || i == section.headers.length - 1
          ? pw.TextAlign.right
          : pw.TextAlign.center,
    );
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.blueGrey200, width: 0.7),
      columnWidths: {
        for (var i = 0; i < section.headers.length; i++)
          i: i == 0
              ? const pw.FlexColumnWidth(3)
              : const pw.FlexColumnWidth(2),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.blue50),
          children: [
            for (var i = 0; i < section.headers.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                    vertical: 7, horizontal: 6),
                child: pw.Text(
                  section.headers[i],
                  textAlign: aligns[i],
                  style: pw.TextStyle(
                    fontSize: 11.5,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900,
                  ),
                ),
              ),
          ],
        ),
        if (section.rows.isEmpty)
          pw.TableRow(
            children: [
              for (var i = 0; i < section.headers.length; i++)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      vertical: 7, horizontal: 6),
                  child: pw.Text(
                    i == 0 ? tr('لا توجد بيانات') : '',
                    textAlign: aligns[i],
                    style: const pw.TextStyle(
                        fontSize: 11, color: PdfColors.grey600),
                  ),
                ),
            ],
          )
        else
          ...section.rows.map(
            (row) => pw.TableRow(
              children: [
                for (var i = 0; i < row.length; i++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 7, horizontal: 6),
                    child: pw.Text(
                      row[i],
                      textAlign: aligns[i],
                      style: const pw.TextStyle(
                          fontSize: 11, color: PdfColors.black),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  final children = <pw.Widget>[
    // الهيدر — نفس هوية بقية التقارير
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
        pw.Text(
          '${tr('تاريخ الطباعة:')} ${DateFormat('yyyy/MM/dd — HH:mm').format(DateTime.now())}',
          style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
        ),
      ],
    ),
    pw.SizedBox(height: 14),
    kpiGrid(),
    pw.SizedBox(height: 14),
  ];

  for (final chart in charts) {
    children
      ..add(chartBlock(chart))
      ..add(pw.SizedBox(height: 14));
  }

  for (final section in sections) {
    children
      ..add(sectionTitle(section.title))
      ..add(sectionTable(section))
      ..add(pw.SizedBox(height: 12));
  }

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(22),
      theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFontBold),
      build: (context) => [
        pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: children,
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
