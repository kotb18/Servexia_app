// ignore_for_file: file_names

import 'dart:convert';
import 'dart:io';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:country_picker/country_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:maintenance/features/groups/join_group_screen.dart';
import 'package:maintenance/features/subscription/plan_selection_page.dart';
import 'package:maintenance/core/services/billing_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

final BillingService billingService = BillingService();
String? _completePhoneNumber;
//String? _selectedCountryCode;

class Creategroup extends StatefulWidget {
  const Creategroup({super.key});
  static const String screenroute = 'createGroup';

  @override
  State<Creategroup> createState() => _CreategroupState();
}

class _CreategroupState extends State<Creategroup> {
  static String _localKey(String uid) => 'face_data_$uid';
  final _formKey = GlobalKey<FormState>();
  final egyptPhoneRegex = RegExp(r'^(?:\+20|0)?1[0125][0-9]{8}$');
  final TextEditingController _areaController = TextEditingController();
  final _groupNameController = TextEditingController();
  final _purposeController = TextEditingController();
  final _adminController = TextEditingController();
  final _phoneController = TextEditingController();
  File? _image;
  String _selectedArea = 'Egypt';
  bool _loading = false;
  String _selectedCountryCode = 'EG';
  // متغيرات الحالة (تم نقلها من النطاق العام إلى داخل الكلاس)
  bool isUsed = true;
  DateTime? expiredAt;
  String? status;
  List? faceEmbeddingAdmin = [];
  String? _imageUrl;

  // الحصول على معرف المستخدم الحالي بسهولة
  String get uid => FirebaseAuth.instance.currentUser!.uid;

  final List<String> areas = [
    'القاهرة',
    'الجيزة',
    'الإسكندرية',
    'الدقهلية',
    'البحر الأحمر',
    'البحيرة',
    'الفيوم',
    'الغربية',
    'الإسماعيلية',
    'المنوفية',
    'المنيا',
    'القليوبية',
    'الوادي الجديد',
    'الشرقية',
    'السويس',
    'أسوان',
    'أسيوط',
    'بني سويف',
    'بورسعيد',
    'دمياط',
    'جنوب سيناء',
    'كفر الشيخ',
    'الأقصر',
    'قنا',
    'شمال سيناء',
    'سوهاج',
    'مطروح',
  ];
  Map<String, bool> permissions = {
    'المخازن': true,
    'إضافة صنف مخزني': true,
    'الفواتير والمشتريات': true,
    'العملاء والموردين': true,
    'المتجر الإليكتروني': true,
    'الأصول والمعدات': true,
    'إضافة أصل أو معدة': true,
    'إضافة مهمة': true,
    'إنهاء المهام': true,
    'طلبات الانضمام': true,
    'الحضور والانصراف': true,
  };
  int? maxGroup;
  Future<void> getMaxGroups() async {
    // [إصلاح] مستند غائب أو فشل قراءة كانا ينهاران بـ data2! هنا.
    // الدالة السحابية createGroup تفرض الحد خادمياً أصلاً، فالافتراضي
    // الآمن 3 عند أي غياب — والواجهة تعرض رسالة الحد من الخادم.
    try {
      final doc2 = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (!mounted) return;
      final data2 = doc2.data();
      setState(() {
        final value = data2?['maxGroups'];
        maxGroup = value is num ? value.toInt() : 3;
      });
    } catch (_) {
      if (mounted) setState(() => maxGroup = 3);
    }
  }

