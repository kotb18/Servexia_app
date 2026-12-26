import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:go_router/go_router.dart';
import 'package:maintenance/features/groups/join_group_screen.dart';
import 'package:maintenance/features/store/inventory_item_model.dart';
import 'package:maintenance/features/store/inventory_store_service.dart';
import 'package:maintenance/features/store/store_product_detail_screen.dart';
import 'package:maintenance/features/assets/add_asset_screen.dart';
import 'package:maintenance/features/inventory/add_warehouse_item_screen.dart';
import 'package:maintenance/features/workspace/add_task_screen.dart';
import 'package:maintenance/features/admin/feedback_screen.dart';
import 'package:maintenance/features/admin/groups_screen.dart';
import 'package:maintenance/features/admin/main_admin_screen.dart';
import 'package:maintenance/features/admin/platform_admin_guard.dart';
import 'package:maintenance/features/assets/assets_screen.dart';
import 'package:maintenance/features/workspace/attendance_screen.dart';
import 'package:maintenance/features/groups/create_group_screen.dart'
    hide billingService;
import 'package:maintenance/firebase_options.dart';
import 'package:maintenance/features/workspace/home_screen.dart';
import 'package:maintenance/features/invoices/invoice_settings_screen.dart';
import 'package:maintenance/features/groups/join_requests_screen.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/features/invoices/customers_suppliers_screen.dart';
import 'package:maintenance/features/reports/report_page.dart';
import 'package:maintenance/features/invoices/invoice_page.dart';
import 'package:maintenance/features/auth/sign_in_screen.dart';
import 'package:maintenance/features/auth/splash_screen.dart';
import 'package:maintenance/features/workspace/tasks_screen.dart';
import 'package:maintenance/features/workspace/teamwork_screen.dart';
import 'package:maintenance/features/auth/terms_and_conditions_screen.dart';
import 'package:maintenance/features/settings/update_version_screen.dart';
import 'package:maintenance/features/inventory/warehouse_item_movement_screen.dart';
import 'package:maintenance/features/inventory/warehouse_screen.dart';
import 'package:maintenance/features/workspace/workspace_screen.dart';
import 'package:maintenance/core/services/billing_service.dart';
import 'package:maintenance/features/store/store_home_screen.dart';
import 'package:maintenance/features/store/store_dashboard_screen.dart';
import 'package:maintenance/features/store/store_cart_screen.dart';
import 'package:maintenance/features/store/store_setup_screen.dart';
import 'package:maintenance/features/store/select_products_screen.dart';
import 'package:maintenance/features/store/store_orders_screen.dart';
import 'package:maintenance/features/store/store_preview_screen.dart';
import 'package:maintenance/features/store/customer_orders_screen.dart';
import 'package:maintenance/features/store/store_checkout_screen.dart';
import 'package:maintenance/features/store/store_cart_service.dart';
import 'package:maintenance/features/store/store_service.dart';
import 'package:maintenance/features/store/store_model.dart';
import 'package:provider/provider.dart';

// ✅ Conditional import للـ Platform Setup
import 'package:maintenance/core/setup/mobile_setup.dart'
    if (dart.library.html) 'package:maintenance/core/setup/web_setup.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:maintenance/core/utils/app_logger.dart';

final FlutterLocalNotificationsPlugin _notifications =
    FlutterLocalNotificationsPlugin();

bool _notificationsInitialized = false;

