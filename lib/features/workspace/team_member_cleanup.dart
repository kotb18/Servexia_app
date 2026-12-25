import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// 🧹 [إصلاح C2 + M7 — تقرير المراجعة الشاملة]
///
/// إزالة عضو من المجموعة صارت **خادمية بالكامل** عبر الدالة السحابية
/// «removeMember» — كانت تنفَّذ من العميل بباتش تفشل قاعدتان منه:
///
///  - [C2] تعديل groups/{gid}.members لا يسمح به إلا المشرف، فكان زر
///    "المغادرة" الذاتية يفشل دائماً (مغادرة العضو لنفسه صارت عبر
///    الدالة leaveGroup — انظر home_screen).
///  - [M7] حذف صورة العضو المُزال وصورة وجهه من Storage تسمح قواعد
///    التخزين لصاحب الملف فقط — الآن يحذفها السيرفر بصلاحيات Admin
///    مع بصمة الوجه والصلاحيات وكل بيانات العضوية.
///
/// تُستخدم من صفحة الفريق (TeamScreen) لحذف عضو بواسطة المشرف.
Future<void> removeMemberFromGroupAndTeam({
  required String groupId,
  required String memberId,
  bool unsubscribeFromTopic = false,
}) async {
  final callable = FirebaseFunctions.instance.httpsCallable(
    'removeMember',
    options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
  );
  await callable.call({
    'groupId': groupId,
    'memberId': memberId,
  });

  // 🔹 إلغاء اشتراك هذا الجهاز من إشعارات المجموعة (اختياري)
  if (unsubscribeFromTopic && !kIsWeb) {
    await FirebaseMessaging.instance.unsubscribeFromTopic(groupId);
  }
}

/// [M7] لم يعد العميل يحذف ملفات العضو المُزال من Storage — الدالة
/// السحابية removeMember تمسحها بصلاحيات Admin (صورة العضو + كل ما
/// تحت users/{groupId}/{memberId}). تُبقى الدالة كلا-عملية (no-op)
/// حفاظاً على توافق الاستدعاءات القديمة.
Future<void> deleteMemberStorage({
  required String groupId,
  required String memberId,
}) async {
  // لا شيء: الحذف يتم خادمياً داخل removeMember.
}
