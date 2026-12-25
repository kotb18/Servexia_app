import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';
import 'package:maintenance/features/inventory/inventory_valuation_service.dart';
import 'package:maintenance/features/store/store_erp_service.dart';
import 'package:maintenance/features/store/store_order_model.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== شاشة فحص الاتساق المحاسبي ====================
/// [إصلاح خطة 1-4 — ربط القيود بمصادرها وكشف الفروق]
///
/// تجمع هذه الشاشة في مكان واحد كل صور عدم الاتساق بين المستندات
/// التشغيلية والدفاتر المحاسبية:
///
///  1. **فواتير بلا قيود**: فواتير بيع/شراء/مرتجعات ليس لها قيد ترحيل
///     (بيانات تاريخية قبل تفعيل النظام أو من مسارات قديمة).
///     ← زر إعادة المعالجة ينشئ القيود الناقصة.
///
///  2. **قيود بلا مستندات**: قيود تلقائية فقدت فاتورتها أو عمل صيانتها
///     أو طلب متجرها (الحالة الأخطر — حركة دفترية بلا مستند تشغيلي).
///     ← تعرض للمراجعة اليدوية/الحذف الإداري المدقق.
///
///  3. **أصناف مخزنية بلا تكلفة رسمية**: أصناف سعرها البيعي موجود
///     لكن حقل التكلفة (cost) فارغ — فواتيرها تخرج بدون COGS دقيق.
///     ← تنبيه لتعبئة التكلفة.
///
///  4. **طلبات متجر مدفوعة/مؤكدة غير منفذة محاسبياً**: لم تُخصم من
///     المخزون ولم تُرحّل كإيراد (كانت TODO قبل الإصلاح).
///
///  5. **مطابقة المجاميع الشهرية مع القيود** [إصلاح N1 — تقرير
///     v3 Update]: مقارنة مستندات monthlyTotals بالقيود الفعلية —
///     أي انحراف (تعديل فاتورة قديم، كتابة يدوية، فشل جزئي) يظهر
///     هنا ويُصلحه زر إعادة البناء.
///
///  6. **تقييم المخزون ومطابقته مع الأستاذ** [إصلاح P0-3 — مراجعة
///     Servexia]: قيمة المخزون الفعلية (كمية × تكلفة، وبالمقارنة
///     تقييم FIFO الاسترشادي) مقابل رصيد حساب المخزون 1104 في
///     دفتر الأستاذ — يكشف الحركات المخزنية بلا أثر محاسبي
///     (إضافة/صرف يدوي، أرصدة افتتاحية، حذف أصناف).
class ConsistencyScreen extends StatefulWidget {
  final String groupId;
  const ConsistencyScreen({super.key, required this.groupId});

  @override
  State<ConsistencyScreen> createState() => _ConsistencyScreenState();
}

class _ConsistencyScreenState extends State<ConsistencyScreen> {
  bool _loading = false;
  List<Map<String, dynamic>> _missingEntries = []; // فواتير بلا قيود
  List<Map<String, dynamic>> _orphanEntries = []; // قيود بلا مستندات
  List<Map<String, dynamic>> _unfulfilledStoreOrders = []; // طلبات متجر
  List<Map<String, dynamic>> _zeroCostItems = []; // أصناف بلا تكلفة
  Map<String, Map<String, Map<String, double>>> _totalsMismatches =
      {}; // [N1] مجاميع شهرية لا تطابق القيود
  // [إصلاح P0-3] تقييم المخزون مقابل حساب 1104 (null = بلا نظام محاسبي)
  InventoryValuationReport? _inventoryValuation;
  String? _error;

  String get _groupId => widget.groupId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // [إصلاح H3 — المراجعة الثالثة] مزامنة صامتة لـ lockedUntil من
      // سجل الإقفالات للمجموعات القائمة (القواعد الجديدة تقرأ القفل
      // من جذر المحاسبة) — آمنة ومتكررة بلا أثر
      AccountingService.syncLockedUntilFromClosings(_groupId);

