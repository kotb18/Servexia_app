import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ==================== خصوصية بيانات الحضور وبصمة الوجه ====================
/// [إصلاح P2-10 + خطة 10 — الحوكمة والأمان]
///
/// بيانات بصمة الوجه شديدة الحساسية. كانت تُجمع وتُخزن (بصمة رقمية
/// + صورة على Storage) دون موافقة صريحة أو سياسة ظاهرة أو مسار حذف.
///
/// هذه الخدمة تفرض:
///  1. **موافقة صريحة واعية** قبل أي تسجيل: حوار يشرح ماذا يُجمع،
///     وأين يُخزن، ولماذا، ومدة الاحتفاظ، وحق الحذف في أي وقت.
///     الموافقة تُوثّق (وقت + مستخدم + مجموعة) في faceConsent.
///  2. **حق الحذف الكامل**: حذف البصمة من الجهاز المحلي ومن Firestore
///     والصورة من Storage وسجل الموافقة — بنقرة واحدة.
///  3. **سياسة ظاهرة**: نص السياسة متاح برمجياً [policyText] لعرضه
///     في التطبيق (شاشة الحضور + شاشة الخصوصية العامة).
///
/// ملاحظة تشفير: البصمة نفسها قائمة متجهات رقمية غير قابلة لإعادة
/// بناء الصورة منها، وتُحفظ في Firestore لمقارنة الحضور فقط. قواعد
/// firestore.rules تقصر قراءتها على صاحبها والمشرفين فقط.
class FacePrivacyService {
  static const int retentionDays = 365;

  /// نص سياسة خصوصية بيانات الوجه والحضور (يُعرض كاملاً للمستخدم)
  static const String policyText = 'سياسة بيانات الحضور وبصمة الوجه\n\n'
      '1) ماذا نجمع: بصمة وجه رقمية (متجه رياضي لا يمكن إعادة بناء '
      'صورة وجه منه) وصورة شخصية واحدة لأغراض التعرف، وبيانات حضور '
      'الانصراف (الوقت والموقع الجغرافي وقت التحديد).\n\n'
      '2) لماذا: تأكيد هوية المسجل للحضور ومنع تسجيل الحضور نيابة عن '
      'الآخرين، ومتابعة ساعات العمل داخل مجموعتك فقط.\n\n'
      '3) أين تُخزن: البصمة على جهازك وفي قاعدة بيانات المجموعة '
      '(faceEmbedding) والصورة في مساحة تخزين مؤمّنة، ولا تُشارك مع '
      'أي طرف ثالث.\n\n'
      '4) الاحتفاظ: تُحفظ طوال عضويتك النشطة في المجموعة، ويمكنك '
      'طلب حذفها فوراً في أي وقت من زر "حذف بصمة الوجه" دون أي أثر '
      'على بقية بياناتك.\n\n'
      '5) الوصول: أنت ومشرفو مجموعتك فقط. لا يمكن لأي مجموعة أخرى '
      'أو مستخدم آخر الوصول إلى بصمتك.\n\n'
      '6) حقك: يمكنك سحب الموافقة وحذف كل بيانات الوجه في أي وقت، '
      'ويمكنك تسجيل الحضور يدوياً لدى مشرف المجموعة كبديل.';

  static DocumentReference<Map<String, dynamic>> _consentRef(
      String groupId, String uid) {
    return FirebaseFirestore.instance
        .collection('faceConsent')
        .doc(groupId)
        .collection('users')
        .doc(uid);
  }

  /// هل وثّق المستخدم موافقته على بيانات الوجه في هذه المجموعة؟
  static Future<bool> hasConsent(String groupId, String uid) async {
    try {
      final doc = await _consentRef(groupId, uid).get();
      return doc.exists && doc.data()?['consented'] == true;
    } catch (_) {
      return false;
    }
  }

  /// توثيق موافقة صريحة (وقت + نص السياسة المعتمدة)
  static Future<void> recordConsent(String groupId, String uid) async {
    await _consentRef(groupId, uid).set({
      'consented': true,
      'consentedAt': FieldValue.serverTimestamp(),
      'policyVersion': 'face-privacy-1.0',
      'retentionDays': retentionDays,
    });
  }

  /// [حق الحذف] حذف كل بيانات الوجه للمستخدم في مجموعة محددة:
  ///  1. البصمة المحلية من SharedPreferences
  ///  2. البصمة السحابية من Firestore (faceEmbedding)
  ///  3. الصورة من Firebase Storage
  ///  4. رابط الصورة من ملف العضو (faceImageUrl)
  ///  5. سجل الموافقة نفسه (حذف كامل)
  static Future<void> deleteAllFaceData(String groupId, String uid) async {
    // (1) المحلي
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('face_data_$groupId $uid');
    await prefs.remove('faceImage$groupId $uid');

    // (2) البصمة السحابية
    await FirebaseFirestore.instance
        .collection('faceEmbedding')
        .doc(groupId)
        .collection('users')
        .doc(uid)
        .delete();

    // (3) الصورة من Storage
    try {
      await FirebaseStorage.instance
          .ref()
          .child('users')
          .child(groupId)
          .child(uid)
          .delete();
    } catch (_) {
      // لا صورة أو تعذر الوصول: لا يمنع الحذف
    }

    // (4) رابط الصورة من ملف العضو
    await FirebaseFirestore.instance
        .collection('teams')
        .doc(groupId)
        .collection('members')
        .doc(uid)
        .set({
      'faceImageUrl': FieldValue.delete(),
    }, SetOptions(merge: true));

    // (5) سجل الموافقة
    await _consentRef(groupId, uid).delete();
  }

  /// حوار الموافقة الكامل قبل تسجيل بصمة الوجه:
  /// يعرض السياسة كاملة ويطلب موافقة صريحة، ثم يوثقها.
  /// يُرجع true إذا وافق المستخدم ووُثّقت الموافقة.
  static Future<bool> showConsentDialogAndRecord(
      BuildContext context, String groupId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return false;

    // سبق أن وافق ولم يسحب موافقته
    if (await hasConsent(groupId, uid)) return true;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          const Icon(Icons.privacy_tip_rounded, color: Color(0xFF1D4ED8)),
          const SizedBox(width: 8),
          Expanded(child: Text('موافقة على استخدام بصمة الوجه')),
        ]),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Text(
              policyText,
              style: const TextStyle(fontSize: 12.5, height: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('أرفض (سأسجل الحضور يدوياً)'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('أوافق وأرغب بالتسجيل'),
            style: FilledButton.styleFrom(backgroundColor: Color(0xFF1D4ED8)),
          ),
        ],
      ),
    );
    if (accepted != true) return false;
    await recordConsent(groupId, uid);
    return true;
  }
}
