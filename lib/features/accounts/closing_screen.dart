import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_permissions.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة إقفال الفترات المالية:
/// - معاينة إجمالي الإيرادات والمصروفات وصافي الربح حتى تاريخ الإقفال.
/// - تنفيذ قيد إقفال يقفل حسابات النتيجة ويرحّل الصافي إلى الأرباح المحتجزة.
/// - منع أي تقييد لاحق على الفترة المقفلة (قفل تاريخي).
class ClosingScreen extends StatefulWidget {
  final String groupId;

  const ClosingScreen({super.key, required this.groupId});

  @override
  State<ClosingScreen> createState() => _ClosingScreenState();
}

class _ClosingScreenState extends State<ClosingScreen> {
  bool _loading = true;
  bool _closing = false;
  String? _error;

  DateTime _closeDate = DateTime(DateTime.now().year, DateTime.now().month, 1)
      .subtract(const Duration(days: 1));
  Map<String, dynamic>? _preview;
  List<PeriodCloseModel> _closings = [];
  DateTime? _lockedBefore;

  final _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameCtrl.text =
        '${_monthName(_closeDate.month)} ${_closeDate.year}';
    _load();
  }

  static String _monthName(int m) {
    final names = [
      tr('يناير'), tr('فبراير'), tr('مارس'), tr('أبريل'), tr('مايو'), tr('يونيو'),
      tr('يوليو'), tr('أغسطس'), tr('سبتمبر'), tr('أكتوبر'), tr('نوفمبر'), tr('ديسمبر'),
    ];
    return names[m - 1];
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final preview =
          await PaymentService.previewClosing(widget.groupId, _closeDate);
      final closings = await PaymentService.listClosings(widget.groupId);
      final lockedBefore =
          await AccountingService.getLatestClosingDate(widget.groupId);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _closings = closings;
        _lockedBefore = lockedBefore;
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

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _closeDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _closeDate = DateTime(picked.year, picked.month, picked.day);
        _nameCtrl.text = '${_monthName(picked.month)} ${picked.year}';
      });
      _load();
    }
  }

  Future<void> _close() async {
    if (_lockedBefore != null &&
        !_closeDate.isAfter(DateTime(
            _lockedBefore!.year, _lockedBefore!.month, _lockedBefore!.day))) {
      showAppSnackBar(
          context, tr('تاريخ الإقفال يجب أن يكون بعد آخر إقفال.'), error: true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          const Icon(Icons.lock_rounded, color: Color(0xFFDC2626)),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('تأكيد إقفال الفترة'))),
        ]),
        content: Text(
          '${tr('سيتم إنشاء قيد إقفال يقفل حسابات الإيرادات والمصروفات وترحيل الصافي إلى الأرباح المحتجزة، ثم يُمنع أي تقييد قبل')} ${formatDateDisplay(_closeDate)}.\n\n${tr('لا يمكن التراجع بسهولة عن هذه الخطوة — يُنصح بأخذ نسخة احتياطية أولاً.')}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('إلغاء'))),
          FilledButton.icon(
            onPressed: () => Navigator.pop(d, true),
            icon: const Icon(Icons.lock_rounded, size: 18),
            label: Text(tr('إقفال الآن')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _closing = true);
    final user = FirebaseAuth.instance.currentUser;
    try {
      final result = await PaymentService.closePeriod(
        widget.groupId,
        periodName: _nameCtrl.text.trim().isEmpty
            ? '${_monthName(_closeDate.month)} ${_closeDate.year}'
            : _nameCtrl.text.trim(),
        closeDate: _closeDate,
        closedByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      setState(() => _closing = false);
      showAppSnackBar(
        context,
        '${tr('تم إقفال الفترة.')} ${tr('صافي الربح')}: ${(result['netIncome'] as double).toStringAsFixed(2)}',
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _closing = false);
      showAppSnackBar(context, '${tr('تعذر الإقفال:')} $e', error: true);
    }
  }

  /// [إصلاح P1-6 + P0 — مراجعة ثانية] عكس إقفال: حوار سبب إلزامي ثم
  /// تنفيذ معكوس عبر PaymentService.reverseClosing — يُنشأ قيد عكسي
  /// موثق لقيد الإقفال ويبقى سجل الإقفال دائماً بحالة معكوسة
  /// (لا حذف لقيد ولا لسجل — التاريخ المالي دائم).
  Future<void> _reverseClosing(PeriodCloseModel closing) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          const Icon(Icons.lock_open_rounded, color: Color(0xFFDC2626)),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('عكس إقفال الفترة'))),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trParams('سيُنشأ قيد عكسي موثق لقيد إقفال الفترة "{p1}" فتعود الإيرادات والمصروفات لأرصدتها، وتُفتح الفترة للتقييد من جديد. يبقى سجل الإقفال دائماً بحالة "معكوس" لأغراض التدقيق.',
                  {'p1': closing.periodName}),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 6),
            Text(
              tr('تُوثّق العملية كاملة في سجل التدقيق — لا حذف لأي قيد.'),
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: tr('سبب عكس الإقفال (إلزامي)'),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('تراجع'))),
          FilledButton.icon(
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(d).showSnackBar(SnackBar(
                    content:
                        Text(tr('يرجى إدخال السبب ليُسجَّل في سجل التدقيق.'))));
                return;
              }
              Navigator.pop(d, true);
            },
            icon: const Icon(Icons.lock_open_rounded, size: 18),
            label: Text(tr('عكس الإقفال بقيد عكسي')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || !mounted) return;

    final user = FirebaseAuth.instance.currentUser;
    try {
      await PaymentService.reverseClosing(
        widget.groupId,
        closingId: closing.id,
        reason: reason,
        reversedByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      showAppSnackBar(
          context, tr('تم عكس الإقفال بقيد عكسي موثق وإعادة فتح الفترة.'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, '${tr('تعذر عكس الإقفال:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('إقفال الفترات المالية')),
        backgroundColor: const Color(0xFF1D4ED8),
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
                      const Icon(Icons.error_outline_rounded,
                          size: 60, color: Color(0xFFDC2626)),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: _load, child: Text(tr('إعادة المحاولة'))),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // تحذير الفترة المقفلة
                      if (_lockedBefore != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEA580C).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFEA580C)
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.lock_clock_rounded,
                                  color: Color(0xFFEA580C)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${tr('الفترات مقفلة حتى')}: ${formatDateDisplay(_lockedBefore!)} — ${tr('لا يمكن إضافة قيود قبل هذا التاريخ')}',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      // معاينة الإقفال
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('إقفال حتى تاريخ'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 10),
                              InkWell(
                                onTap: _pickDate,
                                borderRadius: BorderRadius.circular(12),
                                child: InputDecorator(
                                  decoration: InputDecoration(
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    suffixIcon: const Icon(
                                        Icons.calendar_month_rounded,
                                        size: 20),
                                  ),
                                  child:
                                      Text(formatDateDisplay(_closeDate)),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _nameCtrl,
                                decoration: InputDecoration(
                                  labelText: tr('اسم الفترة'),
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_preview != null) ...[
                        Row(
                          children: [
                            Expanded(
                              child: InfoTile(
                                label: tr('إجمالي الإيرادات'),
                                value: (_preview!['totalRevenues'] as double)
                                    .toStringAsFixed(2),
                                color: const Color(0xFF10B981),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InfoTile(
                                label: tr('إجمالي المصروفات'),
                                value: (_preview!['totalExpenses'] as double)
                                    .toStringAsFixed(2),
                                color: const Color(0xFFEF4444),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        InfoTile(
                          label: tr('صافي الربح (الخسارة)'),
                          value: (_preview!['netIncome'] as double)
                              .toStringAsFixed(2),
                          color:
                              (_preview!['netIncome'] as double) >= 0
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFDC2626),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${tr('عدد القيود المشمولة')}: ${_preview!['entriesIncluded']}',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey[500]),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _closing ? null : _close,
                        icon: _closing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.lock_rounded, size: 20),
                        label: Text(tr('إقفال الفترة وترحيل الأرباح')),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1D4ED8),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                      const SizedBox(height: 22),
                      // سجل الإقفالات
                      if (_closings.isNotEmpty) ...[
                        Text(tr('سجل الإقفالات السابقة'),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 10),
                        for (final c in _closings)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey[200]!),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  c.isReversed
                                      ? Icons.lock_open_rounded
                                      : c.isProfit
                                          ? Icons.trending_up_rounded
                                          : Icons.trending_down_rounded,
                                  color: c.isReversed
                                      ? Colors.grey
                                      : c.isProfit
                                          ? const Color(0xFF059669)
                                          : const Color(0xFFDC2626),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${c.periodName} • ${formatDateDisplay(c.closeDate)}'
                                        '${c.isReversed ? ' • ${tr('معكوس')}' : ''}',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: c.isReversed
                                                ? Colors.grey
                                                : null,
                                            decoration: c.isReversed
                                                ? TextDecoration.lineThrough
                                                : null),
                                      ),
                                      Text(
                                        c.isReversed
                                            ? '${tr('سبب العكس')}: ${c.reversalReason}'
                                            : '${tr('إيرادات')}: ${c.totalRevenues.toStringAsFixed(2)} • ${tr('مصروفات')}: ${c.totalExpenses.toStringAsFixed(2)} • ${tr('قيود')}: ${c.entriesIncluded}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey[500]),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  c.netIncome.toStringAsFixed(2),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: c.isReversed
                                        ? Colors.grey
                                        : c.isProfit
                                            ? const Color(0xFF059669)
                                            : const Color(0xFFDC2626),
                                  ),
                                ),
                                // [إصلاح P1-6 + P0] زر عكس الإقفال —
                                // متاح فقط لمن يملك صلاحية "الإقفال
                                // والاستعادة"، ولا يظهر للإقفالات المعكوسة
                                if (!c.isReversed)
                                  FutureBuilder<bool>(
                                    future: AccountingPermissions.hasPermission(
                                        widget.groupId,
                                        AccountingPermissions.kCloseAndRestore),
                                    builder: (context, snap) {
                                      if (snap.data != true) {
                                        return const SizedBox.shrink();
                                      }
                                      return IconButton(
                                        icon: const Icon(
                                            Icons.lock_open_rounded,
                                            size: 20,
                                            color: Color(0xFFDC2626)),
                                        tooltip: tr('عكس الإقفال'),
                                        onPressed: () => _reverseClosing(c),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
    );
  }
}
