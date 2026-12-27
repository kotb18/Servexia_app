import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:maintenance/features/admin/platform_admin_guard.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class UserDetails extends StatefulWidget {
  const UserDetails({super.key, required this.groupId});
  final String groupId;
  static const String screenroute = 'UserDetails';

  @override
  State<UserDetails> createState() => _UserDetailsState();
}

class _UserDetailsState extends State<UserDetails> {
  late Future<_GroupOverview> _overviewFuture;
  // String? _ownerId;
  // [حماية Main Admin] تفاصيل أي مجموعة في المشروع لأدمن المنصة
  // فقط — أدمن مجموعة معيّنة لا يصل لهذه الشاشة أصلاً. التحميل
  // مؤجل لما بعد الحارس حتى لا تُقرأ بيانات قبل التأكد.
  late final Future<bool> _isPlatformAdmin =
      PlatformAdminGuard.isCurrentUserPlatformAdmin();

  @override
  void initState() {
    super.initState();
    _overviewFuture = _loadOverviewWhenAllowed();
  }

  Future<_GroupOverview> _loadOverviewWhenAllowed() async {
    final allowed = await _isPlatformAdmin;
    if (!allowed) {
      return const _GroupOverview(
        group: <String, dynamic>{},
        sections: <String, _SectionData>{},
      );
    }
    return _loadOverview();
  }

  Future<_GroupOverview> _loadOverview() async {
    final firestore = FirebaseFirestore.instance;
    final groupSnapshot = await firestore
        .collection('groups')
        .doc(widget.groupId)
        .get();

    // [إصلاح متابعة المجموعات] كل قسم يُحمّل مستقلاً: Future.wait
    // واحد كان يفشل كلياً عند رفض أي قسم واحد (permission-denied)
    // فتظهر شاشة خطأ عامة بدل بيانات المجموعة نفسها. القسم المرفوض
    // يُعرض فارغاً ويُسجّل سببه، وباقي الأقسام تعمل طبيعياً.
    //
    // [تحسين تكلفة Firestore] العدّ الدقيق لكل قسم بـ count() التجميعي
    // (قراءة إحصاء واحدة من الفهرس) + جلب أول 100 مستند فقط للعرض
    // داخل القسم الموسّع — بدل تحميل كل مستندات كل قسم كاملة
    // (مخزون/فواتير/حضور/طلبات... كانت تُقرأ جميعها لعرض رقم فقط).
    Future<_SectionData> loadSection(
      String label,
      Query<Map<String, dynamic>> query,
    ) async {
      try {
        final countSnap = await query.count().get();
        final docsSnap = await query.limit(100).get();
        final count = countSnap.count ?? docsSnap.docs.length;
        return _SectionData(count: count, docs: docsSnap.docs);
      } catch (e) {
        debugPrint('Group overview section "$label" failed: $e');
        return const _SectionData(count: 0, docs: []);
      }
    }

    // قسم الأعضاء يظل بقراءة كاملة (عددهم محدود بحجم الفريق ويُستخدم
    // في بيانات المجموعة بالأعلى).
    Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
        loadMembers() async {
      try {
        final snap = await firestore
            .collection('teams')
            .doc(widget.groupId)
            .collection('members')
            .get();
        return snap.docs;
      } catch (e) {
        debugPrint('Group overview section "الأعضاء" failed: $e');
        return const [];
      }
    }

    final membersDocs = await loadMembers();
    final sectionResults = await Future.wait([
      loadSection(
        'بصمات الوجه',
        firestore
            .collection('faceEmbedding')
            .doc(widget.groupId)
            .collection('users'),
      ),
      loadSection(
        'المهام',
        firestore.collection('tasks').doc(widget.groupId).collection('items'),
      ),
      loadSection(
        'الأصول',
        firestore.collection('assets').doc(widget.groupId).collection('items'),
      ),
      loadSection(
        'المخزون',
        firestore
            .collection('inventory')
            .doc(widget.groupId)
            .collection('items'),
      ),
      loadSection(
        'سجلات الحضور',
        firestore
            .collection('attendance')
            .doc(widget.groupId)
            .collection('records'),
      ),
      loadSection(
        'الفواتير',
        firestore
            .collection('invoices')
            .doc(widget.groupId)
            .collection('items'),
      ),
      loadSection(
        'العملاء والموردون',
        firestore
            .collection('customersSuppliers')
            .doc(widget.groupId)
            .collection('persons'),
      ),
      loadSection(
        'صلاحيات الموظفين',
        firestore
            .collection('employees_permissions')
            .doc(widget.groupId)
            .collection('items'),
      ),
      loadSection(
        'طلبات المتجر',
        firestore
            .collection('store_orders')
            .doc(widget.groupId)
            .collection('items'),
      ),
      loadSection(
        'منتجات المتجر',
        // [إصلاح] المسار الفعلي لمنتجات المتجر هو
        // store_products/{gid}/items (قراءة عامة في القواعد)، لا
        // stores/{gid}/items غير الموجود في القواعد أصلاً — الأخير
        // كان يُرفض دائماً بـ permission-denied.
        firestore
            .collection('store_products')
            .doc(widget.groupId)
            .collection('items'),
      ),
    ]);

    _SectionData sectionAt(int index) {
      final r = sectionResults[index];
      if (r is _SectionData) return r;
      return const _SectionData(count: 0, docs: []);
    }

    return _GroupOverview(
      group: groupSnapshot.data() ?? <String, dynamic>{},
      sections: {
        'الأعضاء': _SectionData(
          count: membersDocs.length,
          docs: membersDocs,
        ),
        'بصمات الوجه': sectionAt(0),
        'المهام': sectionAt(1),
        'الأصول': sectionAt(2),
        'المخزون': sectionAt(3),
        'سجلات الحضور': sectionAt(4),
        'الفواتير': sectionAt(5),
        'العملاء والموردون': sectionAt(6),
        'صلاحيات الموظفين': sectionAt(7),
        'طلبات المتجر': sectionAt(8),
        'منتجات المتجر': sectionAt(9),
      },
    );
  }

