import 'dart:async';
import 'dart:math' as math;

import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:maintenance/features/subscription/plan_selection_page.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/localization/language_selector.dart';
import 'package:maintenance/core/services/billing_service.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:maintenance/core/utils/app_logger.dart';
import 'package:maintenance/core/utils/platform_image.dart';
import 'package:maintenance/core/utils/responsive.dart';

List<QueryDocumentSnapshot<Object?>> groups = [];
final BillingService billingService = BillingService();

final InAppReview inAppReview = InAppReview.instance;
Future<void> showRateDialog(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();

  // لو اتعرض قبل كده، نطلع
  final bool dialogShown = prefs.getBool('rate_dialog_shown') ?? false;

  if (dialogShown) return;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        title: Text(tr('رأيك يهمنا ❤️')),
        content: Text(tr('هل التطبيق مفيد ليك؟')),
        actions: [
          TextButton(
            child: Text(tr('لا')),
            onPressed: () async {
              await prefs.setBool('rate_dialog_shown', true);
              Navigator.pop(context);
            },
          ),
          ElevatedButton(
            child: Text(tr('نعم ⭐')),
            onPressed: () async {
              await prefs.setBool('rate_dialog_shown', true);
              Navigator.pop(context);

              if (await inAppReview.isAvailable()) {
                inAppReview.requestReview();
              }
            },
          ),
        ],
      );
    },
  );
}

String uid = FirebaseAuth.instance.currentUser!.uid;

String? planIdForGroups;
int? maxGroup;
int? maxMembers;
int? maxAssets;
int? maxWarehouseItems;
int? currentGroupsCount;

// [إصلاح L7 — تقرير المراجعة الشاملة] أُزيل الثابت mainAdminUid —
// عضوية أدمن المنصة تُحدّد من قائمة admins/masry (يرصدها المستخدم
// الأدمن نفسه بعد تسجيل دخوله — القواعد تقصر قراءتها عليه) أو من
// Custom Claims، لا من معرّف مكتوب داخل الكود.

// Constants for Modern UI
class AppColors {
  static const Color primary = Color(0xFF2563EB);
  static const Color backgroundStart = Color(0xFF0F172A);
  static const Color backgroundEnd = Color(0xFF1E293B);
  static const Color cardColor = Color.fromARGB(255, 49, 62, 85);
  static const Color accentColor = Color(0xFF10B981);
  static const Color glassWhite = Color(0x1FFFFFFF);
}

class Homepage extends StatefulWidget {
  const Homepage({super.key, required this.isAdmin});
  static const String screenroute = 'homePage';
  final bool isAdmin;

  @override
  State<Homepage> createState() => _HomepageState();
}

