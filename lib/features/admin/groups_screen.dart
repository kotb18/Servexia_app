import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:maintenance/features/admin/users_details_screen.dart';
import 'package:maintenance/features/admin/platform_admin_guard.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

class GroupsMintor extends StatefulWidget {
  const GroupsMintor({super.key});
  static const String screenroute = 'groupsMintor';

  @override
  State<GroupsMintor> createState() => _GroupsMintorState();
}

class _GroupsMintorState extends State<GroupsMintor> {
  // ألوان التصميم
  final Color primaryColor = const Color(0xFF1A237E); // أزرق داكن احترافي
  final Color accentColor = const Color(0xFF3949AB);
  // [حماية Main Admin] متابعة كل مجموعات المشروع لأدمن المنصة فقط.
  late final Future<bool> _isPlatformAdmin =
      PlatformAdminGuard.isCurrentUserPlatformAdmin();

  // [تحسين تكلفة Firestore] شارة عدد المجموعات بـ count() التجميعي —
  // قراءة إحصاء واحدة بدل بث كل مجموعات المشروع لعدّ docs.length.
  late final Future<int> _groupsCountFuture = FirebaseFirestore.instance
      .collection('groups')
      .count()
      .get()
      .then((s) => s.count ?? 0);

  @override
  Widget build(BuildContext context) {
    return PlatformAdminGuard.wrap(
      context,
      future: _isPlatformAdmin,
      child: Scaffold(
        backgroundColor: Colors.grey[50], // خلفية فاتحة جداً لإبراز البطاقات
        appBar: AppBar(
          title: Text(
            tr('متابعة المجموعات'),
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            // أيقونة لعرض العدد الإجمالي في الهيدر (عدّ تجميعي — بقراءة مستندات)
            FutureBuilder<int>(
              future: _groupsCountFuture,
              builder: (context, snapshot) {
                int count = snapshot.data ?? 0;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        trParams('{p1} مجموعة', {'p1': count}),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: StreamBuilder<QuerySnapshot>(
          // [تحسين تكلفة Firestore] حد أقصى وقائي 500 مجموعة للعرض
          // بدل بث كامل بلا نهاية — مجموعة المشروع الكاملة أقل من ذلك
          // طويلاً، والعدد الدقيق يظهر في شارة الهيدر.
          stream: FirebaseFirestore.instance
              .collection('groups')
              .limit(500)
              .snapshots(),
          builder: (context, snapshot) {
            // [إصلاح الشاشة الفارغة] أي خطأ في الاستعلام (permission-denied
            // من القواعد مثلاً) كان يصل هنا بـ hasData=false فيُعرض كأنه
            // "لا توجد مجموعات" — فيبدو أن الشاشة فارغة رغم وجود بيانات.
            // الآن الخطأ يُعرض صراحة مع رسالته لسهولة التشخيص.
            if (snapshot.hasError) {
              AppLog.e('groups monitor stream error', snapshot.error);
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 64,
                        color: Colors.red[400],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr('حدث خطأ أثناء تحميل المجموعات'),
                        style: TextStyle(
                          color: Colors.grey[700],
                          fontSize: 16,
                          fontFamily: 'Cairo',
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${snapshot.error}',
                        style: TextStyle(color: Colors.grey[500], fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr(
                          'تأكد أن قواعد Firestore المنشورة تسمح لأدمن المنصة بقراءة كل المجموعات (انشر firestore.rules المرفقة).',
                        ),
                        style: TextStyle(color: Colors.grey[500], fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return _buildEmptyState();
            }

            final groups = snapshot.data!.docs;

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: groups.length,
              itemBuilder: (context, index) {
                final groupData = groups[index].data() as Map<String, dynamic>;
                return _buildGroupCard(
                  groupData['name'] ?? tr('بدون اسم'),
                  groupData['adminName'] ?? tr('بدون مسؤول'),
                  groups[index].id,
                );
              },
            );
          },
        ),
      ),
    );
  }

  // تصميم بطاقة المجموعة
  Widget _buildGroupCard(String name, String admin, String id) {
    return InkWell(
      onTap: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => UserDetails(groupId: id)));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 10,
          ),
          leading: CircleAvatar(
            backgroundColor: primaryColor.withValues(alpha: 0.1),
            child: Icon(Icons.group_work_rounded, color: primaryColor),
          ),
          title: Text(
            name,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              fontFamily: 'Cairo',
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.person_outline, size: 14, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      trParams('المسؤول: {p1}', {'p1': admin}),
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                  ),
                ],
              ),
              Text(id, style: TextStyle(color: Colors.grey[500], fontSize: 12)),
            ],
          ),
          trailing: Icon(
            Icons.arrow_forward_ios_rounded,
            size: 16,
            color: Colors.grey[400],
          ),
          onTap: () {
            Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => UserDetails(groupId: id)));
          },
        ),
      ),
    );
  }

  // واجهة تظهر عند عدم وجود بيانات
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.group_off_outlined, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            tr('لا توجد مجموعات حالياً'),
            style: TextStyle(
              color: Colors.grey[500],
              fontSize: 18,
              fontFamily: 'Cairo',
            ),
          ),
        ],
      ),
    );
  }
}
