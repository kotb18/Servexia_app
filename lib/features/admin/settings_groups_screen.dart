import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:maintenance/features/admin/platform_admin_guard.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class SettingsGroups extends StatefulWidget {
  const SettingsGroups({super.key});
  static const String screenroute = 'SettingsGroups';

  @override
  State<SettingsGroups> createState() => _SettingsGroupsState();
}

class _SettingsGroupsState extends State<SettingsGroups> {
  // [حماية Main Admin] إعدادات المنصة وفترة السماح الجماعية لأدمن
  // المنصة فقط — أدمن مجموعة معيّنة لا يصل لهذه الشاشة.
  late final Future<bool> _isPlatformAdmin =
      PlatformAdminGuard.isCurrentUserPlatformAdmin();

  @override
  Widget build(BuildContext context) {
    return PlatformAdminGuard.wrap(
      context,
      future: _isPlatformAdmin,
      child: Scaffold(
        appBar: AppBar(title: Text(tr('اعدادات التطبيق'))),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  // الأيقونة
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.event_available_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 28,
                    ),
                  ),

                  const SizedBox(width: 14),

                  // النص
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('فترة السماح'),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          tr('تعديل موعد انتهاء اشتراك مالك المجموعة'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),

                  // زر التعديل
                  IconButton.filled(
                    tooltip: tr('تعديل فترة السماح'),
                    onPressed: () {
                      _adjustingGracePeriod();
                    },
                    icon: const Icon(Icons.edit_calendar_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _adjustingGracePeriod() async {
    // [إصلاح فترة السماح] النسخة السابقة كانت تقرأ كل مستندات users
    // من العميل ثم تكتب expiredAt/status عليها مباشرة في batch —
    // وكلاهما مرفوض الآن بقواعد H2 (قراءة users لصاحب المستند فقط،
    // وكتابة حقول الاشتراك من العميل ممنوعة إطلاقاً حتى للأدمن)،
    // فكان الحفظ يفشل دائماً ولا تتغير أي انتهاءات. الآن العملية
    // الجماعية كاملة على الخادم عبر adminSetAllSubscriptions:
    // تمر على كل المستخدمين بترقيم صفحات، وتكتب الانتهاء وتمدد
    // willDeleteAt لمجموعات كل مالك، وتوثق في platform_audit —
    // بلا أي قراءة أو كتابة جماعية من العميل.
    final now = DateTime.now();
    DateTime selectedDate = now.add(const Duration(days: 31));
    bool isSelected = false;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                tr('تعديل موعد انتهاء الاشتراك'),
                // textDirection: TextDirection.rtl,
              ),

              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 24),

                  ElevatedButton.icon(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );

                      if (date == null) return;

                      setState(() {
                        selectedDate = DateTime(
                          date.year,
                          date.month,
                          date.day,
                          selectedDate.hour,
                          selectedDate.minute,
                        );
                        isSelected = true;
                      });
                    },
                    icon: const Icon(Icons.calendar_month),
                    // [إصلاح] التسمية تعرض التاريخ المختار نفسه لا
                    // تاريخ اليوم الثابت.
                    label: Text(DateFormat('yyyy/MM/dd').format(selectedDate)),
                  ),
                ],
              ),

              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: Text(tr('إلغاء')),
                ),

                FilledButton(
                  onPressed: !isSelected
                      ? null
                      : () async {
                          try {
                            // [إصلاح فترة السماح] نداء خادمي واحد جماعي
                            // (لا قراءة users من العميل ولا حلقة نداءات
                            // فردية): الدالة تمر على كل المستخدمين
                            // وتمدد willDeleteAt لمجموعاتهم وتوثق العملية.
                            final callable = FirebaseFunctions.instance
                                .httpsCallable(
                                  'adminSetAllSubscriptions',
                                  options: HttpsCallableOptions(
                                    timeout: const Duration(seconds: 300),
                                  ),
                                );
                            final result = await callable.call({
                              'expiredAtMs':
                                  selectedDate.millisecondsSinceEpoch,
                            });
                            final data = Map<String, dynamic>.from(
                              (result.data as Map?) ?? const {},
                            );
                            final usersUpdated =
                                (data['usersUpdated'] as num?)?.toInt() ?? 0;
                            if (!dialogContext.mounted) return;

                            Navigator.pop(dialogContext);

                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  trParams(
                                    'تم تعديل موعد انتهاء الاشتراك بنجاح لـ {p1} مستخدم',
                                    {'p1': usersUpdated},
                                  ),
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!dialogContext.mounted) return;

                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  trParams('حدث خطأ: {p1}', {'p1': e}),
                                ),
                              ),
                            );
                          }
                        },
                  child: Text(tr('حفظ')),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
