import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_pagination/firebase_pagination.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/workspace/add_task_screen.dart';
import 'package:maintenance/features/branch_copy/copy_to_branch_sheet.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

TextEditingController commentController = TextEditingController();

class TasksScreen extends StatefulWidget {
  final String groupId;
  final bool isAdmin;
  final bool isFinishTasks;

  const TasksScreen({
    super.key,
    required this.groupId,
    required this.isAdmin,
    required this.isFinishTasks,
  });

  static const String screenroute = 'tasks';

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  @override
  void dispose() {
    super.dispose();
    commentController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasksRef = FirebaseFirestore.instance
        .collection('tasks')
        .doc(widget.groupId)
        .collection('items')
        .orderBy('createdAt', descending: true);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: Text(
          tr('المهام والأعطال'),
          style: const TextStyle(
            color: Color(0xFF172033),
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF172033),
        elevation: 0,
        surfaceTintColor: Colors.white,
      ),
      // [تحسين تكلفة Firestore] قائمة المهام على صفحات (15 مهمة) مع
      // تحديث حي وتمرير لا نهائي — بدلاً من استريم يقرأ كل المهام
      // دفعة واحدة عند فتح الشاشة.
      body: FirestorePagination(
        key: const ValueKey('tasks-pagination'),
        query: tasksRef,
        limit: 15,
        viewType: ViewType.list,
        isLive: true,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        initialLoader: const Center(child: CircularProgressIndicator()),
        bottomLoader: const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        ),
        onEmpty: Center(child: Text(tr('لا توجد مهام'))),
        itemBuilder: (context, docs, index) {
          final task = docs[index];
          final List assets = task['assets'] ?? [];

              final List<String> assignedTo = (task['assignedTo'] as List)
                  .map<String>((m) => m['name'].toString())
                  .toList();
              final bool isReport = task['isReport'];
              final createdAt = task['createdAt'] != null
                  ? DateFormat(
                      'dd/MM/yyyy – HH:mm',
                    ).format((task['createdAt'] as Timestamp).toDate())
                  : '';
              final timeReq = task['taskDateTime'] != null
                  ? DateFormat(
                      'dd/MM/yyyy – HH:mm',
                    ).format((task['taskDateTime'] as Timestamp).toDate())
                  : '';

              return Card(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: const BorderSide(color: Color(0xFFE7ECF3)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      /// ================== ASSETS ==================
                      if (assets.isNotEmpty)
                        Column(
                          children: assets.map<Widget>((asset) {
                            return Column(
                              children: [
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isReport
                                          ? const Color(0xFFFEF2F2)
                                          : const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                        color: isReport
                                            ? const Color(0xFFFECACA)
                                            : const Color(0xFFBFDBFE),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isReport
                                              ? Icons.build_circle_outlined
                                              : Icons.assignment_outlined,
                                          size: 16,
                                          color: isReport
                                              ? const Color(0xFFDC2626)
                                              : const Color(0xFF2563EB),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isReport
                                              ? tr('بلاغ عطل')
                                              : tr('مهمة على أصل'),
                                          style: TextStyle(
                                            color: isReport
                                                ? const Color(0xFFB91C1C)
                                                : const Color(0xFF1D4ED8),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Card(
                                  margin: EdgeInsets.zero,
                                  color: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    side: const BorderSide(
                                      color: Color(0xFFE7ECF3),
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    contentPadding:
                                        const EdgeInsetsDirectional.fromSTEB(
                                          14,
                                          10,
                                          14,
                                          10,
                                        ),
                                    minLeadingWidth: 62,
                                    leading: Container(
                                      width: 60,
                                      height: 60,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color(0xFF14B8A6),
                                            Color(0xFF0F766E),
                                          ],
                                        ),
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 3,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF0F766E,
                                            ).withValues(alpha: 0.22),
                                            blurRadius: 10,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(5),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              (asset['number'] ?? '')
                                                  .toString(),
                                              maxLines: 1,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                color: Colors.white,
                                                letterSpacing: 0.3,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      (asset['name'] ?? tr('أصل غير مسمى'))
                                          .toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        color: Color(0xFF172033),
                                      ),
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _AssetInfoLine(
                                            icon: Icons.location_city_outlined,
                                            label: tr('الموقع'),
                                            value: (asset['site'] ?? '—')
                                                .toString(),
                                          ),
                                          const SizedBox(height: 4),
                                          _AssetInfoLine(
                                            icon: Icons.place_outlined,
                                            label: tr('المكان'),
                                            value: (asset['location'] ?? '—')
                                                .toString(),
                                          ),
                                        ],
                                      ),
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_left_rounded,
                                      color: Color(0xFF94A3B8),
                                      size: 24,
                                    ),
                                    onTap: () {
                                      debugPrint(
                                        'Asset ID: ${asset['assetId']}',
                                      );
                                    },
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),

                      /// ================== DATE ==================
                      if (createdAt.isNotEmpty)
                        Row(
                          children: [
                            const Icon(Icons.schedule, size: 16),
                            Text(
                              isReport
                                  ? tr('توقيت انشاء البلاغ')
                                  : tr('توقيت انشاء المهمة:'),
                              style: const TextStyle(fontSize: 10),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              createdAt,
                              style: const TextStyle(fontSize: 10),
                            ),
                          ],
                        ),

                      const SizedBox(height: 8),

                      /// ================== TITLE + STATUS ==================
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              task['title'],
                              style: const TextStyle(
                                fontSize: 18,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF172033),
                              ),
                            ),
                          ),
                          !isReport
                              ? _StatusChip(status: task['status'])
                              : const SizedBox.shrink(),
                        ],
                      ),

