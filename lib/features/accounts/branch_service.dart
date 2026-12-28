import 'package:cloud_firestore/cloud_firestore.dart';

/// ==================== خدمة ربط الفروع بالمجموعات ====================
/// تدير العلاقة بين المجموعة الرئيسية (الشركة الأم) والفروع التابعة لها.
///
/// هيكل البيانات في Firestore (مجموعة groups الموجودة أصلاً):
///   groups/{branchId}  ← يُضاف له حقلان عند ربطه كفرع:
///       mainGroupId    ← معرف المجموعة الرئيسية
///       mainGroupName  ← اسم المجموعة الرئيسية (نسخة للعرض السريع)
///
/// الفروع تُجلب دائماً باستعلام: groups.where('mainGroupId', == الرئيسية)
/// حتى يبقى الهيكل بسيطاً وبدون أي مجموعات جديدة.
class BranchService {
  static const int maxHierarchyDepth = 20; // حماية من الحلقات المفرغة

  // ----------------- قراءة البيانات -----------------

  /// بيانات مستند مجموعة (اسم، مسؤول، الأعضاء، ربط الفرع...)
  static Future<Map<String, dynamic>> getGroupData(String groupId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('groups')
          .doc(groupId)
          .get();
      return doc.data() ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// كل المجموعات التي يديرها المستخدم (adminId == uid)
  /// — مرشحات الربط كفرع، ومنها تُبنى قائمة الفروع المتاحة.
  static Future<List<Map<String, dynamic>>> getAdminGroups(String uid) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('groups')
          .where('adminId', isEqualTo: uid)
          .get();
      final groups = snapshot.docs
          .map((d) => {
                'id': d.id,
                ...d.data(),
              })
          .toList();
      groups.sort((a, b) =>
          (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
      return groups;
    } catch (_) {
      return [];
    }
  }

  /// فروع مجموعة رئيسية معينة (المجموعات التي mainGroupId لها = الرئيسية)
  /// [adminUid] يقيّد النتيجة بفروع المجموعات الرئيسية التي يملكها
  /// المستخدم — حتى يكون الاستعلام قابلاً للإثبات بقواعد Firestore.
  static Future<List<Map<String, dynamic>>> getBranchesOf(
      String mainGroupId, {String? adminUid}) async {
    try {
      Query<Map<String, dynamic>> query = FirebaseFirestore.instance
          .collection('groups')
          .where('mainGroupId', isEqualTo: mainGroupId);
      if (adminUid != null && adminUid.isNotEmpty) {
        query = query.where('mainGroupAdminUid', isEqualTo: adminUid);
      }
      final snapshot = await query.get();
      final branches = snapshot.docs
          .map((d) => {
                'id': d.id,
                ...d.data(),
              })
          .toList();
      branches.sort((a, b) =>
          (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
      return branches;
    } catch (_) {
      return [];
    }
  }

  /// التحقق من أن مجموعة رئيسية مرشحة لا تنتهي سلسلتها بالفرع نفسه
  /// (يمنع الربط الدائري: أ ← ب ← أ).
  static Future<bool> _wouldCreateCycle(
      String branchId, String candidateMainId) async {
    var current = candidateMainId;
    for (var i = 0; i < maxHierarchyDepth; i++) {
      if (current == branchId) return true;
      final data = await getGroupData(current);
      final parent = (data['mainGroupId'] ?? '').toString();
      if (parent.isEmpty) return false;
      current = parent;
    }
    return true; // سلسلة أطول من المسموح — نعتبرها حلقة احتياطاً
  }

  // ----------------- عمليات الربط -----------------

  /// ربط مجموعة كفرع تابع لمجموعة رئيسية.
  /// - لا يمكن ربط المجموعة بنفسها.
  /// - لا يمكن ربطها بمجموعة تابعة لها (حلقة).
  /// - يجب أن يكون المستخدم مسؤول الفرع ومسؤول المجموعة الرئيسية معاً.
  static Future<void> linkBranch({
    required String branchId,
    required String mainGroupId,
    required String uid,
  }) async {
    if (branchId == mainGroupId) {
      throw StateError('لا يمكن ربط المجموعة بنفسها كفرع.');
    }

    final branchData = await getGroupData(branchId);
    final mainData = await getGroupData(mainGroupId);

    if ((branchData['adminId'] ?? '') != uid) {
      throw StateError('يجب أن تكون مسؤول المجموعة الفرعية لربطها.');
    }
    if ((mainData['adminId'] ?? '') != uid) {
      throw StateError('يجب أن تكون مسؤول المجموعة الرئيسية لربط فرع بها.');
    }
    if ((branchData['mainGroupId'] ?? '').toString().isNotEmpty) {
      throw StateError(
          'هذه المجموعة مرتبطة كفرع لمجموعة أخرى — افصلها أولاً ثم اربطها من جديد.');
    }
    // الهيكل مستويان فقط: مجموعة رئيسية + فروع مباشرة.
    // مجموعة لها فروع لا يمكن أن تصبح فرعاً لمجموعة أخرى.
    final branchChildren = await FirebaseFirestore.instance
        .collection('groups')
        .where('mainGroupId', isEqualTo: branchId)
        // [إصلاح] قيّد الاستعلام بمسؤول الفرع حتى يكون قابلاً للإثبات
        // بقواعد القراءة (كان يُرفض بـ permission-denied فيفشل الربط).
        .where('mainGroupAdminUid', isEqualTo: uid)
        .limit(1)
        .get();
    if (branchChildren.docs.isNotEmpty) {
      throw StateError(
          'لا يمكن ربط مجموعة رئيسية (لها فروع تابعة) كفرع لمجموعة أخرى.');
    }
    if (await _wouldCreateCycle(branchId, mainGroupId)) {
      throw StateError('لا يمكن الربط: سيؤدي ذلك إلى دورة في هيكل الفروع.');
    }

    await FirebaseFirestore.instance
        .collection('groups')
        .doc(branchId)
        .update({
      'mainGroupId': mainGroupId,
      'mainGroupName': (mainData['name'] ?? '').toString(),
      // [إصلاح] يُسجَّل مسؤول المجموعة الرئيسية على الفرع حتى يستطيع
      // قراءة فروعه بقاعدة القراءة (mainGroupAdminUid == uid) — دونها
      // كان استعلام الفروع يُرفض بـ permission-denied ويعود فارغاً.
      'mainGroupAdminUid': uid,
      'linkedAt': FieldValue.serverTimestamp(),
    });
  }

  /// فصل فرع عن مجموعته الرئيسية (يعود مستقلاً).
  static Future<void> unlinkBranch({
    required String branchId,
    required String uid,
  }) async {
    final branchData = await getGroupData(branchId);
    if ((branchData['adminId'] ?? '') != uid) {
      throw StateError('يجب أن تكون مسؤول المجموعة لفصلها.');
    }
    await FirebaseFirestore.instance
        .collection('groups')
        .doc(branchId)
        .update({
      'mainGroupId': '',
      'mainGroupName': '',
      'mainGroupAdminUid': '',
      'linkedAt': FieldValue.serverTimestamp(),
    });
  }

  // ----------------- سياق الترابط (يُستخدم في كل شاشات التقارير) -----------------

  /// يجمع كل معلومات الترابط لمجموعة معينة في استدعاء واحد:
  /// - هل هي فرع تابع؟ (وما اسم مجموعتها الرئيسية)
  /// - هل هي مجموعة رئيسية لها فروع؟
  /// - ما المجموعات الموحدة المتاحة للتقارير الموحدة؟
  static Future<LinkageContext> getLinkageContext(
      String groupId, String uid) async {
    final data = await getGroupData(groupId);
    final groupName = (data['name'] ?? '').toString();
    final mainGroupId = (data['mainGroupId'] ?? '').toString();
    final mainGroupName = (data['mainGroupName'] ?? '').toString();
    final isAdmin = (data['adminId'] ?? '') == uid;

    String effectiveMainId = groupId;
    String effectiveMainName = groupName;
    var isBranch = false;

    // إذا كانت هذه المجموعة فرعاً — فالموحدة تُبنى من مجموعتها الرئيسية
    if (mainGroupId.isNotEmpty) {
      isBranch = true;
      effectiveMainId = mainGroupId;
      effectiveMainName =
          mainGroupName.isNotEmpty ? mainGroupName : 'المجموعة الرئيسية';
    }

    final branches = await getBranchesOf(effectiveMainId, adminUid: uid);
    final branchSummaries = branches
        .map((b) => BranchLite(
              groupId: b['id'].toString(),
              name: (b['name'] ?? 'فرع').toString(),
              isAdmin: (b['adminId'] ?? '') == uid,
            ))
        .toList();

    // التقارير الموحدة متاحة فقط لمسؤول المجموعة الرئيسية
    final mainData = await getGroupData(effectiveMainId);
    final isAdminOfMain = (mainData['adminId'] ?? '') == uid;

    return LinkageContext(
      groupId: groupId,
      groupName: groupName,
      isBranch: isBranch,
      mainGroupId: effectiveMainId,
      mainGroupName: effectiveMainName,
      branches: branchSummaries,
      isAdmin: isAdmin,
      isAdminOfMain: isAdminOfMain,
      hasBranches: branchSummaries.isNotEmpty,
    );
  }
}

/// فرع مرتبط (بيانات خفيفة للقوائم)
class BranchLite {
  final String groupId;
  final String name;
  final bool isAdmin;

  BranchLite({
    required this.groupId,
    required this.name,
    required this.isAdmin,
  });
}

/// سياق الترابط الكامل لمجموعة
class LinkageContext {
  final String groupId; // المجموعة الحالية
  final String groupName; // اسم المجموعة الحالية
  final bool isBranch; // هل المجموعة الحالية فرع تابع؟
  final String mainGroupId; // المجموعة الرئيسية الفعلية (نفسها إن لم تكن فرعاً)
  final String mainGroupName; // اسم المجموعة الرئيسية
  final List<BranchLite> branches; // الفروع التابعة للمجموعة الرئيسية
  final bool isAdmin; // هل المستخدم مسؤول المجموعة الحالية؟
  final bool isAdminOfMain; // هل المستخدم مسؤول المجموعة الرئيسية؟
  final bool hasBranches; // هل توجد فروع مرتبطة؟

  LinkageContext({
    required this.groupId,
    required this.groupName,
    required this.isBranch,
    required this.mainGroupId,
    required this.mainGroupName,
    required this.branches,
    required this.isAdmin,
    required this.isAdminOfMain,
    required this.hasBranches,
  });

  /// هل يمكن عرض التقارير الموحدة؟ (فروع موجودة + المستخدم مسؤول الرئيسية)
  bool get canConsolidate => hasBranches && isAdminOfMain;

  /// كل معرفات المجموعات الموحدة (الرئيسية + الفروع)
  List<String> get consolidatedIds =>
      [mainGroupId, ...branches.map((b) => b.groupId)];
}