class _HomepageState extends State<Homepage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  Timer? _androidPromoTimer;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  String? creatorId;
  bool isMainAdmin = false;
  String? token = '';
  String? youTubeUrl;
  String? websiteUrl;
  String? whatsNumber;
  bool isLoading = false;

  /// [إصلاح L7] فحص أدمن المنصة من قاعدة البيانات لا من كود ثابت.
  /// قراءة admins/masry تنجح لأدمن المنصة فقط (القواعد الجديدة H6)
  /// ويفشل غيره بلا أثر — لا كشف لقائمة المديرين بعد الآن.
  ///
  /// [إصلاح ظهور زر Main Admin] الخلل السابق كان مزدوجاً:
  ///  1. لا يوجد `setState` بعد اكتمال الفحص غير المتزامن، فلا يُعاد
  ///     بناء الشاشة أبداً ويبقى الزر مخفياً رغم أن النتيجة `true`.
  ///  2. الفحص لم يقرأ Custom Claim (`admin == true`) رغم أنه المسار
  ///     الأوثق في القواعد والدوال السحابية، فمن ضُبط له Claim فقط
  ///     دون إضافته لقائمة `admins/masry` لم يظهر له الزر.
  /// الآن: Claim أولاً (بلا أي قراءة من Firestore)، ثم القائمة كاحتياط.
  Future<void> _detectMainAdmin() async {
    var result = false;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // المسار الأوثق: Custom Claim يضبطه الخادم (Admin SDK) فقط،
        // ولا يحتاج لقراءة admins/masry أصلاً.
        final tokenResult = await user.getIdTokenResult().timeout(
          const Duration(seconds: 8),
        );
        result = tokenResult.claims!['admin'] == true;
      }
      if (!result) {
        final email = FirebaseAuth.instance.currentUser?.email;
        final snap = await FirebaseFirestore.instance
            .collection('admins')
            .doc('masry')
            .get()
            .timeout(const Duration(seconds: 8));
        if (snap.exists) {
          final data = snap.data() ?? const <String, dynamic>{};
          final adminUids = (data['adminUids'] as List?) ?? const [];
          final adminEmails = (data['admins'] as List?) ?? const [];
          result =
              adminUids.contains(uid) ||
              (email != null && adminEmails.contains(email));
        }
      }
    } catch (_) {
      // لا صلاحية قراءة = ليس أدمن منصة
      result = false;
    }
    // بدون هذا الاستدعاء لا يُعاد بناء الواجهة بعد اكتمال الفحص،
    // فيبقى الزر مخفياً مهما كانت النتيجة.
    if (!mounted) return;
    setState(() => isMainAdmin = result);
    AppLog.d('MainAdmin detection finished: isMainAdmin=$result');
  }

  Future<void> getVariables() async {
    final doc = await FirebaseFirestore.instance
        .collection('variables')
        .doc('kotb')
        .get();

    if (!doc.exists) {
      return;
    }
    final data = doc.data();
    youTubeUrl = data!['youTubeUrl'];
    websiteUrl = data['websiteUrl'];
    whatsNumber = data['whatsNumber'];

    final doc2 = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();

    if (!doc2.exists) {
      return;
    }
    final data2 = doc2.data();
    planIdForGroups = data2!['id'] ?? 'main';
    final doc3 = await FirebaseFirestore.instance
        .collection('plans')
        .doc(planIdForGroups)
        .get();

    if (!doc3.exists) {
      return;
    }
    final data3 = doc3.data();
    maxGroup = data3!['maxGroups'] ?? 3;
  }

  @override
  void initState() {
    super.initState();
    billingService.init();
    groups.clear();
    getVariables();
    // [إصلاح L7] الفحص من قاعدة البيانات — انظر _detectMainAdmin
    _detectMainAdmin();

    getToken();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fadeAnimation = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _controller.forward();
    _scheduleAndroidAppDialog();
  }

  void _scheduleAndroidAppDialog() {
    // يظهر فقط لمستخدم الويب على جهاز/متصفح Android.
    if (!kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    _androidPromoTimer = Timer(const Duration(seconds: 5), () async {
      if (!mounted) return;

      final prefs = await SharedPreferences.getInstance();
      const promoKey = 'android_app_promo_dialog_shown';
      if (!mounted || (prefs.getBool(promoKey) ?? false)) return;

      // حفظ الحالة قبل العرض لتجنب تكرار الحوار عند إعادة بناء الصفحة.
      await prefs.setBool(promoKey, true);
      if (!mounted) return;

      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => Directionality(
          textDirection: LocaleController.instance.direction,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            icon: const Icon(
              Icons.android_rounded,
              color: Color(0xFF3DDC84),
              size: 42,
            ),
            title: Text(tr('تجربة أفضل على تطبيق Servexia')),
            content: Text(
              tr('استخدم التطبيق على أندرويد للوصول إلى تجربة أسهل وأسرع.'),
              textAlign: TextAlign.center,
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(tr('ليس الآن')),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.download_rounded),
                label: Text(tr('تحميل التطبيق')),
                onPressed: () async {
                  final uri = Uri.parse(
                    'https://play.google.com/store/apps/details?id=com.masry.maintenance',
                  );
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                },
              ),
            ],
          ),
        ),
      );
    });
  }

  Future<void> getToken() async {
    token = await FirebaseMessaging.instance.getToken();
  }

  // static String _localKey(String uid) => 'face_data_$uid';
  @override
  void dispose() {
    _androidPromoTimer?.cancel();
    _controller.dispose();
    billingService.dispose();
    super.dispose();
  }

  void createGroup() async {
    await FirebaseFirestore.instance.collection('actions').doc(uid).set({
      'createGroup0': FieldValue.increment(1),
    }, SetOptions(merge: true));
    await context.push('/create-group');
  }

  void joinGroup() async {
    await FirebaseFirestore.instance.collection('actions').doc(uid).set({
      'joinGroup1': FieldValue.increment(1),
    }, SetOptions(merge: true));
    await context.push('/join-group');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundStart,
      drawer: _buildModernDrawer(),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.backgroundStart, AppColors.backgroundEnd],
              ),
            ),
            child: SafeArea(
              child: CustomScrollView(
                slivers: [
                  _buildModernAppBar(),
                  SliverToBoxAdapter(
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: SlideTransition(
                        position: _slideAnimation,
                        child: Column(
                          children: [
                            const SizedBox(height: 20),
                            PageContainer(
                              maxWidth: Breakpoints.compactMaxWidth,
                              child: Column(
                                children: [
                                  HexagonImage(
                                    imagePath: 'images/2.png',
                                    size: context.isDesktop ? 140 : 160,
                                  ),
                                  const SizedBox(height: 30),
                                  _buildQuickActions(),
                                  const SizedBox(height: 30),
                                  _buildSectionTitle(tr('مجموعاتك النشطة')),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _buildGroupsList(),
                ],
              ),
            ),
          ),
          if (isLoading)
            Positioned.fill(
              child: Container(
                color: Colors.black45,
                child: const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildModernAppBar() {
    return SliverAppBar(
      floating: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 28),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      title: const Text(
        "Servexia",
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 30,
        ),
      ),
      centerTitle: true,
      /*  actions: [
        IconButton(
          icon: const Icon(
            Icons.notifications_none_rounded,
            color: Colors.white,
          ),
          onPressed: () {},
        ),
      ], */
    );
  }

  Widget _buildQuickActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: _buildActionButton(
              title: tr('إنشاء مجموعة/فرع'),
              icon: Icons.add_business_rounded,
              color: AppColors.primary,
              onTap: () async {
                setState(() {
                  isLoading = true;
                });
                await getVariables();
                if (currentGroupsCount != null &&
                    currentGroupsCount! >= (maxGroup ?? 3)) {
                  setState(() {
                    isLoading = false;
                  });
                  AwesomeDialog(
                    context: context,
                    dialogType: DialogType.warning,
                    animType: AnimType.bottomSlide,
                    title: tr('لقد وصلت إلى الحد الأقصى للمجموعات'),
                    desc: tr(
                      'لا يمكنك إنشاء مجموعات جديدة. يرجى الترقية للاستمتاع بخدمات إضافية.',
                    ),
                    btnOkText: tr('الترقية الآن'),
                    btnOkOnPress: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) =>
                              const FirestoreDynamicPlansPage(),
                        ),
                      );
                    },
                  ).show();
                  return;
                } else {
                  createGroup();
                  setState(() {
                    isLoading = false;
                  });
                }
              },
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: _buildActionButton(
              title: tr('إنضمام لمجموعة/فرع'),
              icon: Icons.group_add_rounded,
              color: AppColors.accentColor,
              onTap: () {
                joinGroup();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          if (isMainAdmin)
            TextButton(
              onPressed: () async {
                context.push('/admin/mainAdmin');
              },
              child: Text(
                'main admin',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGroupsList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('groups')
          .where('members', arrayContains: uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SliverFillRemaining(
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }
        final groups = snapshot.data!.docs;
        currentGroupsCount = groups
            .where((group) => group['adminId'] == uid)
            .length;
        AppLog.d("Current Groups Count: $currentGroupsCount");
        if (groups.isEmpty) {
          return SliverFillRemaining(
            child: Center(
              child: Column(
                children: [
                  Text(
                    tr('لا توجد مجموعات حالياً'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr('إنشيء مجموعة/فرع الاّن وابدأ التجربة.'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => context.isDesktop
                ? Container(
                    alignment: Alignment.topCenter,
                    constraints: const BoxConstraints(
                      maxWidth: Breakpoints.compactMaxWidth,
                    ),
                    child: _ModernGroupTile(
                      groupId: groups[index].id,
                      uid: uid,
                      billingService: billingService,
                      onLoadingChanged: (value) {
                        if (!mounted) return;
                        setState(() {
                          isLoading = value;
                        });
                      },
                    ),
                  )
                : _ModernGroupTile(
                    groupId: groups[index].id,
                    uid: uid,
                    billingService: billingService,
                    onLoadingChanged: (value) {
                      if (!mounted) return;
                      setState(() {
                        isLoading = value;
                      });
                    },
                  ),
            childCount: groups.length,
          ),
        );
      },
    );
  }

  Widget _buildModernDrawer() {
    final user = FirebaseAuth.instance.currentUser;
    return Drawer(
      backgroundColor: AppColors.backgroundStart,
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(color: Colors.transparent),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white24,
              child: user?.photoURL != null
                  ? ClipOval(
                      child: WebImage(
                        src: user!.photoURL!,
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                      ),
                    )
                  : const Icon(Icons.person, color: Colors.white),
            ),
            accountName: Text(user?.displayName ?? tr('مستخدم Servexia')),
            accountEmail: Text(user?.email ?? ''),
          ),
          _buildDrawerItem(
            Icons.workspace_premium_outlined,
            tr('الاشتراكات والباقات'),
            () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const FirestoreDynamicPlansPage(),
                ),
              );
            },
          ),
          _buildDrawerItem(
            Icons.feedback_outlined,
            tr('الاقتراحات والشكاوى'),
            () {
              _showFeedbackDialog(context);
            },
          ),
          _buildDrawerItem(
            kIsWeb ? Icons.download : Icons.ios_share,
            kIsWeb ? tr('تحميل التطبيق للأندرويد') : tr('مشاركة التطبيق'),
            () async {
              const appUrl =
                  'https://play.google.com/store/apps/details?id=com.masry.maintenance';

              if (kIsWeb) {
                final uri = Uri.parse(appUrl);

                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              } else {
                await Share.share(
                  'جرب تطبيق Servexia لإدارة المبيعات والصيانة 👷‍♂️🔧\n'
                  'حمّل التطبيق من هنا:\n'
                  '$appUrl',
                  sharePositionOrigin: const Rect.fromLTWH(0, 0, 100, 100),
                );
              }
            },
          ),
          _buildDrawerItem(
            kIsWeb ? Icons.ios_share : Icons.language,
            kIsWeb ? tr('مشاركة الموقع') : tr('فتح الموقع'),
            () async {
              final url = websiteUrl ?? 'https://servexia-2498k.web.app/';

              if (kIsWeb) {
                await Share.share(
                  'جرب موقع Servexia لإدارة المبيعات والصيانة 👷‍♂️🔧\n'
                  'زيارة الموقع من هنا:\n'
                  '$url',
                  sharePositionOrigin: const Rect.fromLTWH(0, 0, 100, 100),
                );
              } else {
                final uri = Uri.parse(url);

                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.platformDefault);
                }
              }
            },
          ),
          _buildDrawerItem(
            Icons.chat_outlined,
            tr('تواصل واتـــــس اب'),
            () async {
              final Uri url = Uri.parse(
                'https://wa.me/$whatsNumber?text=${Uri.encodeComponent('')}',
              );
              if (await canLaunchUrl(url)) {
                await launchUrl(url, mode: LaunchMode.externalApplication);
              } else {
                throw 'تعذر فتح واتساب';
              }
            },
          ),
          _buildDrawerItem(Icons.help_outline, tr('شرح طريقة عمل التطبيق'), () {
            launchUrl(Uri.parse(youTubeUrl ?? 'https://youtu.be/F-NiFb6uWQ0'));
          }),
          _buildDrawerItem(
            Icons.privacy_tip_outlined,
            tr("سياسة الخصوصية"),
            () {
              launchUrl(
                Uri.parse('https://sites.google.com/view/servexia-policy'),
              );
            },
          ),
          _buildDrawerItem(Icons.info_outline, tr('عن التطبيق'), () {
            _showAboutDialog(context);
          }),
          // اختيار لغة التطبيق (عربي / English / Français)
          _buildDrawerItem(Icons.language_rounded, tr('اللغة / Language'), () {
            showLanguageSelector(context);
          }),
          Spacer(),
          _buildDrawerItem(Icons.logout_rounded, tr("تسجيل الخروج"), () async {
            showDialog(
              context: context,
              builder: (context) {
                return AlertDialog(
                  title: Text(tr('تأكيد تسجيل الخروج')),
                  content: Text(tr('هل أنت متأكد أنك تريد تسجيل الخروج؟')),
                  actions: [
                    TextButton(
                      onPressed: () async {
                        Navigator.pop(context);
                      },
                      child: Text(tr('إلغاء')),
                    ),
                    TextButton(
                      onPressed: () async {
                        await FirebaseAuth.instance.signOut();
                        /*  final prefs = await SharedPreferences.getInstance();
            for (var groupId in groups) {
              await prefs.remove(_localKey('$groupId $uid'));
            } */

                        if (context.mounted) {
                          context.go('/signIn');
                        }
                      },
                      child: Text(
                        tr('تسجيل الخروج'),
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                );
              },
            );
          }, color: Colors.redAccent),
          const SizedBox(height: 50),
        ],
      ),
    );
  }

  void _showFeedbackDialog(BuildContext context) {
    final TextEditingController feedbackController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(tr('الاقتراحات والشكاوى'), textAlign: TextAlign.right),
          content: TextField(
            controller: feedbackController,
            maxLines: 5,
            textDirection: LocaleController.instance.direction,
            decoration: InputDecoration(
              hintText: tr('اكتب اقتراحك أو شكواك هنا...'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: [
            TextButton(
              child: Text(tr('إلغاء')),
              onPressed: () => Navigator.pop(context),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(tr('إرسال'), style: TextStyle(color: Colors.white)),
              onPressed: () async {
                if (feedbackController.text.trim().isEmpty) return;

                await FirebaseFirestore.instance.collection('feedback').add({
                  'userId': FirebaseAuth.instance.currentUser?.uid,
                  'email': FirebaseAuth.instance.currentUser?.email,
                  'message': feedbackController.text.trim(),
                  'createdAt': FieldValue.serverTimestamp(),
                });

                Navigator.pop(context);

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(tr('تم إرسال رسالتك بنجاح 🙏'))),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildDrawerItem(
    IconData icon,
    String title,
    VoidCallback onTap, {
    Color color = Colors.white70,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      onTap: onTap,
    );
  }
}

class _ModernGroupTile extends StatefulWidget {
  final String groupId;
  final String uid;
  final BillingService billingService;
  final ValueChanged<bool> onLoadingChanged;

  const _ModernGroupTile({
    required this.groupId,
    required this.uid,
    required this.billingService,
    required this.onLoadingChanged,
  });

  @override
  State<_ModernGroupTile> createState() => _ModernGroupTileState();
}

class _ModernGroupTileState extends State<_ModernGroupTile> {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('groups')
          .doc(widget.groupId)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final group = snapshot.data!.data() as Map<String, dynamic>;
        final isGroupAdmin = group['adminId'] == widget.uid;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: uid == group['adminId'] ? Colors.blue : Colors.green,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.business_center_rounded,
                color: AppColors.primary,
              ),
            ),
            title: Text(
              group['name'] ?? tr('مجموعة'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (group['purpose'] != null &&
                    group['purpose'].toString().isNotEmpty)
                  Text(
                    group['purpose'],
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12,
                    ),
                  ),
                Text(
                  group['area'] ?? '',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 12,
                  ),
                ),
                Divider(color: Colors.white.withValues(alpha: 0.4)),
                Text(
                  isGroupAdmin
                      ? tr('لمسح المجموعة اضغط مطولاً')
                      : tr('لمغادرة المجموعة اضغط مطولاً'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
            trailing: const Icon(
              Icons.arrow_forward_ios_rounded,
              color: Colors.white24,
              size: 18,
            ),
            onTap: () => _handleTap(context, group),
            onLongPress: () => _handleLongPress(context, group),
          ),
        );
      },
    );
  }

  Future<void> _handleLongPress(
    BuildContext context,
    Map<String, dynamic> group,
  ) async {
    final isGroupAdmin = group['adminId'] == widget.uid;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isGroupAdmin ? tr('تأكيد الحذف') : tr('تأكيد المغادرة'),
          style: const TextStyle(color: Colors.red),
        ),
        content: Text(
          isGroupAdmin
              ? tr(
                  'هل أنت متأكد من رغبتك في حذف المجموعة؟ سيؤدي ذلك الى مسح جميع البيانات داخل هذه المجموعة.',
                )
              : tr('هل أنت متأكد من رغبتك في مغادرة المجموعة؟'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('إلغاء')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              isGroupAdmin ? tr('حذف') : tr('مغادرة'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    widget.onLoadingChanged(true);
    try {
      if (isGroupAdmin) {
        // [إصلاح C3 + M8 — تقرير المراجعة الشاملة] الحذف المتسلسل عبر
        // الدالة السحابية deleteGroup بصلاحيات Admin: باتش العميل كانت
        // تفشل (حذف حركات المخزون ممنوع ومسار tasks/.../works بلا قاعدة
        // أصلاً) وكان حذف "مجلد" Storage يترك كل ملفاته يتيمة.
        final callable = FirebaseFunctions.instance.httpsCallable(
          'deleteGroup',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 300)),
        );
        await callable.call({'groupId': widget.groupId});
      } else {
        // [إصلاح C2 — تقرير المراجعة الشاملة] مغادرة المجموعة عبر
        // الدالة السحابية leaveGroup التي تتحقق من هوية العضو وتنظف
        // عضويته وصلاحياته وبصمة وجهه وصورته — كانت العملية تعدّل
        // groups من العميل وهو مسموح للمشرف فقط فيفشل الزر دائماً.
        final callable = FirebaseFunctions.instance.httpsCallable(
          'leaveGroup',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
        );
        await callable.call({'groupId': widget.groupId});
        // صورة العضو لنفسه: صاحبها يحذفها مباشرة (قواعد Storage تسمح)
        await _deleteStorageIfExists('users/${widget.groupId}/${widget.uid}');
        await FirebaseMessaging.instance.unsubscribeFromTopic(widget.groupId);
      }
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Group action error: ${e.code}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.message?.isNotEmpty == true
                  ? e.message!
                  : tr('حدث خطأ، حاول مرة أخرى'),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Group action error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(tr('حدث خطأ، حاول مرة أخرى'))));
      }
    } finally {
      widget.onLoadingChanged(false);
    }
  }

  Future<void> _deleteStorageIfExists(String path) async {
    try {
      await FirebaseStorage.instance.ref(path).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }

  Future<void> _handleTap(
    BuildContext context,
    Map<String, dynamic> group,
  ) async {
    await FirebaseFirestore.instance.collection('actions').doc(uid).set({
      'openGroup': FieldValue.increment(1),
    }, SetOptions(merge: true));
    widget.onLoadingChanged(true);

    try {
      final adminId = group['adminId'];
      final isAdmin = adminId == widget.uid;

      // لا يقرأ الموظف مستند users الخاص بمدير المجموعة؛
      // قواعد Firestore تسمح للمستخدم بقراءة مستنده هو فقط.
      // فحص انتهاء الاشتراك يتم للمدير صاحب الحساب فقط.
      DateTime? expiredAt;
      if (isAdmin) {
        final adminDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(adminId)
            .get();
        expiredAt = (adminDoc.data()?['expiredAt'] as Timestamp?)?.toDate();
      }

      if (expiredAt != null && expiredAt.isBefore(DateTime.now())) {
        if (!context.mounted) return;

        await AwesomeDialog(
          context: context,
          dialogType: DialogType.warning,
          title: isAdmin ? tr('انتهت صلاحية اشتراكك') : tr('تم تعليق المجموعة'),
          desc: isAdmin
              ? tr('يرجى التجديد للاستمرار')
              : tr('تواصل مع المشرف لتجديد الاشتراك'),
          btnCancelText: isAdmin ? tr('إلغاء') : null,
          btnOkText: isAdmin ? tr('تجديد الاشتراك') : tr('حسنا'),
          btnOkOnPress: isAdmin
              ? () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const FirestoreDynamicPlansPage(),
                  ),
                )
              : () {},
          btnCancelOnPress: isAdmin ? () {} : null,
        ).show();
        return;
      }
      if (!kIsWeb) {
        await FirebaseMessaging.instance.subscribeToTopic(group['docId']);
      }
      if (!context.mounted) return;
      widget.onLoadingChanged(false);
      context.push(
        '/workspace/${Uri.encodeComponent(group['docId'].toString())}?country=${Uri.encodeComponent(group['area'].toString())}',
      );
    } catch (e) {
      debugPrint('Error opening workspace: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('حدث خطأ أثناء فتح المجموعة'))),
        );
      }
    } finally {
      widget.onLoadingChanged(false);
    }
  }
}

