import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:maintenance/core/repositories/repository_base.dart';

/// ==================== مستودع الحضور ====================
/// [إصلاح L3 + H3/H4 — تقرير المراجعة الشاملة]
///
/// نموذج عملي لطبقة المستودعات: كل عمليات بيانات الحضور (التي كانت
/// مبعثرة داخل attendance_screen مع كتابات مباشرة على Firestore)
/// صارت هنا — الشاشة تعرض فقط وتمسك هذا المستودع:
///
///  - تسجيل الحضور/الانصراف عبر الدالة السحابية recordAttendance
///    (هوية ملزمة + وقت السيرفر + فحص بصمة ونطاق جغرافي خادميان).
///  - قراءة سجلات اليوم بمفتاح dateKey النصي مع توافق السجلات القديمة.
///
/// الدالة النقية [buildDateKey] قابلة للاختبار بلا Firebase إطلاقاً.
class AttendanceRepository extends Repository {
  AttendanceRepository({String? groupId})
      : _groupId = groupId,
        _functions = FirebaseFunctions.instance;

  final String? _groupId;
  final FirebaseFunctions _functions;

  String get groupId {
    final g = _groupId;
    if (g == null || g.isEmpty) {
      throw StateError('AttendanceRepository: معرف المجموعة مطلوب.');
    }
    return g;
  }

  /// مفتاح يوم YYYY-MM-DD — نفس صيغة السيرفر (businessDateKey) بلا
  /// أي مشاكل مناطق زمنية.
  static String buildDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// [C4 + H3 + H4] تسجيل حضور/انصراف عبر الدالة السحابية — الطريق
  /// الوحيد لكتابة سجلات الحضور بعد إغلاق القواعد.
  ///
  /// يرجع بيانات السجل كما كتبها السيرفر (أو null إن كانت الاستجابة فارغة).
  Future<Map<String, dynamic>?> record({
    required String type, // 'checkIn' | 'checkOut'
    required double lat,
    required double lng,
    required List<dynamic> liveEmbedding,
    String locationName = '',
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('يجب تسجيل الدخول أولاً.');
    }
    final callable = _functions.httpsCallable(
      'recordAttendance',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
    );
    final result = await callable.call<Map<String, dynamic>>({
      'groupId': groupId,
      'type': type,
      'lat': lat,
      'lng': lng,
      'faceEmbedding': liveEmbedding,
      if (locationName.isNotEmpty) 'locationName': locationName,
    });
    return result.data;
  }

  /// سجلات يوم واحد بمفتاح dateKey — يدمج السجلات القديمة
  /// (المكتوبة قبل هذا الإصدار بطابع date) مع الجديدة.
  Future<Map<String, Map<String, dynamic>>> loadDay(DateTime day) async {
    final dateKey = buildDateKey(day);
    final startOfDay = DateTime(day.year, day.month, day.day);
    final records = <String, Map<String, dynamic>>{};

    final snap = await collection(
      'attendance/$groupId/records',
    ).where('dateKey', isEqualTo: dateKey).get();
    for (final doc in snap.docs) {
      final memberId = doc.data()['memberId'];
      if (memberId is String && memberId.isNotEmpty) {
        records[memberId] = doc.data();
      }
    }

    try {
      final legacy = await collection(
        'attendance/$groupId/records',
      ).where('date', isEqualTo: startOfDay).get();
      for (final doc in legacy.docs) {
        final memberId = doc.data()['memberId'];
        if (memberId is String && !records.containsKey(memberId)) {
          records[memberId] = doc.data();
        }
      }
    } catch (_) {
      // استعلام التوافق القديم اختياري — سجلات اليوم الجديدة أعلاه
    }
    return records;
  }
}
