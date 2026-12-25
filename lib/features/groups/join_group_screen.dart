import 'dart:convert';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:maintenance/core/ai/ai_service.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key});
  static const String screenroute = 'joinGroup';

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final _formKey = GlobalKey<FormState>();
  static String _localKey(String uid) => 'face_data_$uid';

  final nameController = TextEditingController();
  final jobController = TextEditingController();

  bool isLoading = false;
  String? scannedGroupId;
  String? _completePhoneNumber;
  File? _image;
  String? _imageUrl;
  List<double> faceEmbedding = [];
  final _phoneController = TextEditingController();
  final _webInviteCodeController = TextEditingController();

  final String uid = FirebaseAuth.instance.currentUser!.uid;
  @override
  void initState() {
    _phoneController.text =
        FirebaseAuth.instance.currentUser!.phoneNumber ?? '';
    if (FirebaseAuth.instance.currentUser!.phoneNumber != null &&
        _phoneController.text.startsWith('0')) {
      _phoneController.text = _phoneController.text.substring(1);
    }

    super.initState();
  }

  @override
  void dispose() {
    nameController.dispose();
    jobController.dispose();
    _phoneController.dispose();
    _webInviteCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF3155D9);
    const dark = Color(0xFF17234D);
    const softBlue = Color(0xFFEFF3FF);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FC),
        body: Stack(
          children: [
            // خلفية هادئة مع لمسات لونية بسيطة.
            Positioned(
              top: -100,
              right: -70,
              child: _decorativeCircle(
                size: 260,
                color: primary.withValues(alpha: 0.12),
              ),
            ),
            Positioned(
              top: 290,
              left: -120,
              child: _decorativeCircle(
                size: 250,
                color: const Color(0xFF6C63FF).withValues(alpha: 0.07),
              ),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              _roundIconButton(
                                icon: Icons.arrow_forward_rounded,
                                onPressed: () => Navigator.maybePop(context),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(30),
                                  border: Border.all(
                                    color: primary.withValues(alpha: 0.1),
                                  ),
                                ),
                                child:  Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      size: 16,
                                      color: primary,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      tr('دعوة آمنة'),
                                      style: TextStyle(
                                        color: dark,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // Header
                          Container(
                            padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              gradient: const LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [Color(0xFF3F63E6), Color(0xFF253B9D)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: primary.withValues(alpha: 0.25),
                                  blurRadius: 26,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 68,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.groups_rounded,
                                    color: Colors.white,
                                    size: 34,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                 Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr('انضم إلى فريقك'),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 24,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 7),
                                      Text(
                                        tr('أكمل بياناتك للانضمام إلى مجموعة العمل بسهولة وأمان'),
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 13,
                                          height: 1.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // بيانات المستخدم
                          _sectionCard(
                            title: tr('البيانات الأساسية'),
                            subtitle: tr('اكتب بياناتك كما ستظهر لأعضاء الفريق'),
                            icon: Icons.person_outline_rounded,
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: nameController,
                                  textInputAction: TextInputAction.next,
                                  decoration: _inputDecoration(
                                    tr('الاسم بالكامل'),
                                    Icons.person_outline_rounded,
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? tr('أدخل الاسم')
                                      : null,
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: jobController,
                                  textInputAction: TextInputAction.next,
                                  decoration: _inputDecoration(
                                    tr('المسمى الوظيفي'),
                                    Icons.work_outline_rounded,
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? tr('أدخل الوظيفة')
                                      : null,
                                ),
                                const SizedBox(height: 14),
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: IntlPhoneField(
                                    controller: _phoneController,
                                    decoration: _inputDecoration(
                                      tr('رقم الهاتف'),
                                      Icons.phone_android_rounded,
                                    ),
                                    initialCountryCode: 'EG',
                                    onChanged: (phone) {
                                      _phoneController.text = phone.number;
                                      _completePhoneNumber =
                                          phone.completeNumber;
                                    },
                                    validator: (phone) {
                                      if (phone == null ||
                                          phone.number.isEmpty) {
                                        return tr('رقم الهاتف مطلوب');
                                      }
                                      if (phone.number.startsWith('0')) {
                                        return tr('لا تبدأ الرقم بـ 0 بعد كود الدولة');
                                      }
                                      if (!phone.isValidNumber()) {
                                        return tr('رقم غير صحيح');
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // بصمة الوجه اختيارية على الهاتف فقط.
                          if (!kIsWeb)
                            _sectionCard(
                              title: tr('التحقق بالوجه'),
                              subtitle: tr('خطوة اختيارية لزيادة أمان الحساب'),
                              icon: Icons.face_retouching_natural_rounded,
                              child: OutlinedButton.icon(
                                onPressed: isLoading
                                    ? null
                                    : () async {
                                        FocusManager.instance.primaryFocus
                                            ?.unfocus();
                                        final result =
                                            await Navigator.push<
                                              FaceRegisterResult
                                            >(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const FaceRegisterScreen(),
                                              ),
                                            );
                                        if (result != null && mounted) {
                                          setState(() {
                                            _image = result.image;
                                            faceEmbedding = result.embedding;
                                          });
                                        }
                                      },
                                icon: Icon(
                                  faceEmbedding.isEmpty
                                      ? Icons.camera_alt_outlined
                                      : Icons.check_circle_rounded,
                                  color: faceEmbedding.isEmpty
                                      ? primary
                                      : Colors.green,
                                ),
                                label: Text(
                                  faceEmbedding.isEmpty
                                      ? tr('التقاط بصمة الوجه (اختياري)')
                                      : tr('تم تسجيل بصمة الوجه بنجاح'),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: dark,
                                  minimumSize: const Size.fromHeight(52),
                                  side: BorderSide(
                                    color: faceEmbedding.isEmpty
                                        ? primary.withValues(alpha: 0.35)
                                        : Colors.green.withValues(alpha: 0.45),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                ),
                              ),
                            ),
                          if (!kIsWeb) const SizedBox(height: 14),

                          // الدعوة والرقم السري للويب.
                          _sectionCard(
                            title: kIsWeb ? tr('رمز الدعوة') : tr('دعوة المجموعة'),
                            subtitle: kIsWeb
                                ? tr('أدخل الرقم السري المكوّن من 6 أرقام')
                                : tr('استخدم كاميرا الهاتف لمسح رمز المجموعة'),
                            icon: kIsWeb
                                ? Icons.password_rounded
                                : Icons.qr_code_scanner_rounded,
                            child: kIsWeb
                                ? TextFormField(
                                    controller: _webInviteCodeController,
                                    keyboardType: TextInputType.number,
                                    maxLength: 6,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 7,
                                      color: dark,
                                    ),
                                    decoration:
                                        _inputDecoration(
                                          tr('الرقم السري المؤقت'),
                                          Icons.lock_outline_rounded,
                                        ).copyWith(
                                          counterText: '',
                                          hintText: '000000',
                                          hintStyle: TextStyle(
                                            color: Colors.grey.shade400,
                                            letterSpacing: 7,
                                          ),
                                        ),
                                    validator: (value) {
                                      final code = value?.trim() ?? '';
                                      if (!RegExp(r'^\d{6}$').hasMatch(code)) {
                                        return tr('أدخل رقمًا سريًا مكوّنًا من 6 أرقام');
                                      }
                                      return null;
                                    },
                                  )
                                : Container(
                                    padding: const EdgeInsets.all(15),
                                    decoration: BoxDecoration(
                                      color: softBlue,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: primary.withValues(alpha: 0.12),
                                      ),
                                    ),
                                    child:  Row(
                                      children: [
                                        Icon(
                                          Icons.info_outline_rounded,
                                          color: primary,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            tr('اضغط على الزر بالأسفل لفتح الكاميرا ومسح QR الدعوة.'),
                                            style: TextStyle(
                                              color: dark,
                                              fontSize: 13,
                                              height: 1.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 18),

                          // زر التنفيذ الرئيسي.
                          SizedBox(
                            height: 58,
                            child: ElevatedButton.icon(
                              onPressed: isLoading ? null : joinWithInvite,
                              icon: isLoading
                                  ? const SizedBox(
                                      width: 21,
                                      height: 21,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      kIsWeb
                                          ? Icons.login_rounded
                                          : Icons.qr_code_scanner_rounded,
                                    ),
                              label: Text(
                                isLoading
                                    ? tr('جارٍ إرسال طلب الانضمام...')
                                    : (kIsWeb
                                          ? tr('تأكيد الرقم والانضمام')
                                          : tr('مسح QR وإرسال طلب الانضمام')),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primary,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: primary.withValues(
                                  alpha: 0.55,
                                ),
                                elevation: 8,
                                shadowColor: primary.withValues(alpha: 0.3),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(17),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 13),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                size: 15,
                                color: Colors.grey.shade600,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                tr('سيتم إرسال طلبك للأدمن للموافقة'),
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _decorativeCircle({required double size, required Color color}) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }

  Widget _roundIconButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(Icons.arrow_forward_rounded, color: Color(0xFF17234D)),
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8ECF5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D1D2A55),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF3FF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: const Color(0xFF3155D9), size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF17234D),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          child,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 21),
      filled: true,
      fillColor: const Color(0xFFFAFBFE),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      labelStyle: TextStyle(color: Colors.grey.shade600, fontSize: 13),
      floatingLabelStyle: const TextStyle(
        color: Color(0xFF3155D9),
        fontWeight: FontWeight.w700,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE2E7F2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFF3155D9), width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.6),
      ),
    );
  }

  Future<void> joinWithInvite() async {
    if (!_formKey.currentState!.validate()) return;

    if (_completePhoneNumber == null) {
      _showError(tr('رقم الهاتف مطلوب'));
      return;
    }
    if (_phoneController.text.startsWith('0')) {
      _showError(tr('لا تبدأ الرقم بـ 0 بعد كود الدولة'));
      return;
    }
    /* if (faceEmbedding.isEmpty) {
      _showError(tr('بصمة الوجه مطلوبة'));
      return;
    } */
    _phoneController.text = '';

    Map<String, dynamic> data;
    if (kIsWeb) {
      final code = _webInviteCodeController.text.trim();
      final inviteDoc = await FirebaseFirestore.instance
          .collection('webInvites')
          .doc(code)
          .get();

      if (!inviteDoc.exists || inviteDoc.data() == null) {
        _showError(tr('الرقم السري غير صحيح أو منتهي'));
        return;
      }

      data = inviteDoc.data()!;
      if (data['type'] != 'group_invite' || data['code'] != code) {
        _showError(tr('الرقم السري غير صالح'));
        return;
      }
    } else {
      final scanResult = await Navigator.push<String>(
        context,
        MaterialPageRoute(builder: (_) => const QrScanScreen()),
      );

      if (scanResult == null) return;

      try {
        final decoded = jsonDecode(scanResult);
        if (decoded is! Map) throw const FormatException();
        data = Map<String, dynamic>.from(decoded);
      } catch (_) {
        _showError(tr('QR غير صالح'));
        return;
      }

      if (data['type'] != 'group_invite') {
        _showError(tr('QR غير صالح'));
        return;
      }
    }

    final rawExpiresAt = data['expiresAt'];
    if (rawExpiresAt is! num) {
      _showError(tr('بيانات الدعوة غير صالحة'));
      return;
    }
    final expiresAt = DateTime.fromMillisecondsSinceEpoch(rawExpiresAt.toInt());

    if (DateTime.now().isAfter(expiresAt)) {
      _showError(tr('QR منتهي الصلاحية'));
      return;
    }

    final groupId = data['groupId']?.toString();
    if (groupId == null || groupId.isEmpty) {
      _showError(tr('بيانات المجموعة غير صالحة'));
      return;
    }
    final checkDoc = await FirebaseFirestore.instance
        .collection('teams')
        .doc(groupId)
        .collection('members')
        .doc(uid)
        .get();
    if (checkDoc.exists) {
      // 🛡️ تمييز الحالتين: عضو معتمد فعلاً أم طلب انضمام معلّق لم يُعتمد بعد.
      final alreadyConfirmed = checkDoc.data()?['confirm'] == true;
      _showError(
        alreadyConfirmed
            ? tr('انت موجود بالفعل في هذه المجموعه.')
            : tr('لديك طلب انضمام قيد المراجعة بالفعل، انتظر موافقة الأدمن'),
      );
      return;
    }

    setState(() => isLoading = true);
    final prefs = await SharedPreferences.getInstance();

    final memberRef = FirebaseFirestore.instance
        .collection('teams')
        .doc(groupId)
        .collection('members')
        .doc(uid);
    if (_image != null && faceEmbedding.isNotEmpty) {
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
      await prefs.setString(
        _localKey('faceImage$groupId $uid'),
        jsonEncode(_imageUrl),
      );

      await prefs.setString(
        _localKey('$groupId $uid'),
        jsonEncode(faceEmbedding),
      );
    }

    await memberRef.set({
      'id': uid,
      'name': nameController.text.trim(),
      'job': jobController.text.trim(),
      'phone': _completePhoneNumber!,
      'joinedAt': Timestamp.now(),
      'confirm': false,
      'photoURL': FirebaseAuth.instance.currentUser!.photoURL ?? '',
      'faceImageUrl': _imageUrl,
      'userGmail': FirebaseAuth.instance.currentUser?.email ?? '',
    });
    FirebaseFirestore.instance
        .collection('faceEmbedding')
        .doc(groupId)
        .collection('users')
        .doc(uid)
        .set({
          'faceEmbedding': faceEmbedding,
          'updatedAt': FieldValue.serverTimestamp(),
        });
    final facePreRef = FirebaseFirestore.instance
        .collection('faceEmbedding')
        .doc(groupId);
    facePreRef.set({'lastFaceEmbeddingUpdate': FieldValue.serverTimestamp()});

    // 🛡️ تنظيف ذاتي ضد البيانات القديمة: طالب الانضمام لا يجوز أن يكون
    // داخل members أو admins في مستند الجروب قبل موافقة الأدمن.
    // لو كان uid متبقياً هناك من تجارب/نسخ أقدم، يُزال فوراً هنا
    // حتى لا تظهر له المجموعة في الرئيسية ولا يستطيع فتحها.
    try {
      await FirebaseFirestore.instance
          .collection('groups')
          .doc(groupId)
          .update({
        'members': FieldValue.arrayRemove([uid]),
        'admins': FieldValue.arrayRemove([uid]),
      });
    } catch (_) {
      // لا نمنع إرسال الطلب لو فشل التنظيف (مثلاً بسبب قواعد الأمان) —
      // حارس workspace_screen سيمسك الحالة عند فتح المجموعة على أي حال.
    }
    // ملاحظة: الاشتراك في إشعارات المجموعة (topic) يحدث بعد الموافقة،
    // عند فتح المجموعة أول مرة من الرئيسية — وليس عند إرسال الطلب،
    // حتى لا يستقبل طالب الانضمام إشعارات المجموعة قبل اعتماده.

    setState(() => isLoading = false);

    _showSuccess(tr('تم إرسال طلب الانضمام بنجاح\nفي انتظار موافقة الأدمن'));
  }

  void _showError(String msg) {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.error,
      title: tr('خطأ'),
      desc: msg,
    ).show();
  }

  void _showSuccess(String msg) {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.success,
      title: tr('نجاح'),
      desc: msg,
      btnOkText: tr('حسنا'),
      btnOkOnPress: () {
        Navigator.of(context).pop();
      },
    ).show();
  }
}

class FaceRegisterResult {
  final File image;
  final List<double> embedding;

  FaceRegisterResult({required this.image, required this.embedding});
}

class FaceRegisterScreen extends StatefulWidget {
  const FaceRegisterScreen({super.key});

  @override
  State<FaceRegisterScreen> createState() => _FaceRegisterScreenState();
}

class _FaceRegisterScreenState extends State<FaceRegisterScreen> {
  late CameraController _cameraController;
  late List<CameraDescription> _cameras;

  String statusText = "وجّه الكاميرا لوجهك";
  bool captured = false;
  bool processing = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    _cameras = await availableCameras();

    final frontCamera = _cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
    );

    _cameraController = CameraController(
      frontCamera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    await _cameraController.initialize();
    setState(() {});
    _captureFace();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  Future<void> _captureFace() async {
    await Future.delayed(const Duration(seconds: 2));

    final picture = await _cameraController.takePicture();

    final file = File(picture.path);

    final inputImage = InputImage.fromFile(file);

    final faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableLandmarks: true,
        enableClassification: true,
      ),
    );

    final faces = await faceDetector.processImage(inputImage);

    if (faces.isEmpty) {
      faceDetector.close();

      _showError(tr('لم يتم اكتشاف أي وجه'));

      return;
    }

    if (faces.length > 1) {
      faceDetector.close();

      _showError(tr('يجب أن يكون هناك شخص واحد فقط أمام الكاميرا'));

      return;
    }

    final embedding = await _extractEmbedding(
      imagePath: picture.path,
      face: faces.first,
    );

    faceDetector.close();

    await _cameraController.dispose();

    if (mounted) {
      Navigator.pop(
        context,
        FaceRegisterResult(image: file, embedding: embedding),
      );
    }
  }

  Future<List<double>> _extractEmbedding({
    required String imagePath,
    required Face face,
  }) async {
    final interpreter = await AIService.loadModel();

    final bytes = await File(imagePath).readAsBytes();

    final img.Image original = img.decodeImage(bytes)!;

    final rect = face.boundingBox;

    final img.Image cropped = img.copyCrop(
      original,
      x: rect.left.toInt().clamp(0, original.width - 1),
      y: rect.top.toInt().clamp(0, original.height - 1),
      width: rect.width.toInt().clamp(1, original.width),
      height: rect.height.toInt().clamp(1, original.height),
    );

    final img.Image resized = img.copyResize(cropped, width: 112, height: 112);

    final input = _imageToFloat32(resized);

    final reshapedInput = [
      List.generate(
        112,
        (y) => List.generate(112, (x) {
          final index = (y * 112 * 3) + (x * 3);

          return [input[index], input[index + 1], input[index + 2]];
        }),
      ),
    ];

    final output = List.generate(1, (_) => List.filled(192, 0.0));

    interpreter.run(reshapedInput, output);

    interpreter.close();

    return output.first.map((e) => e.toDouble()).toList();
  }

  Float32List _imageToFloat32(img.Image image) {
    final Float32List convertedBytes = Float32List(1 * 112 * 112 * 3);

    int pixelIndex = 0;

    for (int y = 0; y < 112; y++) {
      for (int x = 0; x < 112; x++) {
        final pixel = image.getPixel(x, y);

        final r = pixel.r.toDouble();

        final g = pixel.g.toDouble();

        final b = pixel.b.toDouble();

        convertedBytes[pixelIndex++] = (r - 127.5) / 127.5;

        convertedBytes[pixelIndex++] = (g - 127.5) / 127.5;

        convertedBytes[pixelIndex++] = (b - 127.5) / 127.5;
      }
    }

    return convertedBytes;
  }

  @override
  Widget build(BuildContext context) {
    if (!_cameraController.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: Stack(
        children: [
          CameraPreview(_cameraController),
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                color: Colors.black54,
                child: Text(
                  statusText,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  bool isProcessing = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) async {
    if (isProcessing) return;

    final barcode = capture.barcodes.first.rawValue;

    if (barcode == null || barcode.isEmpty) return;

    isProcessing = true;

    try {
      final data = jsonDecode(barcode);

      if (data is Map &&
          data.containsKey('groupId') &&
          data.containsKey('type')) {
        await controller.stop();
        if (mounted) {
          Navigator.pop(context, barcode);
        }
      } else {
        _showInvalidQr();
      }
    } catch (_) {
      _showInvalidQr();
    }

    isProcessing = false;
  }

  void _showInvalidQr() {
    ScaffoldMessenger.of(context).showSnackBar(
       SnackBar(content: Text(tr('QR غير صالح')), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title:  Text(tr('مسح QR')),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on),
            onPressed: () => controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(controller: controller, onDetect: _onDetect),

          /// إطار توضيحي في النص
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),

          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child:  Text(
                  tr('وجّه الكاميرا نحو QR الخاص بالمجموعة'),
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