// Keep original Hexagon widgets but with better styling
class HexagonClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final radius = size.width / 2;
    path.moveTo(centerX, centerY - radius);
    for (int i = 1; i <= 6; i++) {
      final angle = 2 * math.pi / 6 * i - math.pi / 2;
      path.lineTo(
        centerX + radius * math.cos(angle),
        centerY + radius * math.sin(angle),
      );
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}

class HexagonImage extends StatelessWidget {
  final String imagePath;
  final double size;
  const HexagonImage({super.key, required this.imagePath, this.size = 150.0});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 30,
            spreadRadius: 10,
          ),
        ],
      ),
      child: ClipPath(
        clipper: HexagonClipper(),
        child: Image.asset(imagePath, fit: BoxFit.cover),
      ),
    );
  }
}

// [إصلاح C3] حذف المجموعة المتسلسل انتقل إلى الدالة السحابية
// deleteGroup (functions/index.js) — انظر _handleLongPress.
void _showAboutDialog(BuildContext context) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'AboutApp',
    barrierColor: Colors.black.withValues(alpha: 0.5),
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, _, _) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text(
            tr('عن التطبيق'),
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          elevation: 0,
          backgroundColor: const Color(0xFF1E88E5),
          foregroundColor: Colors.white,
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E88E5).withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.build_circle,
                      size: 80,
                      color: Color(0xFF1E88E5),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  tr('تطبيق إدارة الصيانة'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr(
                    'هذا التطبيق مخصص لإدارة فرق الصيانة بكفاءة عالية، متابعة الأصول والمعدات، تسجيل المهام والأنشطة، تتبع الحضور والانصراف، وتوثيق أعمال الصيانة والتكاليف بطريقة منظمة وسهلة الاستخدام.',
                  ),
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.6,
                    color: Colors.blueGrey,
                  ),
                ),
                const SizedBox(height: 32),
                Divider(color: Colors.grey.shade300, thickness: 1),
                const SizedBox(height: 24),
                Text(
                  tr('تم التطوير بواسطة'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Al_Ostaz',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.phone,
                            size: 18,
                            color: Colors.grey.shade600,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '01111995883',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.blueGrey,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E88E5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    child: Text(
                      tr('إغلاق'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      return ScaleTransition(
        scale: Tween<double>(begin: 0.95, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: FadeTransition(opacity: animation, child: child),
      );
    },
  );
}