Future<void> initializeNotifications() async {
  if (_notificationsInitialized) return;
  if (kIsWeb) {
    debugPrint('Local notifications are not initialized on the web.');
    return;
  }

  tz.initializeTimeZones();
  // [إصلاح L6 — تقرير المراجعة الشاملة] كانت المنطقة الزمنية ثابتة على
  // Africa/Cairo فيفقد المستخدمون خارج مصر مواعيد تذكيراتهم. الآن
  // تُستخدم منطقة الجهاز نفسها، مع الرجوع للقاهرة عند تعذر قراءتها.
  try {
    final deviceTimeZone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(deviceTimeZone));
  } catch (e) {
    debugPrint('تعذر قراءة منطقة الجهاز الزمنية — الرجوع إلى Africa/Cairo: $e');
    tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
  }

  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initializationSettings = InitializationSettings(
    android: androidSettings,
  );

  await _notifications.initialize(settings: initializationSettings);

  // ملاحظة: لا يمكن استخدام const هنا لأن tr() تُقيَّم وقت التشغيل.
  final channel = AndroidNotificationChannel(
    'task_reminders',
    tr('تنبيهات المهام'),
    description: tr('تنبيهات مواعيد بدء المهام'),
    importance: Importance.high,
  );

  final androidNotifications = _notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  await androidNotifications?.createNotificationChannel(channel);
  await androidNotifications?.requestNotificationsPermission();

  _notificationsInitialized = true;
}

Future<void> scheduleTaskReminder({
  required String taskId,
  required String taskTitle,
  required DateTime startTime,
  int reminderMinutes = 15,
}) async {
  if (kIsWeb) {
    debugPrint('Task reminders are not scheduled on the web.');
    return;
  }
  if (taskId.trim().isEmpty || taskTitle.trim().isEmpty) {
    debugPrint('⚠️ لا يمكن جدولة تنبيه بدون taskId أو عنوان المهمة');
    return;
  }

  if (reminderMinutes < 0) {
    debugPrint('⚠️ عدد دقائق التذكير لا يمكن أن يكون سالبًا');
    return;
  }

  await initializeNotifications();

  final now = DateTime.now();
  final reminderTime = startTime.subtract(Duration(minutes: reminderMinutes));

  // لا نستخدم isBefore فقط؛ الوقت الحالي نفسه لا يصلح للجدولة أيضًا.
  if (!reminderTime.isAfter(now)) {
    debugPrint('⚠️ وقت التنبيه عدى بالفعل: $reminderTime');
    return;
  }

  // تحويل الوقت إلى المنطقة الزمنية المهيأة قبل إرساله إلى الإضافة.
  final scheduledDate = tz.TZDateTime.from(reminderTime, tz.local);
  final notificationId = taskId.hashCode & 0x7fffffff;

  // ملاحظة: لا يمكن استخدام const هنا لأن tr() تُقيَّم وقت التشغيل.
  final notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'task_reminders',
      tr('تنبيهات المهام'),
      channelDescription: tr('تنبيهات مواعيد بدء المهام'),
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
      playSound: true,
    ),
  );

  // التحقق من صلاحية Exact Alarms (Android 12+)
  // إذا لم تكن ممنوحة نستخدم الجدولة غير الدقيقة حتى لا يفشل التنبيه
  final androidNotifications = _notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  final canScheduleExact =
      await androidNotifications?.canScheduleExactNotifications() ?? false;

  final androidScheduleMode = canScheduleExact
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  await _notifications.zonedSchedule(
    id: notificationId,
    title: tr('تنبيه مهمة'),
    body: '$taskTitle ستبدأ بعد $reminderMinutes دقيقة',
    scheduledDate: scheduledDate,
    notificationDetails: notificationDetails,
    androidScheduleMode: androidScheduleMode,
    payload: 'task:$taskId',
  );

  debugPrint('⏰ mode: $androidScheduleMode');

  AppLog.d('✅ تم جدولة تنبيه المهمة: $taskTitle');
  debugPrint('⏰ وقت التنبيه: $scheduledDate');
  debugPrint('🆔 Notification ID: $notificationId');
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    debugPrint('✅ وصلت رسالة في الخلفية');
    debugPrint('📦 البيانات: ${message.data}');

    if (message.data['type'] != 'schedule_task') {
      debugPrint('⚠️ الرسالة ليست رسالة جدولة');
      return;
    }

    final taskId = message.data['taskId'];
    final taskTitle = message.data['title'];
    final taskDateTimeString = message.data['taskDateTime'];
    final reminderMinutes =
        int.tryParse(message.data['reminderMinutes'] ?? '15') ?? 15;

    if (taskId == null || taskTitle == null || taskDateTimeString == null) {
      debugPrint('❌ بيانات الجدولة ناقصة');
      return;
    }

    final taskDateTime = DateTime.tryParse(taskDateTimeString);
    if (taskDateTime == null) {
      debugPrint('❌ تنسيق taskDateTime غير صالح: $taskDateTimeString');
      return;
    }

    await scheduleTaskReminder(
      taskId: taskId,
      taskTitle: taskTitle,
      startTime: taskDateTime,
      reminderMinutes: reminderMinutes,
    );

    AppLog.d('✅ تمت جدولة تنبيه المهمة في الخلفية: $taskTitle');
  } catch (e, stackTrace) {
    AppLog.d('❌ خطأ داخل Background Handler: $e');
    AppLog.d('$stackTrace');
  }
}

