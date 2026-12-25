import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// ==================== صلاحيات النظام المحاسبي ====================
/// [إصلاح خطة التحسين 9 — الحوكمة والأمان]
///
/// فصل صلاحية مشاهدة التقارير عن صلاحية إدخال القيود وعن صلاحية
/// الإقفال والاستعادة والتسويات:
///
///  | الصلاحية             | مفتاح التخزين             | من يملكها                     |
///  |----------------------|---------------------------|-------------------------------|
///  | viewReports          | التقارير المالية          | الأدمن + من مُنحت له          |
///  | manageEntries        | إدخال القيود المحاسبية    | الأدمن + من مُنحت له          |
///  | reconcile            | التسويات المحاسبية        | الأدمن + من مُنحت له          |
///  | closeAndRestore      | الإقفال والاستعادة        | الأدمن فقط (أو مُنحت له)     |
///
/// التخزين:
///  - قائمة المشرفين: groups/{groupId}.admins (مصفوفة معرفات المستخدمين)
///  - صلاحيات الأعضاء: employees_permissions/{groupId}/items/{uid}
///    بنفس نمط بقية صلاحيات التطبيق (مفاتيح عربية).
///
/// الاستخدام داخل الخدمات الحساسة (الإقفال، الاستعادة، التسوية،
/// إدخال القيود اليدوية) بحيث يُرفض تنفيذ العملية مع رسالة واضحة
/// حتى لو حاول المستخدم الوصول إليها من أي شاشة.
class AccountingPermissions {
  static const String kViewReports = 'التقارير المالية';
  static const String kManageEntries = 'إدخال القيود المحاسبية';
  static const String kReconcile = 'التسويات المحاسبية';
  static const String kCloseAndRestore = 'الإقفال والاستعادة';

  /// كل مفاتيح الصلاحيات المحاسبية (تُستخدم في شاشة إدارة الصلاحيات)
  static const List<String> allKeys = [
    kViewReports,
    kManageEntries,
    kReconcile,
    kCloseAndRestore,
  ];

  /// هل المستخدم الحالي مشرفاً في المجموعة؟
  static Future<bool> isGroupAdmin(String groupId, String uid) async {
    if (uid.isEmpty) return false;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('groups')
          .doc(groupId)
          .get();
      final admins = (doc.data()?['admins'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toSet();
      return admins.contains(uid);
    } catch (_) {
      // تعذر التحقق: نرفض العمليات الحساسة (fail-closed)
      return false;
    }
  }

  /// جلب صلاحيات المستخدم المحاسبية (المشرف يملكها كلها تلقائياً).
  static Future<Set<String>> loadUserPermissions(
      String groupId, String uid) async {
    if (uid.isEmpty) return const {};
    if (await isGroupAdmin(groupId, uid)) {
      return allKeys.toSet();
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('employees_permissions')
          .doc(groupId)
          .collection('items')
          .doc(uid)
          .get();
      final data = doc.data() ?? const {};
      return allKeys.where((k) => data[k] == true).toSet();
    } catch (_) {
      return const {};
    }
  }

  /// هل يملك المستخدم الحالي صلاحية معينة؟
  static Future<bool> hasPermission(String groupId, String permission) async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return false;
    final perms = await loadUserPermissions(groupId, uid);
    return perms.contains(permission);
  }

  /// التحقق ورمي استثناء صريح إن لم تكن الصلاحية متوفرة.
  /// [operation] اسم العملية ليظهر في رسالة الخطأ.
  static Future<void> assertPermission(
    String groupId,
    String permission, {
    String operation = '',
  }) async {
    final allowed = await hasPermission(groupId, permission);
    if (!allowed) {
      throw StateError(
        'لا تملك صلاحية تنفيذ هذه العملية${operation.isEmpty ? '' : ' ($operation)'}. '
        'راجع مشرف المجموعة لمنح صلاحية "$permission".',
      );
    }
  }
}
