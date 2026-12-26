import 'dart:convert';
import 'dart:ui_web' as ui_web;

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:universal_html/universal_html.dart' as html;

/// صورة موحّدة للويب مع مسار احتياطي عبر عنصر img أصلي.
///
/// بعض سجلات Firestore القديمة تحتوي الرابط كنص JSON مقتبس أو كمصفوفة
/// نصية، لذلك يتم تنظيف القيمة قبل تمريرها إلى المتصفح. عنصر img الأصلي
/// يبقى كخطة بديلة للروابط التي يرفض Flutter تحميلها بسبب CORS.
class WebImage extends StatefulWidget {
  final String src;
  final double? width;
  final double? height;
  final BoxFit? fit;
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

class _WebImageState extends State<WebImage>
    with AutomaticKeepAliveClientMixin {
  static int _counter = 0;

  late final String _viewId;
  html.ImageElement? _imgElement;
  String _resolvedSrc = '';
  // عنصر img الأصلي هو المسار الأساسي على الويب؛ عرض الصور لا يحتاج CORS
  // بينما Image.network قد يفشل عند اختلاف إعدادات bucket القديمة.
  bool _useHtmlFallback = true;
  bool _htmlFallbackFailed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final source = _normalizeSource(widget.src);
    _resolvedSrc = _isWebUrl(source) ? source : '';
    _viewId = 'servexia-image-${_counter++}';
    ui_web.platformViewRegistry.registerViewFactory(_viewId, (int id) {
      final image = html.ImageElement()
        ..src = _resolvedSrc
        ..setAttribute('alt', '')
        ..setAttribute('decoding', 'async')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'block'
        ..style.objectFit = _objectFit(widget.fit)
        ..style.pointerEvents = 'none';
      _applyClipStyle(image);
      image.onError.listen((_) {
        if (mounted) setState(() => _htmlFallbackFailed = true);
      });
      _imgElement = image;
      return image;
    });
    _resolveStorageSource(source);
  }

  @override
  void didUpdateWidget(covariant WebImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSource = _normalizeSource(widget.src);
    if (nextSource != _resolvedSrc) {
      _resolvedSrc = _isWebUrl(nextSource) ? nextSource : '';
      _useHtmlFallback = true;
      _htmlFallbackFailed = false;
      _imgElement?.src = _resolvedSrc;
      _resolveStorageSource(nextSource);
    }
    if (widget.fit != oldWidget.fit) {
      _imgElement?.style.objectFit = _objectFit(widget.fit);
    }
  }

  String _normalizeSource(String value) {
    var source = value.trim();
    if (source.isEmpty) return '';

    // فكّ النصوص التي تم حفظها بالخطأ كـ JSON string أو array.
    for (var i = 0; i < 2; i++) {
      try {
        final decoded = jsonDecode(source);
        if (decoded is String) {
          source = decoded.trim();
          continue;
        }
        if (decoded is List && decoded.isNotEmpty && decoded.first is String) {
          source = (decoded.first as String).trim();
        }
      } catch (_) {
        // القيمة أصلًا رابط عادي.
      }
      break;
    }

    if ((source.startsWith('"') && source.endsWith('"')) ||
        (source.startsWith("'") && source.endsWith("'"))) {
      source = source.substring(1, source.length - 1).trim();
    }
    return source;
  }

  bool _isWebUrl(String source) {
    final uri = Uri.tryParse(source);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  }

  Future<void> _resolveStorageSource(String source) async {
    if (source.isEmpty || _isWebUrl(source)) return;
    try {
      final reference = source.startsWith('gs://')
          ? FirebaseStorage.instance.refFromURL(source)
          : FirebaseStorage.instance.ref(source);
      final downloadUrl = await reference.getDownloadURL();
      if (!mounted || _normalizeSource(widget.src) != source) return;
      setState(() {
        _resolvedSrc = downloadUrl;
        _useHtmlFallback = true;
        _htmlFallbackFailed = false;
      });
    } catch (error) {
      debugPrint('تعذر تحويل مسار Firebase Storage إلى رابط تنزيل: $error');
      if (mounted) setState(() => _htmlFallbackFailed = true);
    }
  }

  String _objectFit(BoxFit? fit) {
    switch (fit) {
      case BoxFit.contain:
      case BoxFit.scaleDown:
      case BoxFit.fitHeight:
        return 'contain';
      case BoxFit.fill:
      case BoxFit.fitWidth:
        return 'fill';
      case BoxFit.none:
        return 'none';
      case BoxFit.cover:
      default:
        return 'cover';
    }
  }

  void _applyClipStyle(html.ImageElement image) {
    final clipRRect = context.findAncestorWidgetOfExactType<ClipRRect>();
    final isCircle = context.findAncestorWidgetOfExactType<ClipOval>() != null ||
        context.findAncestorWidgetOfExactType<CircleAvatar>() != null;

    if (isCircle) {
      image.style.borderRadius = '50%';
    } else if (clipRRect != null) {
      final radius = clipRRect.borderRadius.resolve(Directionality.of(context));
      image.style.borderRadius =
          '${radius.topLeft.x}px ${radius.topRight.x}px '
          '${radius.bottomRight.x}px ${radius.bottomLeft.x}px';
    }
    image.style.overflow = 'hidden';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_resolvedSrc.isEmpty) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: widget.errorWidget ?? _errorPlaceholder(),
      );
    }

    Widget content;
    if (_useHtmlFallback && !_htmlFallbackFailed) {
      content = HtmlElementView(viewType: _viewId);
    } else {
      content = Image.network(
        _resolvedSrc,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return widget.placeholder ?? _loadingPlaceholder(progress);
        },
        errorBuilder: (context, error, stackTrace) {
          return widget.errorWidget ?? _errorPlaceholder();
        },
      );
    }

    return SizedBox(width: widget.width, height: widget.height, child: content);
  }

  Widget _loadingPlaceholder(ImageChunkEvent? progress) {
    final expected = progress?.expectedTotalBytes;
    final value = expected == null || expected == 0
        ? null
        : progress!.cumulativeBytesLoaded / expected;
    return Container(
      width: widget.width,
      height: widget.height,
      color: const Color(0xFFF3F6F8),
      alignment: Alignment.center,
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          value: value,
          color: Colors.teal.shade400,
        ),
      ),
    );
  }

  Widget _errorPlaceholder() {
    return Container(
      width: widget.width,
      height: widget.height,
      color: const Color(0xFFF3F6F8),
      alignment: Alignment.center,
      child: Icon(Icons.image_not_supported_outlined,
          size: 30, color: Colors.blueGrey.shade300),
    );
  }
}