Future<void> main() async {
  // ============================================================
  // 1️⃣ تجهيز Flutter قبل تشغيل أي Plugin
  // ============================================================

  WidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 2️⃣ إعداد GoRouter
  // ============================================================

  GoRouter.optionURLReflectsImperativeAPIs = true;

  // ============================================================
  // 3️⃣ إعدادات الـ Platform الخاصة بتطبيقك
  // ============================================================

  await PlatformSetup.init();

  // ============================================================
  // 4️⃣ تهيئة Firebase
  // ============================================================

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // ============================================================
  // [إصلاح H9 — تقرير المراجعة الشاملة] تفعيل App Check
  // كانت الحزمة مضافة في pubspec بلا أي كود تفعيل — فالدوال وقاعدة
  // البيانات تقبلان أي عميل. الآن يُفعّل التطبيق App Check مباشرة بعد
  // تهيئة Firebase:
  //  - أندرويد: Play Integrity (ومزود التصحيح في نسخ التطوير)
  //  - الويب: reCAPTCHA Enterprise إن ضُبط مفتاحه في إعدادات المشروع،
  //    وإلا يعمل وضع التصحيح في نسخ التطوير فقط
  // مع تطبيق تدريجي للفرض: دوال السيرفر تبدأ في وضع المراقبة
  // (APPCHECK_ENFORCE=false) ثم يُفرض من معاملات النشر — انظر
  // ملف إصلاحات المراجعة داخل المشروع.
  // ============================================================
  try {
    if (kIsWeb) {
      if (kDebugMode) {
        // تطوير الويب: مزود التصحيح. للإنتاج ضبط مفتاح
        // reCAPTCHA Enterprise في Firebase Console ثم مرّره هنا.
        await FirebaseAppCheck.instance.activate(
          webProvider: ReCaptchaV3Provider('debug'),
        );
      }
      // ويب الإنتاج بلا مفتاح مضبوط: لا تفعيل (موثق في تقرير الإصلاحات)
    } else {
      await FirebaseAppCheck.instance.activate(
        androidProvider: kDebugMode
            ? AndroidProvider.debug
            : AndroidProvider.playIntegrity,
      );
    }
  } catch (e) {
    debugPrint('App Check activation skipped: $e');
  }

  // تهيئة Messaging خدمة اختيارية؛ لا نمنع تشغيل الواجهة إذا رفض المتصفح
  // صلاحية الإشعارات أو لم تُضبط خدمة Service Worker الخاصة بـ FCM Web.
  if (!kIsWeb) {
    final FirebaseMessaging fcm = FirebaseMessaging.instance;
    try {
      await fcm.requestPermission(alert: true, badge: true, sound: true);
    } catch (error, stackTrace) {
      debugPrint('FCM permission was not initialized: $error');
      debugPrint('$stackTrace');
    }

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Foreground message: ${message.messageId}');

      debugPrint('Title: ${message.notification?.title}');

      debugPrint('Body: ${message.notification?.body}');

      debugPrint('Data: ${message.data}');

      if (message.data['type'] == 'schedule_task') {
        final taskId = message.data['taskId'];
        final taskTitle = message.data['title'];
        final taskDateTimeString = message.data['taskDateTime'];
        final taskDateTime = taskDateTimeString == null
            ? null
            : DateTime.tryParse(taskDateTimeString);
        final reminderMinutes =
            int.tryParse(message.data['reminderMinutes'] ?? '15') ?? 15;

        if (taskId != null && taskTitle != null && taskDateTime != null) {
          scheduleTaskReminder(
            taskId: taskId,
            taskTitle: taskTitle,
            startTime: taskDateTime,
            reminderMinutes: reminderMinutes,
          );
        }
      }
    });

    // ============================================================
    // 8️⃣ تسجيل Background Handler
    //
    // مهم جدًا:
    // الدالة يجب أن تكون خارج main()
    // وأن تكون Top-Level Function.
    //
    // لذلك وضعنا:
    //
    // @pragma('vm:entry-point')
    //
    // فوقها.
    // ============================================================

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  // ============================================================
  // تهيئة لغة التطبيق (تعدد اللغات)
  // ============================================================
  // تُستدعى بعد تهيئة Firebase لقراءة اللغة المحفوظة محلياً
  // أو من حساب المستخدم. اللغة الافتراضية هي العربية.
  await LocaleController.instance.init();

  // ============================================================
  // 9️⃣ تشغيل التطبيق
  // ============================================================

  runApp(
    Provider<BillingService>(
      create: (_) => billingService,
      dispose: (_, service) => service.dispose(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // الاستماع لوحدة التحكم باللغة: أي تغيير للغة يعيد بناء
    // MaterialApp فوراً وتنعكس اللغة الجديدة على كامل التطبيق.
    return ListenableBuilder(
      listenable: LocaleController.instance,
      builder: (context, _) {
        final controller = LocaleController.instance;
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          title: 'Servexia',
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // اللغات المدعومة: العربية / الإنجليزية / الفرنسية
          supportedLocales: LocaleController.supportedLocales,
          locale: controller.locale,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0F766E),
              brightness: Brightness.light,
            ),
            useMaterial3: true,
            fontFamily: "ElMessiri",
            scaffoldBackgroundColor: const Color(0xFFF7FAFC),
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
              },
            ),
            appBarTheme: const AppBarTheme(
              elevation: 0,
              scrolledUnderElevation: 1,
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              foregroundColor: Color(0xFF0F172A),
              centerTitle: false,
            ),
            cardTheme: CardThemeData(
              elevation: 0,
              margin: EdgeInsets.zero,
              color: Colors.white,
              surfaceTintColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFE7EEF2)),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFD9E3E8)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFD9E3E8)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            // تصميم أفضل على شاشات الكمبيوتر: كثافة بصرية تلقائية
            // (أكثر إحكاماً على سطح المكتب) + شريط تمرير أنيق.
            visualDensity: VisualDensity.adaptivePlatformDensity,
            scrollbarTheme: ScrollbarThemeData(
              thickness: WidgetStateProperty.all(8),
              radius: const Radius.circular(8),
              thumbColor: WidgetStateProperty.all(
                Colors.teal.withValues(alpha: 0.55),
              ),
            ),
          ),
          routerConfig: _router,
        );
      },
    );
  }
}

