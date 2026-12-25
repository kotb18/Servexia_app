import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/branch_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة إدارة الفروع وربطها:
/// - عرض حالة الترابط الحالية (مستقلة / فرع تابع / مجموعة رئيسية).
/// - ربط مجموعات يديرها المستخدم كفروع تابعة لهذه المجموعة.
/// - ربط هذه المجموعة كفرع لمجموعة رئيسية أخرى.
/// - فصل أي فرع ليعود مستقلاً.
/// الترابط يفتح التقارير الموحدة (قائمة دخل وميزانية ومقارنة فروع)
/// من شاشة الحسابات في المجموعة الرئيسية.
class BranchesScreen extends StatefulWidget {
  final String groupId;

  const BranchesScreen({super.key, required this.groupId});

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  static const Color _accent = Color(0xFF0F9D91);

  bool _loading = true;
  bool _busy = false;

  LinkageContext? _linkage;
  List<Map<String, dynamic>> _adminGroups = [];

  String get _groupId => widget.groupId;
  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final linkage = await BranchService.getLinkageContext(_groupId, _uid);
      final adminGroups = await BranchService.getAdminGroups(_uid);
      if (!mounted) return;
      setState(() {
        _linkage = linkage;
        _adminGroups = adminGroups;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showError(tr('حدث خطأ في تحميل بيانات الفروع'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _linkAsBranch(Map<String, dynamic> branchGroup) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await BranchService.linkBranch(
        branchId: branchGroup['id'].toString(),
        mainGroupId: _groupId,
        uid: _uid,
      );
      _showSuccess(
          '${tr('تم ربط «')} ${branchGroup['name']}» كفرع تابع لهذه المجموعة.');
      _load();
    } catch (e) {
      _showError(e.toString().replaceFirst('StateError: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _linkToMain(Map<String, dynamic> mainGroup) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await BranchService.linkBranch(
        branchId: _groupId,
        mainGroupId: mainGroup['id'].toString(),
        uid: _uid,
      );
      _showSuccess(
          '${tr('أصبحت هذه المجموعة فرعاً تابعاً لـ«')} ${mainGroup['name']}».');
      _load();
    } catch (e) {
      _showError(e.toString().replaceFirst('StateError: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink(String branchId, String branchName) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await BranchService.unlinkBranch(branchId: branchId, uid: _uid);
      _showSuccess('${tr('تم فصل «')} $branchName» وعودته مجموعة مستقلة.');
      _load();
    } catch (e) {
      _showError(e.toString().replaceFirst('StateError: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// المجموعات القابلة للربط كفروع لهذه المجموعة:
  /// يستثنى المجموعة نفسها + الفروع المرتبطة بها فعلاً + المجموعات
  /// المرتبطة كفروع لمجموعات أخرى (لتجنب الالتباس).
  List<Map<String, dynamic>> get _candidatesForBranches {
    final linkedIds = _linkage?.branches.map((b) => b.groupId).toSet() ?? {};
    return _adminGroups.where((g) {
      final id = g['id'].toString();
      final mainId = (g['mainGroupId'] ?? '').toString();
      return id != _groupId &&
          !linkedIds.contains(id) &&
          mainId.isEmpty;
    }).toList();
  }

  /// المجموعات التي يمكن لهذه المجموعة أن تصبح فرعاً لها
  /// (ليست هي نفسها، وليست من فروعها — حماية من الدورات تتم في الخدمة)
  List<Map<String, dynamic>> get _candidatesForParent {
    final myBranchIds = _linkage?.branches.map((b) => b.groupId).toSet() ?? {};
    return _adminGroups.where((g) {
      final id = g['id'].toString();
      return id != _groupId && !myBranchIds.contains(id);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: _accent,
          title:  Text(tr('إدارة الفروع وربطها')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  _buildStateCard(),
                  const SizedBox(height: 14),
                  _buildMyBranchesCard(),
                  const SizedBox(height: 14),
                  _buildLinkBranchesCard(),
                  const SizedBox(height: 14),
                  _buildBecomeBranchCard(),
                ],
              ),
      ),
    );
  }

  // ----------------- عناصر الواجهة -----------------

  /// بطاقة حالة الترابط الحالية
  Widget _buildStateCard() {
    final linkage = _linkage;
    if (linkage == null) return const SizedBox();

    final isBranch = linkage.isBranch;
    final hasBranches = linkage.hasBranches;

    IconData icon;
    String title;
    String subtitle;
    Color color;
    if (isBranch) {
      icon = Icons.subdirectory_arrow_right_rounded;
      title = 'فرع تابع لمجموعة «${linkage.mainGroupName}»';
      subtitle =
          'تقارير هذا الفرع تظهر ضمن القوائم الموحدة في شاشة الحسابات بالمجموعة الرئيسية.';
      color = const Color(0xFF2563EB);
    } else if (hasBranches) {
      icon = Icons.hub_rounded;
      title = 'مجموعة رئيسية بها ${linkage.branches.length} فرع';
      subtitle =
          'يمكنك عرض القوائم الموحدة (قائمة الدخل والميزانية ومقارنة الفروع) من شاشة الحسابات هنا.';
      color = const Color(0xFF7C3AED);
    } else {
      icon = Icons.crop_square_rounded;
      title = 'مجموعة مستقلة';
      subtitle =
          'اربط مجموعاتك الأخرى كفروع تابعة لها، أو اربطها هي كفرع لمجموعة أكبر — لتظهر التقارير الموحدة.';
      color = const Color(0xFF64748B);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172033))),
                const SizedBox(height: 6),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF64748B))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// فروع هذه المجموعة (إن كانت رئيسية) مع زر فصل لكل فرع
  Widget _buildMyBranchesCard() {
    final linkage = _linkage;
    if (linkage == null || !linkage.hasBranches) return const SizedBox();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F3FF),
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child:  Row(
              children: [
                Icon(Icons.storefront_rounded,
                    color: Color(0xFF7C3AED), size: 18),
                SizedBox(width: 8),
                Text(tr('الفروع التابعة لهذه المجموعة'),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFF5B21B6))),
              ],
            ),
          ),
          ...linkage.branches.map((b) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: const BoxDecoration(
                    border:
                        Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                child: Row(
                  children: [
                    const Icon(Icons.subdirectory_arrow_right_rounded,
                        size: 16, color: Color(0xFF94A3B8)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(b.name,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _unlink(b.groupId, b.name),
                      icon: const Icon(Icons.link_off_rounded, size: 16),
                      label:  Text(tr('فصل'),
                          style: TextStyle(fontSize: 11.5)),
                      style: TextButton.styleFrom(
                          foregroundColor: Colors.red.shade600),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  /// ربط مجموعات يديرها المستخدم كفروع لهذه المجموعة
  Widget _buildLinkBranchesCard() {
    final candidates = _candidatesForBranches;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            decoration: const BoxDecoration(
              color: Color(0xFFECFDF5),
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child:  Row(
              children: [
                Icon(Icons.add_link_rounded,
                    color: Color(0xFF059669), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(tr('ربط مجموعة كفرع لهذه المجموعة'),
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF047857))),
                ),
              ],
            ),
          ),
          if (candidates.isEmpty)
             Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                tr('لا توجد مجموعات أخرى مستقلة تديرها — أنشئ مجموعة جديدة (فرعاً) ثم اربطها من هنا.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            )
          else
            ...candidates.map((g) => Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: const BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                  child: Row(
                    children: [
                      const Icon(Icons.business_center_rounded,
                          size: 16, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text((g['name'] ?? 'مجموعة').toString(),
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => _linkAsBranch(g),
                        icon: const Icon(Icons.link_rounded, size: 16),
                        label:  Text(tr('ربط كفرع'),
                            style: TextStyle(fontSize: 11.5)),
                        style: TextButton.styleFrom(
                            foregroundColor: _accent),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  /// ربط هذه المجموعة كفرع لمجموعة رئيسية أخرى
  Widget _buildBecomeBranchCard() {
    final linkage = _linkage;
    if (linkage == null) return const SizedBox();
    // مجموعة رئيسية لها فروع: لا يمكن أن تصبح فرعاً (الهيكل مستويان فقط)
    if (!linkage.isBranch && linkage.hasBranches) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child:  Row(
          children: [
            Icon(Icons.info_rounded, color: Color(0xFFD97706), size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                tr('هذه المجموعة رئيسية ولها فروع تابعة، لذلك لا يمكن ربطها كفرع لمجموعة أخرى. الهيكل مستويان: مجموعة رئيسية وفروع مباشرة.'),
                style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
              ),
            ),
          ],
        ),
      );
    }
    if (linkage.isBranch) {
      // فرع تابع بالفعل — زر فصل عن المجموعة الرئيسية
      if (linkage != null && linkage.isBranch) {
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border:
                Border.all(color: Colors.red.shade200),
          ),
          child: Column(
            children: [
               Row(
                children: [
                  Icon(Icons.link_off_rounded, color: Color(0xFFDC2626)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(tr('فصل هذا الفرع عن مجموعته الرئيسية'),
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF172033))),
                  ),
                ],
              ),
              const SizedBox(height: 6),
               Text(
                tr('سيصبح فرعاً مستقلاً بذاته ولن يظهر في القوائم الموحدة لمجموعته الحالية.'),
                style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _unlink(_groupId, linkage.groupName),
                  icon: const Icon(Icons.link_off_rounded, size: 17),
                  label:  Text(tr('فصل عن المجموعة الرئيسية')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade600,
                    side: BorderSide(color: Colors.red.shade300),
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return const SizedBox();
    }

    final candidates = _candidatesForParent;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            decoration: const BoxDecoration(
              color: Color(0xFFEFF6FF),
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child:  Row(
              children: [
                Icon(Icons.account_tree_rounded,
                    color: Color(0xFF2563EB), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(tr('ربط هذه المجموعة كفرع لمجموعة أكبر'),
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF1E40AF))),
                ),
              ],
            ),
          ),
          if (candidates.isEmpty)
             Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                tr('لا توجد مجموعات أخرى تديرها لربط هذه المجموعة كفرع لها.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            )
          else
            ...candidates.map((g) => Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: const BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: Color(0xFFF1F5F9)))),
                  child: Row(
                    children: [
                      const Icon(Icons.business_center_rounded,
                          size: 16, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text((g['name'] ?? 'مجموعة').toString(),
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => _linkToMain(g),
                        icon: const Icon(Icons.subdirectory_arrow_right_rounded,
                            size: 16),
                        label:  Text(tr('تبعية'),
                            style: TextStyle(fontSize: 11.5)),
                        style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF2563EB)),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
