import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== [إصلاح P0-3 — مراجعة Servexia] ====================
/// خدمة تقييم المخزون: المتوسط المرجح وFIFO ومطابقة الدفاتر.
///
/// ما الذي كانت تنقصه المراجعة؟
///  - المتوسط المرجح يُحدَّث عند الشراء فقط، بلا أداة تتحقق أن قيمة
///    المخزون الفعلية (كمية × تكلفة) تطابق رصيد حساب المخزون 1104
///    في دفتر الأستاذ — أي حركة مخزنية بلا قيد (إضافة يدوية، رصيد
///    افتتاحي، حذف صنف) تُنشئ فرقاً صامتاً لا أحد يراه.
///  - لا يوجد أي تقييم FIFO إطلاقاً (لا طبقات ولا استهلاك بالأقدم).
///
/// ما الذي توفره هذه الخدمة (درجتا دقة):
///  1. **المطابقة المحاسبية (دقيقة)**: قيمة المخزون بالمتوسط المرجح
///     الحالي مقابل رصيد 1104 من القيود — كاشف الفروقات الرئيسي.
///  2. **تقييم FIFO (استرشادي للتقارير)**: إعادة تشغيل زمنية لكل
///     حركات الصنف (التي يكتبها كل مسار مؤثر على المخزون: فواتير،
///     مرتجعات، إلغاءات، إضافة/صرف يدوي، أرصدة افتتاحية) مع بناء
///     طبقات تكلفة واستهلاك الأقدم أولاً — يكشف أثر التضخم/الانكماش
///     في أسعار الشراء على القيمة الحقيقية للمخزون.
///
/// حدود التقييم الاسترشادي (موثقة بصدق):
///  - الحركات المولدة من الفواتير لا تحمل حقل cost على مستند الحركة؛
///    تُستكمل كلفتها من unitCost المحفوظة على سطر الفاتورة، وإن غابت
///    (فواتير أقدم من إصلاح M1) تُستخدم التكلفة الحالية للصنف.
///  - هذا تقييم تقريري لا محرك ترحيل: COGS المرحَّل يبقى بالمتوسط
///    المرجح. ترحيل FIFO كامل يحتاج طبقات دائمة على كل حركة (خطة
///    التطوير — بند W-3).
class InventoryValuationService {
  /// فرق يُعتبر جوهرياً عند تجاوزه (وحدة نقدية) — لعرض بنود الفروق
  static const double materialDifference = 1.0;

  // ══════════════ دوال نقية قابلة للاختبار ══════════════

  /// قيمة صنف بالمتوسط المرجح = الكمية × التكلفة الحالية.
  static double weightedAverageValue(double quantity, double unitCost) {
    if (quantity <= 0 || unitCost <= 0) return 0;
    return AccountingService.round2(quantity * unitCost);
  }

  /// إعادة تشغيل التدفقات زمنياً بطريقة FIFO وبناء طبقات المخزون:
  /// الوارد يدخل كطبقة بتكلفته (أقدم أولاً — Map يحفظ ترتيب الإدراج)،
  /// والصادر يستهلك من أقدم طبقة متبقية. أي عجز (صادر يفوق الطبقات
  /// بسبب بيانات تاريخية ناقصة) يُتجاهل في الطبقات وتكشفه المطابقة
  /// مع الكمية الدفترية في تقرير الاتساق.
  ///
  /// تُرجع قيمة الطبقات المتبقية (قيمة المخزون بطريقة FIFO).
  static double fifoLayersValue(
    List<StockFlow> flows, {
    double fallbackUnitCost = 0,
  }) {
    // الأقدم أولاً (التاريخ ثم تسلسل الإدراج)
    final sorted = [...flows]
      ..sort(
        (a, b) => a.date.compareTo(b.date) == 0
            ? a.sequence.compareTo(b.sequence)
            : a.date.compareTo(b.date),
      );

    final layers =
        <
          double,
          double
        >{}; // {unitCost: quantity} — LinkedHashMap يحفظ ترتيب الإدراج
    double fifoValue() {
      double v = 0;
      layers.forEach((cost, qty) => v += cost * qty);
      return AccountingService.round2(v);
    }

    for (final f in sorted) {
      if (f.quantity > 0) {
        final cost = f.unitCost > 0
            ? f.unitCost
            : (fallbackUnitCost > 0 ? fallbackUnitCost : 0.0);
        if (cost > 0) {
          layers[cost] = (layers[cost] ?? 0) + f.quantity;
        }
        // وارد بلا أي تكلفة معلومة: لا يُنشئ طبقة قيمة (كمية بلا تكلفة
        // — تظهر في تقرير الفروق كنقص معلومات بدل اختراع رقم)
      } else if (f.quantity < 0) {
        var remaining = -f.quantity; // كمية موجبة تُستهلك
        // استهلاك من أقدم طبقة (أول مفتاح أُدرج)
        while (remaining > 0.0000001 && layers.isNotEmpty) {
          final oldestCost = layers.keys.first;
          final available = layers[oldestCost]!;
          final take = available >= remaining ? remaining : available;
          final left = available - take;
          if (left <= 0.0000001) {
            layers.remove(oldestCost);
          } else {
            layers[oldestCost] = left;
          }
          remaining -= take;
        }
        // عجز عن تغطية الصادر من الطبقات (بيانات تاريخية ناقصة):
        // يُتجاهل هنا وتكشفه المطابقة مع الكمية الدفترية
      }
    }
    return fifoValue();
  }

