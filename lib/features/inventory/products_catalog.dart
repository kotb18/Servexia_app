import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:maintenance/core/utils/app_logger.dart';

/// ==================== كتالوج المنتجات (بيانات لا كود) ====================
/// [إصلاح L1 — تقرير المراجعة الشاملة]
///
/// كان كتالوج المنتجات (1318 منتجاً) مكتوباً كنص Dart داخل
/// products_screen.dart بملف من 19,258 سطراً — يضخم حجم التطبيق
/// ويصعب تحديثه. الآن:
///  - البيانات في assets/products_catalog.json (685KB) تُحمَّل عند
///    الحاجة وتُخزَّن في الذاكرة — يمكن نقلها لاحقاً إلى Firestore أو
///    CDN بلا أي تغيير في الشاشات.
///  - هذا الملف يعرّض نفس المتغير العام `products` الذي كانت تقرأه
///    الشاشات، فتعمل نقاط الاستيراد القديمة بلا تعديل.
///
/// ملاحظة إصلاح مصاحب: كان المتغير القديم يحتوي غلافاً واحداً فيه
/// الميتاداتا وقائمة products داخله، فكان البحث بالباركود
/// (add_warehouse_item_screen) يمر على الغلاف بدل المنتجات ولا يجد
/// شيئاً — الآن `products` هي قائمة المنتجات نفسها فيعمل البحث.
///
/// التحديث المستقبلي للبيانات: استبدل ملف JSON ثم أعد بناء التطبيق،
/// أو انقل التحميل إلى Firestore لتحديث بلا إصدار (نفس الواجهة هنا).
List<Map<String, dynamic>> products = <Map<String, dynamic>>[];

Map<String, dynamic>? _catalogMeta;
bool _catalogLoaded = false;

/// ميتاداتا الكتالوج (اللغات المدعومة وملاحظات الباركود/الأسواق)
Map<String, dynamic>? get catalogMeta => _catalogMeta;

/// تحميل الكتالوج من الـ asset — مرة واحدة لكل جلسة (idempotent).
/// تُستدعى قبل أي استخدام للبحث في الكتالوج.
Future<void> ensureProductsCatalogLoaded() async {
  if (_catalogLoaded) return;
  try {
    final raw = await rootBundle.loadString(
      'assets/products_catalog.json',
    );
    final decoded = jsonDecode(raw);
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      final wrapper = Map<String, dynamic>.from(decoded.first as Map);
      _catalogMeta = wrapper;
      final list = wrapper['products'];
      products = (list is List)
          ? list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
    }
    _catalogLoaded = true;
  } catch (e) {
    // فشل التحميل: تظل القائمة فارغة — البحث بالباركود يعيد "غير موجود"
    // ولا يتعطل التطبيق. (يُسجل عبر debugPrint في وضع التطوير.)
    _catalogLoaded = true;
    assert(() {
      // ignore: avoid_print
      AppLog.d('products_catalog load failed: $e');
      return true;
    }());
  }
}
