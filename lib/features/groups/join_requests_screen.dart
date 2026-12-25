import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/platform_image.dart';

class AdminApprovalPage extends StatefulWidget {
  final String groupId;

  const AdminApprovalPage({super.key, required this.groupId});
  static const String screenroute = 'adminApproval';

  @override
  State<AdminApprovalPage> createState() => _AdminApprovalPageState();
}

class _AdminApprovalPageState extends State<AdminApprovalPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title:  Text(tr('طلبات الانضمام'))),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('teams')
            .doc(widget.groupId)
            .collection('members')
            .where('confirm', isEqualTo: false)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return  Center(child: Text(tr('لا توجد طلبات حالياً')));
          }

          final pendingMembers = snapshot.data!.docs;

          return ListView.builder(
            itemCount: pendingMembers.length,
            itemBuilder: (context, index) {
              final member = pendingMembers[index];

              return Card(
                margin: const EdgeInsets.all(10),
                child: ListTile(
                  leading: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: ClipOval(
                      child:
                          member['photoURL'] != null &&
                              member['photoURL'].isNotEmpty
                          ? WebImage(
                              src: member['photoURL'],
                              fit: BoxFit.cover,
                            )
                          : Container(
                              color: Colors.grey,
                              child: const Icon(
                                Icons.person,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                    ),
                  ),
                  title: Text(member['name'] ?? ''),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${tr('الوظيفة:')} ${member['job'] ?? ''}'),
                      Text('${tr('الهاتف:')} ${member['phone'] ?? ''}'),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.check, color: Colors.green),
                        onPressed: () => approveMemberWithBatch(
                          groupId: widget.groupId,
                          memberId: member['id'],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () =>
                            _rejectMember(widget.groupId, member['id']),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// ✅ الموافقة على طلب الانضمام:
/// تأكيد العضو (confirm: true) + إضافته لمصفوفة أعضاء الجروب + تصفير
/// صلاحياته القديمة (إن وُجدت) في عملية واحدة — العضو لا يظهر في الرئيسية
/// ولا يستطيع فتح المجموعة إلا بعد هذه العملية، ويبدأ بصلاحيات نظيفة
/// يمنحها له الأدمن من صفحة تفاصيل الموظف.
Future<void> approveMemberWithBatch({
  required String groupId,
  required String memberId,
}) async {
  final firestore = FirebaseFirestore.instance;

  final memberRef = firestore
      .collection('teams')
      .doc(groupId)
      .collection('members')
      .doc(memberId);
  final groupRef = firestore.collection('groups').doc(groupId);

  final memberSnap = await memberRef.get();
  final memberName = memberSnap.data()?['name']?.toString() ?? '';

  final batch = firestore.batch();
  batch.update(memberRef, {'confirm': true});
  batch.update(groupRef, {
    'members': FieldValue.arrayUnion([memberId]),
    'admins': FieldValue.arrayRemove([memberId]),
  });

  // 🛡️ تصفير الصلاحيات القديمة: عضو سبق حذفه ثم أعاد الانضمام
  // لا يبدأ بصلاحيات متبقية من تجارب سابقة («بكامل الصلاحيات»).
  batch.set(
    firestore
        .collection('employees_permissions')
        .doc(groupId)
        .collection('items')
        .doc(memberId),
    {
      'المخازن': false,
      'إضافة صنف مخزني': false,
      'الفواتير والمشتريات': false,
      'العملاء والموردين': false,
      'المتجر الإليكتروني': false,
      'الأصول والمعدات': false,
      'إضافة أصل أو معدة': false,
      'إضافة مهمة': false,
      'إنهاء المهام': false,
      'طلبات الانضمام': false,
      'الحضور والانصراف': false,
      'التقارير المالية': false,
      'إدخال القيود المحاسبية': false,
      'التسويات المحاسبية': false,
      'الإقفال والاستعادة': false,
      'employeeId': memberId,
      'employeeName': memberName,
      'updatedAt': FieldValue.serverTimestamp(),
    },
    SetOptions(merge: false),
  );

  await batch.commit();
}

/// ❌ رفض طلب الانضمام:
/// حذف مستند العضو + بصمة الوجه + صلاحياته القديمة،
/// وإزالته من members/admins في مستند الجروب (تنظيف ضد البيانات القديمة).
Future<void> _rejectMember(String groupId, String uid) async {
  final firestore = FirebaseFirestore.instance;

  final batch = firestore.batch();
  batch.delete(
    firestore
        .collection('teams')
        .doc(groupId)
        .collection('members')
        .doc(uid),
  );
  batch.delete(
    firestore
        .collection('faceEmbedding')
        .doc(groupId)
        .collection('users')
        .doc(uid),
  );

  // 🛡️ تنظيف شامل: المرفوض لا يجوز أن يبقى في قوائم الجروب
  // ولا تحتفظ به صلاحيات قديمة من تجارب سابقة.
  batch.update(
    firestore.collection('groups').doc(groupId),
    {
      'members': FieldValue.arrayRemove([uid]),
      'admins': FieldValue.arrayRemove([uid]),
    },
  );
  batch.delete(
    firestore
        .collection('employees_permissions')
        .doc(groupId)
        .collection('items')
        .doc(uid),
  );

  await batch.commit();

  // حذف صورة الوجه من التخزين (تفشل بهدوء إن لم توجد)
  try {
    await FirebaseStorage.instance.ref('users/$groupId/$uid').delete();
  } on FirebaseException catch (e) {
    if (e.code != 'object-not-found') rethrow;
  }
}