      final missing = await AccountingService.findInvoicesMissingEntries(
        _groupId,
      );
      final orphans = await AccountingService.findEntriesWithoutDocuments(
        _groupId,
      );
      final storeOrders = await StoreErpService.findUnfulfilledOrders(_groupId);
      final zeroCost = await _findZeroCostItems();
      // [إصلاح N1] مطابقة المجاميع الشهرية مع القيود الفعلية
      var totalsMismatch = <String, Map<String, Map<String, double>>>{};
      try {
        totalsMismatch = await MonthlyTotalsService.verifyAgainstEntries(
          _groupId,
        );
      } catch (_) {
        // مجموعة بلا نظام محاسبي أو بلا صلاحية قراءة القيود: بلا فحص
      }
      // [إصلاح P0-3 — مراجعة Servexia] تقييم المخزون (متوسط مرجح وFIFO)
      // ومطابقته مع رصيد حساب المخزون 1104 — في try منفصل حتى لا تُفشل
      // بقية الفحوص لو تعذر قراءة حركات صنف ما.
      InventoryValuationReport? valuation;
      try {
        valuation = await InventoryValuationService.evaluateGroup(_groupId);
      } catch (_) {
        valuation = null;
      }
      if (!mounted) return;
      setState(() {
        _missingEntries = missing;
        _orphanEntries = orphans;
        _unfulfilledStoreOrders = storeOrders;
        _zeroCostItems = zeroCost;
        _totalsMismatches = totalsMismatch;
        _inventoryValuation = valuation;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// أصناف المخزون التي سعرها موجب لكن تكلفتها الرسمية صفرية/فارغة.
  Future<List<Map<String, dynamic>>> _findZeroCostItems() async {
    final snap = await FirebaseFirestore.instance
        .collection('inventory')
        .doc(_groupId)
        .collection('items')
        .get();
    final result = <Map<String, dynamic>>[];
    for (final doc in snap.docs) {
      final d = doc.data();
      final cost =
          (d['cost'] as num?)?.toDouble() ??
          (d['coast'] as num?)?.toDouble() ??
          0.0;
      final price = (d['price'] as num?)?.toDouble() ?? 0.0;
      if (price > 0 && cost <= 0) {
        result.add({
          'itemId': doc.id,
          'name': (d['name'] ?? doc.id).toString(),
          'price': price,
        });
      }
    }
    return result;
  }

  /// إعادة معالجة الفواتير بلا قيود (زر الإصلاح)
  Future<void> _reprocessMissing() async {
    setState(() => _loading = true);
    try {
      final count = await AccountingService.reprocessMissingEntries(_groupId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? '${tr('تم ترحيل')} $count ${tr('قيداً تلقائياً للفواتير الناقصة.')}'
                : tr('لا توجد فواتير بحاجة إلى ترحيل.'),
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr('تعذر إعادة المعالجة:')} $e'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// [إصلاح P0 — تقرير المراجعة الثانية] إبطال قيد يتيم (بلا مستند)
  /// بقيد عكسي موثق — لا حذف. القواعد تمنع حذف القيود (التاريخ المالي
  /// دائم)، والقيد العكسي + وسم isVoided يحققان الاتساق مع بقاء
  /// الأثر التدقيقي كاملاً. يُطلب سبب إلزامي ويُوثق داخل نفس المعاملة.
  Future<void> _deleteOrphanEntry(Map<String, dynamic> orphan) async {
    final entryId = orphan['entryId'].toString();
    final kindLabel = orphan['kind'] == 'invoice'
        ? tr('فاتورة محذوفة')
        : orphan['kind'] == 'maintenance'
        ? tr('عمل صيانة محذوف')
        : tr('طلب متجر محذوف');
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('إبطال قيد بلا مستند')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${tr('هذا القيد مرتبط بـ')}$kindLabel ${tr('ولم يعد له مستند تشغيلي.')}\n'
              '${tr('سيُنشأ قيد عكسي موثق يلغي أثره المالي ويُوسم القيد الأصلي كمبطل مع السبب — لا حذف لأي قيد.')}\n'
              '${tr('تُوثق العملية كاملة في سجل التدقيق داخل نفس المعاملة.')}',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: tr('سبب الإبطال (إلزامي)'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('تراجع')),
          ),
          FilledButton.icon(
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(d).showSnackBar(
                  SnackBar(
                    content: Text(
                      tr('يرجى إدخال السبب ليُسجل في سجل التدقيق.'),
                    ),
                  ),
                );
                return;
              }
              Navigator.pop(d, true);
            },
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(tr('إبطال القيد بقيد عكسي')),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true) return;
    try {
      await AccountingService.voidEntry(
        _groupId,
        entryId,
        reason: reason.isEmpty ? 'قيد بلا مستند تشغيلي' : reason,
        voidContext: 'إبطال قيد يتيم بلا مستند',
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr('تعذر إبطال القيد:')} $e'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// [إصلاح P1 — تقرير المراجعة الثانية] إعادة معالجة طلب متجر فشل
  /// تنفيذه المحاسبي (أو كان النظام المحاسبي معطلاً وقت إنشائه).
  Future<void> _retryOrderErp(Map<String, dynamic> order) async {
    final orderId = order['orderId'].toString();
    setState(() => _loading = true);
    try {
      final invoiceId = await StoreErpService.retryFulfillment(
        _groupId,
        orderId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            invoiceId != null
                ? tr('تم تنفيذ الطلب محاسبياً وربطه بالفاتورة.')
                : tr(
                    'لم يحتج الطلب تنفيذاً محاسبياً (منفذ مسبقاً أو غير مستحق).',
                  ),
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr('تعذر إعادة المعالجة:')} $e'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// [إصلاح N1] إعادة بناء المجاميع الشهرية من القيود — إصلاح أي
  /// انحراف تراكمي في مستندات الأشهر (تعديل قديم، كتابة يدوية).
  /// يعيد كتابة كل شهر من القيود الفعلية ويحدّث علامة البناء.
  Future<void> _rebuildMonthlyTotals() async {
    setState(() => _loading = true);
    try {
      final count = await MonthlyTotalsService.rebuildFromEntries(_groupId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${tr('أعيد بناء مجاميع')} $count ${tr('شهراً من القيود الفعلية — الميزان والتقارير تطابق الدفاتر الآن.')}',
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr('تعذر إعادة البناء:')} $e'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _erpStatusLabel(String? status) {
    switch (status) {
      case StoreErpStatus.failed:
        return tr('فشل التنفيذ المحاسبي');
      case StoreErpStatus.pendingAccounting:
        return tr('بانتظار تفعيل النظام المحاسبي');
      default:
        return tr('لم ينفذ بعد');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('فحص الاتساق المحاسبي')),
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('تحديث'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 60,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _load,
                    child: Text(tr('إعادة المحاولة')),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _summaryCard(),
                  const SizedBox(height: 16),
                  _sectionCard(
                    icon: Icons.receipt_long_rounded,
                    color: const Color(0xFFD97706),
                    title: tr('فواتير بلا قيود'),
                    count: _missingEntries.length,
                    child: _missingEntries.isEmpty
                        ? null
                        : Column(
                            children: [
                              ..._missingEntries.map(
                                (m) => ListTile(
                                  dense: true,
                                  leading: const Icon(
                                    Icons.warning_amber_rounded,
                                    color: Color(0xFFD97706),
                                  ),
                                  title: Text(
                                    '${m['invoiceNumber']} — ${m['type']}',
                                  ),
                                  trailing: Text(
                                    (m['total'] as num?)?.toStringAsFixed(2) ??
                                        '0.00',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed: _reprocessMissing,
                                icon: const Icon(
                                  Icons.auto_fix_high_rounded,
                                  size: 18,
                                ),
                                label: Text(tr('إعادة ترحيل الفواتير الناقصة')),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                ),
                              ),
                            ],
                          ),
                  ),
                  _sectionCard(
                    icon: Icons.link_off_rounded,
                    color: const Color(0xFFDC2626),
                    title: tr('قيود بلا مستندات'),
                    count: _orphanEntries.length,
                    child: _orphanEntries.isEmpty
                        ? null
                        : Column(
                            children: _orphanEntries
                                .map(
                                  (o) => ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.link_off_rounded,
                                      color: Color(0xFFDC2626),
                                    ),
                                    title: Text(
                                      '${o['reference']} — ${tr('إجمالي')} ${(o['total'] as num?)?.toStringAsFixed(2) ?? '0.00'}',
                                    ),
                                    subtitle: Text(
                                      '${tr('نوع المصدر')}: ${o['kind']}',
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: Color(0xFFDC2626),
                                      ),
                                      onPressed: () => _deleteOrphanEntry(o),
                                      tooltip: tr('حذف القيد'),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  _sectionCard(
                    icon: Icons.storefront_rounded,
                    color: const Color(0xFF7C3AED),
                    title: tr('طلبات متجر غير منفذة محاسبياً'),
                    count: _unfulfilledStoreOrders.length,
                    child: _unfulfilledStoreOrders.isEmpty
                        ? null
                        : Column(
                            children: _unfulfilledStoreOrders
                                .map(
                                  (o) => ListTile(
                                    dense: true,
                                    leading: Icon(
                                      Icons.storefront_rounded,
                                      color:
                                          o['erpStatus'] ==
                                              StoreErpStatus.failed
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFF7C3AED),
                                    ),
                                    title: Text(
                                      '${o['orderNumber']} — ${o['customer']}',
                                    ),
                                    subtitle: Text(
                                      '${tr('إجمالي')}: ${(o['total'] as num?)?.toStringAsFixed(2) ?? '0.00'} — ${o['itemsCount']} ${tr('صنفاً')}\n'
                                      '${_erpStatusLabel(o['erpStatus'] as String?)}'
                                      '${(o['erpLastError'] as String?)?.isNotEmpty == true ? ' — ${o['erpLastError']}' : ''}',
                                    ),
                                    isThreeLine: true,
                                    trailing: TextButton.icon(
                                      onPressed: () => _retryOrderErp(o),
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                      ),
                                      label: Text(tr('إعادة تنفيذ')),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  _sectionCard(
                    icon: Icons.money_off_rounded,
                    color: const Color(0xFF0891B2),
                    title: tr('أصناف بلا تكلفة رسمية'),
                    count: _zeroCostItems.length,
                    child: _zeroCostItems.isEmpty
                        ? null
                        : Column(
                            children: _zeroCostItems
                                .map(
                                  (i) => ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.money_off_rounded,
                                      color: Color(0xFF0891B2),
                                    ),
                                    title: Text('${i['name']}'),
                                    subtitle: Text(
                                      '${tr('سعر البيع')}: ${(i['price'] as num?)?.toStringAsFixed(2)} — ${tr('التكلفة غير مسجلة')}',
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  _sectionCard(
                    icon: Icons.fact_check_rounded,
                    color: const Color(0xFFDB2777),
                    title: tr('مطابقة المجاميع الشهرية مع القيود'),
                    count: _totalsMismatches.length,
                    child: _totalsMismatches.isEmpty
                        ? null
                        : Column(
                            children: [
                              ..._totalsMismatches.entries.map((m) {
                                final monthLabel =
                                    '${m.key.substring(0, 4)}/${m.key.substring(4)}';
                                final accounts = m.value;
                                return ListTile(
                                  dense: true,
                                  leading: const Icon(
                                    Icons.fact_check_rounded,
                                    color: Color(0xFFDB2777),
                                  ),
                                  title: Text(
                                    '${tr('شهر')} $monthLabel — ${accounts.length} ${tr('حساباً بفروق')}',
                                  ),
                                  subtitle: Text(
                                    accounts.entries
                                        .take(3)
                                        .map(
                                          (a) =>
                                              '${a.key}: ${tr('مخزن')} ${(a.value['storedDebit'] ?? 0).toStringAsFixed(2)} / ${tr('قيود')} ${(a.value['expectedDebit'] ?? 0).toStringAsFixed(2)}',
                                        )
                                        .join(' — '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed: _rebuildMonthlyTotals,
                                icon: const Icon(
                                  Icons.build_circle_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  tr('إعادة بناء المجاميع من القيود'),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFDB2777),
                                ),
                              ),
                            ],
                          ),
                  ),
                  // [إصلاح P0-3 — مراجعة Servexia] تقييم المخزون ومطابقته
                  // مع رصيد حساب المخزون 1104 في دفتر الأستاذ.
                  _buildValuationCard(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _summaryCard() {
    final valuationMismatch =
        (_inventoryValuation?.hasLedgerMismatch ?? false) ? 1 : 0;
    final total =
        _missingEntries.length +
        _orphanEntries.length +
        _unfulfilledStoreOrders.length +
        _zeroCostItems.length +
        _totalsMismatches.length +
        valuationMismatch;
    final healthy = total == 0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: healthy
              ? const [Color(0xFF059669), Color(0xFF10B981)]
              : const [Color(0xFFB45309), Color(0xFFF59E0B)],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            healthy ? Icons.verified_rounded : Icons.warning_rounded,
            color: Colors.white,
            size: 42,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  healthy
                      ? tr('الدفاتر متسقة — لا فروق مكتشفة')
                      : trParams('يوجد {n} فروقاً بحاجة للمعالجة', {
                          'n': '$total',
                        }),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'فحص ثنائي الاتجاه: فواتير بلا قيود + قيود بلا مستندات + طلبات متجر + تكاليف الأصناف',
                  ),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// [إصلاح P0-3] بطاقة تقييم المخزون: قيمة فعلية بالمتوسط المرجح
  /// مقابل رصيد 1104، وتقييم FIFO الاسترشادي مع أبرز بنود الفروق.
  Widget _buildValuationCard() {
    final v = _inventoryValuation;
    if (v == null) {
      // النظام المحاسبي غير مفعّل أو تعذر التقييم — قسم محايد
      return _sectionCard(
        icon: Icons.inventory_rounded,
        color: const Color(0xFF64748B),
        title: tr('تقييم المخزون ومطابقته مع الأستاذ'),
        count: 0,
        child: null,
      );
    }
    final mismatch = v.hasLedgerMismatch;
    final color = mismatch ? const Color(0xFFDC2626) : const Color(0xFF059669);
    return _sectionCard(
      icon: Icons.inventory_rounded,
      color: color,
      title: tr('تقييم المخزون ومطابقته مع الأستاذ'),
      count: mismatch ? 1 : 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            dense: true,
            leading: Icon(Icons.inventory_rounded, color: color),
            title: Text(
              '${tr('قيمة المخزون (متوسط مرجح)')}: ${v.totalWeightedAverageValue.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${tr('رصيد حساب المخزون 1104')}: ${v.ledgerInventoryBalance.toStringAsFixed(2)}\n'
              '${tr('الفرق')}: ${v.ledgerDifference.toStringAsFixed(2)} — ${v.summaryLabel}\n'
              '${tr('تقييم FIFO الاسترشادي')}: ${v.totalFifoValue.toStringAsFixed(2)} (${tr('فرق عن المتوسط')}: ${v.fifoVsWaDifference.toStringAsFixed(2)})',
            ),
            isThreeLine: true,
          ),
          if (v.itemsWithMaterialFifoGap.isNotEmpty) ...[
            const Divider(height: 8),
            Text(
              tr('أبرز الفروق بين FIFO والمتوسط المرجح (أثر أسعار الشراء):'),
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            ...v.itemsWithMaterialFifoGap.take(5).map(
              (i) => ListTile(
                dense: true,
                leading: Icon(Icons.layers_rounded, color: Colors.amber[700]),
                title: Text(i.name),
                subtitle: Text(
                  '${tr('كمية')}: ${i.quantity.toStringAsFixed(1)} — '
                  '${tr('متوسط مرجح')}: ${i.weightedAverageValue.toStringAsFixed(2)} • '
                  'FIFO: ${i.fifoValue.toStringAsFixed(2)}',
                ),
              ),
            ),
          ],
          const Divider(height: 8),
          Text(
            trParams('({n} صنفاً بقيمة حركة {m}) — التقييم الاسترشادي من سجل حركة الأصناف وأسطر الفواتير', {
              'n': '${v.items.length}',
              'm': '${v.movementsRead}',
            }),
            style: TextStyle(fontSize: 11, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required IconData icon,
    required Color color,
    required String title,
    required int count,
    Widget? child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(icon, color: color),
            title: Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: count == 0 ? const Color(0xFF10B981) : color,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (child != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: child,
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                tr('لا يوجد — كل شيء سليم'),
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
