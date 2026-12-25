import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_pagination/firebase_pagination.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/accounts_dashboard_page.dart';
import 'package:maintenance/features/accounts/payment_models.dart';
import 'package:maintenance/features/accounts/payment_service.dart';
import 'package:maintenance/features/branch_copy/copy_to_branch_sheet.dart';
import 'package:maintenance/features/invoices/invoice_page.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/models/shared_models.dart';
import 'package:maintenance/core/services/data_service.dart';
import 'package:maintenance/core/utils/app_logger.dart';

// [L2 — تقرير المراجعة الشاملة] التقسيم إلى
// ملفات part داخل نفس المكتبة — بلا أي تغيير سلوكي:
part 'my_invoices_screen_part1.dart';
part 'my_invoices_screen_part2.dart';

class MyInvoicesPage extends StatefulWidget {
  final String groupId;
  final bool isSelectionMode;
  final Function(Invoice)? onInvoiceSelected;
  final String customerId;
  final String customerName;
  final String screenroute = '/myInvoices';
  final bool isFromCustomerScreen;

  const MyInvoicesPage({
    super.key,
    required this.groupId,
    required this.isSelectionMode,
    this.onInvoiceSelected,
    required this.customerId,
    required this.customerName,
    required this.isFromCustomerScreen,
  });

  @override
  State<MyInvoicesPage> createState() => _MyInvoicesPageState();
}

class _MyInvoicesPageState extends State<MyInvoicesPage> {
  final InvoiceService _invoiceService = InvoiceService();

  // الفلاتر
  String _selectedType = 'الكل';
  String _searchQuery = '';
  List<Invoice>? _searchableInvoices;
  bool _isLoadingSearch = false;
  String? _searchError;
  DateTime? _startDate;
  DateTime? _endDate;
  String _selectedPaymentMethod = 'الكل';
  String _selectedInstallmentStatus = 'الكل';

  /// هل يمكن نسخ بيانات هذا الفرع إلى فروع أخرى؟ (مالك الفرع فقط)
  bool _canCopyToBranch = false;

  /// بناء الـ Query ديناميكياً
  Query<Map<String, dynamic>> get _invoicesQuery {
    return _invoiceService.getInvoicesQuery(
      widget.groupId,
      customerId: widget.isFromCustomerScreen ? widget.customerId : null,
      type: _selectedType == 'الكل' ? null : _selectedType,
      paymentMethod: _selectedPaymentMethod,
      installmentStatus: _selectedInstallmentStatus,
      fromDate: _startDate,
      toDate: _endDate,
      searchText: _searchQuery.isEmpty ? null : _searchQuery,
      excludeReturns: widget.isSelectionMode,
      excludeMaintenance: widget.isSelectionMode,
      excludeQuotes: widget.isSelectionMode,
    );
  }

  /// مفتاح فريد يتغير مع كل فلتر لإعادة بناء الـ Pagination
  String get _filterKey {
    return '${widget.groupId}_'
        '${widget.customerId}_'
        '${widget.isSelectionMode}_'
        '${_selectedType}_' // ✅ صح: ${_selectedType}_
        '${_searchQuery}_'
        '${_selectedPaymentMethod}_'
        '${_selectedInstallmentStatus}_'
        '${_startDate?.millisecondsSinceEpoch}_'
        '${_endDate?.millisecondsSinceEpoch}';
  }

  @override
  void initState() {
    super.initState();
    // هل المستخدم الحالي مالك هذا الفرع؟ (لتمكين النسخ إلى فروعه الأخرى)
    BranchCopyService().isBranchOwner(widget.groupId).then((isOwner) {
      if (mounted) setState(() => _canCopyToBranch = isOwner);
    });
  }

  void _editInvoice(Invoice invoice) async {
    if (widget.onInvoiceSelected != null) {
      widget.onInvoiceSelected!(invoice);
      if (!mounted) return;
      Navigator.pop(context, ModalRoute.withName(InvoicePage.screenroute));
    } else {
      if (!mounted) return;
      Navigator.pop(context, {'invoice': invoice, 'isEditMode': true});
    }
  }

