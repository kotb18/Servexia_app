import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== مكتبة الرسوم البيانية المحاسبية ====================
/// [إضافة مركز التقارير والتحليلات]
///
/// رسوم بيانية مبنية بـ CustomPainter الخالص — **بدون أي حزمة خارجية
/// جديدة** حتى لا يتغير pubspec ولا تتأثر عملية البناء:
///  - [AccountingBarChart]   أعمدة مجمعة (إيرادات مقابل مصروفات)
///  - [AccountingLineChart]  خط بمنطقة متدرجة (اتجاه صافي الربح — يقبل السالب)
///  - [AccountingDonutChart] دائري مجوف مع مفتاح ونسب
///  - [AccountingHBarChart]  شرائط أفقية (ترتيب الحسابات)
///  - [ChartCard]            بطاقة عنوان موحدة للرسم
///  - [ChartEmptyView]       حالة فراغ
///
/// المخططات تدعم الأرقام السالبة (خسارة)، الأرقام الكبيرة (تنسيق مضغوط
/// 1.2M/450K)، وتظهر قيم النقاط فوق الأعمدة — ولا تتطلب اتصالاً بشبكة.

/// نقطة في سلسلة رسم بياني
class ChartPoint {
  final String label;
  final double value;
  final double value2; // السلسلة الثانية (اختيارية)

  const ChartPoint(this.label, this.value, [this.value2 = 0]);
}

/// شريحة في رسم التوزيع (دائري / شرائط)
class ChartSlice {
  final String label;
  final double value;
  final Color color;

  const ChartSlice(this.label, this.value, this.color);
}

/// تنسيق مضغوط للأرقام الكبيرة (450K / 1.2M) بأرقام لاتينية
/// متوافقة مع تنسيق التقارير في التطبيق.
final NumberFormat _compactFormatter = NumberFormat.compact(locale: 'en_US');

String compactMoney(num v) => _compactFormatter.format(v);

// ---------------------------------------------------------------------------
// بطاقة رسم بيانية موحدة
// ---------------------------------------------------------------------------
class ChartCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const ChartCard({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 17),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172033),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// حالة فراغ للرسم البياني
class ChartEmptyView extends StatelessWidget {
  final IconData icon;
  final String message;

  const ChartEmptyView({super.key, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 44, color: Colors.grey.shade300),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// رسم الأعمدة المجمعة (سلسلتان)
// ---------------------------------------------------------------------------
class AccountingBarChart extends StatelessWidget {
  final List<ChartPoint> points;
  final String series1Name;
  final String series2Name;
  final Color color1;
  final Color color2;
  final double height;

  const AccountingBarChart({
    super.key,
    required this.points,
    required this.series1Name,
    required this.series2Name,
    required this.color1,
    required this.color2,
    this.height = 250,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return ChartEmptyView(
        icon: Icons.bar_chart_rounded,
        message: tr('لا توجد بيانات كافية للرسم البياني'),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _legendDot(color1, series1Name),
            const SizedBox(width: 16),
            _legendDot(color2, series2Name),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: height,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => CustomPaint(
              painter: _BarChartPainter(
                points: points,
                progress: t,
                color1: color1,
                color2: color2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String name) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          name,
          style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
        ),
      ],
    );
  }
}

class _BarChartPainter extends CustomPainter {
  final List<ChartPoint> points;
  final double progress;
  final Color color1;
  final Color color2;

  static const Color _gridColor = Color(0xFFE2E8F0);
  static const Color _labelColor = Color(0xFF64748B);
  static const double _topPad = 20;
  static const double _bottomPad = 24;
  static const double _rightPad = 8;

  _BarChartPainter({
    required this.points,
    required this.progress,
    required this.color1,
    required this.color2,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width < 40 || size.height < 60) return;

    // عرض تسميات المحور الرأسي لتحديد حشوة اليسار
    final maxValue = _niceMax(
      points.fold<double>(
        0,
        (m, p) => math.max(m, math.max(p.value, p.value2)),
      ),
    );
    final yLabels = List.generate(
      5,
      (i) => compactMoney(maxValue * (1 - i / 4)),
    );
    var labelW = 0.0;
    for (final s in yLabels) {
      labelW = math.max(labelW, _textWidth(s, 10));
    }
    final leftPad = labelW + 10;
    final chartW = size.width - leftPad - _rightPad;
    final chartH = size.height - _topPad - _bottomPad;
    if (chartW <= 0 || chartH <= 0) return;

    // خطوط الشبكة + تسميات القيم
    final grid = Paint()
      ..color = _gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = _topPad + chartH * i / 4;
      if (i == 4) grid.color = const Color(0xFFCBD5E1);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - _rightPad, y),
        grid,
      );
      _paintText(
        canvas,
        yLabels[i],
        Offset(leftPad - 6 - _textWidth(yLabels[i], 10), y - 6),
        fontSize: 10,
      );
      grid.color = _gridColor;
    }

