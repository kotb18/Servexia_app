// [إصلاح L1 — تقرير المراجعة الشاملة]
//
// كان هذا الملف 19,258 سطراً من بيانات كتالوج المنتجات مكتوبة كنص
// Dart — حجم تطبيق أكبر وصعوبة تحديث. البيانات انتقلت إلى:
//   assets/products_catalog.json
// ويُحمَّل الكتالوج الآن عبر products_catalog.dart (نفس المتغير العام
// `products` تعتمد عليه الشاشات — انظر add_warehouse_item_screen).
//
// هذا الملف يبقى كبوابة توافق: أي `import products_screen.dart` قديم
// يحصل على نفس `products` والواجهات الجديدة.
export 'package:maintenance/features/inventory/products_catalog.dart';
