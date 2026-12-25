import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════════════════════
/// 🖥️ أدوات التصميم المتجاوب — Servexia
/// ═══════════════════════════════════════════════════════════════════════════
/// توحيد نقاط التوقف (Breakpoints) وحاويات العرض في كامل المشروع:
///
/// - الموبايل:    أقل من 600px
/// - التابلت:     600px حتى 899px
/// - الكمبيوتر:   900px فأكثر
/// - شاشة عريضة: 1200px فأكثر
/// ═══════════════════════════════════════════════════════════════════════════
class Breakpoints {
  static const double mobile = 600;
  static const double tablet = 900;
  static const double desktop = 1200;

  /// أقصى عرض لمحتوى الصفحات العريضة (متاجر، لوحات التحكم، التقارير).
  static const double contentMaxWidth = 1280;

  /// أقصى عرض للمحتوى الضيق (قوائم، نماذج، صفحات التفاصيل).
  static const double compactMaxWidth = 760;
}

/// امتدادات مختصرة على BuildContext لفحص حجم الشاشة في أي مكان.
extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  bool get isMobile => screenWidth < Breakpoints.mobile;

  bool get isTablet =>
      screenWidth >= Breakpoints.mobile && screenWidth < Breakpoints.tablet;

  bool get isDesktop => screenWidth >= Breakpoints.tablet;

  bool get isWideDesktop => screenWidth >= Breakpoints.desktop;

  /// مسافة أفقية مناسبة للحواف تزداد تلقائياً على الشاشات الكبيرة.
  double get horizontalGutter {
    final w = screenWidth;
    if (w < Breakpoints.mobile) return 16;
    if (w < Breakpoints.tablet) return 24;
    if (w < Breakpoints.desktop) return 40;
    return 64;
  }
}

/// حاوية صفحة موحّدة: تُبقي المحتوى بعرض الشاشة كاملاً على الموبايل،
/// وتحصره في عرض أقصى في المنتصف على شاشات الكمبيوتر
/// بدلاً من التمديد القبيح لعرض 1920px كاملة.
class PageContainer extends StatelessWidget {
  final Widget child;

  /// أقصى عرض للمحتوى (افتراضي 1280).
  final double maxWidth;

  /// حشوة داخلية تُطبق دائماً (استخدم [context.horizontalGutter] عادة).
  final EdgeInsets padding;

  /// محاذاة المحتوى داخل الحاوية (افتراضي أعلى المنتصف).
  final Alignment alignment;

  const PageContainer({
    super.key,
    required this.child,
    this.maxWidth = Breakpoints.contentMaxWidth,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.topCenter,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);

    final bool needsConstrain =
        MediaQuery.sizeOf(context).width > maxWidth + padding.horizontal;

    if (!needsConstrain) return content;

    return Container(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: content,
      ),
    );
  }
}

/// عدد أعمدة الشبكة الأنسب لعرض الشاشة المتاح،
/// بشرط ألا يقل عرض كل بلاطة عن [minTileWidth].
int adaptiveGridColumns(
  double availableWidth, {
  double minTileWidth = 240,
  int minColumns = 2,
  int maxColumns = 6,
}) {
  final computed = (availableWidth / minTileWidth).floor();
  return computed.clamp(minColumns, maxColumns);
}
