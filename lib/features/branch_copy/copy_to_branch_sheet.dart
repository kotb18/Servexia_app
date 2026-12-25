import 'package:flutter/material.dart';

import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/features/branch_copy/branch_copy_service.dart';

export 'package:maintenance/features/branch_copy/branch_copy_service.dart';

/// تدفق نسخ البيانات إلى فرع آخر مملوك للمستخدم:
/// اختيار الفرع ← تأكيد ← تنفيذ مع شريط تقدم ← عرض النتيجة.
class CopyToBranchFlow {
  /// بدء عملية النسخ من داخل أي شاشة.
  ///
  /// [type] نوع البيانات المراد نسخها.
  /// [ids] معرّفات العناصر المحددة، أو null لنسخ الكل.
  /// [itemLabel] وصف العنصر/العناصر يظهر في رسالة التأكيد.
  static Future<void> start({
    required BuildContext context,
    required String sourceGroupId,
    required BranchCopyType type,
    List<String>? ids,
    String? itemLabel,
  }) async {
    final service = BranchCopyService();

    // ═══ 0) نسخ صنف مخزني مفرد: تعديل الكمية واسم المخزن أولاً ═══
    double? quantityOverride;
    String? locationOverride;

    final bool isSingleInventoryItem =
        type == BranchCopyType.inventoryItems &&
            ids != null &&
            ids.length == 1;

    if (isSingleInventoryItem) {
      final item = await service.getInventoryItem(
        sourceGroupId,
        ids.first,
      );
      if (!context.mounted) return;

      if (item == null) {
        await showDialog(
          context: context,
          builder: (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.error_outline, color: Colors.red.shade700),
                const SizedBox(width: 8),
                Expanded(child: Text(tr('تعذر العثور على الصنف'))),
              ],
            ),
            content: Text(
              tr('الصنف غير موجود أو تم حذفه من المخزن. حدّث الصفحة وحاول مرة أخرى.'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(tr('حسناً')),
              ),
            ],
          ),
        );
        return;
      }

      final options = await _showSingleItemOptions(
        context: context,
        itemName: item['name'].toString(),
        unit: item['unit'].toString(),
        currentQuantity: (item['quantity'] as num?)?.toDouble() ?? 0,
        currentLocation: item['location'].toString(),
      );
      if (options == null || !context.mounted) return; // أُلغيت العملية

      quantityOverride = options['quantity'] as double?;
      locationOverride = options['location'] as String?;
    }

    // ═══ 1) تحميل الفروع المملوكة للمستخدم ═══
    final loadingFuture = showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(child: Text(tr('جارٍ البحث عن فروعك الأخرى...'))),
            ],
          ),
        ),
      ),
    );

    final branches = await service.getOwnedBranches(sourceGroupId);
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    await loadingFuture;
    if (!context.mounted) return;

    // ═══ 2) لا توجد فروع أخرى ═══
    if (branches.isEmpty) {
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.info_outline, color: Colors.orange.shade700),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('لا توجد فروع أخرى'))),
            ],
          ),
          content: Text(tr(
            'لا تمتلك أي فرع آخر يمكن النسخ إليه.\nأنشئ فرعاً جديداً من الصفحة الرئيسية أولاً ثم عد لعملية النسخ.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('حسناً')),
            ),
          ],
        ),
      );
      return;
    }

    // ═══ 3) اختيار الفرع الهدف ═══
    final target = await _pickTargetBranch(
      context: context,
      branches: branches,
      itemLabel: itemLabel ?? _typeLabel(type),
    );
    if (target == null || !context.mounted) return;

    // ═══ 4) تأكيد العملية ═══
    final confirmed = await _confirmCopy(
      context: context,
      type: type,
      targetBranchName: target['name'].toString(),
      itemLabel: itemLabel ?? _typeLabel(type),
      ids: ids,
      quantityOverride: quantityOverride,
      locationOverride: locationOverride,
    );
    if (confirmed != true || !context.mounted) return;

    // ═══ 5) تنفيذ النسخ مع شريط تقدم ═══
    final progress = ValueNotifier<double>(0);
    final statusText = ValueNotifier<String>(tr('جارٍ تجهيز عملية النسخ...'));

    final resultFuture = service.copyByType(
      type: type,
      sourceGroupId: sourceGroupId,
      targetGroupId: target['groupId'].toString(),
      ids: ids,
      quantityOverride: quantityOverride,
      locationOverride: locationOverride,
      onProgress: (done, total) {
        progress.value = total <= 0 ? 1 : done / total;
        statusText.value = trParams(
          'جارٍ النسخ... ({done} من {total})',
          {'done': '$done', 'total': '$total'},
        );
      },
    );

    final loadingDialogFuture = showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: ValueListenableBuilder<String>(
            valueListenable: statusText,
            builder: (_, text, __) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                Text(text, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ValueListenableBuilder<double>(
                  valueListenable: progress,
                  builder: (_, value, __) => ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: value <= 0 ? null : value,
                      minHeight: 8,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final result = await resultFuture;
    Navigator.of(context, rootNavigator: true).pop(); // إغلاق نافذة التقدم
    await loadingDialogFuture;
    if (!context.mounted) return;

    // ═══ 6) عرض النتيجة ═══
    await _showResult(
      context: context,
      type: type,
      result: result,
      targetBranchName: target['name'].toString(),
    );
  }

  /// شاشة اختيار الفرع الهدف (بحث + قائمة)
  static Future<Map<String, dynamic>?> _pickTargetBranch({
    required BuildContext context,
    required List<Map<String, dynamic>> branches,
    required String itemLabel,
  }) {
    final searchController = TextEditingController();

    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            var filtered = branches;
            final query = searchController.text.trim();
            if (query.isNotEmpty) {
              filtered = branches
                  .where(
                    (b) =>
                        b['name'].toString().contains(query) ||
                        b['area'].toString().contains(query),
                  )
                  .toList();
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.copy_rounded, color: Colors.blue.shade700),
                      const SizedBox(width: 8),
                      Text(
                        tr('نسخ إلى فرع آخر'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    trParams(
                      'اختر الفرع الذي تريد نسخ "{label}" إليه',
                      {'label': itemLabel},
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // حقل البحث
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: searchController,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: tr('ابحث باسم الفرع أو المنطقة...'),
                        prefixIcon: const Icon(Icons.search),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        tr('لا توجد نتائج مطابقة للبحث.'),
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(sheetContext).size.height *
                            0.45,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (sheetContext, index) {
                          final branch = filtered[index];
                          return _BranchCard(
                            branch: branch,
                            onTap: () => Navigator.of(sheetContext).pop(branch),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// نافذة خيارات نسخ صنف مفرد: تعديل الكمية واسم المخزن قبل اختيار الفرع.
  /// تُعرض قبل أي خطوة أخرى في عملية النسخ، وتُرجع null عند الإلغاء.
  static Future<Map<String, dynamic>?> _showSingleItemOptions({
    required BuildContext context,
    required String itemName,
    required String unit,
    required double currentQuantity,
    required String currentLocation,
  }) {
    final qtyController = TextEditingController(
      text: currentQuantity == currentQuantity.roundToDouble()
          ? currentQuantity.toInt().toString()
          : currentQuantity.toString(),
    );
    final locationController = TextEditingController(
      text: currentLocation,
    );

    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        String? qtyError;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.tune_rounded, color: Colors.blue.shade700),
                const SizedBox(width: 8),
                Expanded(child: Text(tr('خيارات نسخ الصنف'))),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    trParams('الصنف: {label}', {'label': itemName}),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: qtyController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: tr('الكمية المنسوخة للفرع الجديد'),
                      hintText: tr('أدخل الكمية'),
                      prefixIcon: const Icon(Icons.numbers_rounded),
                      suffixText: unit.isNotEmpty ? unit : null,
                      errorText: qtyError,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: locationController,
                    decoration: InputDecoration(
                      labelText: tr('اسم المخزن / الموقع في الفرع الجديد'),
                      hintText: tr('مثال: المستودع الرئيسي'),
                      prefixIcon: const Icon(Icons.warehouse_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'يمكنك تعديل الكمية واسم المخزن قبل النسخ، أو تركهما كما في الفرع المصدر.',
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade600,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, null),
                child: Text(tr('إلغاء')),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  final qty = double.tryParse(
                    qtyController.text.trim().replaceAll(',', '.'),
                  );
                  if (qty == null) {
                    setDialogState(
                        () => qtyError = tr('أدخل كمية رقمية صحيحة'));
                    return;
                  }
                  if (qty < 0) {
                    setDialogState(
                        () => qtyError = tr('الكمية لا يمكن أن تكون سالبة'));
                    return;
                  }
                  final loc = locationController.text.trim();
                  Navigator.pop(dialogContext, {
                    'quantity': qty,
                    'location': loc.isNotEmpty ? loc : currentLocation,
                  });
                },
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(tr('متابعة')),
              ),
            ],
          ),
        );
      },
    );
  }

  /// تنسيق الكمية للعرض (بدون أصفار زائدة وبدون أي عملة)
  static String _formatQty(double? qty) {
    if (qty == null) return tr('كما في الفرع المصدر');
    return qty == qty.roundToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
  }

  /// رسالة التأكيد قبل التنفيذ
  static Future<bool?> _confirmCopy({
    required BuildContext context,
    required BranchCopyType type,
    required String targetBranchName,
    required String itemLabel,
    List<String>? ids,
    double? quantityOverride,
    String? locationOverride,
  }) {
    final bool isSingleInventoryItem =
        type == BranchCopyType.inventoryItems &&
            ids != null &&
            ids.length == 1;
    final bool isAllInventoryItems =
        type == BranchCopyType.inventoryItems && ids == null;

    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Icon(Icons.help_outline, color: Colors.blue.shade700),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('تأكيد النسخ'))),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  text: trParams(
                    'سيتم نسخ {label} إلى فرع {branch}.',
                    {'label': itemLabel, 'branch': targetBranchName},
                  ),
                ),
              ),
              // نسخ صنف مفرد: عرض الكمية والمخزن المعتمدين بعد التعديل
              if (isSingleInventoryItem) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.blue.shade100),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.numbers_rounded,
                              size: 15, color: Colors.blue.shade800),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              trParams('الكمية المنسوخة: {qty}', {
                                'qty': _formatQty(quantityOverride),
                              }),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warehouse_rounded,
                              size: 15, color: Colors.blue.shade800),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              trParams('المخزن في الفرع الجديد: {loc}', {
                                'loc': (locationOverride ?? '').trim().isNotEmpty
                                    ? locationOverride!.trim()
                                    : tr('كما في الفرع المصدر'),
                              }),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              // نسخ كل الأصناف: تنبيه بأن الأصناف تُنسخ بنفس الكميات والمواقع
              if (isAllInventoryItems) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline,
                          size: 16, color: Colors.orange.shade800),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(
                            'تنبيه: ستُنسخ جميع الأصناف بنفس الكميات وبنفس المواقع (المخازن) كما هي في الفرع المصدر.',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade900,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _confirmHint(type),
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.grey.shade700,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(tr('نسخ')),
          ),
        ],
      ),
    );
  }

  /// عرض نتيجة العملية
  static Future<void> _showResult({
    required BuildContext context,
    required BranchCopyType type,
    required BranchCopyResult result,
    required String targetBranchName,
  }) async {
    final bool fullSuccess =
        result.copied > 0 && result.failed == 0 && result.skipped == 0;
    final bool nothingCopied = result.copied == 0;

    final Color color = nothingCopied
        ? Colors.red.shade700
        : (fullSuccess ? Colors.green.shade700 : Colors.orange.shade800);
    final IconData icon = nothingCopied
        ? Icons.error_outline
        : (fullSuccess ? Icons.check_circle_outline : Icons.warning_amber);

    final buffer = StringBuffer();
    buffer.write(
      trParams(
        'تم نسخ {copied} من أصل {total}.',
        {'copied': '${result.copied}', 'total': '${result.total}'},
      ),
    );
    if (result.skipped > 0) {
      buffer.write(
        ' ${trParams('تم تخطي {skipped}.', {'skipped': '${result.skipped}'})}',
      );
    }
    if (result.failed > 0) {
      buffer.write(
        ' ${trParams('فشل {failed}.', {'failed': '${result.failed}'})}',
      );
    }

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                nothingCopied
                    ? tr('لم تكتمل عملية النسخ')
                    : fullSuccess
                        ? tr('تم النسخ بنجاح')
                        : tr('اكتملت العملية جزئياً'),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(buffer.toString()),
              if (result.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...result.notes.take(6).map(
                      (note) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 14,
                              color: Colors.grey.shade600,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                note,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: Text(tr('حسناً')),
          ),
        ],
      ),
    );
  }

  /// التسمية لنوع البيانات (تُترجم حسب لغة الواجهة)
  static String _typeLabel(BranchCopyType type) {
    switch (type) {
      case BranchCopyType.inventoryItems:
        return tr('الأصناف المخزنية');
      case BranchCopyType.assets:
        return tr('الأصول والمعدات');
      case BranchCopyType.tasks:
        return tr('المهام');
      case BranchCopyType.members:
        return tr('الأعضاء');
      case BranchCopyType.customersSuppliers:
        return tr('العملاء والموردين');
      case BranchCopyType.invoices:
        return tr('الفواتير');
    }
  }

  /// تفاصيل ما سيحدث عند النسخ حسب النوع
  static String _confirmHint(BranchCopyType type) {
    switch (type) {
      case BranchCopyType.inventoryItems:
        return tr('• تُنسخ بيانات الصنف كاملة (الاسم، الكمية، السعر، التكلفة، الوحدة، الموقع).\n• يُنشأ حركة إدخال افتتاحية لكل صنف منسوخ، ولا يُنسخ سجل الحركات السابق.\n• إذا كان كود الصنف مستخدماً في الفرع الهدف يُولَّد كود جديد تلقائياً.');
      case BranchCopyType.assets:
        return tr('• تُنسخ بيانات الأصل كاملة (الموقع، المكان، الاسم، الموديل).\n• لا يُنسخ سجل أعمال الصيانة السابق لأنه تاريخ يخص الفرع المصدر.\n• إذا كان رقم الأصل مستخدماً في الفرع الهدف يُولَّد رقم جديد تلقائياً.');
      case BranchCopyType.tasks:
        return tr('• تُنسخ المهمة كمهمة جديدة بحالة "قيد التنفيذ" في الفرع الهدف.\n• تُنسخ الأصول المرتبطة بالمهمة تلقائياً إن لم تكن موجودة في الفرع الهدف.\n• تُربط المهمة بالأعضاء الموجودين في الفرع الهدف فقط، ولا يُنسخ سجل التعليقات السابق.');
      case BranchCopyType.members:
        return tr('• يُضاف العضو إلى الفرع الهدف كعضو معتمد مباشرة.\n• تُنسخ صورته وبصمة وجهه وصلاحياته إن وُجدت.\n• لا يُنسخ سجل الحضور والانصراف السابق، ومن يوجد مسبقاً في الفرع الهدف يتم تخطيه.');
      case BranchCopyType.customersSuppliers:
        return tr('• تُنسخ بيانات جهة التعامل كاملة (الاسم، الهاتف، العنوان، النوع، الملاحظات).\n• من يوجد مسبقاً في الفرع الهدف بنفس الاسم والهاتف يُتخطى دون تكرار.\n• فواتير كل جهة تبقى في الفرع المصدر؛ استخدم نسخ الفواتير لنقل سجلاتها.');
      case BranchCopyType.invoices:
        return tr('• تُنسخ الفاتورة ببياناتها الكاملة (الأصناف، الإجماليات، طريقة الدفع، الأقساط).\n• يُولَّد رقم فاتورة جديد من تسلسل الفرع الهدف، ويُحتفظ بالتاريخ التجاري الأصلي.\n• يُعاد ربط العميل/المورد تلقائياً (يُنسخ إن لم يكن موجوداً)، ولا تُنفَّذ حركات مخزنية.\n• فواتير المرتجع لا تُنسخ لأنها مرتبطة بفواتيرها الأصلية في الفرع المصدر.');
    }
  }
}

/// بطاقة فرع داخل قائمة اختيار الفرع الهدف
class _BranchCard extends StatelessWidget {
  final Map<String, dynamic> branch;
  final VoidCallback onTap;

  const _BranchCard({required this.branch, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = branch['name'].toString();
    final area = branch['area'].toString();
    final purpose = branch['purpose'].toString();
    final membersCount = (branch['membersCount'] as num?)?.toInt() ?? 0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.blue.shade50.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.blue.shade100),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.blue.shade700,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.store_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (area.isNotEmpty || purpose.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (area.isNotEmpty) area,
                        if (purpose.isNotEmpty) purpose,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.group_rounded,
                    size: 13,
                    color: Colors.green.shade800,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$membersCount',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green.shade900,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_left_rounded,
              color: Colors.blue.shade700,
            ),
          ],
        ),
      ),
    );
  }
}