                      /// ================== DESCRIPTION ==================
                      if (task['description'] != null &&
                          task['description'].toString().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          task['description'],
                          style: const TextStyle(
                            color: Color(0xFF475569),
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],

                      const SizedBox(height: 10),
                      const Divider(),

                      /// ================== ASSIGNED TO ==================
                      !isReport
                          ? Column(
                              children: [
                                Text(
                                  tr('المكلفون بأنهاء المهمة:'),
                                  style: TextStyle(color: Colors.blueGrey),
                                ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: -8,
                                  children: assignedTo
                                      .map(
                                        (name) => Chip(
                                          avatar: const Icon(
                                            Icons.person,
                                            size: 16,
                                          ),
                                          label: Text(name),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            )
                          : Chip(
                              avatar: const Icon(Icons.person, size: 16),
                              label: Text(
                                trParams('المبلغ: {p1}', {
                                  'p1': assignedTo.isNotEmpty
                                      ? assignedTo.first
                                      : tr('غير معروف'),
                                }),
                              ),
                            ),

                      const Divider(),
                      if (timeReq.isNotEmpty && !isReport)
                        Row(
                          children: [
                            Text(tr('التاريخ المطلوب للبدء في المهمة:')),
                            const SizedBox(width: 6),
                            Text(timeReq, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      if (isReport)
                        Row(
                          children: [
                            Text(tr('حالة العطل:')),
                            const SizedBox(width: 6),
                            Text(
                              task['priority'],
                              style: TextStyle(
                                color: task['priority'] == 'عادي'
                                    ? Colors.green
                                    : task['priority'] == 'عاجل'
                                    ? Colors.orange
                                    : task['priority'] == "طارئ"
                                    ? Colors.red
                                    : Colors.black,
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 5),
                      Card(
                        color: const Color(0xFFF8FAFC),
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: Color(0xFFE7ECF3)),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () async {
                                await addComment(task.id);
                              },
                              label: Text(tr('أضف تعليق')),
                              icon: const Icon(Icons.comment),
                            ),
                            ElevatedButton.icon(
                              onPressed: () async {
                                showComments(task.id);
                              },
                              label: Text(tr('عرض التعليقات')),
                              icon: const Icon(Icons.comment_bank),
                            ),
                            // زر نسخ المهمة إلى فرع آخر (لمالك الفرع)
                            if (widget.isAdmin) ...[
                              ElevatedButton.icon(
                                onPressed: () => CopyToBranchFlow.start(
                                  context: context,
                                  sourceGroupId: widget.groupId,
                                  type: BranchCopyType.tasks,
                                  ids: [task.id],
                                  itemLabel: trParams('المهمة "{label}"', {
                                    'label': task['title'] ?? '',
                                  }),
                                ),
                                label: Text(tr('نسخ')),
                                icon: const Icon(Icons.copy_outlined),
                              ),
                            ],
                          ],
                        ),
                      ),

                      /// ================== ADMIN ACTIONS ==================
                      if (widget.isFinishTasks)
                        Align(
                          alignment: Alignment.centerRight,
                          child: PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert),
                            onSelected: (value) async {
                              if (value == 'confirm') {
                                await _confirmTask(
                                  task,
                                  task['assetIds'],
                                  isReport
                                      ? tr('تأكيد الانتهاء من العطل')
                                      : tr('تـأكيد اتمام المهمة'),
                                );
                              } else if (value == 'copy') {
                                if (!mounted) return;
                                await CopyToBranchFlow.start(
                                  context: context,
                                  sourceGroupId: widget.groupId,
                                  type: BranchCopyType.tasks,
                                  ids: [task.id],
                                  itemLabel: trParams('المهمة "{label}"', {
                                    'label': task['title'] ?? '',
                                  }),
                                );
                              } else if (value == 'delete') {
                                showDialog(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: Text(
                                      isReport
                                          ? tr('حذف البلاغ')
                                          : "حذف المهمة",
                                      style: const TextStyle(color: Colors.red),
                                    ),
                                    content: Text(
                                      isReport
                                          ? tr(
                                              'هل أنت متأكد أنك تريد حذف هذا البلاغ؟',
                                            )
                                          : "هل أنت متأكد أنك تريد حذف هذه المهمة؟",
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: Text(tr('إلغاء')),
                                      ),
                                      ElevatedButton(
                                        onPressed: () async {
                                          await task.reference.delete();

                                          Navigator.pop(context);
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                isReport
                                                    ? tr('تم حذف البلاغ')
                                                    : "تم حذف المهمة",
                                              ),
                                            ),
                                          );
                                        },
                                        child: Text(
                                          tr('حذف'),
                                          style: TextStyle(color: Colors.red),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'confirm',
                                child: Text(
                                  isReport
                                      ? tr('تأكيد اتمام البلاغ')
                                      : tr('تأكيد اتمام المهمة'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'copy',
                                child: Text(tr('نسخ المهمة إلى فرع آخر')),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  isReport
                                      ? tr('حذف البلاغ')
                                      : tr('حذف المهمة'),
                                  style: const TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 15),
                    ],
                  ),
                ),
              );
        },
      ),
    );
  }

  /// ================== STATUS CHIP ==================
  Widget _StatusChip({required String status}) {
    late Color color;
    late Color background;
    late IconData icon;
    late String text;

    switch (status) {
      case 'confirmed':
        color = const Color(0xFF15803D);
        background = const Color(0xFFDCFCE7);
        icon = Icons.check_circle_outline_rounded;
        text = tr('مؤكدة');
        break;
      case 'pending':
        color = const Color(0xFFB45309);
        background = const Color(0xFFFEF3C7);
        icon = Icons.schedule_rounded;
        text = tr('قيد التنفيذ');
        break;
      default:
        color = const Color(0xFF475569);
        background = const Color(0xFFF1F5F9);
        icon = Icons.info_outline_rounded;
        text = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> addComment(String taskId) async {
    commentController = TextEditingController();
    String? name;

    final memberDoc = await FirebaseFirestore.instance
        .collection('teams')
        .doc(widget.groupId)
        .collection('members')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .get();

    name = memberDoc.data()?['name'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr('إضافة تعليق'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: commentController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: tr('اكتب تعليقك هنا...'),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 45),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.send),
                label: Text(tr('إرسال')),
                onPressed: () async {
                  await FirebaseFirestore.instance
                      .collection('tasks')
                      .doc(widget.groupId)
                      .collection('items')
                      .doc(taskId)
                      .update({
                        'comments': FieldValue.arrayUnion([
                          {
                            'comment': commentController.text,
                            'commenter': name ?? '',
                            'commentCreatedAt': Timestamp.now(),
                            'id': FirebaseAuth.instance.currentUser!.uid,
                          },
                        ]),
                      });
                  sendTopicNotification(
                    topic: widget.groupId,
                    title: tr('تعليق جديد'),
                    body: commentController.text,
                  );

                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('تم إضافة التعليق'))),
                  );
                },
              ),
              const SizedBox(height: 60),
            ],
          ),
        );
      },
    );
  }

  void showComments(String taskId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.75,
            child: Column(
              children: [
                Text(
                  tr('التعليقات'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: StreamBuilder<DocumentSnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('tasks')
                        .doc(widget.groupId)
                        .collection('items')
                        .doc(taskId)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final comments =
                          (snapshot.data?.get('comments') as List?) ?? [];

                      if (comments.isEmpty) {
                        return Center(child: Text(tr('لا توجد تعليقات بعد')));
                      }

                      return ListView.builder(
                        itemCount: comments.length,
                        itemBuilder: (context, index) {
                          final comment = comments[index];

                          return InkWell(
                            onLongPress: () {
                              if (comment['id'] ==
                                  FirebaseAuth.instance.currentUser!.uid) {
                                showDialog(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: Text(
                                      tr('حذف التعليق'),
                                      style: TextStyle(color: Colors.red),
                                    ),
                                    content: Text(
                                      tr(
                                        'هل أنت متأكد أنك تريد حذف هذا التعليق؟',
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: Text(tr('إلغاء')),
                                      ),
                                      ElevatedButton(
                                        onPressed: () async {
                                          await FirebaseFirestore.instance
                                              .collection('tasks')
                                              .doc(widget.groupId)
                                              .collection('items')
                                              .doc(taskId)
                                              .update({
                                                'comments':
                                                    FieldValue.arrayRemove([
                                                      comment,
                                                    ]),
                                              });

                                          Navigator.pop(context);
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                tr('تم حذف التعليق'),
                                              ),
                                            ),
                                          );
                                        },
                                        child: Text(
                                          tr('حذف'),
                                          style: TextStyle(color: Colors.red),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    comment['commenter'] ?? tr('مستخدم مجهول'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    comment['comment'] ?? '',
                                    style: const TextStyle(color: Colors.blue),
                                  ),
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.bottomRight,
                                    child: Text(
                                      DateFormat('dd/MM/yyyy – HH:mm').format(
                                        (comment['commentCreatedAt']
                                                as Timestamp)
                                            .toDate(),
                                      ),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// ================== CONFIRM TASK (معدّل: تخزين بيانات الأصل جوه الصيانة) ==================
  Future<void> _confirmTask(
    DocumentSnapshot<Object?> task,
    List assetIds,
    String text,
  ) async {
    final notesController = TextEditingController();
    final costController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(text),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: notesController,
              decoration: InputDecoration(labelText: tr('ملاحظات')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: costController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: tr('التكلفة')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final cost = double.tryParse(costController.text) ?? 0;

    // النظام المحاسبي مفعّل؟ (لترحيل تكلفة الصيانة كقيد تلقائي)
    final accountingActive =
        await AccountingService.isInitializedSafe(widget.groupId);

    var postedToAccounting = 0;

    for (var assetId in assetIds) {
      /// ⬇️ قراءة واحدة فقط لجلب بيانات الأصل (تتدفع وقت التأكيد مش وقت التقرير)
      final assetDoc = await FirebaseFirestore.instance
          .collection('assets')
          .doc(widget.groupId)
          .collection('items')
          .doc(assetId)
          .get();

      final assetData = assetDoc.data() ?? {};

      final workRef = await FirebaseFirestore.instance
          .collection('assets')
          .doc(widget.groupId)
          .collection('items')
          .doc(assetId)
          .collection('works')
          .add({
            'title': task['title'],
            'note': notesController.text.trim(),
            'cost': cost,
            'assignedTo': task['assignedTo'],
            'taskDateTime': Timestamp.now(),

            /// ⬇️ حقول Denormalization — بتوّفر قراءات كتير في التقرير الشهري
            'groupId': widget.groupId,
            'assetId': assetId,
            'site': assetData['site'] ?? '',
            'location': assetData['location'] ?? '',
            'assetName': assetData['name'] ?? '',
            'assetNumber': assetData['number'] ?? '',

            'description': task['description'],
            'createdAt': task['createdAt'],
          });

      // ⬇️ ترحيل تكلفة الصيانة إلى النظام المحاسبي:
      // مدين: مصروفات صيانة (5204) — دائن: النقدية بالصندوق (1101).
      // فشل الترحيل لا يمنع حفظ العمل؛ يُصلح لاحقاً من أداة فحص القيود.
      if (cost > 0 && accountingActive) {
        final posted = await AccountingService.postMaintenanceEntry(
          groupId: widget.groupId,
          workId: workRef.id,
          workData: {
            'id': workRef.id,
            'title': task['title'],
            'cost': cost,
            'assetId': assetId,
            'assetName': assetData['name'] ?? '',
            'assetNumber': assetData['number'] ?? '',
            'taskDateTime': Timestamp.now(),
          },
        );
        if (posted) postedToAccounting++;
      }
      await FirebaseFirestore.instance
          .collection('tasks')
          .doc(widget.groupId)
          .collection('items')
          .doc(task.id)
          .delete();
    }
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          postedToAccounting > 0
              ? tr('تم تأكيد المهمة بنجاح وترحيل تكلفة الصيانة محاسبياً')
              : tr('تم تأكيد المهمة بنجاح'),
        ),
      ),
    );
  }
}

class _AssetInfoLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _AssetInfoLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF64748B)),
        const SizedBox(width: 5),
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF334155),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
