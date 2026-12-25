import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:maintenance/core/privacy/face_privacy_service.dart';
import 'package:maintenance/core/repositories/attendance_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:maintenance/features/groups/join_group_screen.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:maintenance/core/utils/platform_image.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

String? groupId0;
List<double> faceEmbeddingLive = [];
Map<String, dynamic> dataPdf = {};
List<Map<String, dynamic>> dataPdfList = [];
DateTime? selectedDate;

class DailyAttendanceScreen extends StatefulWidget {
  final String groupId;
  final bool isAdmin;
  const DailyAttendanceScreen({
    super.key,
    required this.groupId,
    required this.isAdmin,
  });
  static const String screenroute = 'dailyAttendance';

  @override
  State<DailyAttendanceScreen> createState() => _DailyAttendanceScreenState();
}

class _DailyAttendanceScreenState extends State<DailyAttendanceScreen> {
  // [L3] منطق البيانات عبر مستودع الحضور — لا استدعاءات مبعثرة
  late final AttendanceRepository _attendanceRepo = AttendanceRepository(
    groupId: widget.groupId,
  );
  List<Map<String, dynamic>> members = [];
  bool loading = false;
  Map<String, Map<String, dynamic>> todaysAttendance = {};
  User? currentUser;
  bool _isFaceEmbeddingFound = false;
  static String _localKey(String uid) => 'face_data_$uid';
  String get uid => FirebaseAuth.instance.currentUser!.uid;
  File? _image;

  // ألوان مخصصة للتصميم
  final Color primaryColor = const Color(0xFF1A237E); // أزرق داكن
  final Color accentColor = const Color(0xFF3949AB);
  final Color successColor = const Color(0xFF4CAF50);
  final Color warningColor = const Color(0xFFFFA000);

  @override
  void initState() {
    groupId0 = widget.groupId;
    super.initState();
    currentUser = FirebaseAuth.instance.currentUser;
    _requestLocationPermission();
    _loadMembers();
    _loadTodaysAttendance();
    loadFaceEmbedding();
  }

