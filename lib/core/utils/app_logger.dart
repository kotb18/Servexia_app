import 'package:flutter/foundation.dart';

/// ==================== سجل موحد للتطبيق ====================
/// [إصلاح L4 — تقرير المراجعة الشاملة]
///
/// كان في التطبيق 87 استدعاء print خام و6 كتل catch فارغة تماماً —
/// تسريب معلومات في سجلات الإصدار وإخفاء أعطال بصمت. الآن:
///
///  - [AppLog.d]: رسائل تشخيصية — لا تظهر إلا في نسخ التطوير
///    (kDebugMode)، ولا شيء في سجلات الإصدار المنشور.
///  - [AppLog.e]: أخطاء — تظهر في التطوير، وفي الإصدار تُستقبل هنا
///    نقطة ربط أداة تتبع الأعطال (Crashlytics/Sentry): فعّلها بإضافة
///    الحزمة ثم استبدال السطر الموسوم TODO أدناه.
///
/// استُبدلت كل نداءات print في المشروع بهذه الواجهة تلقائياً
/// (انظر سكربت الأتمتة في تقرير الإصلاحات).
class AppLog {
  AppLog._();

  /// رسالة تشخيصية (تطوير فقط)
  static void d(String message) {
    if (kDebugMode) {
      debugPrint(message);
    }
  }

  /// خطأ مع تفاصيله — نقطة ربط أداة تتبع الأعطال في الإصدار
  static void e(String message, [Object? error, StackTrace? stackTrace]) {
    if (kDebugMode) {
      debugPrint('ERROR: $message');
      if (error != null) {
        debugPrint('ERROR detail: $error');
      }
      if (stackTrace != null) {
        debugPrint('$stackTrace');
      }
      return;
    }
    // TODO(production): اربط أداة تتبع الأعطال هنا، مثلاً:
    // FirebaseCrashlytics.instance.recordError(error ?? message, stackTrace);
  }
}