    // الأعمدة
    final n = points.length;
    final groupW = chartW / n;
    final barW = math.min(groupW * 0.30, 22.0);
    final pairW = barW * 2 + 4;
    final showValues = groupW >= 46 && n <= 10;

    for (var i = 0; i < n; i++) {
      final p = points[i];
      final groupCenter = leftPad + groupW * i + groupW / 2;
      final x1 = groupCenter - pairW / 2;
      final x2 = x1 + barW + 4;

      _drawBar(canvas, x1, barW, p.value, chartH, maxValue, color1);
      _drawBar(canvas, x2, barW, p.value2, chartH, maxValue, color2);

      if (showValues && p.value > 0) {
        _paintText(
          canvas,
          compactMoney(p.value),
          Offset(
            x1 + barW / 2 - _textWidth(compactMoney(p.value), 9) / 2,
            _topPad - 12,
          ),
          fontSize: 9,
          color: color1,
        );
      }

      // تسمية الفترة تحت المجموعة
      final skipLabel = groupW < 34 && i.isOdd;
      if (!skipLabel) {
        final label = p.label;
        final w = _textWidth(label, 10.5);
        final upper = math.max(leftPad, size.width - _rightPad - w);
        final lx = (groupCenter - w / 2).clamp(leftPad, upper).toDouble();
        _paintText(
          canvas,
          label,
          Offset(lx, size.height - _bottomPad + 6),
          fontSize: 10.5,
        );
      }
    }
  }

  void _drawBar(
    Canvas canvas,
    double x,
    double w,
    double value,
    double chartH,
    double max,
    Color color,
  ) {
    if (value <= 0 || max <= 0) return;
    final h = (value / max) * chartH * progress;
    if (h < 1) return;
    final yTop = _topPad + chartH - h;
    final rrect = RRect.fromRectAndCorners(
      Rect.fromLTWH(x, yTop, w, h),
      topLeft: const Radius.circular(4),
      topRight: const Radius.circular(4),
    );
    final paint = Paint()..color = color;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_BarChartPainter old) =>
      old.progress != progress ||
      old.points.length != points.length ||
      old.color1 != color1 ||
      old.color2 != color2;

  // ===== أدوات مساعدة =====

  static double _niceMax(double v) {
    if (v <= 0) return 1;
    final exp = (math.log(v) / math.ln10).floor();
    final base = math.pow(10.0, exp).toDouble();
    for (final m in const [1, 2, 2.5, 5, 10]) {
      if (v <= m * base + 0.0000001) return m * base;
    }
    return 10 * base;
  }

  static double _textWidth(String s, double fontSize) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: fontSize, color: Colors.black),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  static void _paintText(
    Canvas canvas,
    String s,
    Offset offset, {
    double fontSize = 10,
    Color color = _labelColor,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: fontSize, color: color),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: TextAlign.left,
    )..layout();
    tp.paint(canvas, offset);
  }
}

// ---------------------------------------------------------------------------
// رسم الخط بمنطقة متدرجة (يقبل القيم السالبة)
// ---------------------------------------------------------------------------
class AccountingLineChart extends StatelessWidget {
  final List<ChartPoint> points;
  final Color color;
  final String centerLabel;
  final double height;

  const AccountingLineChart({
    super.key,
    required this.points,
    required this.color,
    required this.centerLabel,
    this.height = 240,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return ChartEmptyView(
        icon: Icons.show_chart_rounded,
        message: tr('لا توجد بيانات كافية للرسم البياني'),
      );
    }

    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 750),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          painter: _LineChartPainter(
            points: points,
            progress: t,
            color: color,
            centerLabel: centerLabel,
          ),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<ChartPoint> points;
  final double progress;
  final Color color;
  final String centerLabel;

  static const Color _gridColor = Color(0xFFE2E8F0);
  static const Color _labelColor = Color(0xFF64748B);
  static const double _topPad = 20;
  static const double _bottomPad = 24;
  static const double _rightPad = 10;

