import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_pagination/firebase_pagination.dart';
import 'package:flutter/material.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class FeedbacksPage extends StatelessWidget {
  const FeedbacksPage({super.key});
  static const String screenroute = 'feedbacks';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title:  Text(tr('الاقتراحات والشكاوى'))),
      // [تحسين تكلفة Firestore] مجموعة feedback عامة تكبر باستمرار:
      // القائمة أصبحت مترقمة (20 لكل دفعة مع تمرير تلقائي) مع بقاء
      // التحديث الفوري، بدل بث كل الرسائل مرة واحدة.
      body: FirestorePagination(
        query: FirebaseFirestore.instance
            .collection('feedback')
            .orderBy('createdAt', descending: true),
        limit: 20,
        viewType: ViewType.list,
        isLive: true,
        padding: const EdgeInsets.all(12),
        initialLoader: const Center(child: CircularProgressIndicator()),
        bottomLoader: const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        ),
        onEmpty: Center(child: Text(tr('لا توجد رسائل حتى الآن'))),
        itemBuilder: (context, docs, index) {
          final doc = docs[index];
          final data = doc.data() as Map<String, dynamic>;

          return Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: const Icon(Icons.feedback_outlined),
              title: Text(data['message'] ?? ''),
              subtitle: Text(
                data['email'] ?? tr('مستخدم مجهول'),
                style: const TextStyle(fontSize: 12),
              ),
              trailing: IconButton(
                onPressed: () async {
                  await FirebaseFirestore.instance
                      .collection('feedback')
                      .doc(doc.id)
                      .delete();
                },
                icon: Icon(Icons.delete_outline_rounded),
              ),
            ),
          );
        },
      ),
    );
  }
}
