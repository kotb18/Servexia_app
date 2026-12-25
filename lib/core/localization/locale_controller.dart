/// نظام تعدد اللغات لسيرفيكسيا — الجزء الثاني: وحدة التحكم باللغة.
///
/// - تحفظ اللغة المختارة في SharedPreferences (تعمل على الجوال والويب).
/// - تزامنها مع مستند المستخدم في Firestore (users/{uid}.locale) لمحاولة
///   استرجاعها عند الدخول من جهاز آخر (best-effort).
/// - أي تغيير للغة يبث إشعاراً يعيد بناء واجهة التطبيق فوراً.

import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:maintenance/core/localization/app_localizations.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// دالة الترجمة العامة: تُستخدم في أي مكان داخل التطبيق:
/// ```dart
/// Text(tr('تسجيل الخروج'))
/// ```
/// أو مع متغيرات:
/// ```dart
/// Text(trParams('تم نسخ {copied} من {total}', {'copied': '5', 'total': '7'}))
/// ```
String tr(String key) => LocaleController.instance.translate(key);

/// ترجمة مع استبدال المتغيرات بصيغة {اسم}
String trParams(String key, Map<String, Object?> params) {
  var text = LocaleController.instance.translate(key);

  for (final entry in params.entries) {
    text = text.replaceAll('{${entry.key}}', '${entry.value ?? ''}');
  }

  return text;
}

class LocaleController extends ChangeNotifier {
  LocaleController._();

  static final LocaleController instance = LocaleController._();

  static const String _prefsKey = 'servexia_app_locale';

  AppLanguage _language = AppLanguage.arabic;

  /// اللغة الحالية
  AppLanguage get language => _language;

  /// الـ Locale الحالي (يُمرر لـ MaterialApp)
  Locale get locale => _language.locale;

  /// اتجاه النص للغة الحالية
  TextDirection get direction => _language.direction;

  /// هل اللغة الحالية عربية؟
  bool get isArabic => _language == AppLanguage.arabic;

  /// ترجمة مفتاح باللغة الحالية (مع الرجوع للعربية ثم للمفتاح نفسه)
  String translate(String key) => AppStrings.resolve(_language, key);

  /// قائمة اللغات المدعومة (لمaterialApp)
  static List<Locale> get supportedLocales =>
      AppLanguage.values.map((l) => l.locale).toList();

  /// تهيئة أولية: تُستدعى مرة واحدة قبل تشغيل التطبيق.
  /// الأولوية: اللغة المحفوظة محلياً ثم اللغة المحفوظة في حساب المستخدم.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && saved.isNotEmpty) {
        _language = AppLanguageX.fromCode(saved);
        return;
      }

      // محاولة استرجاع اللغة من حساب المستخدم (إن كان مسجلاً)
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        final remote = doc.data()?['locale']?.toString();
        if (remote != null && remote.isNotEmpty) {
          _language = AppLanguageX.fromCode(remote);
        }
      }
    } catch (_) {
      // أي فشل في القراءة يترك اللغة الافتراضية (العربية)
    }
  }

  /// تغيير اللغة وحفظها فوراً
  Future<void> setLanguage(AppLanguage language) async {
    if (language == _language) return;
    _language = language;
    notifyListeners();

    // حفظ محلي
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, language.code);
    } catch (e) {
   // [إصلاح L4] لم يُبتلع الفشل بصمت — يُسجل على الأقل
   AppLog.e('silent catch in locale_controller.dart', e);
 }

    // مزامنة مع حساب المستخدم (بدون إيقاف الواجهة عند الفشل)
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'locale': language.code,
        }, SetOptions(merge: true));
      }
    } catch (_) {
      debugPrint('LocaleController: تعذر حفظ اللغة في حساب المستخدم');
    }
  }
}
