import 'package:flutter/material.dart';
import 'package:maintenance/features/accounts/payment_widgets.dart';

import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة الصيانة المحاسبية (فحص وإصلاح القيود المفقودة):
/// تفحص فواتير المجموعة مقابل القيود التلقائية وتُظهر الفواتير
/// المحفوظة بلا قيد محاسبي (نتيجة فشل الترحيل وقت الحفظ مثلاً)،
/// كما تفحص أعمال الصيانة ذات التكلفة وتربطها بالنظام المحاسبي،
/// وتتيح إعادة معالجتها بضغطة واحدة مع تكلفة البضاعة المباعة.
class MaintenanceScreen extends StatefulWidget {
  final String groupId;

  const MaintenanceScreen({super.key, required this.groupId});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  bool _scanning = false;
  bool _repairing = false;
  String? _error;
  bool? _scanned;
  List<Map<String, dynamic>> _missing = [];
  List<Map<String, dynamic>> _missingWorks = [];
  int? _repairedCount;

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
      _repairedCount = null;
    });
    try {
      final results = await Future.wait([
        AccountingService.findInvoicesMissingEntries(widget.groupId),
        AccountingService.findMaintenanceWorksMissingEntries(widget.groupId),
      ]);
      if (!mounted) return;
      setState(() {
        _missing = results[0] as List<Map<String, dynamic>>;
        _missingWorks = results[1] as List<Map<String, dynamic>>;
        _scanned = true;
        _scanning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _scanning = false;
      });
    }
  }

  Future<void> _repair() async {
    setState(() => _repairing = true);
    try {
      final invoiceCount =
          await AccountingService.reprocessMissingEntries(widget.groupId);
      final maintenanceCount = await AccountingService
          .reprocessMissingMaintenanceEntries(widget.groupId);
      final count = invoiceCount + maintenanceCount;
      if (!mounted) return;
      setState(() {
        _repairedCount = count;
        _repairing = false;
      });
      showAppSnackBar(
        context,
        count > 0
            ? trParams('تم إنشاء {n} قيداً مفقوداً بنجاح.', {'n': '$count'})
            : tr('لا توجد قيود مفقودة — كل الفواتير مرحّلة.'),
      );
      await _scan();
    } catch (e) {
      if (!mounted) return;
      setState(() => _repairing = false);
      showAppSnackBar(context, '${tr('تعذر الإصلاح:')} $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allFixed =
        _missing.isEmpty && _missingWorks.isEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(tr('فحص وإصلاح القيود')),
        backgroundColor: const Color(0xFFEA580C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _scanning ? null : _scan,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('إعادة الفحص'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // شرح
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEA580C).withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFEA580C).withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.health_and_safety_rounded,
                          color: Color(0xFFEA580C)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('لماذا هذه الأداة؟'),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('ترحيل الفاتورة قد يفشل أحياناً (انقطاع شبكة مثلاً) دون أن يفشل حفظ الفاتورة نفسها، فتبقى فاتورة بلا قيد محاسبي. تفحص هذه الأداة كل الفواتير وأعمال الصيانة ذات التكلفة وتُعيد إنشاء أي قيد مفقود مع تكلفة البضاعة المباعة، وتربط تكلفة الصيانة بحساب مصروفات الصيانة.'),
                    style: TextStyle(fontSize: 12.5, color: Colors.grey[700]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // زر الفحص
            FilledButton.icon(
              onPressed: _scanning ? null : _scan,
              icon: _scanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.search_rounded, size: 20),
              label: Text(tr('فحص الفواتير غير المرحّلة')),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEA580C),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_error!,
                    style: const TextStyle(color: Color(0xFFDC2626))),
              ),
            // النتائج
            if (_scanned == true && _error == null) ...[
              if (allFixed)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.verified_rounded,
                          color: Color(0xFF10B981), size: 40),
                      const SizedBox(height: 8),
                      Text(
                        tr('كل الفواتير مرحّلة — لا توجد قيود مفقودة.'),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF10B981)),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              else ...[
                // ── فواتير بلا قيد ──
                if (_missing.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626).withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: Color(0xFFDC2626)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            trParams('يوجد {n} فاتورة محفوظة بدون قيد محاسبي.',
                                {'n': '${_missing.length}'}),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ..._missing.take(30).map(
                        (m) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey[200]!),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '${m['type']}',
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${m['invoiceNumber']}',
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                (m['total'] as double? ?? 0).toStringAsFixed(2),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFDC2626)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  if (_missing.length > 30)
                    Text(
                      trParams('و{n} فاتورة أخرى...', {
                        'n': '${_missing.length - 30}'
                      }),
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  const SizedBox(height: 14),
                ],
                // ── أعمال صيانة بلا قيد ──
                if (_missingWorks.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEA580C).withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.build_circle_outlined,
                            color: Color(0xFFEA580C)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            trParams(
                                'يوجد {n} عمل صيانة بتكلفة بدون قيد محاسبي.',
                                {'n': '${_missingWorks.length}'}),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ..._missingWorks.take(30).map(
                        (m) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey[200]!),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.build_rounded,
                                  size: 14, color: Color(0xFFEA580C)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${m['title']} — ${m['assetName']}',
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                (m['total'] as double? ?? 0).toStringAsFixed(2),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFEA580C)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  if (_missingWorks.length > 30)
                    Text(
                      trParams('و{n} عمل صيانة آخر...', {
                        'n': '${_missingWorks.length - 30}'
                      }),
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  const SizedBox(height: 14),
                ],
                FilledButton.icon(
                  onPressed: _repairing ? null : _repair,
                  icon: _repairing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.build_rounded, size: 20),
                  label: Text(tr('إعادة معالجة القيود المفقودة')),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
              if (_repairedCount != null && _repairedCount! > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    trParams('آخر إصلاح: أُنشئ {n} قيداً.',
                        {'n': '$_repairedCount'}),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.green[700],
                        fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