  Future<String?> getGooglePhoneNumber() async {
    try {
      final googleSignIn = GoogleSignIn.instance;

      await googleSignIn.initialize(
        serverClientId:
            '840926699694-qslfjros665j55vtofid6rghqe4qsiii.apps.googleusercontent.com',
      );

      // الحصول على الحساب المسجل بالفعل بدون تسجيل دخول تفاعلي
      final googleUser = await googleSignIn.attemptLightweightAuthentication();

      if (googleUser == null) {
        AppLog.d('❌ لا يوجد حساب Google مسجل');
        return null;
      }

      AppLog.d('Google Email: ${googleUser.email}');

      // طلب صلاحية قراءة رقم الهاتف
      final authorization = await googleUser.authorizationClient
          .authorizeScopes([
            'https://www.googleapis.com/auth/user.phonenumbers.read',
          ]);

      final accessToken = authorization.accessToken;

      // قراءة رقم الهاتف من Google People API
      final response = await http.get(
        Uri.parse(
          'https://people.googleapis.com/v1/people/me'
          '?personFields=names,emailAddresses,phoneNumbers',
        ),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      AppLog.d('People API status: ${response.statusCode}');
      AppLog.d('People API response: ${response.body}');
      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);

      final phones = data['phoneNumbers'];

      if (phones == null || phones.isEmpty) {
        AppLog.d('❌ لا يوجد رقم هاتف في حساب Google');
        return null;
      }

      final phone = phones.first['value']?.toString();

      AppLog.d('✅ Google Phone: $phone');

      return phone;
    } catch (e, stack) {
      AppLog.d('❌ Google Phone Error: $e');
      AppLog.d('stack: $stack');
      return null;
    }
  }

  Future<void> _loadGooglePhoneNumber() async {
    final phone = await getGooglePhoneNumber();
    if (!mounted || phone == null) return;

    _phoneController.text = phone;
    if (FirebaseAuth.instance.currentUser?.phoneNumber != null &&
        _phoneController.text.startsWith('0')) {
      _phoneController.text = _phoneController.text.substring(1);
    }
  }

  @override
  void initState() {
    AppLog.d('phone: ${FirebaseAuth.instance.currentUser?.phoneNumber}');
    _checkSubscriptionStatus();
    getMaxGroups();
    super.initState();
    faceEmbeddingAdmin!.clear();
    billingService.init();
    // _loadGooglePhoneNumber();
    _phoneController.text =
        FirebaseAuth.instance.currentUser?.phoneNumber ?? '';
    if (FirebaseAuth.instance.currentUser?.phoneNumber != null &&
        _phoneController.text.startsWith('0')) {
      _phoneController.text = _phoneController.text.substring(1);
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _adminController.text = user.displayName ?? 'Admin';
    }
    _areaController.text = 'Egypt';
    _completePhoneNumber = null;
  }

  @override
  void dispose() {
    _groupNameController.dispose();
    _purposeController.dispose();
    _adminController.dispose();
    _phoneController.dispose();
    _areaController.dispose();
    billingService.dispose();
    faceEmbeddingAdmin!.clear();
    super.dispose();
  }