  Future<void> _requestLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showSnackBar(tr('من فضلك فعّل خدمة الموقع GPS'), isError: true);
      await Geolocator.openLocationSettings();
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _showSnackBar(
          tr('تم رفض إذن الموقع، لا يمكن تسجيل الحضور بدون الموقع'),
          isError: true,
        );
        return;
      }
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
          textAlign: TextAlign.right,
        ),
        backgroundColor: isError ? Colors.redAccent : successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(10),
      ),
    );
  }

  Future<void> _loadMembers() async {
    setState(() => loading = true);
    try {
      // الكود اللي ممكن يعمل الخطأ
    } catch (e, stackTrace) {
      AppLog.d('❌ ERROR: $e');
      AppLog.d('📍 STACK TRACE: $stackTrace');
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('teams')
          .doc(widget.groupId)
          .collection('members')
          .where('confirm', isEqualTo: true)
          .orderBy('joinedAt', descending: false)
          .get();

      setState(() {
        members = snapshot.docs.map<Map<String, dynamic>>((doc) {
          final data = doc.data();
          return {
            'id': doc.id,
            'name': data['name'],
            'job': data['job'],
            'photoURL': data['photoURL'] ?? '',
            'faceImageUrl': data['faceImageUrl'] ?? '',
          };
        }).toList();
      });
    } catch (e) {
      _showSnackBar(trParams('خطأ في تحميل الأعضاء: {p1}', {'p1': e}), isError: true);
    } finally {
      setState(() => loading = false);
    }
  }

  String convertArabicNumbersToEnglish(String input) {
    const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

    for (int i = 0; i < arabic.length; i++) {
      input = input.replaceAll(arabic[i], english[i]);
    }
    return input;
  }

  DateTime convertStringToDate(String value) {
    // استخدم RegExp لاستخراج التاريخ
    final match = RegExp(r'[\d٠-٩]{4}/[\d٠-٩]{2}/[\d٠-٩]{2}').firstMatch(value);
    if (match != null) {
      String dateStr = convertArabicNumbersToEnglish(match.group(0)!);
      return DateFormat('yyyy/MM/dd').parse(dateStr);
    }
    throw Exception('Invalid date format');
  }

  String selectedItem = storedEmbeddingDynamic![0].toString();
  DateTime result1 = DateTime.now();

  void showDropdownMenu(BuildContext context, TapDownDetails details) async {
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    final result = await showMenu(
      context: context,
      position: RelativeRect.fromRect(
        details.globalPosition & const Size(40, 40),
        Offset.zero & overlay.size,
      ),
      items: storedEmbeddingDynamic!.map((item) {
        return PopupMenuItem(value: item, child: Text(item.toString()));
      }).toList(),
    );

    if (result != null) {
      setState(() {
        selectedItem = result.toString();
        result1 = convertStringToDate(selectedItem);
      });

      _loadTodaysAttendance();
    }
  }

  /// [إصلاح C4/H3/H4 — تقرير المراجعة الشاملة] تسجيل الحضور/الانصراف
  /// عبر الدالة السحابية recordAttendance: هوية المتصل ملزمة على
  /// السيرفر، ووقت السيرفر هو المرجع، وبصمة الوجه تُفحص خادمياً،
  /// والنطاق الجغرافي (إن ضُبط) يفرض من السيرفر. العميل لم يعد
  /// يكتب جذر attendance ولا سجلاته مباشرة.
  Future<Map<String, dynamic>?> _callRecordAttendance(
    String type, {
    required double lat,
    required double lng,
    required List<dynamic> liveEmbedding,
    String locationName = '',
  }) {
    return _attendanceRepo.record(
      type: type,
      lat: lat,
      lng: lng,
      liveEmbedding: liveEmbedding,
      locationName: locationName,
    );
  }

  Future<void> _loadTodaysAttendance() async {
    //  final today = DateTime.now();
    dataPdfList.clear();
    final startOfDay = DateTime(result1.year, result1.month, result1.day);
    selectedDate = startOfDay;
    // [L3] تحميل اليوم عبر مستودع الحضور (dateKey + توافق السجلات القديمة)
    final map = await _attendanceRepo.loadDay(result1);
    map.forEach((memberId, record) {
      dataPdf = record;
      dataPdfList.add(dataPdf);
    });

    setState(() {
      todaysAttendance = map;
    });
  }

  Future<void> _checkIn(Map<String, dynamic> member) async {
    final List<dynamic>? storedEmbeddingDynamic = await loadFaceEmbedding();
    // [إصلاح L5 — تقرير المراجعة الشاملة] لا استخدام لمتغير غير قابل
    // للصفر (!) دون فحص — كان الانصراف/الحضور بلا بصمة محفوظة ينهار
    // بخطأ غير معالج.
    if (storedEmbeddingDynamic == null || storedEmbeddingDynamic.isEmpty) {
      _showSnackBar(
        tr('بصمة الوجه غير مسجلة على هذا الجهاز — سجّلها أولاً من زر البصمة.'),
        isError: true,
      );
      return;
    }
    final result = await Navigator.push<FaceRegisterResult>(
      context,
      MaterialPageRoute(builder: (_) => const FaceRegisterScreen()),
    );

    if (result != null) {
      setState(() {
        faceEmbeddingLive = result.embedding;
      });
    }
    // فحص الجهاز للتجربة الفورية فقط — القرار النهائي للسيرفر (H4)
    double similarity = cosineSimilarity(
      storedEmbeddingDynamic,
      faceEmbeddingLive,
    );

    if (similarity >= 0.8) {
      debugPrint('✔ حضور مؤكد (فحص أولي — السيرفر يتحقق نهائياً)');
    } else {
      debugPrint('✖ وجه غير مطابق');
      _showSnackBar(tr('✖ وجه غير مطابق'));
      return;
    }
    setState(() => loading = true);
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
      );

      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      String addressIn = placemarks.isNotEmpty
          ? [
              placemarks.first.street,
              placemarks.first.subLocality,
              placemarks.first.locality,
              placemarks.first.administrativeArea,
              placemarks.first.country,
            ].where((e) => e != null && e.isNotEmpty).join('، ')
          : 'موقع غير معروف';

      // [إصلاح C4 + H3 + H4] الكتابة كلها عبر الدالة السحابية:
      // لا كتابة لجذر attendance (كانت تفشل لغير المشرف)، memberId
      // مربوط بهوية المتصل، والوقت من السيرفر، والبصمة والنطاق
      // الجغرافي يُفحصان خادمياً.
      await _callRecordAttendance(
        'checkIn',
        lat: position.latitude,
        lng: position.longitude,
        liveEmbedding: faceEmbeddingLive,
        locationName: addressIn,
      );

      await _loadTodaysAttendance();
      _showSnackBar(tr('تم تسجيل الدخول بنجاح'));
    } on FirebaseFunctionsException catch (e) {
      _showSnackBar(
        e.message?.isNotEmpty == true
            ? e.message!
            : tr('تعذر تسجيل الدخول. حاول مرة أخرى.'),
        isError: true,
      );
    } catch (e) {
      _showSnackBar(trParams('حدث خطأ أثناء تسجيل الدخول: {p1}', {'p1': e}), isError: true);
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> _checkOut(Map<String, dynamic> member) async {
    final List<dynamic>? storedEmbeddingDynamic = await loadFaceEmbedding();
    // [إصلاح L5 — تقرير المراجعة الشاملة] فحص البصمة قبل الاستخدام —
    // كان `storedEmbeddingDynamic!` بلا فحص يسبب انهياراً غير معالج.
    if (storedEmbeddingDynamic == null || storedEmbeddingDynamic.isEmpty) {
      _showSnackBar(
        tr('بصمة الوجه غير مسجلة على هذا الجهاز — سجّلها أولاً من زر البصمة.'),
        isError: true,
      );
      return;
    }
    final result = await Navigator.push<FaceRegisterResult>(
      context,
      MaterialPageRoute(builder: (_) => const FaceRegisterScreen()),
    );

    if (result != null) {
      setState(() {
        faceEmbeddingLive = result.embedding;
      });
    }
    double similarity = cosineSimilarity(
      storedEmbeddingDynamic,
      faceEmbeddingLive,
    );

    if (similarity >= 0.8) {
      debugPrint('✔ حضور مؤكد (فحص أولي — السيرفر يتحقق نهائياً)');
    } else {
      debugPrint('✖ وجه غير مطابق');
      _showSnackBar(tr('✖ وجه غير مطابق'));
      faceEmbeddingLive.clear();
      return;
    }
    setState(() => loading = true);
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
      );

      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      String addressOut = placemarks.isNotEmpty
          ? [
              placemarks.first.street,
              placemarks.first.subLocality,
              placemarks.first.locality,
              placemarks.first.administrativeArea,
              placemarks.first.country,
            ].where((e) => e != null && e.isNotEmpty).join('، ')
          : 'موقع غير معروف';

      // [إصلاح C4 + H3 + H4] الانصراف عبر الدالة السحابية أيضاً:
      // مدة العمل تُحسب من وقتي السيرفر لا من طوابع العميل.
      final record = await _callRecordAttendance(
        'checkOut',
        lat: position.latitude,
        lng: position.longitude,
        liveEmbedding: faceEmbeddingLive,
        locationName: addressOut,
      );

      // تحديث الواجهة محلياً من رد السيرفر ثم إعادة تحميل التأكيد
      setState(() {
        final existing = todaysAttendance[member['id']] ?? {};
        todaysAttendance[member['id']] = {
          ...existing,
          if (record != null) ..._normalizeServerRecord(record),
        };
      });
      _showSnackBar(trParams(
        'تم تسجيل الخروج بنجاح. مدة العمل: {p1}',
        {'p1': (record?['workDuration'] ?? '').toString()},
      ));
      await _loadTodaysAttendance();
    } on FirebaseFunctionsException catch (e) {
      _showSnackBar(
        e.message?.isNotEmpty == true
            ? e.message!
            : tr('تعذر تسجيل الخروج. حاول مرة أخرى.'),
        isError: true,
      );
    } catch (e) {
      _showSnackBar(trParams('حدث خطأ أثناء تسجيل الخروج: {p1}', {'p1': e}), isError: true);
    } finally {
      setState(() => loading = false);
    }
  }

  /// رد السيرفر يأتي بـ Timestamps متسلسلة — نحوّلها لصيغة الواجهة.
  Map<String, dynamic> _normalizeServerRecord(Map<String, dynamic> record) {
    final out = Map<String, dynamic>.from(record);
    for (final key in ['date', 'checkInTime', 'checkOutTime', 'voidedAt']) {
      final value = out[key];
      if (value is Map && value['_seconds'] != null) {
        out[key] = DateTime.fromMillisecondsSinceEpoch(
          (value['_seconds'] as num).toInt() * 1000,
        );
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    /*  final todayString = DateFormat(
      'EEEE， yyyy/MM/dd',
      'ar',
    ).format(DateTime.now()); */
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title:  Text(
          tr('سجل الحضور اليومي'),
          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
        ),
        centerTitle: true,
        backgroundColor: primaryColor,
        elevation: 0,
        foregroundColor: Colors.white,
      ),
      body: loading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : RefreshIndicator(
              onRefresh: () async {
                await _loadMembers();
                await _loadTodaysAttendance();
              },
              child: Column(
                children: [
                  GestureDetector(
                    onTapDown: (details) {
                      showDropdownMenu(context, details);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.calendar_today,
                                color: Colors.blue,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                selectedItem,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          widget.isAdmin
                              ? ElevatedButton.icon(
                                  onPressed: () async {
                                    await _loadTodaysAttendance();
                                    generateDailyAttendancePdf(dataPdfList);
                                  },

                                  icon: Icon(Icons.picture_as_pdf),
                                  label:  Text(tr('تقرير PDF')),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue.withValues(
                                      alpha: 0.1,
                                    ),
                                    foregroundColor: Colors.blue,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: const BorderSide(
                                        color: Colors.blue,
                                        width: 1.5,
                                      ),
                                    ),
                                    elevation: 0,
                                  ),
                                )
                              : SizedBox.shrink(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ✅ هنا لازم Expanded عشان ListView تاخد المساحة المتاحة
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 16,
                      ),
                      itemCount: members.length,
                      itemBuilder: (context, index) {
                        final member = members[index];
                        final attendanceData = todaysAttendance[member['id']];
                        final checkedIn = attendanceData != null;
                        final checkedOut =
                            attendanceData?['checkOutTime'] != null;

                        return _buildMemberCard(
                          member,
                          attendanceData,
                          checkedIn,
                          checkedOut,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildMemberCard(
    Map<String, dynamic> member,
    Map<String, dynamic>? attendanceData,
    bool checkedIn,
    bool checkedOut,
  ) {
    AppLog.d(member['faceImageUrl']);
    String checkInTimeStr = '';
    String checkOutTimeStr = '';

    if (checkedIn) {
      final tsIn = attendanceData!['checkInTime'];
      if (tsIn != null && tsIn is Timestamp) {
        checkInTimeStr = DateFormat('hh:mm a').format(tsIn.toDate());
      }
      final tsOut = attendanceData['checkOutTime'];
      if (tsOut != null && tsOut is Timestamp) {
        checkOutTimeStr = DateFormat('hh:mm a').format(tsOut.toDate());
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // شريط جانبي ملون حسب الحالة
              Container(
                width: 6,
                color: checkedOut
                    ? successColor
                    : (checkedIn ? warningColor : Colors.grey[300]),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: primaryColor.withValues(
                              alpha: 0.1,
                            ),
                            child:
                                member['faceImageUrl'] != null &&
                                    member['faceImageUrl'].toString().isNotEmpty
                                ? ClipOval(
                                    child: WebImage(
                                      src: member['faceImageUrl'],
                                      width: 56, // ضعف الـ radius = 28 × 2
                                      height: 56,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : member['photoURL'] != null &&
                                      member['photoURL'].toString().isNotEmpty
                                ? ClipOval(
                                    child: WebImage(
                                      src: member['photoURL'],
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Icon(
                                    Icons.person,
                                    color: primaryColor,
                                    size: 30,
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  member['name'],
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                                Text(
                                  member['job'] ?? tr('موظف'),
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 13,
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // أيقونة الحالة
                          if (checkedOut)
                            Icon(
                              Icons.check_circle,
                              color: successColor,
                              size: 28,
                            )
                          else if (checkedIn)
                            Icon(
                              Icons.access_time_filled,
                              color: warningColor,
                              size: 28,
                            ),
                        ],
                      ),
                      if (checkedIn) ...[
                        const Divider(height: 20),
                        InkWell(
                          onTap: () {
                            openGoogleMaps(
                              attendanceData['checkInLat'],
                              attendanceData['checkInLng'],
                            );
                          },
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_on,
                                size: 16,
                                color: Colors.grey[600],
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '${tr('الدخول:')} ${attendanceData!['locationIn']}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[700],
                                    fontFamily: 'Cairo',
                                    decoration: TextDecoration.underline,
                                  ),
                                  /*  maxLines: 1,
                                  overflow: TextOverflow.ellipsis, */
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (checkedOut)
                          InkWell(
                            onTap: () {
                              openGoogleMaps(
                                attendanceData['checkOutLat'],
                                attendanceData['checkOutLng'],
                              );
                            },
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  size: 16,
                                  color: Colors.grey[600],
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${tr('الخروج:')} ${attendanceData['locationOut']}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[700],
                                      fontFamily: 'Cairo',
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildTimeInfo(
                              tr('وقت الدخول'),
                              checkInTimeStr,
                              Icons.login,
                              Colors.blue,
                            ),
                            if (checkedOut)
                              _buildTimeInfo(
                                tr('وقت الخروج'),
                                checkOutTimeStr,
                                Icons.logout,
                                Colors.orange,
                              ),
                            if (attendanceData['workDuration'] != null)
                              _buildTimeInfo(
                                tr('المدة'),
                                '${attendanceData['workDuration']}',
                                Icons.timer,
                                Colors.purple,
                              ),
                          ],
                        ),
                      ],
                      // أزرار التحكم (تظهر فقط للمستخدم الحالي)
                      if (member['id'] == currentUser?.uid &&
                          !checkedOut &&
                          selectedItem == storedEmbeddingDynamic![0]) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () =>
                                handleFaceEmbedding(checkedIn, member),
                            icon: Icon(checkedIn ? Icons.logout : Icons.login),
                            label: Text(
                              checkedIn
                                  ? tr('تسجيل الخروج الآن')
                                  : tr('تسجيل الدخول الآن'),
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: checkedIn
                                  ? warningColor
                                  : primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimeInfo(String label, String time, IconData icon, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: Colors.grey[600],
                fontFamily: 'Cairo',
              ),
            ),
          ],
        ),
        Text(
          time,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            fontFamily: 'Cairo',
          ),
        ),
      ],
    );
  }

  /// ================================
  /// 📥 تحميل بصمة الوجه (Local → Firebase)
  /// ================================
  Future<List<dynamic>?> loadFaceEmbedding() async {
    final firestore = FirebaseFirestore.instance;
    final auth = FirebaseAuth.instance;

    /// 🔑 Key خاص بكل مستخدم
    String localKey(String uid) => 'face_data_$uid';

    final user = auth.currentUser;

    if (user == null) return null;

    final prefs = await SharedPreferences.getInstance();
    final localValue = prefs.get(localKey('$groupId0 ${user.uid}'));

    // ✅ 1. لو موجود محليًا
    if (localValue != null) {
      final List decoded = localValue is String
          ? jsonDecode(localValue) as List
          : localValue is List
          ? localValue
          : <dynamic>[];
      setState(() {
        _isFaceEmbeddingFound = true;
        AppLog.d('yessssssssssssssssssssssssssss');
      });
      return decoded.map((e) => e.toDouble()).toList();
    }

    // ☁️ 2. مش موجود محليًا → Firebase
    final doc = await firestore
        .collection('faceEmbedding')
        .doc(groupId0)
        .collection('users')
        .doc(user.uid)
        .get();

    if (!doc.exists || doc.data()?['faceEmbedding'] == null) {
      return null;
    }

    final List cloudData = doc['faceEmbedding'];

    final embedding = cloudData.map((e) => (e as num).toDouble()).toList();

    // 💾 خزنه محليًا
    await prefs.setString(
      localKey('$groupId0 ${user.uid}'),
      jsonEncode(embedding),
    );
    if (embedding.isNotEmpty) {
      setState(() {
        _isFaceEmbeddingFound = true;
        //  AppLog.d('yessssssssssssssssssssssssssss');
      });
      return embedding;
    }
    return embedding;
  }

  void handleFaceEmbedding(bool checkedIn, Map<String, dynamic> member) {
    if (kIsWeb) {
      AppLog.d('المستخدم فاتح من Web');
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          return AlertDialog(
            title:  Text(tr('بصمة الوجه متاحة عبر تطبيق الاندرويد فقط')),
            content:  Text(
              tr('لتسجيل الحضور الرجاء تحميل التطبيق (للاندرويد).'),
            ),
            actions: [
              TextButton(
                child:  Text(tr('الغاء')),
                onPressed: () async {
                  Navigator.pop(context);
                },
              ),
              ElevatedButton(
                child:  Text(tr('تحميل')),
                onPressed: () async {
                  Navigator.pop(context);
                  openGooglePlay();
                },
              ),
            ],
          );
        },
      );
    } else {
      AppLog.d('المستخدم فاتح من App');
      if (!_isFaceEmbeddingFound) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return AlertDialog(
              title:  Text(tr('بصمة الوجه ليست مسجله.')),
              content:  Text(tr('سجل بصمة الوجه الاْن.')),
              actions: [
                TextButton(
                  child:  Text(tr('الغاء')),
                  onPressed: () async {
                    Navigator.pop(context);
                  },
                ),
                ElevatedButton(
                  child:  Text(tr('تسجيل')),
                  onPressed: () async {
                    Navigator.pop(context);
                    FocusManager.instance.primaryFocus?.unfocus();
                    // [إصلاح P2-10]: لا تسجيل لبيانات الوجه دون موافقة
                    // صريحة موثقة على سياسة الخصوصية الظاهرة.
                    final consented = await FacePrivacyService
                        .showConsentDialogAndRecord(
                            context, widget.groupId);
                    if (!consented) {
                      _showSnackBar(tr('لم تُسجل بصمة الوجه: يمكن تسجيل الحضور يدوياً لدى مشرف المجموعة.'));
                      return;
                    }
                    final FaceRegisterResult? result =
                        await Navigator.push<FaceRegisterResult>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const FaceRegisterScreen(),
                          ),
                        );

                    if (result != null) {
                      setState(() {
                        faceEmbeddingLive = result.embedding;
                        _isFaceEmbeddingFound = true;
                        _image = result.image;
                        _showSnackBar(tr('تم تسجيل بصمة الوجه بنجاح.'));
                      });
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString(
                        _localKey('${widget.groupId} $uid'),
                        jsonEncode(faceEmbeddingLive),
                      );

                      // إنشاء Batch
                      final batch = FirebaseFirestore.instance.batch();
                      final memberRef = FirebaseFirestore.instance
                          .collection('teams')
                          .doc(widget.groupId)
                          .collection('members')
                          .doc(uid);
                      final storageRef = FirebaseStorage.instance
                          .ref()
                          .child('users')
                          .child(widget.groupId)
                          .child(uid);

                      await storageRef.putFile(
                        _image!,
                        SettableMetadata(contentType: 'image/jpeg'),
                      );

                      final imageUrl = await storageRef.getDownloadURL();
                      batch.set(memberRef, {
                        'faceImageUrl': imageUrl,
                      }, SetOptions(merge: true));
                      await prefs.setString(
                        _localKey('faceImage${widget.groupId} $uid'),
                        jsonEncode(imageUrl),
                      );
                      // faceEmbedding
                      final faceRef = FirebaseFirestore.instance
                          .collection('faceEmbedding')
                          .doc(widget.groupId)
                          .collection('users')
                          .doc(uid);
                      final facePreRef = FirebaseFirestore.instance
                          .collection('faceEmbedding')
                          .doc(widget.groupId);
                      batch.set(facePreRef, {
                        'lastFaceEmbeddingUpdate': FieldValue.serverTimestamp(),
                      });
                      batch.set(faceRef, {
                        'faceEmbedding': faceEmbeddingLive,
                        'updatedAt': FieldValue.serverTimestamp(),
                      });
                      await batch.commit();
                    }
                  },
                ),
                // [إصلاح P2-10 — حق الحذف وسياسة ظاهرة لبيانات الوجه]
                TextButton(
                  child: Text(tr('سياسة خصوصية بصمة الوجه'),
                      style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (policyContext) => AlertDialog(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                        title: Text(tr('سياسة بيانات الحضور وبصمة الوجه')),
                        content: SizedBox(
                          width: double.maxFinite,
                          child: SingleChildScrollView(
                            child: Text(FacePrivacyService.policyText,
                                style: const TextStyle(
                                    fontSize: 12.5, height: 1.6)),
                          ),
                        ),
                        actions: [
                          FilledButton(
                            onPressed: () => Navigator.pop(policyContext),
                            child: Text(tr('فهمت')),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                TextButton(
                  child: Text(tr('حذف بصمة الوجه وكل بياناتها'),
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFDC2626))),
                  onPressed: () async {
                    Navigator.pop(context); // إغلاق حوار التسجيل أولاً
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                        title: Text(tr('حذف بصمة الوجه')),
                        content: Text(tr(
                            'سيُحذف نهائياً: البصمة من هذا الجهاز ومن قاعدة البيانات، وصورة الوجه، وسجل الموافقة. يمكنك التسجيل مجدداً في أي وقت. متابعة؟')),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: Text(tr('تراجع'))),
                          FilledButton.icon(
                            onPressed: () => Navigator.pop(d, true),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: Text(tr('حذف نهائي')),
                            style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626)),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return;
                    try {
                      await FacePrivacyService.deleteAllFaceData(
                          widget.groupId, uid);
                      if (!mounted) return;
                      setState(() {
                        _isFaceEmbeddingFound = false;
                        faceEmbeddingLive.clear();
                      });
                      _showSnackBar(tr('تم حذف بصمة الوجه وكل بياناتها.'));
                    } catch (e) {
                      if (!mounted) return;
                      _showSnackBar(trParams('تعذر الحذف: {p1}', {'p1': e}),
                          isError: true);
                    }
                  },
                ),
              ],
            );
          },
        );
      } else {
        checkedIn ? _checkOut(member) : _checkIn(member);
      }
    }
  }

  void openGooglePlay() {
    launchUrl(
      Uri.parse(
        'https://play.google.com/store/apps/details?id=com.masry.maintenance',
      ),
      mode: LaunchMode.externalApplication,
    );
  }
}

List<dynamic>? storedEmbeddingDynamic = [
  DateFormat('EEEE， yyyy/MM/dd', 'ar').format(DateTime.now()),
  DateFormat(
    'EEEE， yyyy/MM/dd',
    'ar',
  ).format(DateTime.now().subtract(Duration(days: 1))),
  DateFormat(
    'EEEE， yyyy/MM/dd',
    'ar',
  ).format(DateTime.now().subtract(Duration(days: 2))),
  DateFormat(
    'EEEE， yyyy/MM/dd',
    'ar',
  ).format(DateTime.now().subtract(Duration(days: 3))),
  DateFormat(
    'EEEE， yyyy/MM/dd',
    'ar',
  ).format(DateTime.now().subtract(Duration(days: 4))),
  DateFormat(
    'EEEE， yyyy/MM/dd',
    'ar',
  ).format(DateTime.now().subtract(Duration(days: 5))),
  DateFormat(
    'EEEE， yyyy/MM/dd',
    'ar',
  ).format(DateTime.now().subtract(Duration(days: 6))),
];

double cosineSimilarity(List<dynamic> v1, List<dynamic> v2) {
  double dot = 0.0;
  double norm1 = 0.0;
  double norm2 = 0.0;

  for (int i = 0; i < v1.length; i++) {
    dot += v1[i] * v2[i];
    norm1 += v1[i] * v1[i];
    norm2 += v2[i] * v2[i];
  }

  return dot / (sqrt(norm1) * sqrt(norm2));
}

Future<void> openGoogleMaps(double lat, double lng) async {
  final Uri googleMapsUrl = Uri.parse(
    'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
  );

  if (await canLaunchUrl(googleMapsUrl)) {
    await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
  } else {
    throw 'Could not open Google Maps';
  }
}

// الدالة الآن تستقبل قائمة (List) من البيانات

Future<void> generateDailyAttendancePdf(
  List<Map<String, dynamic>> allDataList,
) async {
  final pdf = pw.Document();

  // تحميل الخطوط العربية
  final arabicFont = await PdfGoogleFonts.cairoRegular();
  final arabicFontBold = await PdfGoogleFonts.cairoBold();

  // استخراج التاريخ من أول سجل
  String reportDate = '---';
  reportDate = selectedDate != null
      ? DateFormat('yyyy/MM/dd', 'ar').format(selectedDate!)
      : '---';

  String formatTime(dynamic d) {
    if (d == null) return '---';
    DateTime date = d is Timestamp ? d.toDate() : d;
    return DateFormat('hh:mm a').format(date);
  }

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFontBold),
      build: (context) {
        return [
          pw.Directionality(
            textDirection:
                pw.TextDirection.rtl, // ضمان الاتجاه من اليمين لليسار
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // الهيدر: العنوان والتاريخ
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          tr('تقرير الحضور والانصراف اليومي'),
                          style: pw.TextStyle(
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue900,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          trParams('تاريخ التقرير: {p1}', {'p1': reportDate}),
                          style: pw.TextStyle(
                            fontSize: 15,
                            color: PdfColors.blueGrey900,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 25),

                // الجدول المجمع (بدون عمود الموقع)
                pw.Table(
                  border: pw.TableBorder.all(
                    color: PdfColors.grey400,
                    width: 0.5,
                  ),
                  columnWidths: {
                    0: const pw.FlexColumnWidth(
                      1.5,
                    ), // اسم الموظف (أقصى اليمين)
                    1: const pw.FlexColumnWidth(1.5), // وقت الدخول
                    2: const pw.FlexColumnWidth(1.5), // وقت الخروج
                    3: const pw.FlexColumnWidth(2.5), // المدة (أقصى اليسار)
                  },
                  children: [
                    // صف العناوين (مرتب من اليمين لليسار)
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.blueGrey100,
                      ),
                      children: [
                        _buildCell(tr('المدة'), isHeader: true),
                        _buildCell(tr('وقت الخروج'), isHeader: true),
                        _buildCell(tr('وقت الدخول'), isHeader: true),
                        _buildCell(tr('اسم الموظف'), isHeader: true),
                      ],
                    ),
                    // صفوف البيانات
                    ...allDataList.map((data) {
                      return pw.TableRow(
                        children: [
                          _buildCell(data['workDuration'] ?? "---"),
                          _buildCell(formatTime(data['checkOutTime'])),
                          _buildCell(formatTime(data['checkInTime'])),
                          _buildCell(data['name'] ?? "---"),
                        ],
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
        ];
      },
      // تذييل الصفحة باللغة العربية ومن اليمين لليسار
      footer: (context) => pw.Directionality(
        textDirection: pw.TextDirection.rtl,
        child: pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            trParams('صفحة {p1} من {p2}', {'p1': context.pageNumber, 'p2': context.pagesCount}),
            style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey600),
          ),
        ),
      ),
    ),
  );
  final fileName =
      'تقرير_الحضور_اليومي_${DateFormat('yyyy_MM_dd').format(selectedDate!)}.pdf';
  await Printing.layoutPdf(
    onLayout: (PdfPageFormat format) async => pdf.save(),
    name: fileName,
  );
  await Printing.sharePdf(bytes: await pdf.save(), filename: fileName);
  allDataList.clear();
}

// دالة مساعدة لبناء الخلية مع محاذاة النص لليمين
pw.Widget _buildCell(String text, {bool isHeader = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 8),
    child: pw.Text(
      text,
      textAlign: pw.TextAlign.right,
      style: pw.TextStyle(
        fontSize: isHeader ? 15 : 13,
        fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    ),
  );
}
