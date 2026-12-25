import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:maintenance/features/admin/admin_plans_page.dart';
import 'package:maintenance/features/admin/feedback_screen.dart';
import 'package:maintenance/features/admin/groups_screen.dart';
import 'package:maintenance/features/admin/notification_screen.dart';
import 'package:maintenance/features/admin/settings_groups_screen.dart';
import 'package:maintenance/features/admin/platform_admin_guard.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

class MainAdmin extends StatefulWidget {
  const MainAdmin({super.key});
  static const String screenroute = 'mainAdmin';

  @override
  State<MainAdmin> createState() => _MainAdminState();
}

class _MainAdminState extends State<MainAdmin> {
  bool _isLoading = false;
  // [حماية Main Admin] الفحص مرة واحدة عند فتح الشاشة — إخفاء زر
  // الصفحة الرئيسية وحده لا يكفي؛ المسار المباشر (/admin/mainAdmin)
  // كان يفتح اللوحة لأي مسجل دخول.
  late final Future<bool> _isPlatformAdmin =
      PlatformAdminGuard.isCurrentUserPlatformAdmin();

  @override
  Widget build(BuildContext context) {
    return PlatformAdminGuard.wrap(
      context,
      future: _isPlatformAdmin,
      child: Scaffold(
        appBar: AppBar(title: Text(tr('لوحة تحكم الأدمن')), centerTitle: true),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;

                    int crossAxisCount;

                    if (width < 600) {
                      crossAxisCount = 2; // موبايل
                    } else if (width < 1000) {
                      crossAxisCount = 3; // تابلت / شاشة متوسطة
                    } else {
                      crossAxisCount = 4; // ويب
                    }

                    return GridView.count(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      children: [
                        _adminButton(
                          icon: Iconsax.message_question,
                          title: tr('الاقتراحات\nوالشكاوى'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const FeedbacksPage(),
                              ),
                            );
                          },
                        ),
                        _adminButton(
                          icon: Iconsax.message_question,
                          title: tr('متابعة الإشتراكات'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AdminPlansPage(),
                              ),
                            );
                          },
                        ),
                        _adminButton(
                          icon: Icons.group,
                          title: tr('متابعة المجموعات'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const GroupsMintor(),
                              ),
                            );
                          },
                        ),
                        _adminButton(
                          icon: Iconsax.notification,
                          title: tr('ارسال اشعار الى المستخدمين'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const Notificationpage(),
                              ),
                            );
                          },
                        ),
                        _adminButton(
                          icon: Iconsax.user,
                          title: tr('مسح السجلات المنتهية'),
                          onTap: () {
                            deleteExpiredAttendance(context);
                          },
                        ),

                        _adminButton(
                          icon: Iconsax.setting,
                          title: tr('الإعدادات'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => SettingsGroups(),
                              ),
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _adminButton({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 36, color: Colors.blue),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  // [إصلاح مسح السجلات المنتهية] المسار القديم كان معطلاً بالكامل:
  //  1. يستعلم بحقل `expiredAt` على سجلات الحضور — وهذا الحقل غير
  //     موجود أصلاً في أي سجل حضور (السجلات تُكتب بـ dateKey/date
  //     وcheckInTime)، فالنتيجة دائماً صفر.
  //  2. قراءة كل جذور attendance وحذف السجلات من العميل ترفضها
  //     القواعد (records: الحذف لصلاحية الحضور/مشرف المجموعة فقط،
  //     والجذر: isGroupMember) — فأي خطأ كان يُبتلع وتبقى الشاشة
  //     في حالة تحميل بلا أي رسالة.
  // الآن: الدالة السحابية adminCleanupExpiredData تمسح خادمياً
  // (Admin SDK يتجاوز القواعد) — سجلات أقدم من 90 يوماً والمجموعات
  // المنتهية (willDeleteAt). لا احتياط عميل: المسار القديم كان
  // يرجع صفراً دائماً (حقل expiredAt غير موجود) ويُبتلع خطؤه،
  // فأي فشل هنا (دالة غير منشورة مثلاً) يظهر برسالة صريحة بدل
  // نجاح وهمي.
  Future<void> deleteExpiredAttendance(BuildContext context) async {
    setState(() {
      _isLoading = true;
    });
    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'adminCleanupExpiredData',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 300)),
      );
      final result = await callable.call<Map<String, dynamic>>({});
      final data = Map<String, dynamic>.from((result.data as Map?) ?? const {});
      final deletedCount = (data['deletedAttendance'] as num?)?.toInt() ?? 0;
      final deletedGroups = (data['deletedGroups'] as num?)?.toInt() ?? 0;

      if (!mounted) return;
      await showDialog<void>(
        context: this.context,
        builder: (dialogContext) => AlertDialog(
          content: Text(
            trParams('تم مسح {p1} سجل حضور منتهي و{p2} مجموعة منتهية بنجاح', {
              'p1': deletedCount,
              'p2': deletedGroups,
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('حسنًا')),
            ),
          ],
        ),
      );
    } catch (e) {
      AppLog.e('deleteExpiredAttendance failed', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              trParams(
                'فشل مسح السجلات المنتهية: {p1} — تأكد أن دالة adminCleanupExpiredData منشورة (firebase deploy --only functions)',
                {'p1': e},
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
}
