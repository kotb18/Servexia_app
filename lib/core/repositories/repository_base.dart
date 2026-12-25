import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// ==================== أساس طبقة المستودعات (Repository) ====================
/// [إصلاح L3 — تقرير المراجعة الشاملة]
///
/// كان في التطبيق 36 شاشة/صفحة تستدعي Firestore مباشرة مع مئات
/// استدعاءات setState — منطق مكرر يصعب اختباره. هذا الأساس هو نقطة
/// الانطلاق للهيكلة التدريجية (المرحلة 4 من خطة العمل في التقرير):
///
///   الشاشة (UI)  →  XxxRepository (منطق البيانات)  →  Firestore/الدوال
///
/// القواعد:
///  - المستودع لا يستورد Flutter/material إطلاقاً (قابل للاختبار بلا واجهة).
///  - كل عملية بيانات تُعرَّض كدالة واحدة مسماة بوضوح — لا استدعاءات
///    مبعثرة داخل build/setState.
///  - الشاشة تمسك المستودع ولا تعرف تفاصيل المسارات أو الصيغ.
///
/// تم اعتماد النمط فعلياً في مسارات إصلاحات هذه المراجعة:
///  - AttendanceRepository (الحضور — الدالة السحابية + التحميل الموحد)
///  - StoreOrderService (طلبات المتجر — الدالة السحابية placeStoreOrder)
///  - backup_screen → restoreAccountingBackup (استعادة النسخ)
/// بقية الشاشات تُرحَّل تدريجياً على نفس النمط بلا ضغط زمني.
abstract class Repository {
  /// المستخدم الحالي — قد يختفي بين الشاشات؛ المستودع يتعامل معه بأمان.
  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  bool get isSignedIn => currentUid != null;

  /// مرجع مجموعة بصيغة موحدة (يمنع أخطاء المسارات المتناثرة).
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      FirebaseFirestore.instance.collection(path);

  DocumentReference<Map<String, dynamic>> doc(String path) =>
      FirebaseFirestore.instance.doc(path);
}