  // ══════════════ التقييم على مستوى المجموعة ══════════════

  /// تقييم شامل لمخزون المجموعة ومطابقته مع دفتر الأستاذ.
  ///
  /// يُرجع null إذا لم يكن النظام المحاسبي مفعلاً (لا يوجد حساب 1104
  /// للمطابقة أصلاً).
  static Future<InventoryValuationReport?> evaluateGroup(String groupId) async {
    final initialized = await AccountingService.isInitializedSafe(groupId);
    if (!initialized) return null;

    final firestore = FirebaseFirestore.instance;

    // (1) كل الأصناف (الكمية والتكلفة الحالية — أساس المتوسط المرجح)
    final itemsSnap = await firestore
        .collection('inventory')
        .doc(groupId)
        .collection('items')
        .get();

    // (2) كل الفواتير غير الملغاة — مصدر unitCost لأسطر الحركات
    final invoicesSnap = await firestore
        .collection('invoices')
        .doc(groupId)
        .collection('items')
        .get();
    // {invoiceId: {itemId: unitCost}} — يشمل الملغاة أيضاً لأن حركة
    // العكس تشير إليها ويجب أن تحمل نفس التكلفة
    final lineCostsByInvoice = <String, Map<String, double>>{};
    for (final doc in invoicesSnap.docs) {
      final d = doc.data();
      final costs = <String, double>{};
      for (final raw in (d['items'] as List<dynamic>? ?? []).whereType<Map>()) {
        final itemId = (raw['itemId'] ?? '').toString();
        if (itemId.isEmpty) continue;
        final unitCost =
            (raw['unitCost'] as num?)?.toDouble() ??
            (raw['cost'] as num?)?.toDouble() ??
            (raw['coast'] as num?)?.toDouble() ??
            0;
        if (unitCost > 0) costs[itemId] = unitCost;
      }
      lineCostsByInvoice[doc.id] = costs;
    }

    // (3) إعادة تشغيل حركات كل صنف
    final rows = <ItemValuation>[];
    int movementsRead = 0;
    for (final itemDoc in itemsSnap.docs) {
      final item = itemDoc.data();
      final itemId = itemDoc.id;
      final quantity = (item['quantity'] as num?)?.toDouble() ?? 0.0;
      final currentCost =
          (item['cost'] as num?)?.toDouble() ??
          (item['coast'] as num?)?.toDouble() ??
          0.0;
      final name = (item['name'] ?? itemId).toString();

      final waValue = weightedAverageValue(quantity, currentCost);

      // قراءة سجل حركة الصنف (كل مسار مؤثر يكتب هنا)
      final movementsSnap = await firestore
          .collection('inventory')
          .doc(groupId)
          .collection('items')
          .doc(itemId)
          .collection('movements')
          .get();
      movementsRead += movementsSnap.size;

      final flows = <StockFlow>[];
      int seq = 0;
      for (final m in movementsSnap.docs) {
        final md = m.data();
        final type = (md['type'] ?? 'out').toString();
        final qty = (md['qty'] as num?)?.toDouble() ?? 0;
        if (qty <= 0) continue;
        final isIn = type == 'in';
        // التكلفة: من مستند الحركة (افتتاحي/نسخ فرع) ← من سطر الفاتورة
        // المرجعة ← تكلفة الصنف الحالية (احتياطي موثق)
        final invoiceId = (md['invoiceId'] ?? '').toString();
        var unitCost =
            (md['cost'] as num?)?.toDouble() ??
            (md['coast'] as num?)?.toDouble() ??
            0;
        if (unitCost <= 0 && invoiceId.isNotEmpty) {
          unitCost = lineCostsByInvoice[invoiceId]?[itemId] ?? 0;
        }
        DateTime date = DateTime.now();
        final created = md['createdAt'];
        if (created is Timestamp) date = created.toDate();
        flows.add(
          StockFlow(
            date: date,
            sequence: seq++,
            quantity: isIn ? qty : -qty,
            unitCost: unitCost > 0 ? unitCost : 0,
          ),
        );
      }

      final fifoValue = fifoLayersValue(flows, fallbackUnitCost: currentCost);

      rows.add(
        ItemValuation(
          itemId: itemId,
          name: name,
          quantity: quantity,
          currentUnitCost: currentCost,
          weightedAverageValue: waValue,
          fifoValue: fifoValue,
          movementsCount: movementsSnap.size,
        ),
      );
    }

    // (4) رصيد حساب المخزون 1104 من القيود (مدين − دائن)
    final entries = await AccountingService.getAllEntries(groupId);
    double ledgerDebit = 0, ledgerCredit = 0;
    for (final e in entries) {
      for (final l in e.lines) {
        if (l.code == AccCodes.inventory) {
          ledgerDebit += l.debit;
          ledgerCredit += l.credit;
        }
      }
    }
    final ledgerBalance = AccountingService.round2(ledgerDebit - ledgerCredit);

    return InventoryValuationReport(
      items: rows,
      ledgerInventoryBalance: ledgerBalance,
      movementsRead: movementsRead,
    );
  }
}