  /// 🔹 التحقق من حالة الاشتراك
  ///
  /// [إصلاح فترة السماح/الاشتراك] الخللان السابقان:
  ///  1. الدالة `void ... async` والمستدعي لا ينتظرها، فكان
  ///     `_handleGroupCreation` يقرأ isUsed/expiredAt فوراً قبل
  ///     اكتمال القراءة من Firestore ويتخذ قرار التجربة/الانتهاء
  ///     بقيم افتراضية قديمة.
  ///  2. `isUsed = data['users'].contains(uid)`: حقل users لا يُكتب
  ///     إلا عند بدء التجربة المجانية (startFreeTrial) — المشترك
  ///     المدفوع أو الممدّد يدوياً من الأدمن قد لا يحمله أصلاً
  ///     فيُعامل كجديد وتظهر له نافذة التجربة بدل المتابعة،
  ///     ولا يُفحص انتهاؤه أصلاً.
  /// الآن: Future حقيقي يُنتظر قبل أي قرار، وisUsed = وجود تاريخ
  /// انتهاء أو وجود uid في users (أي اشتراك/تجربة مسجلة فعلاً).
  Future<void> _checkSubscriptionStatus() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (!mounted) return;
      if (!doc.exists) {
        setState(() {
          isUsed = false;
          expiredAt = null;
          status = null;
        });
        return;
      }
      final data = doc.data() as Map<String, dynamic>;
      final List<dynamic> users = (data['users'] as List?) ?? const [];
      final rawExpiry = data['expiredAt'];
      setState(() {
        isUsed = users.contains(uid) || rawExpiry != null;
        if (rawExpiry is Timestamp) {
          expiredAt = rawExpiry.toDate();
        } else if (rawExpiry is DateTime) {
          expiredAt = rawExpiry;
        } else {
          expiredAt = null;
        }
        status = data['status']?.toString();
      });
    } catch (e) {
      // فشل القراءة لا يجب أن يمنع الإنشاء: الدالة السحابية
      // createGroup تعيد فحص الاشتراك والحد الأقصى خادمياً أصلاً.
      debugPrint("Error fetching subscription: $e");
    }
  }

  /// 🔹 عرض نافذة المراجعة قبل الإنشاء
  void _showPreview() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('مراجعة البيانات'), textAlign: TextAlign.right),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trParams('📌 المجموعة: {p1}', {'p1': _groupNameController.text}),
            ),
            Text(
              '${tr('👤 الأدمن:')} ${_adminController.text.isEmpty ? 'admin' : _adminController.text}',
            ),
            Text(trParams('📍 المنطقة: {p1} ', {'p1': _selectedArea})),
            Text('${tr('📞 الهاتف:')} ${_completePhoneNumber ?? ''}'),
            if (_purposeController.text.isNotEmpty)
              Text(trParams('📝 الغرض: {p1}', {'p1': _purposeController.text})),
          ],
        ),
        actions: [
          TextButton(
            child: Text(tr('تعديل')),
            onPressed: () => Navigator.pop(context),
          ),
          ElevatedButton(
            child: Text(tr('تأكيد الإنشاء')),
            onPressed: () async {
              Navigator.pop(context);
              _handleGroupCreation();
            },
          ),
        ],
      ),
    );
  }

  /// 🔹 معالجة منطق إنشاء المجموعة (الاشتراك + التجربة)
  Future<void> _handleGroupCreation() async {
    await FirebaseFirestore.instance.collection('actions').doc(uid).set({
      'createGroup2': FieldValue.increment(1),
    }, SetOptions(merge: true));

    // [إصلاح] انتظار فحص الاشتراك قبل قراءة isUsed/expiredAt —
    // بدونه كانت القرارات التالية تُبنى على قيم افتراضية قديمة.
    await _checkSubscriptionStatus();

    setState(() => _loading = true);

    try {
      // 2. حالة المستخدم الجديد (تجربة مجانية)
      if (!isUsed) {
        AppLog.d('🔹 المستخدم جديد، عرض تجربة مجانية');
        _showFreeTrialDialog();

        return;
      }
      final docs = await FirebaseFirestore.instance
          .collection('groups')
          // [إصلاح] كان الفلتر members.0 == uid غير قابل للإثبات بقواعد
          // القراءة (العضوية عبر arrayContains) فكان الاستعلام يُرفض
          // بـ permission-denied. الآن يُعدّ المجموعات التي يملكها
          // المستخدم — وهو نفس منطق الحد الخادمي (adminId == uid).
          .where('adminId', isEqualTo: uid)
          .get();

      final groups = docs.docs;
      int currentGroupsCount = groups.length;
      if (currentGroupsCount >= maxGroup!) {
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
                builder: (context) => const FirestoreDynamicPlansPage(),
              ),
            );
          },
        ).show();
        return;
      }
      // 1. حالة انتهاء الاشتراك
      if (isUsed && expiredAt != null && expiredAt!.isBefore(DateTime.now())) {
        AppLog.d(
          '33333333333333333333333333333333333333333333333333333333333333333333333333',
        );
        _showExpiredDialog();
        return;
      }

      AppLog.d('111111111111111111111111111111111111111111');
      // 3. حالة الاشتراك الفعال
      await _executeCreationLogic();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(trParams('حدث خطأ: {p1}', {'p1': e}))),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showExpiredDialog() {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.warning,
      animType: AnimType.bottomSlide,
      title: tr('انتهت صلاحية اشتراكك'),
      desc: tr('يرجى الاشتراك مرة أخرى للاستمرار في استخدام التطبيق'),
      btnCancelText: tr('إلغاء'),
      btnOkText: tr('الاشتراك الآن'),
      btnCancelOnPress: () {},
      btnOkOnPress: () async {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => const FirestoreDynamicPlansPage(),
          ),
        );
      },
    ).show();
  }

  void _showFreeTrialDialog() async {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.info,
      title: tr('جرب لمدة شهر مجانًا'),
      desc: tr('استمتع بجميع مزايا Servexia لمدة 30 يومًا مجانًا.'),
      btnOkText: tr('ابدأ التجربة'),
      btnCancelText: tr('إلغاء'),
      btnCancelOnPress: () async {
        await FirebaseFirestore.instance.collection('actions').doc(uid).set({
          'cancel': FieldValue.increment(1),
        }, SetOptions(merge: true));
      },
      btnOkOnPress: () async {
        await FirebaseFirestore.instance.collection('actions').doc(uid).set({
          'createGroup1': FieldValue.increment(1),
        }, SetOptions(merge: true));
        if (_loading) return;

        setState(() => _loading = true);

        try {
          // [إصلاح H2 — تقرير المراجعة الثالثة] تسجيل التجربة المجانية
          // انتقل للخادم (Cloud Function startFreeTrial) — كان يُكتب
          // من العميل مباشرة بنفس حقول الباقة، والقواعد الجديدة تمنع
          // العميل كتابة حقول الاشتراك إطلاقاً (منع رفع الباقة ذاتياً).
          final callable = FirebaseFunctions.instance.httpsCallable(
            'startFreeTrial',
            //  timeout: const Duration(seconds: 45),
          );
          final result = await callable.call(<String, dynamic>{});
          final data = Map<String, dynamic>.from(result.data as Map);
          if (data['alreadyActive'] == true) {
            // لديه اشتراك/تجربة سارية — تابع الإنشاء مباشرة
          }

          // التنفيذ بعد نجاح التسجيل فقط
          await _executeCreationLogic();
        } catch (e, stackTrace) {
          debugPrint('Free trial error: $e');
          debugPrintStack(stackTrace: stackTrace);

          if (!mounted) return;

          _showError(e.toString().replaceFirst('Exception: ', ''));
        } finally {
          if (mounted) {
            setState(() => _loading = false);
          }
        }
      },
    ).show();
  }

  void _showError(String msg) {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.error,
      title: tr('خطأ'),
      desc: msg,
      btnOkText: tr('حسنًا'),
      btnOkOnPress: () {},
    ).show();
  }

  /// 🔹 الكود الفعلي لإنشاء المجموعة في قاعدة البيانات (تم توحيده لمنع التكرار)
  ///
  /// [إصلاح H2 + C4 — تقرير المراجعة الشاملة]
  /// إنشاء المجموعة وكل جذور التهيئة (teams/attendance/inventory/tasks/
  /// employees_permissions/faceEmbedding) صار عبر الدالة السحابية
  /// «createGroup» حصراً — قواعد Firestore تمنع إنشاء المجموعات من
  /// العميل الآن، والدالة:
  ///  - تفرض اشتراكاً سارياً (expiredAt) قبل الإنشاء،
  ///  - وتفرض حد maxGroups بعدّ مجموعات المستخدم فعلياً من السيرفر،
  ///  - وتنشئ جذر attendance مرة واحدة [C4] (كان التطبيق يعيد كتابته
  ///    عند كل تسجيل حضور فيفشل لغير المشرف).
  /// صورة الوجه تُرفع من العميل بعدها لمساره المسموح (users/{gid}/{uid}).
  Future<void> _executeCreationLogic() async {
    final String adminName = _adminController.text.trim().isNotEmpty
        ? _adminController.text.trim()
        : 'admin';

    setState(() => _loading = true);
    try {
      final fcmToken = kIsWeb ? '' : (await FirebaseMessaging.instance.getToken() ?? '');

      final callable = FirebaseFunctions.instance.httpsCallable(
        'createGroup',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 90)),
      );
      final result = await callable.call<Map<String, dynamic>>({
        'name': _groupNameController.text.trim(),
        'adminName': adminName,
        'area': _selectedArea,
        'purpose': _purposeController.text.trim(),
        'permissions': permissions,
        'phone': _completePhoneNumber ?? '',
        'photoURL': FirebaseAuth.instance.currentUser?.photoURL ?? '',
        'userGmail': FirebaseAuth.instance.currentUser?.email ?? '',
        if (faceEmbeddingAdmin != null && faceEmbeddingAdmin!.isNotEmpty)
          'faceEmbedding': faceEmbeddingAdmin,
        if (fcmToken.isNotEmpty) 'fcmToken': fcmToken,
      });

      final groupId = (result.data['groupId'] ?? '').toString();
      if (groupId.isEmpty) {
        throw StateError(tr('تعذر إنشاء المجموعة — حاول مرة أخرى.'));
      }

      // 🔹 حفظ بصمة الوجه محلياً (المفتاح يشمل معرف المجموعة الجديد)
      if (faceEmbeddingAdmin!.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _localKey('$groupId $uid'),
          jsonEncode(faceEmbeddingAdmin ?? []),
        );

        // رفع صورة الوجه لمسار العضو المسموح في قواعد Storage
        if (_image != null) {
          try {
            final storageRef = FirebaseStorage.instance
                .ref()
                .child('users')
                .child(groupId)
                .child(uid);
            await storageRef.putFile(
              _image!,
              SettableMetadata(contentType: 'image/jpeg'),
            );
            _imageUrl = await storageRef.getDownloadURL();
            await FirebaseFirestore.instance
                .collection('teams')
                .doc(groupId)
                .collection('members')
                .doc(uid)
                .set({
              'faceImageUrl': _imageUrl,
            }, SetOptions(merge: true));
            await prefs.setString(
              _localKey('faceImage$groupId $uid'),
              jsonEncode(_imageUrl),
            );
          } catch (e) {
            debugPrint('Face image upload skipped: $e');
          }
        }
      }

      // الاشتراك في التوبيك (خارج الدفعة — تظل إشعارات المهام تعمل)
      if (!kIsWeb) {
        await FirebaseMessaging.instance.subscribeToTopic('${groupId}admin');
        await FirebaseMessaging.instance.subscribeToTopic(groupId);
      }

      if (!mounted) return;

      context.go('/workspace/${Uri.encodeComponent(groupId)}');
    } on FirebaseFunctionsException catch (e) {
      _showError(
        e.message?.isNotEmpty == true
            ? e.message!
            : tr('تعذر إنشاء المجموعة. حاول مرة أخرى.'),
      );
    } catch (e) {
      _showError(trParams('تعذر إنشاء المجموعة: {p1}', {'p1': e}));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // الخلفية
          Positioned.fill(
            child: Image.asset(
              'images/22.jpeg',
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  Container(color: Colors.grey[900]),
            ),
          ),

          // طبقة التظليل
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.7),
                    Colors.black.withValues(alpha: 0.4),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          // محتوى الفورم
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 800),
                builder: (context, value, child) {
                  return Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 30 * (1 - value)),
                      child: child,
                    ),
                  );
                },
                child: Card(
                  elevation: 15,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(25),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.arrow_back,
                                  color: Colors.black,
                                ),
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                              ),
                              Text(
                                tr('إنشاء مجموعة جديدة'),
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 25),

                          _buildTextField(
                            controller: _groupNameController,
                            label: tr('اسم المجموعة'),
                            icon: Icons.group_work,
                          ),
                          const SizedBox(height: 15),

                          _buildTextField(
                            controller: _adminController,
                            label: tr('اسم الأدمن'),
                            icon: Icons.person_outline,
                          ),
                          const SizedBox(height: 15),

                          TextFormField(
                            controller: _areaController,
                            readOnly: true,
                            decoration: _inputDecoration(
                              tr('اختر منطقة العمل'),
                              Icons.public,
                            ),
                            onTap: () {
                              showCountryPicker(
                                context: context,
                                showPhoneCode: true,
                                onSelect: (Country country) {
                                  setState(() {
                                    _selectedArea = country.name;
                                    _areaController.text = country.name;

                                    // كود الدولة ISO مثل EG
                                    _selectedCountryCode = country.countryCode;
                                  });
                                },
                              );
                            },
                            validator: (v) => v == null || v.isEmpty
                                ? tr('اختر منطقة العمل')
                                : null,
                          ),

                          const SizedBox(height: 15),

                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: IntlPhoneField(
                              //  controller: _phoneController,
                              key: ValueKey(_selectedCountryCode),

                              decoration: _inputDecoration(
                                tr('رقم الهاتف'),
                                Icons.phone_android,
                              ),

                              initialCountryCode: _selectedCountryCode,

                              onChanged: (phone) {
                                _phoneController.text = phone.number;
                                _completePhoneNumber = phone.completeNumber;
                              },
                            ),
                          ),

                          const SizedBox(height: 15),

                          _buildTextField(
                            controller: _purposeController,
                            label: tr('الغرض (اختياري)'),
                            icon: Icons.notes,
                            maxLines: 2,
                            required: false,
                          ),
                          const SizedBox(height: 15),
                          // ممكن الغي الزر ده لاحقا
                          if (!kIsWeb)
                            SizedBox(
                              width: double.infinity,
                              height: 55,
                              child: ElevatedButton.icon(
                                icon: _image == null
                                    ? const Icon(Icons.face)
                                    : ClipRRect(
                                        borderRadius: BorderRadius.circular(50),
                                        child: Image.file(
                                          _image!,
                                          width: 40,
                                          height: 40,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                label: Text(
                                  faceEmbeddingAdmin!.isEmpty
                                      ? tr('التقاط بصمة الوجه (اختياري)')
                                      : tr('تم تسجيل الوجه ✔'),
                                ),
                                onPressed: () async {
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  final FaceRegisterResult? result =
                                      await Navigator.push<FaceRegisterResult>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const FaceRegisterScreen(),
                                        ),
                                      );

                                  if (result != null) {
                                    setState(() {
                                      _image = result.image;
                                      faceEmbeddingAdmin = result.embedding;

                                      AppLog.d('مسار الصورة: ${_image!.path}');
                                      AppLog.d(
                                        'عدد قيم embedding: ${faceEmbeddingAdmin!.length}',
                                      );
                                    });
                                  }
                                },
                              ),
                            ),
                          const SizedBox(height: 15),
                          SizedBox(
                            width: double.infinity,
                            height: 55,
                            child: ElevatedButton.icon(
                              icon: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.check_circle_outline),
                              label: Text(
                                _loading
                                    ? tr('جاري المعالجة...')
                                    : tr('معاينة وإنشاء'),
                              ),
                              style: ElevatedButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                backgroundColor: Theme.of(context).primaryColor,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _loading
                                  ? null
                                  : () async {
                                      await FirebaseFirestore.instance
                                          .collection('actions')
                                          .doc(uid)
                                          .set({
                                            'preview': FieldValue.increment(1),
                                          }, SetOptions(merge: true));
                                      // faceEmbeddingAdmin = ['kkkk'];
                                      if (!_formKey.currentState!.validate()) {
                                        return;
                                      }
                                      if (_completePhoneNumber == null) {
                                        AwesomeDialog(
                                          context: context,
                                          title: tr('خطأ'),
                                          desc: tr('رقم الهاتف مطلوب'),
                                          dialogType: DialogType.error,
                                        ).show();
                                        return;
                                      }
                                      if (_phoneController.text.startsWith(
                                        '0',
                                      )) {
                                        _showError(
                                          tr(
                                            'لا تبدأ الرقم بـ 0 بعد كود الدولة',
                                          ),
                                        );
                                        return;
                                      }
                                      /*   if (faceEmbeddingAdmin.isEmpty) {
                                        _showError(tr('بصمة الوجه مطلوبة'));
                                        return;
                                      } */
                                      if (_formKey.currentState!.validate()) {
                                        //  _phoneController.text = '';
                                        _showPreview();
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_loading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.4),
                child: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      label: Text(label),
      prefixIcon: Icon(icon),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: Theme.of(context).primaryColor, width: 2),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    bool required = true,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator:
          validator ??
          (required
              ? (v) =>
                    v == null || v.trim().isEmpty ? tr('هذا الحقل مطلوب') : null
              : null),
      decoration: _inputDecoration(label, icon),
    );
  }
}
