import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════════════════════
/// 🖼️ SmartImage — نسخة الموبايل (Stub)
/// ═══════════════════════════════════════════════════════════════════════════
/// نفس واجهة نسخة الويب بالضبط حتى تعمل جميع الشاشات على المنصتين
/// دون أي تعديل، مع نفس مؤشر التحميل وصفحة الخطأ الاحتياطية.
/// ═══════════════════════════════════════════════════════════════════════════
class WebImage extends StatelessWidget {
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
  Widget build(BuildContext context) {
    if (src.trim().isEmpty) {
      return SizedBox(
        width: width,
        height: height,
        child: errorWidget ?? _buildErrorPlaceholder(),
      );
    }

    return Image.network(
      src,
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return placeholder ??
            _buildLoadingPlaceholder(
              progress: loadingProgress.expectedTotalBytes != null
                  ? loadingProgress.cumulativeBytesLoaded /
                        loadingProgress.expectedTotalBytes!
                  : null,
            );
      },
      errorBuilder: (context, error, stackTrace) =>
          errorWidget ?? _buildErrorPlaceholder(),
    );
  }

  Widget _buildLoadingPlaceholder({double? progress}) {
    return Container(
      width: width,
      height: height,
      color: Colors.grey.shade200,
      alignment: Alignment.center,
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          value: (progress != null && progress < 1) ? progress : null,
          color: Colors.grey.shade500,
        ),
      ),
    );
  }

  Widget _buildErrorPlaceholder() {
    return Container(
      width: width,
      height: height,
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
