import 'dart:convert';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

/// صورة موحّدة للويب.
///
/// بعض سجلات Firestore القديمة تحتوي الرابط كنص JSON مقتبس أو كمصفوفة
/// نصية، لذلك يتم تنظيف القيمة قبل تحميلها.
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
  String _resolvedSrc = '';
  // القيمة الأصلية (رابط أو مسار Storage) لمقارنتها عند إعادة البناء.
  String _source = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _setSource(_normalizeSource(widget.src));
  }

  @override
  void didUpdateWidget(covariant WebImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _normalizeSource(widget.src);
    if (next != _source) _setSource(next);
  }

  void _setSource(String source) {
    _source = source;
    _resolvedSrc = _isWebUrl(source) ? source : '';
    _resolveStorageSource(source);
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
    return uri != null &&
        const {'http', 'https', 'data', 'blob'}.contains(uri.scheme);
  }

  Future<void> _resolveStorageSource(String source) async {
    if (source.isEmpty || _isWebUrl(source)) return;
    try {
      final reference = source.startsWith('gs://')
          ? FirebaseStorage.instance.refFromURL(source)
          : FirebaseStorage.instance.ref(source);
      final downloadUrl = await reference.getDownloadURL();
      if (!mounted || _normalizeSource(widget.src) != source) return;
      setState(() => _resolvedSrc = downloadUrl);
    } catch (error) {
      debugPrint('تعذر تحويل مسار Firebase Storage إلى رابط تنزيل: $error');
    }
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

    return Image.network(
      _resolvedSrc,
      width: widget.width,
      height: widget.height,
      fit: widget.fit ?? BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      // يرسم الصورة داخل Flutter، ولو منعها CORS يستخدم عنصر img.
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return widget.placeholder ?? _loadingPlaceholder(progress);
      },
      errorBuilder: (context, error, stackTrace) {
        debugPrint('تعذر تحميل الصورة: $_resolvedSrc ($error)');
        return widget.errorWidget ?? _errorPlaceholder();
      },
    );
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
