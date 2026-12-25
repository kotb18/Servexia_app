import 'package:cloud_firestore/cloud_firestore.dart';

/// 🛡️ حرس العضوية المشترك — مصدر الحقيقة الواحد للتحقق من دخول المجموعة.
///
/// يستخدمه: workspace_screen (لوحة المجموعة) + teamwork_screen (صفحة الفريق)
/// + join_group_screen (تنظيف ذاتي عند إرسال الطلب).
///
/// القاعدة الذهبية:
/// - طالب الانضمام يملك مستند عضوية في teams/{groupId}/members/{uid}
///   بحالة confirm == false فقط — ولا يُضاف إلى groups/{groupId}.members
///   إلا بعد موافقة الأدمن.
/// - لذلك أي مستخدم حالة مستند عضويته confirm == false يُعتبر
///   «طلب قيد المراجعة» ويُمنع من الدخول حتى لو ظهر اسمه في members
///   بسبب بيانات قديمة (dirty data) من نسخ أقدم من التطبيق.
///
/// النتيجة دائماً أحد ثلاث حالات:
enum MembershipAccess { staff, confirmedMember, pendingRequest, outsider }

/// تصنيف مستخدم بالنسبة لمجموعة معينة.
///
/// - [staff]: المالك أو مشرف (موجود في admins) — دخول كامل.
/// - [confirmedMember]: عضو معتمد (في members و confirm == true) — دخول كامل.
/// - [pendingRequest]: طلب انضمام معلّق (confirm == false) — ممنوع من الدخول.
/// - [outsider]: لا علاقة له بالمجموعة — ممنوع من الدخول.
Future<MembershipAccess> classifyMembership({
  required String groupId,
  required String uid,
}) async {
  final firestore = FirebaseFirestore.instance;

  final groupSnap = await firestore.collection('groups').doc(groupId).get();

  // المجموعة غير موجودة أصلاً → لا دخول.
  if (!groupSnap.exists) return MembershipAccess.outsider;

  final data = groupSnap.data()!;
  final List members = List.from(data['members'] ?? []);
  final List admins = List.from(data['admins'] ?? []);
  final String ownerId = (data['adminId'] ?? '').toString();

  final bool isStaff = ownerId == uid || admins.contains(uid);

  if (isStaff) return MembershipAccess.staff;
  if (!members.contains(uid)) return MembershipAccess.outsider;

  // المستخدم موجود في members — تأكد أن عضويته معتمدة فعلاً:
  // مستند عضويته موجود بحالة confirm == false → طلب معلّق (بيانات قديمة).
  try {
    final memberSnap = await firestore
        .collection('teams')
        .doc(groupId)
        .collection('members')
        .doc(uid)
        .get();

    if (memberSnap.exists) {
      final confirm = memberSnap.data()?['confirm'];
      if (confirm == false) return MembershipAccess.pendingRequest;
    }
  } catch (_) {
    // تعذر قراءة مستند العضوية — نتعامل بحذر ونعامله كطلب معلّق.
    return MembershipAccess.pendingRequest;
  }

  return MembershipAccess.confirmedMember;
}

/// هل لديه طلب انضمام معلّق على هذه المجموعة؟ (confirm == false)
Future<bool> isPendingJoinRequest({
  required String groupId,
  required String uid,
}) async {
  try {
    final memberSnap = await FirebaseFirestore.instance
        .collection('teams')
        .doc(groupId)
        .collection('members')
        .doc(uid)
        .get();

    return memberSnap.exists && memberSnap.data()?['confirm'] == false;
  } catch (_) {
    return false;
  }
}
