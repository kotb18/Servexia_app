import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:maintenance/features/admin/admin_plans_page.dart';
import 'package:maintenance/features/admin/feedback_screen.dart';
import 'package:maintenance/features/admin/groups_screen.dart';
import 'package:maintenance/features/admin/notification_screen.dart';
import 'package:maintenance/features/admin/settings_groups_screen.dart';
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
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title:  Text(tr('لوحة تحكم الأدمن')), centerTitle: true),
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
                            MaterialPageRoute(builder: (_) => AdminPlansPage()),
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
                            MaterialPageRoute(builder: (_) => SettingsGroups()),
                          );
                        },
                      ),
                    ],
                  );
                },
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

  Future<void> deleteExpiredAttendance(BuildContext context) async {
    setState(() {
      _isLoading = true;
    });
    final firestore = FirebaseFirestore.instance;
    final batch = firestore.batch();

    final attendanceSnapshot = await firestore.collection('attendance').get();

    int deletedCount = 0;

    for (final groupDoc in attendanceSnapshot.docs) {
      final expiredRecords = await groupDoc.reference
          .collection('records')
          .where('expiredAt', isLessThan: Timestamp.now())
          .get();
      AppLog.d('11111111111');
      for (final record in expiredRecords.docs) {
        batch.delete(record.reference);
        deletedCount++;
      }
    }

    if (deletedCount > 0) {
      await batch.commit();
    }
    await deleteGroupBatch();

    if (!mounted) return;

    await showDialog<void>(
      context: this.context,
      builder: (dialogContext) => AlertDialog(
        content: Text(trParams('تم مسح {p1} سجل حضور منتهي بنجاح', {'p1': deletedCount})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child:  Text(tr('حسنًا')),
          ),
        ],
      ),
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> deleteGroupBatch() async {
    final firestore = FirebaseFirestore.instance;
    final batch = firestore.batch();
    await firestore
        .collection('groups')
        .where('willDeleteAt', isLessThan: Timestamp.fromDate(DateTime.now()))
        .get()
        .then((snapshot) async {
          for (final doc in snapshot.docs) {
            batch.delete(doc.reference);
            final groupRef = firestore.collection('groups').doc(doc.id);
            batch.delete(groupRef);

            // ===== teams =====
            final teamRef = firestore.collection('teams').doc(doc.id);
            final teamsSnapshot = await teamRef.collection('members').get();

            for (final item in teamsSnapshot.docs) {
              batch.delete(item.reference);
            }

            batch.delete(teamRef);
            //====== users ======
            final usersRef = firestore.collection('faceEmbedding').doc(doc.id);
            final usersSnapshot = await usersRef.collection('users').get();

            for (final item in usersSnapshot.docs) {
              batch.delete(item.reference);
            }

            batch.delete(teamRef);

            // ===== tasks =====
            final tasksRef = firestore.collection('tasks').doc(doc.id);
            final taskItemsSnapshot = await tasksRef.collection('items').get();

            for (final item in taskItemsSnapshot.docs) {
              final worksSnapshot = await item.reference
                  .collection('works')
                  .get();

              for (final work in worksSnapshot.docs) {
                batch.delete(work.reference);
              }

              batch.delete(item.reference);
            }
            batch.delete(tasksRef);

            // ===== assets =====
            final assetsRef = firestore.collection('assets').doc(doc.id);
            final assetItemsSnapshot = await assetsRef
                .collection('items')
                .get();

            for (final item in assetItemsSnapshot.docs) {
              final worksSnapshot = await item.reference
                  .collection('works')
                  .get();

              for (final work in worksSnapshot.docs) {
                batch.delete(work.reference);
              }

              batch.delete(item.reference);
            }
            batch.delete(assetsRef);
            /////////////warehouse///////////////
            final warehouseRef = firestore.collection('inventory').doc(doc.id);
            final warehouseItemsSnapshot = await warehouseRef
                .collection('items')
                .get();

            for (final item in warehouseItemsSnapshot.docs) {
              final worksSnapshot = await item.reference
                  .collection('movements')
                  .get();

              for (final work in worksSnapshot.docs) {
                batch.delete(work.reference);
              }

              batch.delete(item.reference);
            }
            batch.delete(warehouseRef);

            // ===== attendance =====
            final attendanceRef = firestore
                .collection('attendance')
                .doc(doc.id);

            final recordsSnapshot = await attendanceRef
                .collection('records')
                .get();

            for (final record in recordsSnapshot.docs) {
              batch.delete(record.reference);
            }

            batch.delete(attendanceRef);
            //========= faceEmbedding ======
            final faceEmbeddingRef = firestore
                .collection('faceEmbedding')
                .doc(doc.id);
            final faceEmbeddingItemsSnapshot = await faceEmbeddingRef
                .collection('users')
                .get();
            for (final item in faceEmbeddingItemsSnapshot.docs) {
              batch.delete(item.reference);
            }
            batch.delete(faceEmbeddingRef);
            // =====  invoices =====
            final invoicesRef = firestore.collection('invoices').doc(doc.id);
            final invoiceItemsSnapshot = await invoicesRef
                .collection('items')
                .get();

            for (final item in invoiceItemsSnapshot.docs) {
              batch.delete(item.reference);
            }
            batch.delete(invoicesRef);
            //======customers ======
            final customersRef = firestore
                .collection('customersSuppliers')
                .doc(doc.id);
            final customersItemsSnapshot = await customersRef
                .collection('persons')
                .get();

            for (final item in customersItemsSnapshot.docs) {
              batch.delete(item.reference);
            }
            batch.delete(customersRef);
            //========employees ======
            final employeesRef = firestore
                .collection('employees_permissions')
                .doc(doc.id);
            final employeesItemsSnapshot = await employeesRef
                .collection('items')
                .get();
            for (final item in employeesItemsSnapshot.docs) {
              batch.delete(item.reference);
            }
            batch.delete(employeesRef);
            //==========store_orders========
            final storeOrdersRef = firestore
                .collection('store_orders')
                .doc(doc.id);
            final storeOrdersItemsSnapshot = await storeOrdersRef
                .collection('items')
                .get();
            for (final item in storeOrdersItemsSnapshot.docs) {
              batch.delete(item.reference);
            }
            batch.delete(storeOrdersRef);
            //=========stores========
            final storesRef = firestore.collection('stores').doc(doc.id);
            final storesItemsSnapshot = await storesRef
                .collection('items')
                .get();
            for (final item in storesItemsSnapshot.docs) {
              batch.delete(item.reference);
            }
            batch.delete(storesRef);

            // ===== COMMIT =====
            await batch.commit();
            await FirebaseStorage.instance.ref('users/${doc.id}').delete();
            await FirebaseStorage.instance.ref('stores/${doc.id}').delete();
          }
        });

    // ===== groups =====
  }
}