// GoRouter Configuration
bool _showSplashOnStartup = true;

List<Map> _routeMaps(dynamic value) {
  if (value is! List) return <Map>[];
  return value.whereType<Map>().map((item) => Map.from(item)).toList();
}

String _routeValue(Map extra, String key, String fallback) =>
    (extra[key] ?? fallback).toString();

final GoRouter _router = GoRouter(
  navigatorKey: appNavigatorKey,
  initialLocation: '/',
  redirect: (context, state) {
    // Keep the original startup flow: the app always starts at SplashScreen.
    // The only preserved deep link is the public store URL, which SplashScreen
    // supported before the router migration.
    if (_showSplashOnStartup) {
      _showSplashOnStartup = false;
      if (state.uri.path != '/') {
        final queryParameters = state.uri.path.startsWith('/shop/')
            ? {'shopLink': state.uri.toString()}
            : <String, String>{};
        return Uri(path: '/', queryParameters: queryParameters).toString();
      }
    }
    return null;
  },
  routes: [
    // SplashScreen - دايماً يفتح أولاً
    GoRoute(
      path: '/',
      name: 'splash',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/legacy',
      name: 'legacy',
      builder: (context, state) {
        final page = state.extra;
        return page is Widget ? page : const SplashScreen();
      },
    ),

    // صفحة المتجر من لينك خارجي
    GoRoute(
      path: '/shop/:groupId',
      name: 'shop',
      builder: (context, state) {
        final groupId = Uri.decodeComponent(
          (state.pathParameters['groupId'] ?? '').trim(),
        );

        debugPrint('🌐 SHOP ROUTE');
        debugPrint('📍 Location: ${state.uri}');
        debugPrint('🆔 groupId: "$groupId"');

        return StoreHomeScreen(groupId: groupId, isPreview: false);
      },
    ),
    GoRoute(
      path: '/store-dashboard/:groupId',
      name: 'storeDashboard',
      builder: (context, state) =>
          StoreDashboardScreen(groupId: state.pathParameters['groupId'] ?? ''),
    ),
    GoRoute(
      path: '/store-dashboard/:groupId/setup',
      name: 'storeSetup',
      builder: (context, state) => StoreSetupScreen(
        groupId: state.pathParameters['groupId'] ?? '',
        isFromSettings: state.uri.queryParameters['isFromSettings'] == 'true',
      ),
    ),
    GoRoute(
      path: '/store-dashboard/:groupId/products',
      name: 'storeProducts',
      builder: (context, state) =>
          SelectProductsScreen(groupId: state.pathParameters['groupId'] ?? ''),
    ),
    GoRoute(
      path: '/store-dashboard/:groupId/orders',
      name: 'storeOrders',
      builder: (context, state) =>
          StoreOrdersScreen(storeId: state.pathParameters['groupId'] ?? ''),
    ),
    GoRoute(
      path: '/store-dashboard/:groupId/preview',
      name: 'storePreview',
      builder: (context, state) => StorePreviewScreen(
        groupId: state.pathParameters['groupId'] ?? '',
        storeName: state.uri.queryParameters['storeName'] ?? '',
      ),
    ),
    GoRoute(
      path: '/shop/:groupId/cart',
      name: 'storeCart',
      builder: (context, state) => StoreCartScreen(
        groupId: state.pathParameters['groupId'] ?? '',
        shippingFee:
            double.tryParse(state.uri.queryParameters['shippingFee'] ?? '') ??
            0,
        makeSetStateOnCartChange: false,
        deviceTokrn: state.uri.queryParameters['deviceToken'] ?? '',
      ),
    ),
    GoRoute(
      path: '/shop/:groupId/orders',
      name: 'customerOrders',
      builder: (context, state) => MyOrdersScreen(
        customerId: state.uri.queryParameters['customerId'] ?? '',
        groupId: state.pathParameters['groupId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/shop/:groupId/checkout',
      name: 'storeCheckout',
      builder: (context, state) => StoreCheckoutScreen(
        cartService: StoreCartService(),
        groupId: state.pathParameters['groupId'] ?? '',
        shippingFee:
            double.tryParse(state.uri.queryParameters['shippingFee'] ?? '') ??
            0,
        deviceTokrn: state.uri.queryParameters['deviceToken'] ?? '',
      ),
    ),
    GoRoute(
      path: '/shop/:groupId/product/:sku',
      name: 'productDetail',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final sku = state.pathParameters['sku'] ?? '';
        final service = InventoryStoreService();
        final storeFuture = StoreService().getStoreById(groupId);
        final feeFromUrl =
            double.tryParse(state.uri.queryParameters['shippingFee'] ?? '');

        return FutureBuilder<InventoryItemModel?>(
          future: service.getPublicItemById(groupId, sku), // أو getItemBySku
          builder: (context, snapshot) {
            // Loading
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            // خطأ
            if (snapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Text(trParams('خطأ: {p1}', {'p1': snapshot.error})),
                ),
              );
            }

            // مش موجود
            if (!snapshot.hasData || snapshot.data == null) {
              return Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 80,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr('المنتج غير موجود'),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => context.go('/shop/$groupId'),
                        child: Text(tr('الرجوع للمتجر')),
                      ),
                    ],
                  ),
                ),
              );
            }

            // المنتج قد يُفتح مباشرةً برابط، لذلك لا نعتمد على أن رسوم
            // الشحن والرمز قد وصلا من شاشة المتجر السابقة.
            return FutureBuilder<StoreModel?>(
              future: storeFuture,
              builder: (context, storeSnapshot) {
                if (storeSnapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }
                final store = storeSnapshot.data;
                return StoreProductDetailScreen(
                  groupId: groupId,
                  item: snapshot.data!,
                  shippingFee: feeFromUrl ?? store?.shippingFee ?? 0.0,
                  deviceToken: state.uri.queryParameters['deviceToken'] ??
                      store?.deviceToken ??
                      '',
                  isPreview: state.uri.queryParameters['isPreview'] == 'true',
                );
              },
            );
          },
        );
      },
    ),
    // Routes القديمة
    GoRoute(
      path: '/signIn',
      name: 'logIn',
      builder: (context, state) => const Login(fromCheckout: false),
    ),
    GoRoute(
      path: '/termsAndConditions',
      name: 'terms',
      builder: (context, state) => const TermsAndConditionsScreen(),
    ),
    GoRoute(
      path: '/home',
      name: 'home',
      builder: (context, state) {
        final isAdmin = state.uri.queryParameters['isAdmin'] == 'true';
        return Homepage(isAdmin: isAdmin);
      },
    ),
    GoRoute(
      path: '/create-group',
      name: 'createGroup',
      builder: (context, state) => const Creategroup(),
    ),
    GoRoute(
      path: '/join-group',
      name: 'joinGroup',
      builder: (context, state) => JoinGroupScreen(),
    ),
    GoRoute(
      path: '/workspace/:workspaceId',
      name: WorkspaceHomeScreen.screenroute,
      builder: (context, state) {
        final workspaceId = state.pathParameters['workspaceId'] ?? '';
        final country = state.uri.queryParameters['country'] ?? '';
        return WorkspaceHomeScreen(workspaceId: workspaceId, country: country);
      },
    ),
    GoRoute(
      path: '/team/:groupId',
      name: 'team',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final adminId = state.uri.queryParameters['adminId'] ?? '';
        final isAdmin = state.uri.queryParameters['isAdmin'] == 'true';
        final isXadmin = state.uri.queryParameters['isXadmin'] == 'true';
        return TeamScreen(
          groupId: groupId,
          adminId: adminId,
          isAdmin: isAdmin,
          isXadmin: isXadmin,
        );
      },
    ),
    GoRoute(
      path: '/admin-approval/:groupId',
      name: 'adminApproval',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        return AdminApprovalPage(groupId: groupId);
      },
    ),
    GoRoute(
      path: '/add-task',
      name: 'addTask',
      builder: (context, state) => AddTaskScreen(
        groupId: state.uri.queryParameters['groupId'] ?? '',
        fromConstTasks: state.uri.queryParameters['fromConstTasks'] == 'true',
        description: TextEditingController(),
        title: TextEditingController(),
      ),
    ),
    GoRoute(
      path: '/add-asset/:groupId',
      name: 'addAsset',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        return AddAssetScreen(groupId: groupId);
      },
    ),
    GoRoute(
      path: '/assets/:groupId',
      name: 'assets',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        return AssetsScreen(groupId: groupId);
      },
    ),
    GoRoute(
      path: '/tasks/:groupId',
      name: 'tasks',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final isAdmin = state.uri.queryParameters['isAdmin'] == 'true';
        final isFinishTasks =
            state.uri.queryParameters['isFinishTasks'] == 'true';
        return TasksScreen(
          groupId: groupId,
          isAdmin: isAdmin,
          isFinishTasks: isFinishTasks,
        );
      },
    ),
    GoRoute(
      path: '/attendance/:groupId',
      name: 'attendance',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final isAdmin = state.uri.queryParameters['isAdmin'] == 'true';
        return DailyAttendanceScreen(groupId: groupId, isAdmin: isAdmin);
      },
    ),
    GoRoute(
      path: '/update-version',
      name: 'updateVersion',
      builder: (context, state) => Updateversion(
        storeLink: state.uri.queryParameters['storeLink'] ?? '',
      ),
    ),
    /*   GoRoute(
      path: '/planSelectionPage',
      name: '/plan-selection',
      builder: (context, state) => PlanSelectionPage(),
    ), */
    GoRoute(
      path: '/add-inventory/:groupId',
      name: 'addInventory',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        return AddInventoryItemScreen(
          groupId: groupId,
          isFromInvoice: state.uri.queryParameters['isFromInvoice'] == 'true',
          invoiceType: state.uri.queryParameters['invoiceType'] ?? '',
          customerId: state.uri.queryParameters['customerId'] ?? '',
          isEditMode: state.uri.queryParameters['isEditMode'] == 'true',
          itemsPurchase: state.uri.queryParameters['itemsPurchase'] == 'true'
              ? []
              : [],
          isFromWarehouseScreen:
              state.uri.queryParameters['isFromWarehouseScreen'] == 'true',
        );
      },
    ),
    GoRoute(
      path: '/store/:groupId',
      name: 'store',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final extra = state.extra is Map
            ? state.extra as Map
            : const <String, dynamic>{};
        List<Map<dynamic, dynamic>> readInvoiceItems(String key) {
          final value = extra[key];
          if (value is! List) return <Map<dynamic, dynamic>>[];
          return value
              .whereType<Map>()
              .map((item) => Map<dynamic, dynamic>.from(item))
              .toList();
        }

        return StoreScreen(
          groupId: groupId,
          isFromInvoice: state.uri.queryParameters['isFromInvoice'] == 'true',
          deletedItems: state.uri.queryParameters['deletedItems'] == 'true',
          invoiceType: state.uri.queryParameters['invoiceType'] ?? '',
          customerId: state.uri.queryParameters['customerId'] ?? '',
          isEditMode: state.uri.queryParameters['isEditMode'] == 'true' ||
              state.uri.queryParameters['isEditeMode'] == 'true',
          customerName: state.uri.queryParameters['name'] ?? '',
          customerPhone: state.uri.queryParameters['phone'] ?? '',
          customerAddress: state.uri.queryParameters['address'] ?? '',
          isFromConstCustomers:
              state.uri.queryParameters['isFromConstCustomers'] == 'true',
          isFromWorkSpace:
              state.uri.queryParameters['isFromWorkSpace'] == 'true',
          itemsPurchase: readInvoiceItems('itemsPurchase'),
          itemsSale: readInvoiceItems('itemsSale'),
          country: state.uri.queryParameters['country'] ?? '',
        );
      },
    ),
    GoRoute(
      path: '/inventory-details/:groupId/:itemId',
      name: 'inventoryDetails',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final itemId = state.pathParameters['itemId'] ?? '';
        return InventoryItemDetailsScreenRefactored(
          groupId: groupId,
          itemId: itemId,
          deletedItems: state.uri.queryParameters['deletedItems'] == 'true',
          country: state.uri.queryParameters['country'] ?? '',
        );
      },
    ),
    GoRoute(
      path: '/admin/mainAdmin',
      name: 'mainAdmin',
      // [حماية Main Admin] المسار المباشر محمي بنفس حارس الشاشة:
      // أدمن المنصة فقط — أدمن مجموعة معيّنة لا يصل هنا أصلاً.
      builder: (context, state) => PlatformAdminGuard.wrap(
        context,
        future: PlatformAdminGuard.isCurrentUserPlatformAdmin(),
        child: const MainAdmin(),
      ),
    ),
    GoRoute(
      path: '/feedbacks',
      name: 'feedbacks',
      builder: (context, state) => const FeedbacksPage(),
    ),
    GoRoute(
      path: '/add-report/:groupId',
      name: 'addReport',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        return AddReportPage(groupId: groupId);
      },
    ),
    GoRoute(
      path: '/groups-monitor',
      name: 'groupsMonitor',
      // [حماية Main Admin] متابعة كل مجموعات المشروع لأدمن المنصة فقط.
      builder: (context, state) => PlatformAdminGuard.wrap(
        context,
        future: PlatformAdminGuard.isCurrentUserPlatformAdmin(),
        child: const GroupsMintor(),
      ),
    ),
    GoRoute(
      path: '/invoice',
      name: 'invoice',
      builder: (context, state) {
        final extra = state.extra is Map ? state.extra as Map : const {};
        return InvoicePage(
          groupId: _routeValue(extra, 'groupId',
              state.uri.queryParameters['groupId'] ?? ''),
          itemsSale: _routeMaps(extra['itemsSale']),
          itemsPurchase: _routeMaps(extra['itemsPurchase']),
          name: _routeValue(extra, 'name',
              state.uri.queryParameters['name'] ?? ''),
          phone: _routeValue(extra, 'phone',
              state.uri.queryParameters['phone'] ?? ''),
          address: _routeValue(extra, 'address',
              state.uri.queryParameters['address'] ?? ''),
          customerId: _routeValue(extra, 'customerId',
              state.uri.queryParameters['customerId'] ?? ''),
          isFromConstCustomers:
              (extra['isFromConstCustomers']?.toString() ??
                      state.uri.queryParameters['isFromConstCustomers']) ==
                  'true',
          isFromWorkSpace:
              (extra['isFromWorkSpace']?.toString() ??
                      state.uri.queryParameters['isFromWorkSpace']) ==
                  'true',
          type: _routeValue(extra, 'type',
              state.uri.queryParameters['type'] ?? ''),
          isFormStore:
              (extra['isFormStore']?.toString() ??
                      state.uri.queryParameters['isFormStore']) ==
                  'true',
          isEditMode:
              (extra['isEditMode']?.toString() ??
                      state.uri.queryParameters['isEditMode']) ==
                  'true',
        );
      },
    ),
    GoRoute(
      path: '/customers-suppliers/:groupId',
      name: 'customersSuppliers',
      builder: (context, state) {
        final groupId = state.pathParameters['groupId'] ?? '';
        final extra = state.extra is Map ? state.extra as Map : const {};
        return CustomersSuppliers(
          groupId: groupId,
          isFromInvoice:
              (extra['isFromInvoice']?.toString() ??
                      state.uri.queryParameters['isFromInvoice']) ==
                  'true',
          itemsSale: _routeMaps(extra['itemsSale']),
          itemsPruchase: _routeMaps(extra['itemsPruchase'] ?? extra['itemsPurchase']),
          invoiceType: _routeValue(extra, 'invoiceType',
              state.uri.queryParameters['invoiceType'] ?? ''),
          isEditMode:
              (extra['isEditMode']?.toString() ??
                      state.uri.queryParameters['isEditMode']) ==
                  'true',
        );
      },
    ),
    GoRoute(
      path: '/invoice-settings',
      name: 'invoiceSettings',
      builder: (context, state) {
        final extra = state.extra is Map ? state.extra as Map : const {};
        return InvoiceSettingsPage(
          groupId: _routeValue(extra, 'groupId',
              state.uri.queryParameters['groupId'] ?? ''),
          items: _routeMaps(extra['items']),
          isFromConstCustomers:
              (extra['isFromConstCustomers']?.toString() ??
                      state.uri.queryParameters['isFromConstCustomers']) ==
                  'true',
          customerId: _routeValue(extra, 'customerId',
              state.uri.queryParameters['customerId'] ?? ''),
          name: _routeValue(extra, 'name',
              state.uri.queryParameters['name'] ?? ''),
          phone: _routeValue(extra, 'phone',
              state.uri.queryParameters['phone'] ?? ''),
          address: _routeValue(extra, 'address',
              state.uri.queryParameters['address'] ?? ''),
        );
      },
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 80, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            tr('الصفحة غير موجودة'),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => context.go('/'),
            child: Text(tr('الرجوع للرئيسية')),
          ),
        ],
      ),
    ),
  ),
);