  _LineChartPainter({
    required this.points,
    required this.progress,
    required this.color,
    required this.centerLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width < 40 || size.height < 60) return;

    var vMin = 0.0;
    var vMax = 0.0;
    for (final p in points) {
      vMin = math.min(vMin, p.value);
      vMax = math.max(vMax, p.value);
    }
    final yMin = vMin < 0 ? _niceFloor(vMin) : 0;
    final yMax = vMax > 0 ? _niceMax(vMax) : math.max(1.0, -yMin);
    final span = yMax - yMin;
    if (span <= 0) return;

    final labelW = math.max(
      _textWidth(compactMoney(yMax), 10),
      _textWidth(compactMoney(yMin), 10),
    );
    final leftPad = labelW + 10;
    final chartW = size.width - leftPad - _rightPad;
    final chartH = size.height - _topPad - _bottomPad;
    if (chartW <= 0 || chartH <= 0) return;

    double yOf(double v) => _topPad + (yMax - v) / span * chartH;
    double xOf(int i) => points.length == 1
        ? leftPad + chartW / 2
        : leftPad + chartW * i / (points.length - 1);

    // الشبكة والتسميات
    final grid = Paint()
      ..color = _gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = yMax - span * i / 4;
      final y = yOf(v);
      if ((v - 0).abs() < 0.0000001) {
        grid.color = const Color(0xFF94A3B8);
      } else {
        grid.color = _gridColor;
      }
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - _rightPad, y),
        grid,
      );
      final s = compactMoney(v);
      _paintText(
        canvas,
        s,
        Offset(leftPad - 6 - _textWidth(s, 10), y - 6),
        fontSize: 10,
      );
    }

    // إحداثيات النقاط
    final xs = List.generate(points.length, xOf);
    final ys = List.generate(points.length, (i) => yOf(points[i].value));

    // مسار منحنى ناعم (نقاط وسطية)
    final curve = Path()..moveTo(xs.first, ys.first);
    for (var i = 1; i < points.length; i++) {
      final midX = (xs[i - 1] + xs[i]) / 2;
      curve.cubicTo(midX, ys[i - 1], midX, ys[i], xs[i], ys[i]);
    }

    // منطقة متدرجة تحت الخط حتى خط الصفر
    final zeroY = yOf(0);
    final area = Path.from(curve)
      ..lineTo(xs.last, zeroY)
      ..lineTo(xs.first, zeroY)
      ..close();
    final areaPaint = Paint()
      ..shader = ui.Gradient.linear(Offset(0, _topPad), Offset(0, zeroY), [
        color.withValues(alpha: 0.22),
        color.withValues(alpha: 0.02),
      ]);

    // الخط نفسه
    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    // ظهور تدريجي من اليسار عبر قصّ مستطيل
    final visibleCount = math.max(1, (points.length * progress).ceil());
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        0,
        0,
        (points.length == 1 ? xOf(0) : leftPad + chartW * progress + 2)
            .clamp(leftPad, size.width.toDouble())
            .toDouble(),
        size.height,
      ),
    );
    canvas.drawPath(area, areaPaint);
    canvas.drawPath(curve, linePaint);
    canvas.restore();

    // النقاط + قيمها
    final dotFill = Paint()..color = Colors.white;
    final dotStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final labelStep = points.length <= 8 ? 1 : (points.length / 6).ceil();
    for (var i = 0; i < points.length; i++) {
      if (i >= visibleCount) break;
      canvas.drawCircle(Offset(xs[i], ys[i]), 3.6, dotFill);
      canvas.drawCircle(Offset(xs[i], ys[i]), 3.6, dotStroke);

      if (i % labelStep == 0 || i == points.length - 1) {
        final s = compactMoney(points[i].value);
        final above = points[i].value >= 0;
        final tw = _textWidth(s, 9.5);
        final upper = math.max(leftPad, size.width - _rightPad - tw);
        _paintText(
          canvas,
          s,
          Offset(
            (xs[i] - tw / 2).clamp(leftPad, upper).toDouble(),
            above ? ys[i] - 16 : ys[i] + 7,
          ),
          fontSize: 9.5,
          color: color,
        );
      }
    }

    // تسميات الفترة
    final xStep = points.length <= 8 ? 1 : (points.length / 6).ceil();
    for (var i = 0; i < points.length; i += xStep) {
      final w = _textWidth(points[i].label, 10.5);
      final upper = math.max(leftPad, size.width - _rightPad - w);
      final lx = (xs[i] - w / 2).clamp(leftPad, upper).toDouble();
      _paintText(
        canvas,
        points[i].label,
        Offset(lx, size.height - _bottomPad + 6),
        fontSize: 10.5,
      );
    }

    // وسط الرسم: اسم المؤشر (نص خفيف)
    if (centerLabel.isNotEmpty) {
      _paintText(
        canvas,
        centerLabel,
        Offset(
          size.width - _rightPad - _textWidth(centerLabel, 11),
          _topPad - 14,
        ),
        fontSize: 11,
        color: color.withValues(alpha: 0.75),
      );
    }
  }

  @override
  bool shouldRepaint(_LineChartPainter old) =>
      old.progress != progress ||
      old.points.length != points.length ||
      old.color != color ||
      old.centerLabel != centerLabel;

  static double _niceMax(double v) {
    if (v <= 0) return 1;
    final exp = (math.log(v) / math.ln10).floor();
    final base = math.pow(10.0, exp).toDouble();
    for (final m in const [1, 2, 2.5, 5, 10]) {
      if (v <= m * base + 0.0000001) return m * base;
    }
    return 10 * base;
  }

  static double _niceFloor(double v) {
    if (v >= 0) return 0;
    final exp = (math.log(v.abs()) / math.ln10).floor();
    final base = math.pow(10.0, exp).toDouble();
    for (final m in const [1, 2, 2.5, 5, 10]) {
      if (v.abs() <= m * base + 0.0000001) return -m * base;
    }
    return -10 * base;
  }

  static double _textWidth(String s, double fontSize) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: fontSize),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  static void _paintText(
    Canvas canvas,
    String s,
    Offset offset, {
    double fontSize = 10,
    Color color = _labelColor,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: fontSize, color: color),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }
}