  void _refresh() {
    setState(() {
      // [حماية Main Admin] التحديث اليدوي يمر بنفس فحص الحارس
      // حتى لا يُقرأ شيء بعد انتهاء الصلاحية/تسجيل الدخول.
      _overviewFuture = _loadOverviewWhenAllowed();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PlatformAdminGuard.wrap(
      context,
      future: _isPlatformAdmin,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FB),
        appBar: AppBar(
          title: Text(tr('تفاصيل المجموعة')),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: tr('تحديث البيانات'),
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: FutureBuilder<_GroupOverview>(
          future: _overviewFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _ErrorView(
                message: tr('تعذر تحميل بيانات المجموعة'),
                onRetry: _refresh,
              );
            }
            if (!snapshot.hasData || snapshot.data!.group.isEmpty) {
              return _ErrorView(
                message: tr('المجموعة غير موجودة أو تم حذفها'),
                onRetry: _refresh,
              );
            }

            return _buildContent(snapshot.data!);
          },
        ),
      ),
    );
  }

  Widget _buildContent(_GroupOverview overview) {
    final group = overview.group;
    final result = overview.sections['الأعضاء']?.docs
            .map((doc) => doc.data())
            .toList() ??
        <Map<String, dynamic>>[];
    final activeSections = overview.sections.entries
        .where((entry) => entry.value.count > 0)
        .toList();

    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildGroupHeader(group),
          const SizedBox(height: 16),
          _buildStats(overview.sections),
          const SizedBox(height: 20),
          Text(
            tr('بيانات المجموعة'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          _buildGroupFields(group, result),
          const SizedBox(height: 20),
          Text(
            tr('المحتوى المرتبط'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (activeSections.isEmpty)
            _EmptySection(message: tr('لا توجد بيانات مرتبطة بهذه المجموعة'))
          else
            ...activeSections.map(
              (entry) => _buildSection(entry.key, entry.value),
            ),
          Card(
            elevation: 0,
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Padding(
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
                      _adjustingGracePeriod(group: group);
                    },
                    icon: const Icon(Icons.edit_calendar_rounded),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 40),
          SizedBox(height: 60),
        ],
      ),
    );
  }

  Future<void> _adjustingGracePeriod({
    required Map<String, dynamic> group,
  }) async {
    // [إصلاح كراش] مالك المجموعة من حقل adminId الموثوق، مع رجوع
    // آمن لقائمة admins[0]، ثم null — أي غياب يوقف الحوار برسالة
    // بدل RangeError عند فتح قائمة فارغة/غائبة.
    final String? adminId = _resolveGroupOwnerId(group);
    if (adminId == null || adminId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('تعذر تحديد مالك المجموعة لتعديل فترة السماح')),
        ),
      );
      return;
    }

    // [متابعة H2 — تقرير v3 Update] القراءة تبقى من العميل (صاحبها
    // يقرأ مستنده)، أما الكتابة فانتقلت للدالة السحابية adminSetSubscription.
    //
    // [إصلاح فترة السماح] القراءة قد تُرفض (permission-denied) إن لم
    // تكن قواعد users تسمح لأدمن المنصة بقراءة مستندات الآخرين —
    // فكان الاستثناء يوقف فتح حوار التعديل أصلاً قبل أي كتابة.
    // الآن أي فشل قراءة يُحتمل: نفتح الحوار بتاريخ اليوم ونكمل
    // (الحوار يعرض «غير متاح» بدلاً من التوقف)،
    // والكتابة نفسها خادمية عبر adminSetSubscription فلا تتأثر.
    Map<String, dynamic> data = const {};
    try {
      final userSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(adminId)
          .get();
      if (userSnap.exists) {
        data = userSnap.data() ?? const {};
      }
    } catch (e) {
      // نتابع بلا بيانات حالية — الحوار سيبدأ من اليوم.
      data = const {};
    }

    DateTime expiredAt;

    final expiredValue = data['expiredAt'];

    if (expiredValue is Timestamp) {
      expiredAt = expiredValue.toDate();
    } else if (expiredValue is DateTime) {
      expiredAt = expiredValue;
    } else {
      // لو مفيش تاريخ انتهاء، نبدأ من اليوم
      expiredAt = DateTime.now();
    }

    if (!mounted) return;

    DateTime selectedDate = expiredAt;
    // [إصلاح] إن لم تُقرأ بيانات فعلية (غياب/رفض) نعلّم ذلك لنعرض
    // «غير متاح» في الحوار بدل تاريخ اليوم المضلل كأنه الحالي.
    final bool hasCurrentExpiry = expiredValue != null;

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
                  Text(
                    tr('موعد انتهاء الاشتراك الحالي:'),
                    // textDirection: TextDirection.rtl,
                  ),

                  const SizedBox(height: 12),

                  Text(
                    hasCurrentExpiry
                        ? DateFormat('yyyy/MM/dd - hh:mm a').format(expiredAt)
                        : tr('غير متاح حالياً — اختر تاريخاً جديداً'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                    //  textDirection: TextDirection.rtl,
                  ),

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
                      });
                    },
                    icon: const Icon(Icons.calendar_month),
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
                  onPressed: () async {
                    try {
                      // [متابعة H2 — تقرير v3 Update] الكتابة صارت خادمية:
                      // قواعد H2 تمنع العميل كتابة حقول الاشتراك في
                      // users/groups — الدالة السحابية adminSetSubscription
                      // تتحقق من أدمن المنصة وتكتب الحقول وتمدد عمر
                      // المجموعات وتوثق العملية في سجل التدقيق (كانت
                      // الكتابة المباشرة من العميل ستفشل الآن برفض).
                      final callable = FirebaseFunctions.instance.httpsCallable(
                        'adminSetSubscription',
                        options: HttpsCallableOptions(
                          timeout: const Duration(seconds: 60),
                        ),
                      );
                      await callable.call({
                        'uid': adminId,
                        'expiredAtMs': selectedDate.millisecondsSinceEpoch,
                        'status': '1',
                      });
                      if (!dialogContext.mounted) return;

                      Navigator.pop(dialogContext);

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr('تم تعديل موعد انتهاء الاشتراك بنجاح'),
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!dialogContext.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(trParams('حدث خطأ: {p1}', {'p1': e})),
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

  Widget _buildGroupHeader(Map<String, dynamic> group) {
    final name = _displayValue(group['name'], fallback: tr('مجموعة بدون اسم'));
    final status = _displayValue(group['status'], fallback: tr('غير محدد'));
    return Card(
      elevation: 0,
      color: const Color(0xFF172554),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Colors.white.withValues(alpha: .16),
              child: const Icon(
                Icons.groups_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    trParams('المعرّف: {p1}', {'p1': widget.groupId}),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .75),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            _StatusBadge(status: status),
          ],
        ),
      ),
    );
  }

  Widget _buildStats(
    Map<String, _SectionData> sections,
  ) {
    final stats = <MapEntry<String, IconData>>[
      MapEntry('الأعضاء', Icons.people_alt_outlined),
      MapEntry('المهام', Icons.task_alt_outlined),
      MapEntry('الأصول', Icons.inventory_2_outlined),
      MapEntry('الفواتير', Icons.receipt_long_outlined),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: stats.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 2.25,
      ),
      itemBuilder: (context, index) {
        final stat = stats[index];
        return Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(stat.value, color: const Color(0xFF2563EB)),
                const SizedBox(width: 10),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${sections[stat.key]?.count ?? 0}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      stat.key,
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGroupFields(
    Map<String, dynamic> group,
    List<Map<String, dynamic>> result,
  ) {
    // [إصلاح كراش RangeError] قسم الأعضاء قد يكون فارغاً (رفض
    // قراءة أو مجموعة بلا أعضاء بعد) — result[0] كان ينهار فوراً
    // عند فتح الشاشة. الهاتف يُستخرج الآن بأمان من أول عضو يحمله،
    // وغيابه يعني إخفاء السطر أصلاً (فلتر القيم الفارغة بالأسفل).
    String? ownerPhone;
    for (final member in result) {
      final phone = member['phone']?.toString().trim();
      if (phone != null && phone.isNotEmpty) {
        ownerPhone = phone;
        break;
      }
    }
    final fields = <String, dynamic>{
      'المسؤول': group['adminName'],
      'منطقة العمل': group['area'],
      'الغرض': group['purpose'],
      'تاريخ الإنشاء': group['createdAt'],
      'موعد الحذف': group['willDeleteAt'],
      'الهاتف': ownerPhone,
    };
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Column(
        children: fields.entries
            .where(
              (entry) =>
                  entry.value != null && entry.value.toString().isNotEmpty,
            )
            .map((entry) {
              final isPhone = entry.key == 'الهاتف';

              final tile = ListTile(
                dense: true,
                leading: const Icon(
                  Icons.info_outline,
                  size: 20,
                  color: Colors.blueGrey,
                ),
                title: Text(
                  entry.key,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                subtitle: Text(_displayValue(entry.value)),
              );

              if (!isPhone) return tile;

              return Dismissible(
                key: const ValueKey('phone_tile'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  color: Colors.green,
                  child: Row(
                    children: [
                      Icon(Icons.call, color: Colors.white),
                      SizedBox(width: 8),
                      Text(tr('اتصال'), style: TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
                confirmDismiss: (_) async {
                  final phone = entry.value.toString().trim();

                  final uri = Uri(scheme: 'tel', path: phone);

                  if (phone.isNotEmpty && await canLaunchUrl(uri)) {
                    await launchUrl(uri);
                  }

                  return false; // إبقاء عنصر الهاتف في مكانه
                },
                child: tile,
              );
            })
            .toList(),
      ),
    );
  }

  Widget _buildSection(
    String title,
    _SectionData section,
  ) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: const Color(0xFFE0E7FF),
          child: Text(
            '${section.count}',
            style: const TextStyle(color: Color(0xFF3730A3)),
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(trParams('{p1} سجل', {'p1': section.count})),
        children: [
          ...section.docs.map(_buildDocumentTile).toList(),
          // [تحسين تكلفة Firestore] عرض أول 100 مستند فقط لكل قسم —
          // العدد الإجمالي الدقيق يظهر في شارة القسم.
          if (section.count > section.docs.length)
            ListTile(
              dense: true,
              leading: const Icon(Icons.more_horiz_rounded, size: 20),
              title: Text(
                trParams(
                  'يتم عرض أول {p1} سجل من إجمالي {p2}',
                  {'p1': '${section.docs.length}', 'p2': '${section.count}'},
                ),
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDocumentTile(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final visibleFields = data.entries.take(4).toList();
    return ListTile(
      dense: true,
      leading: const Icon(Icons.description_outlined, size: 20),
      title: Text(
        _displayValue(
          data['name'] ?? data['title'] ?? data['employeeName'],
          fallback: document.id,
        ),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: visibleFields.isEmpty
          ? Text(trParams('المعرّف: {p1}', {'p1': document.id}))
          : Text(
              visibleFields
                  .map((entry) => '${entry.key}: ${_displayValue(entry.value)}')
                  .join('  |  '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
    );
  }

  String _displayValue(dynamic value, {String fallback = '-'}) {
    if (value == null) return fallback;
    if (value is Timestamp) return _formatDate(value.toDate());
    if (value is DateTime) return _formatDate(value);
    if (value is List) return value.join(', ');
    if (value is Map) {
      return value.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join(', ');
    }
    final text = value.toString();
    return text.isEmpty ? fallback : text;
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  /// [إصلاح كراش] تحديد مالك المجموعة المستهدف بفترة السماح:
  /// `adminId` أولاً (يكتبه createGroup خادمياً)، ثم أول عنصر في
  /// `admins`، ثم أول عنصر في `members` — مع null آمن عند غياب
  /// الكل بدل استثناء فهرس.
  String? _resolveGroupOwnerId(Map<String, dynamic> group) {
    final direct = group['adminId']?.toString().trim();
    if (direct != null && direct.isNotEmpty) return direct;
    for (final key in ['admins', 'members']) {
      final list = group[key];
      if (list is List && list.isNotEmpty) {
        final first = list.first?.toString().trim();
        if (first != null && first.isNotEmpty) return first;
      }
    }
    return null;
  }
}

/// [تحسين تكلفة Firestore] بيانات قسم واحد في نظرة المجموعة:
/// العدد الدقيق (count تجميعي) + أول 100 مستند للعرض.
class _SectionData {
  const _SectionData({required this.count, required this.docs});

  final int count;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

class _GroupOverview {
  const _GroupOverview({required this.group, required this.sections});

  final Map<String, dynamic> group;
  final Map<String, _SectionData> sections;
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final isActive = status.toLowerCase() == 'active' || status == 'نشط';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: (isActive ? Colors.green : Colors.orange).withValues(alpha: .18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: isActive ? Colors.greenAccent : Colors.orangeAccent,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(message, style: const TextStyle(color: Colors.grey)),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 56,
              color: Colors.blueGrey,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(tr('إعادة المحاولة')),
            ),
          ],
        ),
      ),
    );
  }
}
