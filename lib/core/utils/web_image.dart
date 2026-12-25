import 'package:flutter/material.dart';
import 'package:universal_html/universal_html.dart' as html;
import 'dart:ui_web' as ui_web;

/// ═══════════════════════════════════════════════════════════════════════════
/// 🖼️ SmartImage — نسخة الويب
/// ═══════════════════════════════════════════════════════════════════════════
/// استراتيجية العرض (تحل مشكلة "الصور لا تظهر في الويب" نهائياً):
///
/// 1️⃣ المسار الأساسي: Image.network عبر محرك رسم Flutter نفسه.
///     المزايا: القص (ClipRRect / ClipOval) يعمل بشكل صحيح، والصورة تظهر
///     تحت الحوارات والقوائم، ولا تختفي عند التمرير في القوائم.
///     الشرط: تفعيل CORS على Firebase Storage (ملف cors.json في جذر المشروع).
///
/// 2️⃣ المسار الاحتياطي التلقائي: عند فشل التحميل (عادة بسبب CORS) يتحول
///     المكون تلقائياً إلى عنصر <img> حقيقي داخل HtmlElementView، وهو لا
///     يحتاج أي إعدادات CORS لعرض الصورة.
///     ملاحظة: لا يمكن قص عناصر الويب بواسطة Flutter، لذلك يقرأ المكون
///     أقرب ClipRRect / ClipOval / CircleAvatar في شجرة الواجهة ويطبّق
///     نفس الزوايا الدائرية عبر CSS ليبقى الشكل متطابقاً.
/// ═══════════════════════════════════════════════════════════════════════════
class WebImage extends StatefulWidget {
  final String src;
  final double? width;
  final double? height;
  final BoxFit? fit;

  /// عناصر بديلة اختيارية (placeholder أثناء التحميل / عند الفشل).
  final Widget? placeholder;
  final Widget? errorWidget;

  const WebImage({
    super.key,
    required this.src,
    this.width,
    this.height,
    this.fit,
    this.placeholder,
    this.errorWidget,
  });

  @override
  State<WebImage> createState() => _WebImageState();
}

class _WebImageState extends State<WebImage> with AutomaticKeepAliveClientMixin {
  static int _counter = 0;

  late final String _viewId;
  html.ImageElement? _imgElement;
  bool _useFallback = false;
  bool _fallbackFailed = false;
  String? _lastSrc;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastSrc = widget.src;
    _viewId = 'servexia-smart-image-${_counter++}';
    ui_web.platformViewRegistry.registerViewFactory(_viewId, (int id) {
      final image = html.ImageElement()
        ..src = _lastSrc ?? widget.src
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'block'
        ..style.objectFit = _getObjectFit(widget.fit)
        ..style.pointerEvents = 'none';
      _applyClipStyle(image);
      image.onError.listen((_) {
        if (mounted && !_fallbackFailed) {
          setState(() => _fallbackFailed = true);
        }
      });
      _imgElement = image;
      return image;
    });
  }

  @override
  void didUpdateWidget(WebImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // تحديث عنصر الويب مباشرة عند تغيير المصدر أو طريقة الملاءمة.
    if (widget.src != oldWidget.src) {
      _lastSrc = widget.src;
      _fallbackFailed = false;
      _useFallback = false; // حاول المسار الأساسي مرة أخرى مع المصدر الجديد
      _imgElement?.src = widget.src;
    }
    if (widget.fit != oldWidget.fit) {
      _imgElement?.style.objectFit = _getObjectFit(widget.fit);
    }
  }

  /// يقرأ أقرب أداة قص في شجرة الواجهة ليعيد إنتاج نفس الشكل عبر CSS.
  void _applyClipStyle(html.ImageElement image) {
    final clipRRect = context.findAncestorWidgetOfExactType<ClipRRect>();
    final clipOval = context.findAncestorWidgetOfExactType<ClipOval>();
    final inCircleAvatar =
        context.findAncestorWidgetOfExactType<CircleAvatar>() != null;

    String? radiusCss;
    if (clipOval != null || inCircleAvatar) {
      radiusCss = '50%';
    } else if (clipRRect != null) {
      final r = clipRRect.borderRadius.resolve(Directionality.of(context));
      radiusCss =
          '${r.topLeft.x}px ${r.topRight.x}px '
          '${r.bottomRight.x}px ${r.bottomLeft.x}px';
    }

    if (radiusCss != null) {
      image.style.borderRadius = radiusCss;
      image.style.overflow = 'hidden';
    }
  }

  String _getObjectFit(BoxFit? fit) {
    switch (fit) {
      case BoxFit.cover:
        return 'cover';
      case BoxFit.contain:
      case BoxFit.scaleDown:
      case BoxFit.fitHeight:
        return 'contain';
      case BoxFit.fill:
      case BoxFit.fitWidth:
        return 'fill';
      case BoxFit.none:
        return 'none';
      default:
        return 'cover';
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // لا يوجد مصدر — اعرض العنصر البديل مباشرة.
    if (widget.src.trim().isEmpty) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: widget.errorWidget ?? _buildErrorPlaceholder(),
      );
    }

    final Widget content;

    if (_useFallback && !_fallbackFailed) {
      // المسار الاحتياطي: عنصر <img> حقيقي (لا يحتاج CORS).
      content = HtmlElementView(viewType: _viewId);
    } else if (_fallbackFailed) {
      content = widget.errorWidget ?? _buildErrorPlaceholder();
    } else {
      // المسار الأساسي: صورة Flutter (القص والطبقات تعمل بشكل مثالي).
      content = Image.network(
        widget.src,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return widget.placeholder ??
              _buildLoadingPlaceholder(
                progress: loadingProgress.expectedTotalBytes != null
                    ? loadingProgress.cumulativeBytesLoaded /
                          loadingProgress.expectedTotalBytes!
                    : null,
              );
        },
        errorBuilder: (context, error, stackTrace) {
          // أول فشل (CORS غالباً) → انتقل للمسار الاحتياطي.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_useFallback) {
              setState(() => _useFallback = true);
            }
          });
          return widget.placeholder ?? _buildLoadingPlaceholder(progress: 1);
        },
      );
    }

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: content,
    );
  }

  Widget _buildLoadingPlaceholder({double? progress}) {
    return Container(
      width: widget.width,
      height: widget.height,
      color: Colors.grey.shade200,
      alignment: Alignment.center,
      child: progress != null && progress < 1
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                value: progress,
                color: Colors.grey.shade500,
              ),
            )
          : SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.grey.shade500,
              ),
            ),
    );
  }

  Widget _buildErrorPlaceholder() {
    return Container(
      width: widget.width,
      height: widget.height,
      color: Colors.grey.shade200,
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        size: 30,
        color: Colors.grey.shade400,
      ),
    );
  }
}
