import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';

/// ==================== المجاميع الشهرية للأرصدة ====================
/// [إصلاح M7 — تقرير المراجعة الثالثة — قابلية التوسع]
///
/// كان كل رصيد حساب (مثل رصيد الصندوق أو العملاء) يُحسب بجلب **كل**
/// القيود من بداية النشاط إلى الجهاز وتجميعها محلياً — ومع آلاف القيود
/// في السنة يبطؤ التطبيق وترتفع فاتورة القراءات (وخصوصاً أن سطور القيد
/// مدمجة داخل القيد فلا يمكن الاستعلام بحساب).
///
/// الحل: مستند مجموع لكل شهر `accounting/{gid}/monthlyTotals/{yyyymm}`
/// يحمل خريطة {كود الحساب: {debit, credit}} لهذا الشهر، يُحدَّث
/// **داخل معاملة كتابة كل قيد** (نفس المعاملة — لا انحراف)، وتُقرأ
/// الأرصدة من مستندات الأشهر فقط بدل كل القيود.
///
/// - البناء الأولي (backfill) تلقائي: أول قراءة تكتشف غياب علامة
///   `_meta/built` فتبني المجاميع من القيود مرة واحدة ثم تقرأ منها.
/// - الاستعادة من نسخة احتياطية تستدعي [rebuildFromEntries] لأن
///   القيود تُعاد كتابتها.
/// - القراءة دائماً من المجاميع مع رجوع آمن: أي فشل يجمع من القيود
///   مباشرة كما في الأسلوب القديم (أداء قديم — صحة واحدة).
///
/// [إصلاحات تقرير v3 Update — 20 ديسمبر 2026]
/// - [N2] التحديث داخل المعاملات صار **كتابةً فقط** عبر
///   `FieldValue.increment` مع `set(merge)` — لا `transaction.get`
///   بعد أي كتابة، فلا يرفض Firestore المعاملة على الويب، ويتقلص التنافس
///   على مستند الشهر (N5).
/// - [E2 — تقرير v4 Update] حمولة الكتابة خريطة متداخلة بلا
///   مفاتيح مسطحة بنقاط — انظر
///   [MonthlyTotalsService.monthSetPayload].
/// - [N1] معامل `revert` يخصم سطور قيد قديم من مجاميع شهره — يستخدمه
///   ترحيل تعديل الفاتورة كي لا يتضاعف أثر الفاتورة في المجاميع.
/// - [N3] نهاية نطاق القراءة تُحسب من شهر `to` نفسه (كانت تُبنى بيوم 31
///   فتدخل الشهر التالي للأشهر الأقصر)، والفترة الجزئية (تواريخ داخل
///   الشهور) ترجع للقيود مباشرة بأرقام مطابقة للفترة المطلوبة.
/// - [N1] أداة تحقق [verifyAgainstEntries] تقارن المجاميع المخزنة
///   بالقيود الفعلية (تُعرض في شاشة فحص الاتساق).
class MonthlyTotalsService {
  static CollectionReference<Map<String, dynamic>> _totalsRef(
          String groupId) =>
      AccountingService.rootRef(groupId).collection('monthlyTotals');

