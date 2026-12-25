import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'dart:async';

import 'package:maintenance/core/utils/browser_detector.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

bool? isCompleted;
int? versionNumber;
String? linkStore;
bool admin2 = false;
bool appRun = false;
bool walletRun = false;
bool isAdmin = false;
List<dynamic> admins = [];
User? user;

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  static const String screenroute = 'splsh';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  Future<void> checkAndNavigate() async {
    final shopLink = GoRouterState.of(context).uri.queryParameters['shopLink'];
    if (shopLink != null && shopLink.startsWith('/shop/')) {
      await Future.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      context.go(shopLink);
      return;
    }

    // 1. استخراج الـ groupId من URL أولاً
    final groupId = _extractGroupIdFromUrl();

    // 2. لو فيه groupId في اللينك → روح للمتجر مباشرة
    if (groupId != null && groupId != 'default') {
      await Future.delayed(const Duration(seconds: 3)); // انتظر Animation
      if (!mounted) return;
      AppLog.d('Navigating to shop with groupId: $groupId');
      // استخدم GoRouter للتنقل للمتجر
      context.go('/shop/$groupId');
      return;
    }

    // 3. لو مفيش لينك → كمل الطبيعي
    user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      AppLog.d('kotb');
      if (!mounted) return;
      context.go('/signIn');
      return;
    }

    await getAdmins();

    if (!mounted) return;

    // بيانات الإدارة اختيارية أثناء التطوير أو عند تعذر الوصول إلى Firestore.
    // لا نرسل المستخدم إلى صفحة التحديث إلا إذا كانت البيانات مكتملة وصريحة.
    if (versionNumber != null &&
        versionNumber != 1 &&
        linkStore != null &&
        linkStore!.isNotEmpty) {
      context.go(
        Uri(
          path: '/update-version',
          queryParameters: {'storeLink': linkStore!},
        ).toString(),
      );
      return;
    }

    await Future.delayed(const Duration(seconds: 3));
    if (!mounted) return;

    context.go('/home?isAdmin=$isAdmin');
  }

  // استخراج groupId من URL
  String? _extractGroupIdFromUrl() {
    final uri = Uri.base;
    final host = uri.host;

    // للـ Firebase Hosting: groupId.web.app
    final parts = host.split('.');
    if (parts.length >= 3 &&
        parts.first != 'maintenance-b7282' &&
        parts.first != 'servexia-2498k') {
      return parts.first; // ahmed-store.web.app => ahmed-store
    }

    // من الـ path: /shop/ahmed-store
    if (uri.pathSegments.isNotEmpty && uri.pathSegments.first == 'shop') {
      return uri.pathSegments.length > 1 ? uri.pathSegments[1] : null;
    }

    return null;
  }

  /// [إصلاح H6 + L7 — تقرير المراجعة الشاملة]
  /// إعدادات الإصدار العامة تُقرأ من variables/release المتاح للجميع —
  /// مجموعة admins لم تعد عامة: يقرؤها أدمن المنصة فقط، فيُحدَّد isAdmin
  /// منها، ويفشل القراءة لغير الأدمن بلا أثر (ليس أدمن).
  /// خطوة ترحيل مرة واحدة: انسخ versionNo/shareLink/appRun من
  /// admins/masry إلى variables/release (انظر تقرير الإصلاحات).
  Future<void> getAdmins() async {
    try {
      final releaseDoc = await FirebaseFirestore.instance
          .collection('variables')
          .doc('release')
          .get()
          .timeout(const Duration(seconds: 10));
      if (releaseDoc.exists) {
        final release = releaseDoc.data();
        versionNumber = release?['versionNo'];
        linkStore = release?['shareLink'];
        appRun = release?['appRun'];
      }
    } on TimeoutException {
      debugPrint('Firestore timeout (release settings)');
    } catch (e) {
      debugPrint('release settings read failed: $e');
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('admins')
          .doc('masry')
          .get()
          .timeout(const Duration(seconds: 8));

      if (!doc.exists) {
        admins = [];
        return;
      }

      final data = doc.data();
      final adminEmails = (data?['admins'] as List?) ?? const [];
      final adminUids = (data?['adminUids'] as List?) ?? const [];
      final email = FirebaseAuth.instance.currentUser?.email;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      admins = adminEmails;

      if (user != null && mounted) {
        setState(() {
          isAdmin = (email != null && adminEmails.contains(email)) ||
              (uid != null && adminUids.contains(uid));
        });
      }
    } on TimeoutException {
      debugPrint('Firestore timeout (admins)');
    } catch (e) {
      // لا صلاحية قراءة قائمة المديرين = ليس أدمن منصة (سلوك متوقع)
      admins = [];
      debugPrint('admins read denied (not platform admin)');
    }
  }

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );

    _animation = Tween<double>(
      begin: 1.0,
      end: 1.2,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

    _controller.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkAndNavigate();
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Column(
        children: [
          // ✅ البانر يظهر لو المستخدم في In-App Browser
          if (BrowserDetector.isInAppBrowser)
            Center(
              child: Container(
                width: double.infinity,
                color: const Color.fromARGB(255, 9, 165, 51),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      const Icon(Icons.ios_share, color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('للتجربة الأفضل، افتح الموقع في المتصفح الخارجي'),
                          style: TextStyle(color: Colors.white, fontSize: 13),
                          textAlign: TextAlign.right,
                        ),
                      ),
                      TextButton(
                        onPressed: BrowserDetector.openInExternalBrowser,
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color.fromARGB(
                            255,
                            56,
                            34,
                            218,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        child: Text(
                          tr('افتح الآن'),
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // ✅ باقي شاشة السبلاش
          Expanded(
            child: Center(
              child: AnimatedBuilder(
                animation: _animation,
                builder: (context, child) =>
                    Transform.scale(scale: _animation.value, child: child),
                child: SizedBox(
                  height: size.height,
                  child: Image.asset(
                    'images/222.png',
                    fit: BoxFit.fill,
                    errorBuilder: (context, error, stackTrace) => Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF3155D9), Color(0xFF17234D)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.build_circle_outlined,
                        color: Colors.white,
                        size: 96,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
