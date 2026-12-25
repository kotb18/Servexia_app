import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// ==================== سجل التدقيق (Audit Log) ====================
/// [إصلاح خطة التحسين 8 — الحوكمة والأمان]
///
/// سجل تدقيق غير قابل للحذف من واجهة التطبيق لكل العمليات الحساسة:
///  - تعديل دليل الحسابات (إضافة/تسمية/حذف حساب)
///  - حذف أو إلغاء الفواتير المرحّلة
///  - التسويات المحاسبية (تسوية الصندوق والبنك)
///  - الإقفالات وعكس الإقفالات
///  - استعادة النسخ الاحتياطية
///
/// ملاحظات التصميم:
///  1. كل سجل يُكتب بإضافة (append-only) ولا يوفر التطبيق أي مسار لحذفه.
///  2. قواعد Firestore (firestore.rules) تمنع update/delete على مجموعة
///     auditLog للجميع — الكتابة فقط create.
///  3. كل سجل يتضمن: منفذ العملية، نوعها، وصفها، طابع زمني من الخادم،
///     ومعرفات المستندات المتأثرة، وعنوان IP/الجهاز عند توفره.
///
/// هيكل البيانات:
///   accounting/{groupId}/auditLog/{autoId}
class AuditService {
  /// أنواع أحداث التدقيق
  static const String accountAdded = 'account_added';
  static const String accountRenamed = 'account_renamed';
  static const String accountDeleted = 'account_deleted';
  static const String accountToggled = 'account_toggled';
  static const String invoiceDeleted = 'invoice_deleted';
  static const String invoiceCancelled = 'invoice_cancelled';
  static const String reconciliation = 'reconciliation';
  static const String periodClosed = 'period_closed';
  static const String closingReversed = 'closing_reversed';
  static const String backupRestored = 'backup_restored';
  static const String backupCreated = 'backup_created';
  static const String entryDeleted = 'entry_deleted';
  static const String entryVoided = 'entry_voided'; // [تقرير المراجعة الثانية]
  static const String voucherDeleted = 'voucher_deleted';
  static const String voucherCancelled = 'voucher_cancelled'; // [تقرير المراجعة الثانية]
  static const String storeOrderFulfilled = 'store_order_fulfilled';

  static CollectionReference<Map<String, dynamic>> auditRef(String groupId) =>
      AccountingAuditRef.auditLog(groupId);

  static String get _currentUserName {
    final user = FirebaseAuth.instance.currentUser;
    return user?.displayName ?? user?.email ?? user?.uid ?? '';
  }

  /// كتابة حدث تدقيق واحد.
  /// لا ترمي استثناء أبداً حتى لا تتعطل العملية الأصلية؛ يُعاد المحاولة
  /// عبر فحص الاتساق اللاحق إن فشلت الكتابة (best-effort لكن مرئية).
  ///
  /// [إصلاح P1 — التقرير]: للأحداث الحساسة (الإقفال وعكسه، الاستعادة،
  /// إلغاء السندات، تنفيذ طلبات المتجر، الإبطال الإداري) لا يُستخدم
  /// هذا المسار — استخدم [logRequired] (فشل التدقيق يمنع العملية)
  /// أو [logInTransaction] (التدقيق داخل نفس معاملة Firestore).
  static Future<void> log(
    String groupId, {
    required String action,
    required String details,
    Map<String, String> affectedIds = const {},
  }) async {
    try {
      await auditRef(groupId).add({
        'action': action,
        'details': details,
        'performedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
        'performedByName': _currentUserName,
        'affectedIds': affectedIds,
        'at': FieldValue.serverTimestamp(),
        'appVersion': 'servexia-audit-1',
      });
    } catch (e) {
      // تجاهل: لا نريد أن يفشل الحفظ الأساسي بسبب سجل التدقيق
      // (السجل مُكرر في القيود نفسها).
      // ignore: avoid_print
      AppLog.d('AuditService.log failed (non-fatal): $e');
    }
  }

  /// [إصلاح P1 — التقرير 5.2] تدقيق إلزامي (fail-closed):
  /// فشل كتابة حدث التدقيق يرمى فيُمنَع اعتبار العملية الحساسة ناجحة —
  /// لا تكتمل عملية حساسة بلا أثر تدقيقي بعد اليوم.
  static Future<void> logRequired(
    String groupId, {
    required String action,
    required String details,
    Map<String, String> affectedIds = const {},
  }) async {
    await auditRef(groupId).add({
      'action': action,
      'details': details,
      'performedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
      'performedByName': _currentUserName,
      'affectedIds': affectedIds,
      'at': FieldValue.serverTimestamp(),
      'appVersion': 'servexia-audit-1',
    });
  }

  /// [إصلاح P1 — التقرير 5.2] تدقيق داخل نفس معاملة Firestore:
  /// يربط سجل التدقيق بالعملية الحساسة نفسها (ترتكب معها أو تفشل
  /// معها) — أعلى درجات الذرية بين العملية وأثرها التدقيقي.
  /// [transaction] هي نفس معاملة العملية الحساسة الجارية.
  static void logInTransaction(
    Transaction transaction,
    String groupId, {
    required String action,
    required String details,
    Map<String, String> affectedIds = const {},
  }) {
    transaction.set(
      auditRef(groupId).doc(),
      {
        'action': action,
        'details': details,
        'performedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
        'performedByName': _currentUserName,
        'affectedIds': affectedIds,
        'at': FieldValue.serverTimestamp(),
        'appVersion': 'servexia-audit-1',
      },
    );
  }

  /// قراءة سجل التدقيق (الأحدث أولاً) — تُستخدم في شاشة سجل التدقيق.
  static Future<List<Map<String, dynamic>>> listAuditEvents(
    String groupId, {
    int limit = 100,
  }) async {
    final snap = await auditRef(groupId)
        .orderBy('at', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((d) => {...d.data(), 'id': d.id}).toList();
  }
}

/// مرجع مجموعة سجل التدقيق (مفصول ليتيح لقواعد Firestore الرجوع إليه)
class AccountingAuditRef {
  static CollectionReference<Map<String, dynamic>> auditLog(String groupId) =>
      FirebaseFirestore.instance
          .collection('accounting')
          .doc(groupId)
          .collection('auditLog');
}