  /// مفتاح شهر بصيغة yyyymm (فرز نصي صحيح داخل معرف المستند)
  static String monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}';

  /// [إصلاح N2 — تقرير v3 Update] تحديث مجاميع الشهر داخل معاملة كتابة
  /// القيد — يُستدعى من كل مسارات إنشاء القيود (يدوي، سند، قسط، شيك،
  /// متكرر، إقفال، إهلاك، فاتورة) ومن مسار الإلغاء والتعديل.
  ///
  /// **كتابة فقط**: يعمل بـ `FieldValue.increment` مع `set(merge)` — **دون أي
  /// `transaction.get`**. القراءة بعد الكتابة داخل معاملة Firestore تُرفض
  /// على الويب (وكانت ترتّب إعادة محاولات على الموبايل)، وincrement
  /// يطبّق الخصم/الإضافة ذرياً على الخادم ويقلل التنافس على مستند
  /// الشهر (N5) — عدة مستخدمين يحفظون في نفس اللحظة لا يقرأ بعضهم
  /// كتابة بعض.
  ///
  /// [إصلاح E2 — تقرير v4 Update] الحمولة صارت خريطة **متداخلة**
  /// ({'totals': {code: {'debit': increment}}}) عبر [monthSetPayload] —
  /// كانت مفاتيح مسطحة بنقاط ('totals.1101.debit') لا تُفسَّر
  /// مساراً متداخلاً على الموبيل فتُكتب حقلاً حرفياً
  /// لا يقرؤه أحد، بينما التقارير تقرأ totals المتداخلة فتظل
  /// الأرصدة ثابتة عند آخر إعادة بناء وتتأخر عن القيود
  /// الجديدة وتظهر اختلافاً في فحص الاتساق.
  /// [إصلاح N1] [revert] = true يخصم السطور بدل إضافتها — يستخدمه ترحيل
  /// **تعديل** فاتورة محفوظة لخصم سطور قيدها القديم من شهره قبل إضافة
  /// سطور القيد الجديد، فلا يتضاعف أثر الفاتورة في ميزان المراجعة
  /// ومطابقة العملاء والموردين.
  static Future<void> applyLinesInTransaction(
    Transaction transaction,
    String groupId,
    DateTime entryDate,
    List<JournalLineModel> lines, {
    bool revert = false,
  }) async {
    final deltas = lineDeltas(lines, revert: revert);
    if (deltas.isEmpty) return;
    final monthRef = _totalsRef(groupId).doc(monthKey(entryDate));
    // [E2] خريطة متداخلة واحدة — انظر monthSetPayload أدناه
    transaction.set(
      monthRef,
      monthSetPayload(deltas),
      SetOptions(merge: true),
    );
  }

  /// [إصلاح E2 — تقرير v4 Update] حمولة كتابة الشهر — دالة **نقية**
  /// قابلة للاختبار (يغطيها test/v5_update_test.dart):
  /// خريطة متداخلة `{totals: {code: {debit/credit: increment}}}` —
  /// **لا مفاتيح مسطحة بنقاط**. مفاتيح مثل 'totals.1101.debit' في
  /// `set(merge)` لا تُفسَّر مساراً متداخلاً على الموبايل فتُكتب حقلاً
  /// حرفياً لا يقرؤه أحد، بينما التقارير تقرأ `totals` المتداخلة فتظل
  /// الأرصدة ثابتة عند آخر إعادة بناء. الصيغة المتداخلة تُدمَج عند كل
  /// مستوى مع `merge: true` ويدعم `increment` المتداخل — فتتطابق الكتابة
  /// مع شكل القراءة (`doc['totals'][code]['debit']`) ومع كتابة إعادة
  /// البناء (`'totals': totals`) على الموبايل والويب معاً.
  static Map<String, dynamic> monthSetPayload(
    Map<String, Map<String, double>> deltas,
  ) {
    final totals = <String, dynamic>{};
    deltas.forEach((code, d) {
      totals[code] = {
        'debit': FieldValue.increment(d['debit'] ?? 0),
        'credit': FieldValue.increment(d['credit'] ?? 0),
      };
    });
    return {
      'updatedAt': FieldValue.serverTimestamp(),
      'totals': totals,
    };
  }

  /// [N1/N2] الدلتا الصافية لكل حساب من سطور القيد — دالة **نقية**
  /// قابلة للاختبار (يغطيها test/v4_update_test.dart):
  ///  - تُجمّع السطور المتعددة لنفس الحساب في دلتا واحدة (كتابة واحدة).
  ///  - [revert] = true تعكس الإشارة (خصم القيد القديم عند التعديل).
  ///  - كود الحساب يجب ألا يحتوي نقطة: مفاتيح المسار المتداخل
  ///    (`totals.{code}.debit`) تفسّر النقطة فصلاً بين مستويات. أكواد
  ///    الدليل كلها أرقام بلا نقاط، والرمي هنا حماية fail-closed من
  ///    كود شاذ يفسد المجاميع بصمت.
  static Map<String, Map<String, double>> lineDeltas(
    List<JournalLineModel> lines, {
    bool revert = false,
  }) {
    final sign = revert ? -1.0 : 1.0;
    final result = <String, Map<String, double>>{};
    for (final line in lines) {
      if (line.debit <= 0 && line.credit <= 0) continue;
      if (line.code.isEmpty || line.code.contains('.')) {
        throw StateError(
            'كود حساب غير صالح للمجاميع الشهرية: "${line.code}" — '
            'أكواد الدليل أرقام بلا فواصل.');
      }
      final t = result.putIfAbsent(
          line.code, () => <String, double>{'debit': 0.0, 'credit': 0.0});
      t['debit'] = (t['debit'] ?? 0) + sign * line.debit;
      t['credit'] = (t['credit'] ?? 0) + sign * line.credit;
    }
    return result;
  }

  /// هل المجاميع مبنية لهذه المجموعة؟ (علامة _meta/built)
  static Future<bool> isBuilt(String groupId) async {
    try {
      final snap = await _totalsRef(groupId).doc('_meta').get();
      return (snap.data()?['built'] ?? false) == true;
    } catch (_) {
      return false;
    }
  }

  /// [N1 — أداة التحقق] المجاميع المتوقعة لكل شهر من القيود الفعلية —
  /// دالة **نقية** مشتركة بين rebuildFromEntries وverifyAgainstEntries
  /// (نفس منطق التجميع في المسارين، فلا انحراف بين "ما يُكتب" و"ما
  /// يُتحقق منه").
  static Map<String, Map<String, Map<String, double>>> expectedMonthlyTotals(
      Iterable<JournalEntryModel> entries) {
    final months = <String, Map<String, Map<String, double>>>{};
    for (final e in entries) {
      final key = monthKey(e.date);
      final totals =
          months.putIfAbsent(key, () => <String, Map<String, double>>{});
      for (final line in e.lines) {
        if (line.debit <= 0 && line.credit <= 0) continue;
        final t = totals.putIfAbsent(
            line.code, () => <String, double>{'debit': 0.0, 'credit': 0.0});
        t['debit'] = (t['debit'] ?? 0) + line.debit;
        t['credit'] = (t['credit'] ?? 0) + line.credit;
      }
    }
    return months;
  }

  /// بناء المجاميع من كل القيود مرة واحدة (backfill) — آمن للتنفيذ
  /// المتكرر، ويعيد كتابة الأشهر من القيود الفعلية.
  /// يُرجع عدد مستندات الأشهر المكتوبة.
  static Future<int> rebuildFromEntries(String groupId) async {
    final firestore = FirebaseFirestore.instance;
    final entries = await AccountingService.getAllEntries(groupId);

    // تجميع محلي ثم كتابة مستند لكل شهر
    final months = expectedMonthlyTotals(entries);

    final ops = <void Function(WriteBatch batch)>[];
    months.forEach((key, totals) {
      ops.add((batch) => batch.set(_totalsRef(groupId).doc(key), {
            'totals': totals,
            'updatedAt': FieldValue.serverTimestamp(),
          }));
    });
    ops.add((batch) => batch.set(_totalsRef(groupId).doc('_meta'), {
          'built': true,
          'builtAt': FieldValue.serverTimestamp(),
          'sourceEntries': entries.length,
        }));
    await AccountingService.commitInChunks(firestore, ops);
    return months.length;
  }

  /// التأكد من أن المجاميع مبنية (تبنيها تلقائياً عند أول استخدام).
  static Future<void> ensureBuilt(String groupId) async {
    if (await isBuilt(groupId)) return;
    try {
      await rebuildFromEntries(groupId);
    } catch (_) {
      // فشل البناء: القراءة ستقيم من القيود مباشرة (المسار القديم)
    }
  }

  /// [إصلاح N3] نهاية النطاق الشهري **الشامل** لشهر `to` نفسه.
  /// كانت تُبنى بـ `DateTime(y, m, 31)` فيتدحرج التاريخ للشهر التالي في
  /// الأشهر الأقصر (فبراير/30 يوماً) فيدخل مستند الشهر التالي في الحساب
  /// — الفلتر اليومي في ميزان المراجعة كان يعطي مجاميع شهر إضافي.
  static String inclusiveEndMonthKey(DateTime to) =>
      monthKey(DateTime(to.year, to.month));

  /// [إصلاح N3] هل الفترة تنطبق على شهور كاملة؟ (from أول يوم في شهره
  /// وto آخر يوم في شهره). النطاق المفتوح (from/to = null) شهور كاملة
  /// بحكم تعريفه. الفترة **الجزئية** (تواريخ داخل الشهور) لا يمكن
  /// حصرها من مجاميع شهرية — كانت تعرض شهوراً كاملة، والآن ترجع
  /// للقيود مباشرة بأرقام مطابقة للفترة المطلوبة (صحة أولاً).
  static bool isWholeMonthRange(DateTime? from, DateTime? to) {
    if (from == null || to == null) return true;
    if (from.day != 1) return false;
    // آخر يوم في شهر to: اليوم صفر من الشهر التالي (دارت تدعم التدحرج)
    return to.day == DateTime(to.year, to.month + 1, 0).day;
  }

  /// مجاميع حساب واحد من مستندات الأشهر — بدون جلب كل القيود.
  /// يُرجع {debit, credit} الخام للمجموع المطلوب.
  /// [from]/[to] اختياريان: تقييد النطاق الزمني (شهور فقط — الفترة
  /// الجزئية ترجع للقيود كي تطابق الأرقام الفترة المطلوبة بالضبط).
  static Future<Map<String, double>> accountTotals(
    String groupId,
    String code, {
    DateTime? from,
    DateTime? to,
  }) async {
    await ensureBuilt(groupId);

    // [إصلاح N3] فترة جزئية: المجاميع الشهرية لا تحصر يوماً داخل شهر —
    // الحساب من القيود مباشرة (نفس أرقام الأسلوب القديم للفترة نفسها).
    if (!isWholeMonthRange(from, to)) {
      return await _fromEntriesFallback(groupId, code, from: from, to: to);
    }

    double debit = 0, credit = 0;
    try {
      Query<Map<String, dynamic>> query = _totalsRef(groupId);
      if (from != null) {
        query = query.where(FieldPath.documentId,
            isGreaterThanOrEqualTo: monthKey(DateTime(from.year, from.month)));
      }
      if (to != null) {
        // [إصلاح N3] شهر to نفسه — لا يوم 31 المتدحرج للشهر التالي
        query = query.where(FieldPath.documentId,
            isLessThanOrEqualTo: inclusiveEndMonthKey(to));
      }
      final snap = await query.get();
      for (final doc in snap.docs) {
        if (doc.id == '_meta') continue;
        final t = ((doc.data()['totals'] as Map<String, dynamic>?) ?? {})
            [code] as Map<String, dynamic>?;
        if (t == null) continue;
        debit += (t['debit'] as num?)?.toDouble() ?? 0;
        credit += (t['credit'] as num?)?.toDouble() ?? 0;
      }
      // لا مستندات أطلاً = المجاميع لم تُبنَ بعد (مجموعة بلا قيود أو
      // فشل البناء) — رجوع آمن للقيود مباشرة.
      if (snap.docs.where((d) => d.id != '_meta').isEmpty &&
          from == null &&
          to == null) {
        return await _fromEntriesFallback(groupId, code);
      }
      return {
        'debit': AccountingService.round2(debit),
        'credit': AccountingService.round2(credit),
      };
    } catch (_) {
      // أي فشل في القراءة: المسار القديم — صحة واحدة دائماً
      return await _fromEntriesFallback(groupId, code, from: from, to: to);
    }
  }

  /// مجاميع **كل الحسابات** من مستندات الأشهر (للميزان واللوحات) —
  /// استعلام واحد على مستندات الأشهر بدل جلب كل القيود.
  /// يُرجع {code: {debit, credit}} للنطاق الزمني المطلوب.
  static Future<Map<String, Map<String, double>>> allAccountTotals(
    String groupId, {
    DateTime? from,
    DateTime? to,
  }) async {
    await ensureBuilt(groupId);

    // [إصلاح N3] فترة جزئية: من القيود مباشرة بأرقام الفترة المطلوبة
    if (!isWholeMonthRange(from, to)) {
      return await _allFromEntriesFallback(groupId, from: from, to: to);
    }

    try {
      Query<Map<String, dynamic>> query = _totalsRef(groupId);
      if (from != null) {
        query = query.where(FieldPath.documentId,
            isGreaterThanOrEqualTo: monthKey(DateTime(from.year, from.month)));
      }
      if (to != null) {
        // [إصلاح N3] شهر to نفسه — لا يوم 31 المتدحرج للشهر التالي
        query = query.where(FieldPath.documentId,
            isLessThanOrEqualTo: inclusiveEndMonthKey(to));
      }
      final snap = await query.get();
      final docs =
          snap.docs.where((d) => d.id != '_meta').toList();
      if (docs.isEmpty && from == null && to == null) {
        return await _allFromEntriesFallback(groupId);
      }
      final result = <String, Map<String, double>>{};
      for (final doc in docs) {
        final totals = (doc.data()['totals'] as Map<String, dynamic>?) ?? {};
        totals.forEach((code, t) {
          final map =
              t is Map ? Map<String, dynamic>.from(t) : <String, dynamic>{};
          final acc = result.putIfAbsent(
              code.toString(), () => {'debit': 0.0, 'credit': 0.0});
          acc['debit'] =
              (acc['debit'] ?? 0) + ((map['debit'] as num?)?.toDouble() ?? 0);
          acc['credit'] = (acc['credit'] ?? 0) +
              ((map['credit'] as num?)?.toDouble() ?? 0);
        });
      }
      return result.map((k, v) => MapEntry(k, {
            'debit': AccountingService.round2(v['debit'] ?? 0),
            'credit': AccountingService.round2(v['credit'] ?? 0),
          }));
    } catch (_) {
      return await _allFromEntriesFallback(groupId);
    }
  }

  /// المسار الاحتياطي: تجميع كل الحسابات من القيود مباشرة.
  /// [إصلاح N3] يدعم حدود التاريخ (فترات جزئية) عبر getAllEntries
  /// التي تفلتر بحدود اليوم كاملة.
  static Future<Map<String, Map<String, double>>> _allFromEntriesFallback(
    String groupId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final entries =
        await AccountingService.getAllEntries(groupId, start: from, end: to);
    final result = <String, Map<String, double>>{};
    for (final e in entries) {
      for (final l in e.lines) {
        final t = result.putIfAbsent(
            l.code, () => {'debit': 0.0, 'credit': 0.0});
        t['debit'] = (t['debit'] ?? 0) + l.debit;
        t['credit'] = (t['credit'] ?? 0) + l.credit;
      }
    }
    return result;
  }

  /// المسار الاحتياطي: تجميع من كل القيود (نفس الأسلوب السابق).
  /// [إصلاح N3] يدعم حدود التاريخ (فترات جزئية).
  static Future<Map<String, double>> _fromEntriesFallback(
    String groupId,
    String code, {
    DateTime? from,
    DateTime? to,
  }) async {
    final entries =
        await AccountingService.getAllEntries(groupId, start: from, end: to);
    double debit = 0, credit = 0;
    for (final e in entries) {
      for (final l in e.lines) {
        if (l.code == code) {
          debit += l.debit;
          credit += l.credit;
        }
      }
    }
    return {
      'debit': AccountingService.round2(debit),
      'credit': AccountingService.round2(credit),
    };
  }

  /// [إصلاح N1 — أداة التحقق] مقارنة المجاميع الشهرية المخزنة بالقيود
  /// الفعلية — تُعرض في شاشة "فحص الاتساق" ويُصلحها زر إعادة البناء
  /// (rebuildFromEntries). كانت المجاميع تُحدَّث بمسار يخصم القديم عند
  /// التعديل (قبل N1 كانت تضاعف)، وهذه الأداة تكشف أي انحراف تراكمي
  /// من أي مصدر (تعديل قديم، كتابة يدوية، فشل جزئي).
  ///
  /// تُرجع خريطة `{yyyymm: {code: {expectedDebit, expectedCredit,
  /// storedDebit, storedCredit}}}` للأشهر/الحسابات المخالفة فقط —
  /// خريطة فارغة = كل شيء مطابق.
  static Future<Map<String, Map<String, Map<String, double>>>>
      verifyAgainstEntries(String groupId) async {
    final entries = await AccountingService.getAllEntries(groupId);
    final expected = expectedMonthlyTotals(entries);

    final stored = <String, Map<String, Map<String, double>>>{};
    try {
      final snap = await _totalsRef(groupId).get();
      for (final doc in snap.docs) {
        if (doc.id == '_meta') continue;
        final totals = (doc.data()['totals'] as Map<String, dynamic>?) ?? {};
        final m = <String, Map<String, double>>{};
        totals.forEach((code, t) {
          final tm = t is Map ? Map<String, dynamic>.from(t) : const {};
          m[code.toString()] = {
            'debit': (tm['debit'] as num?)?.toDouble() ?? 0,
            'credit': (tm['credit'] as num?)?.toDouble() ?? 0,
          };
        });
        stored[doc.id] = m;
      }
    } catch (_) {
      // تعذر قراءة المجاميع: تبقى stored فارغة فيظهر كل شهر له قيود
      // كمخالف (stored = صفر) — يُعالج بزر إعادة البناء.
    }

    final mismatches = <String, Map<String, Map<String, double>>>{};
    final months = <String>{...expected.keys, ...stored.keys};
    for (final month in months) {
      final exp = expected[month] ?? const <String, Map<String, double>>{};
      final got = stored[month] ?? const <String, Map<String, double>>{};
      final codes = <String>{...exp.keys, ...got.keys};
      final bad = <String, Map<String, double>>{};
      for (final code in codes) {
        final e = exp[code] ?? const {};
        final g = got[code] ?? const {};
        final eD = AccountingService.round2(e['debit'] ?? 0);
        final eC = AccountingService.round2(e['credit'] ?? 0);
        final gD = AccountingService.round2(g['debit'] ?? 0);
        final gC = AccountingService.round2(g['credit'] ?? 0);
        if ((eD - gD).abs() >= 0.005 || (eC - gC).abs() >= 0.005) {
          bad[code] = {
            'expectedDebit': eD,
            'expectedCredit': eC,
            'storedDebit': gD,
            'storedCredit': gC,
          };
        }
      }
      if (bad.isNotEmpty) mismatches[month] = bad;
    }
    return mismatches;
  }
}