// ---------------------------------------------------------------------------
// الرسم الدائري المجوف (توزيع نسبي)
// ---------------------------------------------------------------------------
class AccountingDonutChart extends StatelessWidget {
  final List<ChartSlice> slices;
  final String centerLabel;
  final double size;

  const AccountingDonutChart({
    super.key,
    required this.slices,
    required this.centerLabel,
    this.size = 150,
  });

  double get total => slices.fold<double>(0, (s, x) => s + x.value);

  @override
  Widget build(BuildContext context) {
    if (slices.isEmpty || total <= 0) {
      return ChartEmptyView(
        icon: Icons.donut_large_rounded,
        message: tr('لا توجد بيانات كافية للرسم البياني'),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => CustomPaint(
              painter: _DonutPainter(
                slices: slices,
                progress: t,
                total: total,
                centerLabel: centerLabel,
              ),
              size: Size(size, size),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in slices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsetsDirectional.only(end: 6),
                        decoration: BoxDecoration(
                          color: s.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${(s.value * 100 / total).toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172033),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        compactMoney(s.value),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<ChartSlice> slices;
  final double progress;
  final double total;
  final String centerLabel;

  static const double _stroke = 28;

  _DonutPainter({
    required this.slices,
    required this.progress,
    required this.total,
    required this.centerLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - _stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // الحلقة الخلفية
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = const Color(0xFFEEF2F7),
    );

    // الشرائح مع فجوات صغيرة بينها
    var start = -math.pi / 2;
    final gap = slices.length > 1 ? 0.03 : 0.0;
    for (final s in slices) {
      final sweep = (s.value / total) * 2 * math.pi * progress;
      if (sweep <= gap) continue;
      canvas.drawArc(
        rect,
        start + gap / 2,
        sweep - gap,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke
          ..strokeCap = StrokeCap.butt
          ..color = s.color,
      );
      start += sweep;
    }

    // النص الأوسط: القيمة الإجمالية + التسمية
    final totalStr = compactMoney(total);
    _paintText(
      canvas,
      totalStr,
      Offset(
        center.dx - _textWidth(totalStr, 15) / 2,
        center.dy - (centerLabel.isEmpty ? 7 : 12),
      ),
      fontSize: 15,
      color: const Color(0xFF172033),
      bold: true,
    );
    if (centerLabel.isNotEmpty) {
      _paintText(
        canvas,
        centerLabel,
        Offset(center.dx - _textWidth(centerLabel, 10) / 2, center.dy + 9),
        fontSize: 10,
        color: const Color(0xFF94A3B8),
      );
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress ||
      old.slices.length != slices.length ||
      old.total != total ||
      old.centerLabel != centerLabel;

  static double _textWidth(String s, double fontSize, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  static void _paintText(
    Canvas canvas,
    String s,
    Offset offset, {
    double fontSize = 10,
    Color color = const Color(0xFF64748B),
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }
}

// ---------------------------------------------------------------------------
// الشرائط الأفقية (ترتيب الحسابات)
// ---------------------------------------------------------------------------
class AccountingHBarChart extends StatelessWidget {
  final List<ChartSlice> slices;
  final double barHeight;

  const AccountingHBarChart({
    super.key,
    required this.slices,
    this.barHeight = 10,
  });

  @override
  Widget build(BuildContext context) {
    if (slices.isEmpty) {
      return ChartEmptyView(
        icon: Icons.sort_rounded,
        message: tr('لا توجد بيانات كافية للرسم البياني'),
      );
    }
    final max = slices.fold<double>(0, (m, s) => math.max(m, s.value));

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Column(
        children: [
          for (final s in slices)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      Text(
                        compactMoney(s.value),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172033),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: barHeight,
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2F7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            widthFactor: max > 0 ? (s.value / max) * t : 0,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    s.color,
                                    s.color.withValues(alpha: 0.65),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