  /// [إصلاح P0-2 في الواجهة] حذف/إلغاء فاتورة بالمسار الصحيح:
  ///  - الفاتورة المرحّلة إلى النظام المحاسبي → إلغاء بقيد عكسي
  ///    (مطلوب إدخال سبب يُسجَّل في سجل التدقيق).
  ///  - الفاتورة غير المرحّلة (عرض سعر/صفرية) → حذف مباشر آمن.
  Future<void> _deleteInvoice(Invoice invoice) async {
    final id = invoice.id;
    if (id == null || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('لا يمكن حذف فاتورة بدون معرف.'))),
      );
      return;
    }

    // هل الفاتورة مرحّلة إلى النظام المحاسبي؟
    bool posted = false;
    try {
      posted = await AccountingService.isInitializedSafe(widget.groupId) &&
          await AccountingService.entriesRef(widget.groupId)
              .doc('auto_$id')
              .get()
              .then((d) => d.exists);
    } catch (_) {
      posted = false;
    }

    if (posted) {
      await _confirmCancelInvoice(invoice, id);
    } else {
      await _confirmDeleteUnpostedInvoice(invoice, id);
    }
  }

  /// تأكيد حذف فاتورة غير مرحّلة (عرض سعر أو فاتورة صفرية)
  Future<void> _confirmDeleteUnpostedInvoice(Invoice invoice, String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('تأكيد الحذف')),
        content: Text(
          trParams('هل أنت متأكد أنك تريد حذف الفاتورة رقم {p1}؟', {
            'p1': invoice.invoiceNumber,
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(tr('حذف الفاتورة')),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runInvoiceAction(
      message: tr('جارٍ حذف الفاتورة...'),
      successMessage: tr('تم حذف الفاتورة بنجاح.'),
      failurePrefix: tr('فشل حذف الفاتورة'),
      action: () => _invoiceService.deleteInvoice(widget.groupId, id),
    );
  }

  /// [إصلاح P0-2] تأكيد إلغاء فاتورة مرحّلة بقيد عكسي مع سبب إلزامي
  Future<void> _confirmCancelInvoice(Invoice invoice, String id) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          const Icon(Icons.block_rounded, color: Color(0xFFDC2626)),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('إلغاء فاتورة مرحّلة'))),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trParams(
                  'الفاتورة رقم {p1} مرحّلة في الدفاتر المحاسبية، ولحماية التاريخ المحاسبي والمخزني لن تُحذف.',
                  {'p1': invoice.invoiceNumber}),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              tr('سيتم: إنشاء قيد عكسي كامل، إعادة الكميات للمخزون، وتسجيل السبب في سجل التدقيق.'),
              style: TextStyle(fontSize: 12.5, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: tr('سبب الإلغاء (إلزامي)'),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('تراجع')),
          ),
          FilledButton.icon(
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                      content: Text(
                          tr('يرجى إدخال سبب الإلغاء ليُسجَّل في سجل التدقيق.'))),
                );
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(tr('إلغاء الفاتورة بقيد عكسي')),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB45309),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || !mounted) return;
    await _runInvoiceAction(
      message: tr('جارٍ إلغاء الفاتورة بقيد عكسي...'),
      successMessage: tr('تم إلغاء الفاتورة وترحيل القيد العكسي بنجاح.'),
      failurePrefix: tr('فشل إلغاء الفاتورة'),
      action: () => _invoiceService.cancelInvoice(widget.groupId, id,
          reason: reason),
    );
  }

  /// ينفذ عملية طويلة مع نافذة انتظار غير قابلة للإغلاق ورسائل نتيجة واضحة.
  Future<void> _runInvoiceAction({
    required String message,
    required String successMessage,
    required String failurePrefix,
    required Future<void> Function() action,
  }) async {
    if (!mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Dialog(
          elevation: 4,
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 42,
                  height: 42,
                  child: CircularProgressIndicator(
                    strokeWidth: 3.5,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('يرجى الانتظار وعدم إغلاق الشاشة'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      // يتيح إطارًا للرسم حتى يظهر مؤشر الانتظار قبل بدء تجهيز ملف PDF.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await action();
      if (navigator.mounted && navigator.canPop()) navigator.pop();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMessage),
          backgroundColor: const Color(0xFF15803D),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (navigator.mounted && navigator.canPop()) navigator.pop();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$failurePrefix: $error'),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> showCustomDialog({
    required BuildContext context,
    required String title,
    required String message,
    required Invoice invoice,
    VoidCallback? onConfirm,
  }) async {
    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                if (!mounted) return;
                navigator.pop();
                _printInvoice(invoice, true);
              },
              child: Text(tr('طابعة حرارية')),
            ),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                if (!mounted) return;
                navigator.pop();
                _printInvoice(invoice, false);
              },
              child: Text(tr('طابعة A4')),
            ),
          ],
        );
      },
    );
  }

  Future<void> _printInvoice(Invoice invoice, bool thermalInvoice) async {
    await _runInvoiceAction(
      message: thermalInvoice
          ? tr('جارٍ تجهيز الفاتورة للطابعة الحرارية...')
          : tr('جارٍ تجهيز نسخة A4 للطباعة...'),
      successMessage: tr('تم تجهيز الفاتورة وإرسالها للطباعة.'),
      failurePrefix: tr('تعذرت طباعة الفاتورة'),
      action: () async {
        if (thermalInvoice) {
          final pdfBytes = await ThermalPrinterService.generateThermalPdf(
            invoiceType: invoice.type,
            invoiceNumber: invoice.invoiceNumber,
            invoiceDate: invoice.date,
            clientName: invoice.customerName,
            items: invoice.items.map((item) {
              return {
                'itemId': item.itemId ?? '',
                'name': item.name,
                'quantity': item.quantity,
                'price': item.price,
                'total': item.total,
              };
            }).toList(),
            subtotal: invoice.summary.subTotal,
            discount: invoice.summary.discountValue,
            tax: invoice.summary.taxValue,
            total: invoice.summary.total,
            installmentRate: invoice.installmentRate,
            installmentFee: invoice.installmentFee,
            downPaymentAmount: invoice.downPaymentAmount,
            notes: invoice.notes,
            companyName: invoice.companyName,
            isQuote: invoice.type == 'عرض سعر',
          );
          await ThermalPrinterService.printThermalPdf(pdfBytes);
          await ThermalPrinterService.shareToThermalPrinter(
            pdfBytes,
            'فاتورة_001',
          );
        } else {
          await InvoiceGenerator.generateProfessionalInvoice(
            invoiceType: invoice.type,
            invoiceNumber: invoice.invoiceNumber,
            invoiceDate: invoice.date,
            clientName: invoice.customerName,
            clientAddress: invoice.customerAddress,
            clientPhone: invoice.customerPhone,
            items: invoice.items.map((item) {
              return {
                'itemId': item.itemId ?? '',
                'name': item.name,
                'quantity': item.quantity,
                'price': item.price,
                'total': item.total,
              };
            }).toList(),
            subtotal: invoice.summary.subTotal,
            discount: invoice.summary.discountValue,
            tax: invoice.summary.taxValue,
            total: invoice.summary.total,
            installmentRate: invoice.installmentRate,
            installmentFee: invoice.installmentFee,
            downPaymentAmount: invoice.downPaymentAmount,
            notes: invoice.notes,
            companyName: invoice.companyName,
            companyAddress: invoice.companyAddress,
            companyPhone: invoice.companyPhone,
            companyEmail: invoice.companyEmail,
            companyLogoPath: 'widget.state.companyLogoPath',
            isDue: invoice.paymentMethod == 'آجل',
            isInstallment: invoice.paymentMethod == 'تقسيط',
            dueDates: invoice.installments.map((installment) {
              return {
                'date': installment.date,
                'value': installment.value,
                'status': installment.status,
                'type': installment.type,
              };
            }).toList(),
            showAddress: invoice.showAddress,
            showEmail: invoice.showEmail,
            showDiscount: invoice.showDiscount,
            showLogo: invoice.showLogo,
            showNotes: invoice.showNotes,
            showPhone: invoice.showPhone,
            showTax: invoice.showTax,
            isQuote: invoice.type == 'عرض سعر',
            originalInvoiceNumber: invoice.type == 'مرتجع'
                ? invoice.invoiceNumber
                : null,
          );
        }
      },
    );
  }

  Future<void> _shareInvoicePdf(Invoice invoice) async {
    final thermalInvoice = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('اختيار صيغة PDF')),
        content: Text(tr('اختر تنسيق الفاتورة المراد مشاركتها.')),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.receipt_long_rounded),
            label: Text(tr('حراري')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            icon: const Icon(Icons.description_outlined),
            label: const Text('A4'),
          ),
        ],
      ),
    );
    if (thermalInvoice == null || !mounted) return;

    final safeInvoiceNumber = invoice.invoiceNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );

    await _runInvoiceAction(
      message: thermalInvoice
          ? tr('جارٍ تجهيز PDF الحراري للمشاركة...')
          : tr('جارٍ تجهيز نسخة A4 للمشاركة...'),
      successMessage: tr('تم تجهيز ملف PDF للمشاركة.'),
      failurePrefix: tr('تعذرت مشاركة الفاتورة'),
      action: () async {
        if (thermalInvoice) {
          final pdfBytes = await ThermalPrinterService.generateThermalPdf(
            invoiceType: invoice.type,
            invoiceNumber: invoice.invoiceNumber,
            invoiceDate: invoice.date,
            clientName: invoice.customerName,
            items: invoice.items.map((item) {
              return {
                'itemId': item.itemId ?? '',
                'name': item.name,
                'quantity': item.quantity,
                'price': item.price,
                'total': item.total,
              };
            }).toList(),
            subtotal: invoice.summary.subTotal,
            discount: invoice.summary.discountValue,
            tax: invoice.summary.taxValue,
            total: invoice.summary.total,
            installmentRate: invoice.installmentRate,
            installmentFee: invoice.installmentFee,
            downPaymentAmount: invoice.downPaymentAmount,
            notes: invoice.notes,
            companyName: invoice.companyName,
            isQuote: invoice.type == 'عرض سعر',
          );
          // مشاركة الملف الحراري فقط دون طباعة.
          await Printing.sharePdf(
            bytes: pdfBytes,
            filename: 'invoice_$safeInvoiceNumber.pdf',
          );
        } else {
          // إنشاء A4 بنفس تصميم المولّد الحالي، مع تفعيل المشاركة فقط.
          await InvoiceGenerator.generateProfessionalInvoice(
            invoiceType: invoice.type,
            invoiceNumber: invoice.invoiceNumber,
            invoiceDate: invoice.date,
            clientName: invoice.customerName,
            clientAddress: invoice.customerAddress,
            clientPhone: invoice.customerPhone,
            items: invoice.items.map((item) {
              return {
                'itemId': item.itemId ?? '',
                'name': item.name,
                'quantity': item.quantity,
                'price': item.price,
                'total': item.total,
              };
            }).toList(),
            subtotal: invoice.summary.subTotal,
            discount: invoice.summary.discountValue,
            tax: invoice.summary.taxValue,
            total: invoice.summary.total,
            installmentRate: invoice.installmentRate,
            installmentFee: invoice.installmentFee,
            downPaymentAmount: invoice.downPaymentAmount,
            notes: invoice.notes,
            companyName: invoice.companyName,
            companyAddress: invoice.companyAddress,
            companyPhone: invoice.companyPhone,
            companyEmail: invoice.companyEmail,
            companyLogoPath: 'widget.state.companyLogoPath',
            isDue: invoice.paymentMethod == 'آجل',
            isInstallment: invoice.paymentMethod == 'تقسيط',
            dueDates: invoice.installments.map((installment) {
              return {
                'date': installment.date,
                'value': installment.value,
                'status': installment.status,
                'type': installment.type,
              };
            }).toList(),
            showAddress: invoice.showAddress,
            showEmail: invoice.showEmail,
            showDiscount: invoice.showDiscount,
            showLogo: invoice.showLogo,
            showNotes: invoice.showNotes,
            showPhone: invoice.showPhone,
            showTax: invoice.showTax,
            isQuote: invoice.type == 'عرض سعر',
            originalInvoiceNumber: invoice.type == 'مرتجع'
                ? invoice.invoiceNumber
                : null,
            shareOnly: true,
          );
        }
      },
    );
  }

  void _openInvoiceDetails(Invoice invoice) {
    if (widget.isSelectionMode) {
      Navigator.pop(context, invoice);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            InvoiceDetailPage(invoice: invoice, groupId: widget.groupId),
      ),
    );
  }

  void _openFilterPanel() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => FilterPanel(
        selectedType: _selectedType,
        selectedPaymentMethod: _selectedPaymentMethod,
        selectedInstallmentStatus: _selectedInstallmentStatus,
        startDate: _startDate,
        endDate: _endDate,
        onApply: (type, paymentMethod, installmentStatus, start, end) {
          setState(() {
            _selectedType = type;
            _selectedPaymentMethod = paymentMethod;
            _selectedInstallmentStatus = installmentStatus;
            _startDate = start;
            _endDate = end;
          });
          Navigator.pop(context);
        },
        onReset: () {
          setState(() {
            _selectedType = 'الكل';
            _selectedPaymentMethod = 'الكل';
            _selectedInstallmentStatus = 'الكل';
            _startDate = null;
            _endDate = null;
          });
          Navigator.pop(context);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: !widget.isFromCustomerScreen
            ? const Color(0xFF1E3A8A)
            : Colors.green,
        title: Text(
          (!widget.isSelectionMode && !widget.isFromCustomerScreen)
              ? tr('فواتيري')
              : (widget.isSelectionMode && !widget.isFromCustomerScreen)
              ? tr('اختر فاتورة للإرتجاع')
              : (!widget.isSelectionMode && widget.isFromCustomerScreen)
              ? trParams('فواتير: {name}', {'name': widget.customerName})
              : '',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        actions: [
          // نسخ كل الفواتير إلى فرع آخر (لمالك الفرع فقط)
          if (_canCopyToBranch &&
              !widget.isSelectionMode &&
              !widget.isFromCustomerScreen)
            IconButton(
              tooltip: tr('نسخ الفواتير إلى فرع آخر'),
              icon: const Icon(Icons.copy_all_rounded, color: Colors.white),
              onPressed: () => CopyToBranchFlow.start(
                context: context,
                sourceGroupId: widget.groupId,
                type: BranchCopyType.invoices,
                itemLabel: tr('كل الفواتير'),
              ),
            ),
          if (!widget.isFromCustomerScreen)
            IconButton(
              icon: const Icon(Icons.filter_list, color: Colors.white),
              onPressed: _openFilterPanel,
            ),
        ],
      ),
      body: Column(
        children: [
          if (!widget.isSelectionMode && !widget.isFromCustomerScreen)
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        AccountsDashboardPage(groupId: widget.groupId),
                  ),
                );
              },
              label: Text(tr('الحسابات والإحصائيات')),
              icon: const Icon(Icons.account_balance_wallet_outlined),
            ),

          // ✅ شريط البحث
          if (!widget.isFromCustomerScreen)
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: _handleSearchChanged,
                decoration: InputDecoration(
                  hintText: tr('ابحث برقم الفاتوره او اسم العميل'),
                  hintStyle: TextStyle(color: Colors.grey[400]),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Color(0xFF1E3A8A),
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => _handleSearchChanged(''),
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF1E3A8A)),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
            ),

          // ✅ Chips الفلاتر المفعلة
          if (_selectedType != 'الكل' ||
              _selectedPaymentMethod != 'الكل' ||
              _selectedInstallmentStatus != 'الكل' ||
              _startDate != null ||
              _endDate != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_selectedType != 'الكل')
                    Chip(
                      label: Text(_selectedType),
                      onDeleted: () => setState(() => _selectedType = 'الكل'),
                      backgroundColor: const Color(0xFFDBEAFE),
                      labelStyle: const TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (_selectedPaymentMethod != 'الكل')
                    Chip(
                      label: Text(_selectedPaymentMethod),
                      onDeleted: () =>
                          setState(() => _selectedPaymentMethod = 'الكل'),
                      backgroundColor: const Color(0xFFDBEAFE),
                      labelStyle: const TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (_selectedInstallmentStatus != 'الكل')
                    Chip(
                      label: Text(_selectedInstallmentStatus),
                      onDeleted: () =>
                          setState(() => _selectedInstallmentStatus = 'الكل'),
                      backgroundColor: const Color(0xFFDBEAFE),
                      labelStyle: const TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (_startDate != null)
                    Chip(
                      label: Text(
                        '${tr('من:')} ${DateFormat('dd/MM/yyyy', 'ar').format(_startDate!)}',
                      ),
                      onDeleted: () => setState(() => _startDate = null),
                      backgroundColor: const Color(0xFFDBEAFE),
                      labelStyle: const TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (_endDate != null)
                    Chip(
                      label: Text(
                        '${tr('إلى:')} ${DateFormat('dd/MM/yyyy', 'ar').format(_endDate!)}',
                      ),
                      onDeleted: () => setState(() => _endDate = null),
                      backgroundColor: const Color(0xFFDBEAFE),
                      labelStyle: const TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),

          // ✅ قائمة الفواتير مع Pagination
          Expanded(
            child: _searchQuery.isNotEmpty
                // ✅ وضع البحث: Query منفصل
                ? _buildSearchResults()
                // ✅ وضع الفلاتر: Pagination العادي
                : FirestorePagination(
                    key: ValueKey(_filterKey),
                    query: _invoicesQuery,
                    limit: 5,
                    viewType: ViewType.list,
                    isLive: true,
                    padding: const EdgeInsets.all(16),
                    initialLoader: const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                    bottomLoader: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                    ),
                    onEmpty: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.inbox_outlined,
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            tr('لا توجد فواتير'),
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    itemBuilder: (context, docs, index) {
                      final invoice = Invoice.fromFirestore(docs[index]);
                      return _buildInvoiceCard(invoice);
                    },
                  ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  void _handleSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      _searchError = null;
      if (value.trim().isEmpty) {
        _searchableInvoices = null;
        _isLoadingSearch = false;
      }
    });
    if (value.trim().isNotEmpty) _loadSearchInvoices();
  }

  Future<void> _loadSearchInvoices() async {
    if (_isLoadingSearch || _searchableInvoices != null) return;
    setState(() => _isLoadingSearch = true);
    try {
      final invoices = await _invoiceService.getInvoicesForLocalSearch(
        widget.groupId,
      );
      if (!mounted) return;
      setState(() => _searchableInvoices = invoices);
    } catch (error) {
      if (!mounted) return;
      setState(() => _searchError = 'تعذر تحميل الفواتير للبحث: $error');
    } finally {
      if (mounted) setState(() => _isLoadingSearch = false);
    }
  }

  Widget _buildSearchResults() {
    if (_isLoadingSearch && _searchableInvoices == null) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
      );
    }

    if (_searchError != null && _searchableInvoices == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_searchError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() => _searchError = null);
                  _loadSearchInvoices();
                },
                icon: const Icon(Icons.refresh),
                label: Text(tr('إعادة المحاولة')),
              ),
            ],
          ),
        ),
      );
    }

    final query = _searchQuery.trim().toLowerCase();
    final isNumericSuffix = RegExp(r'^\d+$').hasMatch(query);
    final results = (_searchableInvoices ?? const <Invoice>[]).where((invoice) {
      final number = invoice.invoiceNumber.trim().toLowerCase();
      final customer = invoice.customerName.trim().toLowerCase();
      if (isNumericSuffix) {
        final suffix = RegExp(r'(\d+)$').firstMatch(number)?.group(1);
        return suffix == query;
      }
      return number.contains(query) || customer.contains(query);
    }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (results.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              trParams('لا توجد نتائج لـ "{p1}"', {'p1': _searchQuery}),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: results.length,
      itemBuilder: (context, index) => _buildInvoiceCard(results[index]),
    );
  }

  Widget _buildInvoiceCard(Invoice invoice) {
    // ⚠️ فلترة isSelectionMode + thereIsReturn
    if (widget.isSelectionMode && invoice.thereIsReturn) {
      return const SizedBox.shrink();
    }

    return InvoiceCard(
      groupId: widget.groupId,
      invoice: invoice,
      isSelectionMode: widget.isSelectionMode,
      onTap: () => _openInvoiceDetails(invoice),
      onEdit: () => _editInvoice(invoice),
      onDelete: () => _deleteInvoice(invoice),
      onCopy: (invoice.type == 'مرتجع' || !_canCopyToBranch)
          ? null
          : () => CopyToBranchFlow.start(
              context: context,
              sourceGroupId: widget.groupId,
              type: BranchCopyType.invoices,
              ids: [invoice.id ?? ''],
              itemLabel: invoice.invoiceNumber,
            ),
      onShare: () => _shareInvoicePdf(invoice),
      onPrint: () => showCustomDialog(
        context: context,
        title: tr('اختر نوع الطباعة'),
        message: tr('هل ترغب في طباعة الفاتورة على طابعة حرارية أم طابعة A4؟'),
        invoice: invoice,
      ),
    );
  }
}
