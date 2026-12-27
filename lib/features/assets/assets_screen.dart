import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, rootBundle;
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/branch_copy/copy_to_branch_sheet.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/services/assets_meta_cache.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// [L2 — تقرير المراجعة الشاملة] التقسيم إلى
// ملفات part داخل نفس المكتبة — بلا أي تغيير سلوكي:
part 'assets_screen_part1.dart';

class AssetsScreen extends StatefulWidget {
  final String groupId;

  const AssetsScreen({super.key, required this.groupId});

  static const String screenroute = 'assets';

  @override
  State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen>
    with SingleTickerProviderStateMixin {
  String? selectedSite;
  String? selectedLocation;
  String? selectedAssetName;
  String? selectedAssetId;
  late AnimationController _animationController;

  /// هل يمكن نسخ بيانات هذا الفرع إلى فروع أخرى؟ (مالك الفرع فقط)
  bool _canCopyToBranch = false;

  /// ⬇️ الشهر المحدد للفلتر — null يعني عرض كل الأعمال
  DateTime? selectedMonth;
  Future<List<Map<String, dynamic>>>? _scopedWorksFuture;

  // ─── [تحسين تكلفة Firestore] أعمال الأصل المحدد على دفعات ───
  // بدلاً من قراءة كل أعمال الأصل دفعة واحدة: أول 15 عملاً مع زر
  // «عرض المزيد»، وإجمالي التكلفة يُحسب في السيرفر عبر sum()
  // (قراءة مفوترة واحدة لكل 1000 عمل مطابق) بنفس القيمة القديمة.
  int _worksPageLimit = 15;
  String? _worksScopeKey;
  String? _worksTotalKey;
  Future<double>? _worksTotalFuture;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    // هل المستخدم الحالي مالك هذا الفرع؟ (لتمكين النسخ إلى فروعه الأخرى)
    BranchCopyService().isBranchOwner(widget.groupId).then((isOwner) {
      if (mounted) setState(() => _canCopyToBranch = isOwner);
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.grey.shade50, Colors.white],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            physics: const BouncingScrollPhysics(),
            children: [
              _buildFiltersCard(),
              const SizedBox(height: 16),

              if (selectedAssetId != null) ...[
                _buildActionButtons(),
                const SizedBox(height: 16),
                _buildAssetWorks(), // ← أعمال الأصل مع فلتر الشهر
              ] else if (selectedSite != null) ...[
                _buildScopedWorks(), // ← أعمال الموقع/المكان مع فلتر الشهر
              ] else ...[
                _buildEmptyState(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 🔷 AppBar المحسّن
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title:  Text(
        tr('الأصول والمعدات'),
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22),
      ),
      centerTitle: true,
      elevation: 0,
      backgroundColor: const Color(0xFF1E88E5),
      foregroundColor: Colors.white,
      actions: [
        // زر نسخ كل الأصول إلى فرع آخر (لمالك الفرع)
        if (_canCopyToBranch)
          IconButton(
            tooltip: tr('نسخ كل الأصول إلى فرع آخر'),
            icon: const Icon(Icons.copy_all_rounded),
            onPressed: () => CopyToBranchFlow.start(
              context: context,
              sourceGroupId: widget.groupId,
              type: BranchCopyType.assets,
              itemLabel: tr('كل الأصول والمعدات'),
            ),
          ),
        IconButton(
          tooltip: tr('عرض الأصول حسب الموقع'),
          icon: const Icon(Icons.view_agenda_outlined),
          onPressed: _showSitesSheet,
        ),
      ],
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
      ),
      shadowColor: const Color(0xFF1E88E5).withValues(alpha: 0.3),
    );
  }

  /// فتح قائمة المواقع من أيقونة الـ AppBar ثم الانتقال لشاشة العرض.
  Future<void> _showSitesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                 Text(
                  tr('اختر الموقع لعرض الأصول'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                // [تحسين تكلفة Firestore] قراءة المواقع من الكاش المشترك
                // (استريم واحد لكل جلسة) بدلاً من استريم كامل لكل فتح.
                ListenableBuilder(
                  listenable: AssetsMetaCache.of(widget.groupId),
                  builder: (context, _) {
                    final cache = AssetsMetaCache.of(widget.groupId);
                    if (!cache.isReady) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final sites = cache.sites();

                    if (sites.isEmpty) {
                      return _buildSheetMessage(
                        Icons.location_off_outlined,
                        tr('لا توجد مواقع مسجلة'),
                      );
                    }

                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 420),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: sites.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final site = sites[index];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFE3F2FD),
                              child: Icon(
                                Icons.location_city,
                                color: Color(0xFF1E88E5),
                              ),
                            ),
                            title: Text(site),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () async {
                              Navigator.of(sheetContext).pop();
                              setState(() {
                                selectedSite = site;
                                selectedLocation = null;
                                selectedAssetName = null;
                                selectedAssetId = null;
                                selectedMonth = null;
                                _scopedWorksFuture = null; // إعادة تعيين الشهر
                              });

                              final result = await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ViewAssets(
                                    groupId: widget.groupId,
                                    siteName: site,
                                  ),
                                ),
                              );

                              // بعد await تكون result هي القيمة نفسها وليست Future،
                              // لذلك لا نستخدم result.then هنا.
                              if (!mounted) return;
                              if (result is Map) {
                                setState(() {
                                  selectedSite =
                                      result['site']?.toString() ?? site;
                                  selectedLocation = result['location']
                                      ?.toString();
                                  selectedAssetName = result['name']
                                      ?.toString();
                                  selectedAssetId = result['id']?.toString();
                                });
                              }
                            },
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSheetMessage(IconData icon, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 44, color: Colors.grey.shade400),
            const SizedBox(height: 8),
            Text(message, style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      ),
    );
  }

  /// 🧱 Card الفلاتر المحسّن
  Widget _buildFiltersCard() {
    return Card(
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Colors.blue.shade50],
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E88E5).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.filter_list,
                    color: Color(0xFF1E88E5),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child:  Text(
                    tr('اختر الاصل او الموقع لإظهار الأعمال والصيانات'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildSiteDropdown(),
            const SizedBox(height: 14),
            if (selectedSite != null) _buildLocationDropdown(),
            if (selectedLocation != null) _buildAssetNameDropdown(),
            if (selectedAssetName != null) _buildAssetNumberDropdown(),
          ],
        ),
      ),
    );
  }

  /// 🔽 الموقع
  Widget _buildSiteDropdown() {
    return _buildDropdownWrapper(
      icon: Icons.location_city,
      label: tr('الموقع'),
      // [تحسين تكلفة Firestore] الكاش المشترك بدلاً من استريم كامل
      // لكل قائمة منسدلة — نفس الخيارات بدون قراءات إضافية.
      child: ListenableBuilder(
        listenable: AssetsMetaCache.of(widget.groupId),
        builder: (context, _) {
          final cache = AssetsMetaCache.of(widget.groupId);
          if (!cache.isReady) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }

          final sites = cache.sites();
          final safeSelectedSite = sites.contains(selectedSite)
              ? selectedSite
              : null;

          return DropdownButtonFormField<String>(
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.grey, width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: Color(0xFF1E88E5),
                  width: 2,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              filled: true,
              fillColor: Colors.white,
            ),
            initialValue: safeSelectedSite,
            hint:  Text(tr('اختر الموقع')),
            items: sites
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) {
              setState(() {
                selectedSite = v;
                selectedLocation = null;
                selectedAssetName = null;
                selectedAssetId = null;
                selectedMonth = null;
                _scopedWorksFuture = null; // إعادة تعيين الشهر
              });
            },
          );
        },
      ),
    );
  }

  /// 🔽 المكان
  Widget _buildLocationDropdown() {
    return _buildDropdownWrapper(
      icon: Icons.place,
      label: tr('المكان'),
      // [تحسين تكلفة Firestore] مشتق من الكاش المشترك بدلاً من
      // استريم جديد لكل موقع.
      child: ListenableBuilder(
        listenable: AssetsMetaCache.of(widget.groupId),
        builder: (context, _) {
          final cache = AssetsMetaCache.of(widget.groupId);
          if (!cache.isReady) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }

          final locations = cache.locationsOf(selectedSite);
          final safeSelectedLocation = locations.contains(selectedLocation)
              ? selectedLocation
              : null;

          return DropdownButtonFormField<String>(
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: Color(0xFF1E88E5),
                  width: 2,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              filled: true,
              fillColor: Colors.white,
            ),
            initialValue: safeSelectedLocation,
            hint:  Text(tr('اختر المكان')),
            items: locations
                .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                .toList(),
            onChanged: (v) {
              setState(() {
                selectedLocation = v;
                selectedAssetName = null;
                selectedAssetId = null;
                selectedMonth = null;
                _scopedWorksFuture = null;
              });
            },
          );
        },
      ),
    );
  }

  /// 🔽 اسم الأصل
  Widget _buildAssetNameDropdown() {
    return _buildDropdownWrapper(
      icon: Icons.precision_manufacturing,
      label: tr('اسم المعدة'),
      // [تحسين تكلفة Firestore] مشتق من الكاش المشترك.
      child: ListenableBuilder(
        listenable: AssetsMetaCache.of(widget.groupId),
        builder: (context, _) {
          final cache = AssetsMetaCache.of(widget.groupId);
          if (!cache.isReady) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }

          final names = cache.assetNamesOf(selectedSite, selectedLocation);
          // قد تصل لقطة Firestore القديمة لحظيًا بعد تعديل الاسم.
          final safeSelectedAssetName = names.contains(selectedAssetName)
              ? selectedAssetName
              : null;

          return DropdownButtonFormField<String>(
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: Color(0xFF1E88E5),
                  width: 2,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              filled: true,
              fillColor: Colors.white,
            ),
            initialValue: safeSelectedAssetName,
            hint:  Text(tr('اختر اسم المعدة')),
            items: names
                .map((n) => DropdownMenuItem(value: n, child: Text(n)))
                .toList(),
            onChanged: (v) {
              setState(() {
                selectedAssetName = v;
                selectedAssetId = null;
                selectedMonth = null;
                _scopedWorksFuture = null;
              });
            },
          );
        },
      ),
    );
  }

  /// 🔽 رقم المعدة
  Widget _buildAssetNumberDropdown() {
    return _buildDropdownWrapper(
      icon: Icons.numbers,
      label: tr('رقم المعدة'),
      // [تحسين تكلفة Firestore] مشتق من الكاش المشترك.
      child: ListenableBuilder(
        listenable: AssetsMetaCache.of(widget.groupId),
        builder: (context, _) {
          final cache = AssetsMetaCache.of(widget.groupId);
          if (!cache.isReady) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }

          final assetDocs = cache.assetsOf(
            selectedSite,
            location: selectedLocation,
            name: selectedAssetName,
          );
          final safeSelectedAssetId =
              assetDocs.any((doc) => doc.id == selectedAssetId)
              ? selectedAssetId
              : null;

          return DropdownButtonFormField<String>(
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: Color(0xFF1E88E5),
                  width: 2,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              filled: true,
              fillColor: Colors.white,
            ),
            initialValue: safeSelectedAssetId,
            hint:  Text(tr('اختر رقم المعدة')),
            items: assetDocs
                .map(
                  (doc) => DropdownMenuItem(
                    value: doc.id,
                    child: Text(doc['number'] ?? tr('بدون رقم')),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() {
              selectedAssetId = v;
              selectedMonth = null;
              _scopedWorksFuture = null; // إعادة تعيين الشهر عند تغيير الأصل
            }),
          );
        },
      ),
    );
  }

  /// اختيار أداة AI أو نسخ البرومبت فقط.
  void _showAiPicker() {
    final tools = <({String name, String url, String badge, Color color})>[
      (
        name: 'ChatGPT',
        url: 'https://chatgpt.com/',
        badge: 'GPT',
        color: const Color(0xFF10A37F),
      ),
      (
        name: 'Claude',
        url: 'https://claude.ai/',
        badge: 'C',
        color: const Color(0xFFD97757),
      ),
      (
        name: 'Gemini',
        url: 'https://gemini.google.com/app',
        badge: 'G',
        color: const Color(0xFF4285F4),
      ),
      (
        name: 'Manus',
        url: 'https://manus.im/app',
        badge: 'M',
        color: const Color(0xFF635BFF),
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: BoxDecoration(
            color: Theme.of(sheetContext).colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.teal),
                  ),
                  const SizedBox(width: 12),
                   Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('مساعد الذكاء الاصطناعي'),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          tr('انسخ البرومبت أو اختر الأداة'),
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _copyAssetAiPrompt();
                },
                child: Ink(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.teal.withValues(alpha: 0.08),
                    border: Border.all(
                      color: Colors.teal.withValues(alpha: 0.25),
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child:  Row(
                    children: [
                      Icon(Icons.content_copy_rounded, color: Colors.teal),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('نسخ البرومبت فقط'),
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              tr('جاهز للصق في أي محادثة'),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_left, color: Colors.teal),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  tr('نسخ وفتح الأداة'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              for (final tool in tools)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tool.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      tool.badge,
                      style: TextStyle(
                        color: tool.color,
                        fontWeight: FontWeight.w800,
                        fontSize: tool.badge.length > 1 ? 13 : 19,
                      ),
                    ),
                  ),
                  title: Text(
                    tool.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle:  Text(
                    tr('نسخ البرومبت ثم فتح التطبيق أو الموقع'),
                    style: TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 19),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openAssetInAi(tool.name, tool.url);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _getSelectedAssetData() async {
    final assetId = selectedAssetId;
    if (assetId == null) return null;

    final assetDoc = await FirebaseFirestore.instance
        .collection('assets')
        .doc(widget.groupId)
        .collection('items')
        .doc(assetId)
        .get();
    if (!assetDoc.exists) return null;

    return assetDoc.data() ?? <String, dynamic>{};
  }

  String _buildProfessionalAssetPrompt(Map<String, dynamic> asset) {
    String value(String key, [String? fallback]) {
      final raw = asset[key]?.toString().trim();
      if (raw != null && raw.isNotEmpty) return raw;
      if (fallback != null && fallback.trim().isNotEmpty)
        return fallback.trim();
      return tr('غير متوفر');
    }

    return '''أنت مهندس صيانة خبير. حلّل الأصل التالي وقدّم إجابة عملية ومنظمة:

- الاسم: ${value('name', selectedAssetName)}
- الموديل: ${value('model')}
- الرقم: ${value('number')}
- الموقع/المكان: ${value('site', selectedSite)} / ${value('location', selectedLocation)}

اذكر وظيفة الأصل المحتملة، وخطة صيانة وقائية مختصرة، وأبرز الأعطال وأعراضها وخطوات الفحص الأولية الآمنة. أضف احتياطات السلامة، واطلب البيانات الناقصة اللازمة لتخصيص الإجابة. لا تخترع مواصفات أو تعليمات خاصة بالموديل؛ ميّز بين المعلومة المؤكدة والاحتمال، واجعل فترات الصيانة إرشادية.''';
  }

  Future<void> _copyAssetAiPrompt() async {
    try {
      final asset = await _getSelectedAssetData();
      if (!mounted) return;
      if (asset == null) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(tr('اختر الأصل أولاً أو تعذر العثور عليه'))),
        );
        return;
      }

      await Clipboard.setData(
        ClipboardData(text: _buildProfessionalAssetPrompt(asset)),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(
          content: Text(tr('تم نسخ البرومبت الاحترافي. الصقه في أداة AI')),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(trParams('تعذر تجهيز البرومبت: {p1}', {'p1': e}))));
    }
  }

  Future<void> _openAssetInAi(String aiName, String url) async {
    try {
      final asset = await _getSelectedAssetData();
      if (!mounted) return;
      if (asset == null) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(tr('اختر الأصل أولاً أو تعذر العثور عليه'))),
        );
        return;
      }

      await Clipboard.setData(
        ClipboardData(text: _buildProfessionalAssetPrompt(asset)),
      );

      var launched = false;
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          aiName == 'ChatGPT') {
        // إعادة طريقة فتح ChatGPT السابقة: رابط التطبيق مع رابط ويب احتياطي.
        final appIntent = Uri.parse(
          'intent://chatgpt.com/#Intent;scheme=https;package=com.openai.chatgpt;'
          'S.browser_fallback_url=https%3A%2F%2Fchatgpt.com%2F;end',
        );
        try {
          launched = await launchUrl(
            appIntent,
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {
          launched = false;
        }
      }
      if (!launched) {
        launched = await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            launched
                ? trParams('تم نسخ البرومبت. الصقه في {p1}', {'p1': aiName})
                : trParams('تم نسخ البرومبت، لكن تعذر فتح {p1}. افتحه يدويًا والصق البرومبت.', {'p1': aiName}),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(trParams('حدث خطأ أثناء تجهيز البرومبت: {p1}', {'p1': e}))),
      );
    }
  }

  /// 🎯 أزرار الإجراءات
  Widget _buildActionButtons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.picture_as_pdf,
                //   label: tr('تقرير PDF'),
                color: Colors.blueGrey,
                onPressed: _generateAssetPdf,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildActionButton(
                icon: Icons.edit,
                // label: tr('تعديل الأصل'),
                color: const Color.fromARGB(255, 69, 47, 157),
                onPressed: _editSelectedAsset,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildActionButton(
                icon: Icons.auto_awesome,
                color: Colors.teal,
                onPressed: _showAiPicker,
              ),
            ),
            const SizedBox(width: 12),
            // زر نسخ الأصل إلى فرع آخر (لمالك الفرع)
            if (_canCopyToBranch) ...[
              Expanded(
                child: _buildActionButton(
                  icon: Icons.copy_outlined,
                  color: const Color(0xFF1565C0),
                  onPressed: () => CopyToBranchFlow.start(
                    context: context,
                    sourceGroupId: widget.groupId,
                    type: BranchCopyType.assets,
                    ids: [selectedAssetId!],
                    itemLabel: trParams(
                      'الأصل "{label}"',
                      {'label': selectedAssetName},
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: _buildActionButton(
                icon: Icons.delete_outline,
                // label: tr('حذف الأصل'),
                color: Colors.red,
                onPressed: _showDeleteConfirmation,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 🔘 زر الإجراء
  Widget _buildActionButton({
    required IconData icon,
    // required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon),
      //  label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.1),
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: color, width: 1.5),
        ),
        elevation: 0,
      ),
    );
  }

  /// 📅 اختيار الشهر
  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedMonth ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: tr('اختر شهر للفلترة'),
    );
    if (picked != null) {
      setState(() {
        selectedMonth = DateTime(picked.year, picked.month);
        _scopedWorksFuture = null;
      });
    }
  }

  /// 🧹 مسح فلتر الشهر
  void _clearMonthFilter() {
    setState(() {
      selectedMonth = null;
      _scopedWorksFuture = null;
    });
  }

  /// 📋 شريط فلتر الشهر
  Widget _buildMonthFilterBar({String? scopeLabel}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.calendar_month, color: Color(0xFF1E88E5)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              selectedMonth == null
                  ? (scopeLabel == null
                        ? tr('عرض كل الأعمال')
                        : trParams('عرض كل الأعمال — {p1}', {'p1': scopeLabel}))
                  : '${scopeLabel == null ? '' : '$scopeLabel — '}${tr('شهر:')} ${DateFormat('MMMM - yyyy', 'ar').format(selectedMonth!)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E88E5),
              ),
            ),
          ),
          IconButton(
            onPressed: _pickMonth,
            icon: const Icon(Icons.edit_calendar, size: 20),
            tooltip: tr('اختر شهر'),
          ),
          if (selectedMonth != null)
            IconButton(
              onPressed: _clearMonthFilter,
              icon: const Icon(Icons.close, size: 20, color: Colors.red),
              tooltip: tr('عرض الكل'),
            ),
        ],
      ),
    );
  }

  /// 📋 الأعمال المحسّنة — مع فلتر الشهر
  ///
  /// [تحسين تكلفة Firestore] القائمة تُقرأ على دفعات (أول 15 عملاً
  /// مع زر «عرض المزيد» — زيادة الحد تدفع قراءة الأعمال الجديدة
  /// فقط)، وبطاقة الإجمالي تُحسب في السيرفر عبر sum() لكل الأعمال
  /// المطابقة للفلتر — نفس قيمة الإجمالي القديمة تماماً.
  Widget _buildAssetWorks() {
    final scopeKey =
        '$selectedAssetId|${selectedMonth?.millisecondsSinceEpoch}';

    // إعادة ضبط حد القراءة عند تغيير الأصل أو الشهر (قيمة مشتقة
    // تُحدَّث قبل بناء الاستعلام).
    if (_worksScopeKey != scopeKey) {
      _worksScopeKey = scopeKey;
      _worksPageLimit = 15;
    }

    // ⬇️ بناء الاستعلام: لو فيه شهر محدد، نفلتر بيه (قراءات أقل)
    Query query = FirebaseFirestore.instance
        .collection('assets')
        .doc(widget.groupId)
        .collection('items')
        .doc(selectedAssetId)
        .collection('works')
        .orderBy('taskDateTime', descending: true)
        .limit(_worksPageLimit);

    if (selectedMonth != null) {
      final start = DateTime(selectedMonth!.year, selectedMonth!.month, 1);
      final end = DateTime(selectedMonth!.year, selectedMonth!.month + 1, 1);
      query = query
          .where(
            'taskDateTime',
            isGreaterThanOrEqualTo: Timestamp.fromDate(start),
          )
          .where('taskDateTime', isLessThan: Timestamp.fromDate(end));
    }

    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final works = snap.data!.docs;

        // ⬇️ شريط الفلتر دايمًا ظاهر فوق النتائج
        if (works.isEmpty) {
          return Column(
            children: [
              _buildMonthFilterBar(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      selectedMonth == null
                          ? tr('لا توجد أعمال لهذا الأصل')
                          : tr('لا توجد أعمال في هذا الشهر'),
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        final maybeMore = works.length == _worksPageLimit;

        return Column(
          children: [
            _buildMonthFilterBar(),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: works.length,
              itemBuilder: (context, index) {
                final doc = works[index];
                final d = doc.data() as Map<String, dynamic>;
                final date = d['taskDateTime'] != null
                    ? (d['taskDateTime'] as Timestamp).toDate()
                    : DateTime.now();

                return _buildWorkCard(
                  title: d['title'] ?? tr('بدون عنوان'),
                  description: d['description'] ?? '',
                  date: DateFormat('yyyy/MM/dd').format(date),
                  cost: (d['cost'] as num?)?.toDouble() ?? 0,
                  note: d['note'] ?? '',
                  index: index,
                );
              },
            ),
            // زر تحميل المزيد — يُقرأ الجديد فقط [تحسين تكلفة Firestore]
            if (maybeMore)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(
                      () => _worksPageLimit += 15,
                    ),
                    icon: const Icon(Icons.expand_more, size: 20),
                    label: Text(tr('عرض المزيد من الأعمال')),
                  ),
                ),
              ),
            // بطاقة الإجمالي — محسوبة في السيرفر لكل الأعمال المطابقة
            // (نفس القيمة القديمة حتى لو لم تُعرض كل الدفعات بعد).
            if (!maybeMore)
              // كل الأعمال محمّلة: الإجمالي محلي وحي بلا قراءات إضافية.
              _buildTotalCard(
                works.fold<double>(0, (total, doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return total + ((data['cost'] as num?)?.toDouble() ?? 0);
                }),
              )
            else
            FutureBuilder<double>(
              // يُعاد الحساب عند أي تغيير في الأعمال المعروضة.
              future: _worksTotalFor(
                '$scopeKey|${works.map((d) => '${d.id}:${(d.data() as Map<String, dynamic>)['cost']}').join(',')}',
              ),
              builder: (context, totalSnap) {
                if (!totalSnap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                return _buildTotalCard(totalSnap.data ?? 0);
              },
            ),
          ],
        );
      },
    );
  }

  /// إجمالي تكلفة أعمال الأصل (المطابقة لفلتر الشهر) عبر تجميع sum()
  /// في السيرفر — مع كاش لكل نطاق (أصل + شهر) لتفادي تكرار الاستعلام.
  Future<double> _worksTotalFor(String scopeKey) {
    if (_worksTotalKey != scopeKey || _worksTotalFuture == null) {
      _worksTotalKey = scopeKey;

      Query<Map<String, dynamic>> aggQuery = FirebaseFirestore.instance
          .collection('assets')
          .doc(widget.groupId)
          .collection('items')
          .doc(selectedAssetId)
          .collection('works');

      if (selectedMonth != null) {
        final start =
            DateTime(selectedMonth!.year, selectedMonth!.month, 1);
        final end =
            DateTime(selectedMonth!.year, selectedMonth!.month + 1, 1);
        aggQuery = aggQuery
            .where(
              'taskDateTime',
              isGreaterThanOrEqualTo: Timestamp.fromDate(start),
            )
            .where('taskDateTime', isLessThan: Timestamp.fromDate(end));
      }

      _worksTotalFuture = aggQuery
          .aggregate(sum('cost'))
          .get()
          .then((agg) => agg.getSum('cost') ?? 0.0);
    }
    return _worksTotalFuture!;
  }

  /// 📋 الأعمال على مستوى الموقع أو المكان — لا يتم الاستعلام إلا عند الطلب
  Widget _buildScopedWorks() {
    final scopeLabel = selectedLocation != null
        ? trParams('المكان: {p1}', {'p1': selectedLocation})
        : trParams('الموقع: {p1}', {'p1': selectedSite});

    if (_scopedWorksFuture == null) {
      return Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              _buildMonthFilterBar(scopeLabel: scopeLabel),
              const Icon(
                Icons.manage_search,
                size: 48,
                color: Color(0xFF1E88E5),
              ),
              const SizedBox(height: 12),
              Text(
                trParams('جاهز للاستعلام عن {p1}', {'p1': scopeLabel}),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
               Text(
                tr('اضغط استعلام لتحميل الأعمال حسب النطاق والشهر المحدد.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _scopedWorksFuture = _loadScopedWorks();
                  });
                },
                icon: const Icon(Icons.search),
                label:  Text(tr('استعلام')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E88E5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _scopedWorksFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return _buildScopeError(scopeLabel, snap.error.toString());
        }

        final works = snap.data ?? <Map<String, dynamic>>[];
        double total = 0;
        for (final work in works) {
          total += (work['cost'] as num?)?.toDouble() ?? 0;
        }

        return Column(
          children: [
            _buildMonthFilterBar(scopeLabel: scopeLabel),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _generateScopedPdf,
                    icon: const Icon(Icons.picture_as_pdf),
                    label:  Text(tr('تقرير PDF')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _scopedWorksFuture = _loadScopedWorks();
                    }),
                    icon: const Icon(Icons.refresh),
                    label:  Text(tr('إعادة الاستعلام')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (works.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      selectedMonth == null
                          ? tr('لا توجد أعمال لهذا النطاق')
                          : tr('لا توجد أعمال في هذا الشهر'),
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: works.length + 1,
                itemBuilder: (context, index) {
                  if (index == works.length) {
                    return _buildTotalCard(total);
                  }

                  final work = works[index];
                  final date =
                      (work['taskDateTime'] as Timestamp?)?.toDate() ??
                      DateTime.now();
                  final assetLabel =
                      '${work['assetName'] ?? ''} - ${work['assetNumber'] ?? ''}'
                          .replaceAll(RegExp(r'(^ - | - $)'), '');

                  return _buildWorkCard(
                    title: work['title'] ?? tr('بدون عنوان'),
                    description: work['description'] ?? '',
                    date: DateFormat('yyyy/MM/dd').format(date),
                    cost: (work['cost'] as num?)?.toDouble() ?? 0,
                    note: work['note'] ?? '',
                    index: index,
                    assetLabel: assetLabel,
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildScopeError(String scopeLabel, String error) {
    return Column(
      children: [
        Text(trParams('تعذر الاستعلام عن {p1}', {'p1': scopeLabel})),
        const SizedBox(height: 8),
        Text(
          error,
          style: const TextStyle(color: Colors.red),
          textAlign: TextAlign.center,
        ),
        TextButton(
          onPressed: () => setState(() {
            _scopedWorksFuture = _loadScopedWorks();
          }),
          child:  Text(tr('إعادة المحاولة')),
        ),
      ],
    );
  }

  /// تحميل أعمال كل أصول الموقع أو المكان المحدد عند طلب الاستعلام
  Future<List<Map<String, dynamic>>> _loadScopedWorks() async {
    Query itemsQuery = FirebaseFirestore.instance
        .collection('assets')
        .doc(widget.groupId)
        .collection('items')
        .where('site', isEqualTo: selectedSite);

    if (selectedLocation != null) {
      itemsQuery = itemsQuery.where('location', isEqualTo: selectedLocation);
    }

    final itemsSnap = await itemsQuery.get();
    final result = <Map<String, dynamic>>[];
    final start = selectedMonth == null
        ? null
        : DateTime(selectedMonth!.year, selectedMonth!.month, 1);
    final end = selectedMonth == null
        ? null
        : DateTime(selectedMonth!.year, selectedMonth!.month + 1, 1);

    for (final item in itemsSnap.docs) {
      final itemData = item.data() as Map<String, dynamic>;
      // [تحسين تكلفة Firestore] فلتر الشهر يُطبَّق في السيرفر (نفس
      // النتائج) فلا تُقرأ أعمال خارج الشهر المطلوب إطلاقاً.
      var worksQuery = item.reference
          .collection('works')
          .orderBy('taskDateTime', descending: true);
      if (start != null && end != null) {
        worksQuery = worksQuery
            .where(
              'taskDateTime',
              isGreaterThanOrEqualTo: Timestamp.fromDate(start),
            )
            .where('taskDateTime', isLessThan: Timestamp.fromDate(end));
      }
      final worksSnap = await worksQuery.get();

      for (final work in worksSnap.docs) {
        final data = Map<String, dynamic>.from(work.data());
        final timestamp = data['taskDateTime'];
        final date = timestamp is Timestamp ? timestamp.toDate() : null;

        if (start != null &&
            end != null &&
            (date == null || !date.isBefore(end) || date.isBefore(start))) {
          continue;
        }

        result.add({
          ...data,
          'assetName': itemData['name'] ?? '',
          'assetNumber': itemData['number'] ?? '',
        });
      }
    }

    result.sort((a, b) {
      final aDate = (a['taskDateTime'] as Timestamp?)?.toDate();
      final bDate = (b['taskDateTime'] as Timestamp?)?.toDate();
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });
    return result;
  }

  /// 💳 بطاقة العمل الواحد
  Widget _buildWorkCard({
    required String title,
    required String description,
    required String date,
    required double cost,
    required String note,
    required int index,
    String? assetLabel,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Colors.blue.shade50],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E88E5).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.build,
                      color: Color(0xFF1E88E5),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          date,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (assetLabel != null && assetLabel.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            trParams('الأصل: {p1}', {'p1': assetLabel}),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.blueGrey.shade600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.green.shade300,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      cost.toStringAsFixed(2),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  trParams('الوصف: {p1}', {'p1': description}),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                    height: 1.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade200, width: 1),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.note, size: 16, color: Colors.amber.shade700),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          note,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.amber.shade900,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 💰 بطاقة الإجمالي
  Widget _buildTotalCard(double total) {
    return Card(
      margin: const EdgeInsets.only(top: 8),
      elevation: 3,
      shadowColor: Colors.green.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.green.shade50, Colors.green.shade100],
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selectedMonth == null
                      ? tr('إجمالي التكلفة (كل الأعمال)')
                      : tr('إجمالي تكلفة الشهر'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${total.toStringAsFixed(2)} ',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.attach_money,
                size: 32,
                color: Colors.green,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 📭 حالة فارغة
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 20),
          Text(
            tr('اختر أصل لعرض الأعمال'),
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr('قم بملء جميع الفلاتر لعرض سجل الأعمال'),
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  /// 🎨 Wrapper موحد للـ Dropdowns
  Widget _buildDropdownWrapper({
    required IconData icon,
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: const Color(0xFF1E88E5), size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }

  /// تحميل الأصل المحدد ثم فتح نافذة التعديل
  Future<void> _editSelectedAsset() async {
    // ثبّت المعرّف قبل أي عملية async حتى لا يتغير أثناء فتح نافذة التعديل.
    final assetId = selectedAssetId;
    if (assetId == null || assetId.isEmpty) return;

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('assets')
          .doc(widget.groupId)
          .collection('items')
          .doc(assetId)
          .get();

      if (!mounted) return;
      if (snapshot.exists) {
        await _editAssetNameAndStatus(snapshot.data()!, assetId);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(trParams('تعذر تحميل الأصل للتعديل: {p1}', {'p1': e}))));
    }
  }

  /// تعديل الأصل
  Future<void> _editAssetNameAndStatus(
    Map<String, dynamic> asset,
    String assetId,
  ) async {
    final nameController = TextEditingController(
      text: asset['name']?.toString() ?? '',
    );
    // ⬇️ كنترولر الموديل الجديد
    final modelController = TextEditingController(
      text: asset['model']?.toString() ?? '',
    );

    String selectedStatus = asset['status']?.toString() ?? 'active';
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title:  Text(tr('تعديل الأصل')),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.55,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameController,
                        decoration:  InputDecoration(
                          labelText: tr('اسم المعدة'),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ⬇️ حقل الموديل الجديد
                      TextField(
                        controller: modelController,
                        decoration:  InputDecoration(
                          labelText: tr('الموديل'),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 16),

                      DropdownButtonFormField<String>(
                        initialValue:
                            const [
                              'active',
                              'inactive',
                              'maintenance',
                            ].contains(selectedStatus)
                            ? selectedStatus
                            : 'active',
                        decoration:  InputDecoration(
                          labelText: tr('الحالة'),
                          border: OutlineInputBorder(),
                        ),
                        items:  [
                          DropdownMenuItem(value: 'active', child: Text(tr('نشط'))),
                          DropdownMenuItem(
                            value: 'inactive',
                            child: Text(tr('غير نشط')),
                          ),
                          DropdownMenuItem(
                            value: 'maintenance',
                            child: Text(tr('تحت الصيانة')),
                          ),
                        ],
                        onChanged: isSaving
                            ? null
                            : (value) {
                                if (value != null) {
                                  setDialogState(() {
                                    selectedStatus = value;
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child:  Text(tr('إلغاء')),
                ),

                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    // ⬇️ قراءة قيمة الموديل
                    final model = modelController.text.trim();

                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                         SnackBar(
                          content: Text(tr('من فضلك أدخل اسم المعدة')),
                        ),
                      );
                      return;
                    }

                    try {
                      setDialogState(() {
                        isSaving = true;
                      });
                      // ⬇️ حفظ الموديل مع الاسم والحالة
                      await FirebaseFirestore.instance
                          .collection('assets')
                          .doc(widget.groupId)
                          .collection('items')
                          .doc(assetId)
                          .update({
                            'name': name,
                            'model': model,
                            'status': selectedStatus,
                          });

                      if (!mounted) return;
                      setState(() {
                        selectedAssetName = name;
                      });
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(this.context).showSnackBar(
                         SnackBar(content: Text(tr('تم تعديل الأصل بنجاح'))),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(content: Text(trParams('حدث خطأ أثناء التعديل: {p1}', {'p1': e}))),
                      );
                    }
                  },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      :  Text(tr('حفظ')),
                ),
              ],
            );
          },
        );
      },
    );

    // انتظر انتهاء انتقال إغلاق الحوار قبل التخلص من الكنترولرات
    await Future<void>.delayed(const Duration(milliseconds: 300));
    nameController.dispose();
    modelController.dispose(); // ⬇️ لا تنسَ التخلص من الكنترولر الجديد
  }

  /// 🗑️ تأكيد الحذف
  void _showDeleteConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title:  Text(
          tr('تأكيد الحذف'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content:  Text(
          tr('هل أنت متأكد من حذف هذا الأصل نهائياً؟\nسيتم حذف جميع الأعمال المرتبطة به أيضاً.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child:  Text(tr('إلغاء')),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _deleteAsset();
            },
            child:  Text(tr('حذف'), style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  /// 🗑️ حذف الأصل
  Future<void> _deleteAsset() async {
    try {
      await deleteAllWorks(widget.groupId, selectedAssetId!);
      await FirebaseFirestore.instance
          .collection('assets')
          .doc(widget.groupId)
          .collection('items')
          .doc(selectedAssetId)
          .delete();

      setState(() {
        selectedAssetId = null;
        selectedMonth = null;
        _scopedWorksFuture = null;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:  Text(tr('تم حذف الأصل بنجاح')),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trParams('خطأ في الحذف: {p1}', {'p1': e})),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }

  /// 📄 تحميل الخط العربي
  Future<pw.Font> _loadArabicFont() async {
    final fontData = await rootBundle.load('assets/fonts/ElMessiri-Bold.ttf');
    return pw.Font.ttf(fontData);
  }

  /// 📄 إنشاء تقرير PDF للموقع أو المكان المستعلم عنه
  Future<void> _generateScopedPdf() async {
    if (_scopedWorksFuture == null) return;

    try {
      final works = await _scopedWorksFuture!;
      final arabicFont = await _loadArabicFont();
      const PdfColor primaryColor = PdfColor.fromInt(0xFF1E88E5);
      const PdfColor accentColor = PdfColor.fromInt(0xFFE3F2FD);
      const PdfColor successColor = PdfColor.fromInt(0xFF4CAF50);
      final scopeTitle = selectedLocation != null
          ? tr('تقرير أعمال المكان')
          : tr('تقرير أعمال الموقع');
      final scopeValue = selectedLocation != null
          ? '$selectedLocation'
          : '$selectedSite';
      final period = selectedMonth == null
          ? tr('كل الأعمال')
          : DateFormat('MMMM - yyyy', 'ar').format(selectedMonth!);
      final pdf = pw.Document();
      double total = 0;
      final rows = <List<String>>[];

      for (final work in works) {
        final cost = (work['cost'] as num?)?.toDouble() ?? 0;
        total += cost;
        final timestamp = work['taskDateTime'];
        final date = timestamp is Timestamp
            ? timestamp.toDate()
            : DateTime.now();
        final asset =
            '${work['assetName'] ?? ''} - ${work['assetNumber'] ?? ''}'
                .replaceAll(RegExp(r'(^ - | - $)'), '');
        rows.add([
          work['note'] ?? tr('لا توجد'),
          DateFormat('yyyy/MM/dd').format(date),
          cost.toStringAsFixed(2),
          asset,
          work['title'] ?? tr('بدون عنوان'),
        ]);
      }

      pdf.addPage(
        pw.MultiPage(
          pageTheme: pw.PageTheme(
            textDirection: pw.TextDirection.rtl,
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(30),
          ),
          build: (context) => [
            pw.Container(
              padding: const pw.EdgeInsets.all(15),
              decoration: pw.BoxDecoration(
                color: primaryColor,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Text(
                scopeTitle,
                style: pw.TextStyle(
                  font: arabicFont,
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: accentColor,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: primaryColor, width: 1),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    trParams('النطاق: {p1}', {'p1': scopeValue}),
                    style: pw.TextStyle(font: arabicFont, fontSize: 11),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    trParams('الفترة: {p1}', {'p1': period}),
                    style: pw.TextStyle(font: arabicFont, fontSize: 11),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    '${tr('تاريخ التقرير:')} ${DateFormat('yyyy/MM/dd').format(DateTime.now())}',
                    style: pw.TextStyle(font: arabicFont, fontSize: 11),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              tr('سجل الأعمال والصيانة'),
              style: pw.TextStyle(
                font: arabicFont,
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: primaryColor,
              ),
            ),
            pw.SizedBox(height: 10),
            if (rows.isEmpty)
              pw.Center(
                child: pw.Text(
                  tr('لا توجد أعمال في هذه الفترة'),
                  style: pw.TextStyle(font: arabicFont, fontSize: 12),
                ),
              )
            else
              pw.Table.fromTextArray(
                headers: [tr('ملاحظات'), tr('التاريخ'), tr('التكلفة'), tr('الأصل'), tr('العنوان')],
                data: rows,
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headerStyle: pw.TextStyle(
                  font: arabicFont,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                  fontSize: 9,
                ),
                headerDecoration: const pw.BoxDecoration(color: primaryColor),
                cellStyle: pw.TextStyle(font: arabicFont, fontSize: 9),
                cellAlignment: pw.Alignment.centerRight,
              ),
            pw.SizedBox(height: 20),
            pw.Container(
              alignment: pw.Alignment.centerLeft,
              padding: const pw.EdgeInsets.symmetric(
                vertical: 12,
                horizontal: 15,
              ),
              decoration: pw.BoxDecoration(
                color: accentColor,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: successColor, width: 2),
              ),
              child: pw.Text(
                trParams('إجمالي التكلفة: {p1}', {'p1': total.toStringAsFixed(2)}),
                style: pw.TextStyle(
                  font: arabicFont,
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: successColor,
                ),
              ),
            ),
          ],
        ),
      );

      await Printing.layoutPdf(onLayout: (_) => pdf.save());
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: selectedLocation != null
            ? 'location_report.pdf'
            : 'site_report.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(trParams('خطأ في إنشاء تقرير النطاق: {p1}', {'p1': e}))),
        );
      }
    }
  }

  /// 📄 إنشاء تقرير PDF احترافي — بيحترم فلتر الشهر المحدد
  Future<void> _generateAssetPdf() async {
    try {
      final arabicFont = await _loadArabicFont();

      const PdfColor primaryColor = PdfColor.fromInt(0xFF1E88E5);
      const PdfColor accentColor = PdfColor.fromInt(0xFFE3F2FD);
      const PdfColor successColor = PdfColor.fromInt(0xFF4CAF50);

      final baseTextStyle = pw.TextStyle(font: arabicFont, fontSize: 10);
      final boldTextStyle = pw.TextStyle(
        font: arabicFont,
        fontWeight: pw.FontWeight.bold,
        fontSize: 10,
      );
      final headerTextStyle = pw.TextStyle(
        font: arabicFont,
        fontSize: 20,
        fontWeight: pw.FontWeight.bold,
        color: primaryColor,
      );
      final subHeaderTextStyle = pw.TextStyle(
        font: arabicFont,
        fontSize: 14,
        fontWeight: pw.FontWeight.bold,
        color: primaryColor,
      );
      final totalTextStyle = pw.TextStyle(
        font: arabicFont,
        fontSize: 16,
        fontWeight: pw.FontWeight.bold,
        color: successColor,
      );

      final assetRef = FirebaseFirestore.instance
          .collection('assets')
          .doc(widget.groupId)
          .collection('items')
          .doc(selectedAssetId);

      final assetSnap = await assetRef.get();

      // ⬇️ الـ PDF نفسه بيحترم فلتر الشهر
      Query worksQuery = assetRef.collection('works').orderBy('taskDateTime');

      String reportPeriod = 'كل الأعمال';
      if (selectedMonth != null) {
        final start = DateTime(selectedMonth!.year, selectedMonth!.month, 1);
        final end = DateTime(selectedMonth!.year, selectedMonth!.month + 1, 1);
        worksQuery = worksQuery
            .where(
              'taskDateTime',
              isGreaterThanOrEqualTo: Timestamp.fromDate(start),
            )
            .where('taskDateTime', isLessThan: Timestamp.fromDate(end));
        reportPeriod = DateFormat('MMMM - yyyy', 'ar').format(selectedMonth!);
      }

      final worksSnap = await worksQuery.get();

      final asset = assetSnap.data() ?? {};
      final pdf = pw.Document();
      double total = 0;

      final List<List<String>> worksData = [];
      for (final w in worksSnap.docs) {
        final rawData = w.data();

        final Map<String, dynamic> d = rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : <String, dynamic>{};

        final taskDateTime = d['taskDateTime'];

        final date = taskDateTime is Timestamp
            ? taskDateTime.toDate()
            : DateTime.now();

        final cost = (d['cost'] as num?)?.toDouble() ?? 0.0;

        total += cost;

        worksData.add([
          d['note'] ?? tr('لا توجد'),
          DateFormat('yyyy/MM/dd').format(date),
          '$cost',
          d['description'] ?? tr('لا يوجد'),
          d['title'] ?? tr('بدون عنوان'),
        ]);
      }

      pdf.addPage(
        pw.MultiPage(
          pageTheme: pw.PageTheme(
            textDirection: pw.TextDirection.rtl,
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(30),
          ),
          footer: (context) => pw.Container(
            alignment: pw.Alignment.center,
            margin: const pw.EdgeInsets.only(top: 10),
            child: pw.Text(
              trParams('صفحة {p1} من {p2}', {'p1': context.pageNumber, 'p2': context.pagesCount}),
              style: pw.TextStyle(
                font: arabicFont,
                fontSize: 10,
                color: PdfColors.grey600,
              ),
            ),
          ),
          build: (context) => [
            // Header
            pw.Container(
              padding: const pw.EdgeInsets.all(15),
              decoration: pw.BoxDecoration(
                color: primaryColor,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    tr('تقرير تفصيلي للأصل'),
                    style: headerTextStyle.copyWith(color: PdfColors.white),
                  ),
                  pw.Text(
                    DateFormat('yyyy/MM/dd').format(DateTime.now()),
                    style: pw.TextStyle(
                      font: arabicFont,
                      fontSize: 11,
                      color: PdfColors.white,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // بيانات الأصل
            pw.Text(tr('معلومات الأصل'), style: subHeaderTextStyle),
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: accentColor,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: primaryColor, width: 1),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                    children: [
                      pw.Text(
                        '${tr('الموقع:')} ${asset['site'] ?? ''}',
                        style: boldTextStyle,
                      ),
                      //  pw.SizedBox(width: 80),
                      pw.Text(
                        '${tr('المكان:')} ${asset['location'] ?? ''}',
                        style: boldTextStyle,
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                    children: [
                      pw.Text(
                        '${tr('اسم المعدة:')} ${asset['name'] ?? ''}',
                        style: boldTextStyle,
                      ),
                      //  pw.SizedBox(width: 80),
                      pw.Text(
                        '${tr('رقم المعدة:')} ${asset['number'] ?? ''}',
                        style: boldTextStyle,
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                    children: [
                      pw.Text(
                        '${tr('الحالة:')} ${asset['status'] == 'active'
                            ? tr('نشط')
                            : asset['status'] == 'inactive'
                            ? tr('غير نشط')
                            : tr('تحت الصيانة')}',
                        style: boldTextStyle,
                      ),
                      //  pw.SizedBox(width: 80),
                      pw.Text(trParams('الفترة: {p1}', {'p1': reportPeriod}), style: boldTextStyle),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // جدول الأعمال
            pw.Text(tr('سجل الأعمال والصيانة'), style: subHeaderTextStyle),
            pw.SizedBox(height: 10),
            if (worksData.isEmpty)
              pw.Center(
                child: pw.Text(
                  tr('لا توجد أعمال في هذه الفترة'),
                  style: pw.TextStyle(font: arabicFont, fontSize: 12),
                ),
              )
            else
              pw.Table.fromTextArray(
                headers: [tr('ملاحظات'), tr('التاريخ'), tr('التكلفة'), tr('الوصف'), tr('العنوان')],
                data: worksData,
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headerStyle: pw.TextStyle(
                  font: arabicFont,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                  fontSize: 10,
                ),
                headerDecoration: const pw.BoxDecoration(color: primaryColor),
                cellStyle: baseTextStyle,
                cellAlignment: pw.Alignment.centerRight,
                columnWidths: {
                  0: const pw.FlexColumnWidth(1.5),
                  1: const pw.FlexColumnWidth(1.2),
                  2: const pw.FlexColumnWidth(1.2),
                  3: const pw.FlexColumnWidth(2),
                  4: const pw.FlexColumnWidth(1.5),
                },
              ),
            pw.SizedBox(height: 20),

            // الإجمالي
            pw.Container(
              alignment: pw.Alignment.centerLeft,
              padding: const pw.EdgeInsets.symmetric(
                vertical: 12,
                horizontal: 15,
              ),
              decoration: pw.BoxDecoration(
                color: accentColor,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: successColor, width: 2),
              ),
              child: pw.Text(
                trParams(tr('إجمالي التكلفة: {p1} '), {'p1': total.toStringAsFixed(2)}),
                style: totalTextStyle,
              ),
            ),
          ],
        ),
      );

      await Printing.layoutPdf(onLayout: (_) => pdf.save());
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: 'asset_report.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trParams('خطأ في إنشاء التقرير: {p1}', {'p1': e})),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }
}
