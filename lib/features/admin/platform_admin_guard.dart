import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// حارس صفحات أدمن المنصة (Main Admin) — ملف واحد مشترك لكل الشاشات.
///
/// هذه الصفحات (لوحة Main Admin، متابعة المجموعات، تفاصيل المجموعة،
/// إعدادات المنصة/فترة السماح) خاصة بأدمن المنصة فقط: هو من يتابع
/// **كل** مجموعات المشروع. أدمن مجموعة معيّنة (داخل مجموعته) لا
/// علاقة له بهذه الصفحات إطلاقاً، ولا يجب أن يصل إليها حتى لو
/// عرف رابطها أو فُتحت له بمسار مباشر.
///
/// الفحص بنفس مسارات isPlatformAdmin() في قواعد Firestore:
///  1. Custom Claim: token.admin == true (الأوثق — من الخادم فقط)
///  2. البريد ضمن admins/masry.admins
///  3. المعرّف ضمن admins/masry.adminUids
///
/// ملحوظة أمان: هذا الحارس طبقة واجهة (UX) — الحماية الحقيقية على
/// البيانات في قواعد Firestore والدوال السحابية، فحتى لو تجاوز
/// أحدهم هذه الشاشة فلن يقرأ شيئاً ولن تُنفّذ له عملية إدارية.
class PlatformAdminGuard {
  PlatformAdminGuard._();

  /// هل المستخدم الحالي أدمن منصة؟
  static Future<bool> isCurrentUserPlatformAdmin() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return false;

      // المسار الأوثق أولاً: Custom Claim لا يحتاج أي قراءة.
      final tokenResult = await user.getIdTokenResult().timeout(
        const Duration(seconds: 8),
      );
      if (tokenResult.claims!['admin'] == true) return true;

      // احتياط: قائمة admins/masry (قراءتها لأدمن المنصة فقط بالقواعد).
      final snap = await FirebaseFirestore.instance
          .collection('admins')
          .doc('masry')
          .get()
          .timeout(const Duration(seconds: 8));
      if (!snap.exists) return false;
      final data = snap.data() ?? const <String, dynamic>{};
      final adminUids = (data['adminUids'] as List?) ?? const [];
      final adminEmails = (data['admins'] as List?) ?? const [];
      final email = user.email;
      return adminUids.contains(user.uid) ||
          (email != null && adminEmails.contains(email));
    } catch (_) {
      // أي فشل (لا صلاحية قراءة القائمة، مهلة...) = ليس أدمن منصة.
      return false;
    }
  }

  /// يبني واجهة الحارس حول محتوى الشاشة الأصلي:
  /// - أثناء الفحص: مؤشر تحميل.
  /// - أدمن منصة: المحتوى كما هو.
  /// - غير ذلك: شاشة رفض واضحة (هذه الصفحة لأدمن المنصة فقط).
  ///
  /// [future] نتيجة فحص تُحسب مرة واحدة في initState للشاشة.
  static Widget wrap(
    BuildContext context, {
    required Future<bool> future,
    required Widget child,
  }) {
    return FutureBuilder<bool>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == true) return child;
        AppLog.d('PlatformAdminGuard: non platform-admin blocked');
        return Scaffold(
          appBar: AppBar(
            title: Text(tr('لوحة تحكم الأدمن')),
            centerTitle: true,
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 72,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    tr('هذه الصفحة خاصة بأدمن المنصة فقط'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'صفحات متابعة كل المجموعات وإعدادات المنصة لأدمن المنصة وحده — أدمن المجموعة يدير مجموعته من مساحته الخاصة.',
                    ),
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: Text(tr('رجوع')),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