/// تدفق مخزني: كمية موجبة وارد وسالبة صادر
class StockFlow {
  final DateTime date;
  final int sequence; // تسلسل الإدراج لضمان استقرار الترتيب لنفس التاريخ
  final double quantity;
  final double unitCost;

  const StockFlow({
    required this.date,
    required this.sequence,
    required this.quantity,
    required this.unitCost,
  });
}

/// تقييم صنف واحد
class ItemValuation {
  final String itemId;
  final String name;
  final double quantity;
  final double currentUnitCost;

  /// القيمة بالمتوسط المرجح (كمية × تكلفة حالية) — الأساس الدفتري
  final double weightedAverageValue;

  /// القيمة بطريقة FIFO من إعادة تشغيل الحركات — استرشادية
  final double fifoValue;

  final int movementsCount;

  const ItemValuation({
    required this.itemId,
    required this.name,
    required this.quantity,
    required this.currentUnitCost,
    required this.weightedAverageValue,
    required this.fifoValue,
    required this.movementsCount,
  });

  /// الفرق بين قيمتي FIFO والمتوسط المرجح لهذا الصنف
  double get fifoVsWaDifference =>
      AccountingService.round2(fifoValue - weightedAverageValue);
}

/// تقرير تقييم مخزون المجموعة
class InventoryValuationReport {
  final List<ItemValuation> items;
  final double ledgerInventoryBalance;
  final int movementsRead;

  const InventoryValuationReport({
    required this.items,
    required this.ledgerInventoryBalance,
    required this.movementsRead,
  });

  /// إجمالي قيمة المخزون بالمتوسط المرجح
  double get totalWeightedAverageValue => AccountingService.round2(
    items.fold<double>(0, (sum, i) => sum + i.weightedAverageValue),
  );

  /// إجمالي قيمة المخزون بطريقة FIFO (استرشادي)
  double get totalFifoValue => AccountingService.round2(
    items.fold<double>(0, (sum, i) => sum + i.fifoValue),
  );

  /// الفرق الجوهري: قيمة المخزون الفعلية مقابل رصيد حساب 1104
  /// كل فرق هنا يعني حركة مخزنية بلا أثر محاسبي (أو قيد بلا حركة)
  double get ledgerDifference => AccountingService.round2(
    totalWeightedAverageValue - ledgerInventoryBalance,
  );

  /// هل يوجد فرق جوهري يستدعي المراجعة؟
  bool get hasLedgerMismatch =>
      ledgerDifference.abs() >= InventoryValuationService.materialDifference;

  /// الفرق بين تقييم FIFO والمتوسط المرجح (أثر تغير أسعار الشراء)
  double get fifoVsWaDifference =>
      AccountingService.round2(totalFifoValue - totalWeightedAverageValue);

  /// البنود ذات الفرق الجوهري بين FIFO والمتوسط المرجح
  List<ItemValuation> get itemsWithMaterialFifoGap =>
      items
          .where(
            (i) =>
                i.fifoVsWaDifference.abs() >=
                InventoryValuationService.materialDifference,
          )
          .toList()
        ..sort(
          (a, b) =>
              b.fifoVsWaDifference.abs().compareTo(a.fifoVsWaDifference.abs()),
        );

  String get summaryLabel {
    final d = ledgerDifference;
    if (d.abs() < InventoryValuationService.materialDifference) {
      return tr('المخزون مطابق للحساب 1104');
    }
    return d > 0
        ? tr('قيمة مخزون غير مرحّلة في الدفاتر (حركات بلا قيود)')
        : tr('رصيد دفتري 1104 أكبر من قيمة المخزون الفعلية');
  }
}
