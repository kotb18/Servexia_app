// ignore_for_file: file_names

import 'dart:io';

import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:maintenance/Subscruption/plan_selection_page.dart';
import 'package:maintenance/addAwarehouseItem.dart';
import 'package:maintenance/customersSuppliers.dart';
import 'package:maintenance/homePage.dart';
import 'package:maintenance/invoiceSettings.dart';
import 'package:maintenance/models.dart';
import 'package:maintenance/myInvoices.dart';
import 'package:maintenance/accounts/accounting_service.dart';
import 'package:maintenance/warehouseScreen.dart';
import 'package:maintenance/workSpace.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maintenance/l10n/locale_controller.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 1: CONSTANTS & THEME ══════════════════════════════════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF2563EB);
  static const Color primaryDark = Color(0xFF1D4ED8);
  static const Color secondary = Color(0xFF0EA5E9);
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color divider = Color(0xFFE2E8F0);
}

class AppTheme {
  const AppTheme._();

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    fontFamily: 'Cairo',
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      elevation: 0,
      centerTitle: true,
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: AppColors.textPrimary,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: AppColors.surface,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.primary),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.background,
      selectedColor: AppColors.primary,
      labelStyle: const TextStyle(fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 2: INVOICE TYPE MODEL ═════════════════════════════════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class InvoiceTypeModel {
  final String title;
  final String type;
  final String titleEnglish;
  final IconData icon;
  final Color color;
  final bool affectsStock;
  final bool needsWarehouseItems;
  final bool allowsManualItems;
  final bool requiresOriginalInvoice;

  const InvoiceTypeModel({
    required this.title,
    required this.type,
    required this.titleEnglish,
    required this.icon,
    required this.color,
    required this.affectsStock,
    required this.needsWarehouseItems,
    required this.allowsManualItems,
    required this.requiresOriginalInvoice,
  });
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 3: GLOBAL STATE (FIXED - Encapsulated in ChangeNotifier) ══════════
// ═══════════════════════════════════════════════════════════════════════════════

class InvoiceState extends ChangeNotifier {
  DateTime selectedDate = DateTime.now();
  int lastInvoiceNumber = 0;
  double priceSumItems = 0.0;
  double discountValue = 0.0;
  double taxValue = 0.0;
  double total = 0.0;

  String? companyName;
  String? companyAddress;
  String? companyPhone;
  String? companyEmail;
  String? companyLogoPath;

  // Form controllers belong to the invoice state, not file-level globals.
  final nameController = TextEditingController();
  final addressController = TextEditingController();
  final phoneController = TextEditingController();
  final notesController = TextEditingController();
  final taxController = TextEditingController(text: '0');
  final discountController = TextEditingController(text: '0');
  final installmentRateController = TextEditingController(text: '0');
  final downPaymentController = TextEditingController(text: '0');
  final numberOfInstallmentsController = TextEditingController(text: '1');
  final installmentPeriodController = TextEditingController(text: '30');
  final maintenanceDescController = TextEditingController();
  final maintenancePriceController = TextEditingController();

  double? amountPaid;
  double? amountDue;

  // Installment calculation details
  double baseTotal = 0.0;
  double installmentRate = 0.0;
  double installmentFee = 0.0;
  double finalTotal = 0.0;
  double downPaymentPercent = 0.0;
  double downPaymentAmount = 0.0;
  double downPaymentValue = 0.0;
  double remainingAmount = 0.0;
  int numberOfInstallments = 1;
  int installmentPeriodDays = 30;

  bool showLogo = true;
  bool showAddress = true;
  bool showPhone = true;
  bool showEmail = true;
  bool showNotes = true;
  bool showTax = true;
  bool showDiscount = true;

  // For return invoices
  String? originalInvoiceId;
  String? originalInvoiceNumber;
  String? generatedInvoiceNumber;

  // Transient form data belongs to the state, not file-level globals.
  String? selectedPaymentMethod = 'كاش';
  String returnType = '';
  final List<Map> returnItems = [];
  final List<Map<String, dynamic>> maintenanceItems = [];

  // Payment schedule
  List<Map<String, dynamic>> paymentScheduleData = [
    {
      "type": "مدفوع",
      "value": 0.0,
      'valuePicked': false,
      "date": DateTime.now(),
      'datePicked': false,
      "status": "تم",
    },
    {
      "type": "مستحق",
      "value": 0.0,
      "valuePicked": false,
      "date": DateTime.now().add(const Duration(days: 30)),
      'datePicked': false,
      "status": "!",
    },
  ];
  List<int> paymentIndexes = [0, 1];

  // Loading state
  bool _loading = false;
  bool get loading => _loading;
  set loading(bool value) {
    _loading = value;
    notifyListeners();
  }

  // Recalculate flag
  bool _reCalculate = false;
  bool get reCalculate => _reCalculate;
  set reCalculate(bool value) {
    _reCalculate = value;
    notifyListeners();
  }

  void resetPaymentSchedule() {
    paymentScheduleData = [
      {
        "type": "مدفوع",
        "value": 0.0,
        'valuePicked': false,
        "date": DateTime.now(),
        'datePicked': false,
        "status": "تم",
      },
      {
        "type": "مستحق",
        "value": 0.0,
        "valuePicked": false,
        "date": DateTime.now().add(const Duration(days: 30)),
        'datePicked': false,
        "status": "!",
      },
    ];
    paymentIndexes = [0, 1];
    notifyListeners();
  }

  void reset() {
    selectedDate = DateTime.now();
    priceSumItems = 0.0;
    discountValue = 0.0;
    taxValue = 0.0;
    total = 0.0;
    baseTotal = 0.0;
    installmentRate = 0.0;
    installmentFee = 0.0;
    finalTotal = 0.0;
    downPaymentPercent = 0.0;
    downPaymentValue = 0.0;
    remainingAmount = 0.0;
    numberOfInstallments = 1;
    installmentPeriodDays = 30;
    originalInvoiceId = null;
    originalInvoiceNumber = null;
    generatedInvoiceNumber = null;
    selectedPaymentMethod = 'كاش';
    returnType = '';
    returnItems.clear();
    maintenanceItems.clear();
    nameController.clear();
    addressController.clear();
    phoneController.clear();
    notesController.clear();
    taxController.text = '0';
    discountController.text = '0';
    installmentRateController.text = '0';
    downPaymentController.text = '0';
    numberOfInstallmentsController.text = '1';
    installmentPeriodController.text = '30';
    resetPaymentSchedule();
    notifyListeners();
  }

  @override
  void dispose() {
    nameController.dispose();
    addressController.dispose();
    phoneController.dispose();
    notesController.dispose();
    taxController.dispose();
    discountController.dispose();
    installmentRateController.dispose();
    downPaymentController.dispose();
    numberOfInstallmentsController.dispose();
    installmentPeriodController.dispose();
    maintenanceDescController.dispose();
    maintenancePriceController.dispose();
    super.dispose();
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 4: MAIN PAGE ══════════════════════════════════════════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class InvoicePage extends StatefulWidget {
  const InvoicePage({
    super.key,
    required this.groupId,
    required this.itemsSale,
    required this.name,
    required this.phone,
    required this.address,
    required this.customerId,
    required this.isFromConstCustomers,
    required this.isFromWorkSpace,
    required this.itemsPurchase,
    required this.type,
    this.invoice,
    required this.isEditMode,
    required this.isFormStore,
    this.orderId,
  });

  static const String screenroute = 'InvoicePage';

  final String groupId;
  final List<Map> itemsSale;
  final List<Map> itemsPurchase;
  final String name;
  final String phone;
  final String address;
  final String customerId;
  final bool isFromConstCustomers;
  final bool isFromWorkSpace;
  final String type;
  final Invoice? invoice;
  final bool isEditMode;
  final bool isFormStore;
  final String? orderId;

  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  String selectedFilter = 'بيع';
  late double totalBeforeReturn = 0.0;
  late double totalPaidInstallments = 0.0;
  late String paymentMethodReturn = '';
  late bool isEditMode;

  /// [إصلاح M2 — تقرير المراجعة الثالثة] هل نعدّل فاتورة بيع/شراء محفوظة؟
  /// بنودها المخزنية مُقفلة: لا حذف ولا تغيير كميات (القيد والمخزون
  /// مرتبطان بالكميات وقت الإصدار) — التصحيح بمرتجع أو إلغاء وإعادة إصدار.
  bool get isEditingSavedStockInvoice =>
      widget.isEditMode && widget.invoice?.id != null;
  String invoiceCreatorName = 'currentUser';
  final List<InvoiceTypeModel> invoiceTypes = [
    InvoiceTypeModel(
      title: tr('فاتورة بيع'),
      type: tr('بيع'),
      titleEnglish: 'sale',
      icon: Icons.shopping_cart_outlined,
      color: AppColors.success,
      affectsStock: true,
      needsWarehouseItems: true,
      allowsManualItems: false,
      requiresOriginalInvoice: false,
    ),
    InvoiceTypeModel(
      title: tr('فاتورة شراء'),
      type: tr('شراء'),
      titleEnglish: 'purchase',
      icon: Icons.shopping_bag_outlined,
      color: AppColors.primary,
      affectsStock: true,
      needsWarehouseItems: true,
      allowsManualItems: false,
      requiresOriginalInvoice: false,
    ),
    InvoiceTypeModel(
      title: tr('مرتجع'),
      type: tr('مرتجع'),
      titleEnglish: 'return',
      icon: Icons.assignment_return_outlined,
      color: AppColors.danger,
      affectsStock: true,
      needsWarehouseItems: false,
      allowsManualItems: false,
      requiresOriginalInvoice: true,
    ),
    InvoiceTypeModel(
      title: tr('فاتورة صيانة'),
      type: tr('صيانة'),
      titleEnglish: 'maintenance',
      icon: Icons.build_outlined,
      color: AppColors.warning,
      affectsStock: false,
      needsWarehouseItems: false,
      allowsManualItems: true,
      requiresOriginalInvoice: false,
    ),
    InvoiceTypeModel(
      title: tr('عرض سعر'),
      type: tr('عرض سعر'),
      titleEnglish: 'quote',
      icon: Icons.description_outlined,
      color: AppColors.secondary,
      affectsStock: false,
      needsWarehouseItems: true,
      allowsManualItems: true,
      requiresOriginalInvoice: false,
    ),
  ];
  Invoice? result;
  late InvoiceState state;
  Future<void> getInvoiceCreatorName() async {
    final doc = await FirebaseFirestore.instance
        .collection('teams')
        .doc(widget.groupId)
        .collection('members')
        .doc(uid)
        .get();
    if (doc.exists && mounted) {
      setState(() {
        invoiceCreatorName = doc.data()?['name'] ?? invoiceCreatorName;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    selectedFilter = widget.type;
    state = InvoiceState();
    isEditMode = widget.isEditMode;
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _loadSettings();
    getInvoiceCreatorName();
  }

  @override
  void dispose() {
    _animationController.dispose();
    state.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('invoices')
          .doc(widget.groupId)
          .get();

      if (doc.exists) {
        final data = doc.data()!;
        setState(() {
          state.companyName = data['name'] ?? '';
          state.companyAddress = data['address'] ?? '';
          state.companyPhone = data['phone'] ?? '';
          state.companyEmail = data['email'] ?? '';
          state.showLogo = data['showLogo'] ?? true;
          state.showAddress = data['showAddress'] ?? true;
          state.showPhone = data['showPhone'] ?? true;
          state.showEmail = data['showEmail'] ?? true;
          state.showNotes = data['showNotes'] ?? true;
          state.showTax = data['showTax'] ?? true;
          state.showDiscount = data['showDiscount'] ?? true;
          state.lastInvoiceNumber = data['lastInvoiceNumber'] ?? 0;
        });
      }

      final prefs = await SharedPreferences.getInstance();
      state.companyLogoPath = prefs.getString('logoPath${widget.groupId}');
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
  }

  void _resetForNewType(String newType) {
    setState(() {
      selectedFilter = newType;
      state.reset();
      widget.itemsPurchase.clear();
      widget.itemsSale.clear();
      state.returnItems.clear();
      state.returnType = '';
      state.selectedPaymentMethod = 'كاش';
      state.taxController.text = '0.0';
      state.discountController.text = '0.0';
      state.nameController.clear();
      state.phoneController.clear();
      state.addressController.clear();

      // Clear items based on type
      if (newType != 'بيع' && newType != 'عرض سعر') {
        widget.itemsSale.clear();
      }
      if (newType != 'شراء' && newType != 'عرض سعر') {
        widget.itemsPurchase.clear();
      }
    });
    _animationController.forward(from: 0);
    setState(() => state.reCalculate = true);
  }

  Future<void> _selectOriginalInvoice(bool isSelectionMode) async {
    state.returnItems.clear();
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MyInvoicesPage(
          groupId: widget.groupId,
          isSelectionMode: isSelectionMode,
          customerId: widget.customerId,
          customerName: widget.name,
          isFromCustomerScreen: false,
        ),
      ),
    );
    if (result != null && result is Invoice) {
      debugPrint('Selected original invoice: ${result.invoiceNumber}');
      setState(() {
        state.originalInvoiceId = result.id;
        state.originalInvoiceNumber = result.invoiceNumber;

        // Auto-fill customer data from original invoice
        final customer = result.customer;
        state.nameController.text = customer.name ?? '';
        state.phoneController.text = customer.phone ?? '';
        state.addressController.text = customer.address ?? '';
        state.returnType = result.type;
        state.selectedPaymentMethod = result.paymentMethod;
        state.discountController.text = result.summary.discountPercent
            .toString();
        state.taxController.text = result.summary.taxPercent.toString();
        totalBeforeReturn = double.parse(
          result.summary.total.toStringAsFixed(2),
        );
        paymentMethodReturn = result.paymentMethod;
        if (paymentMethodReturn == 'كاش') {
          totalPaidInstallments = double.parse(
            result.summary.total.toStringAsFixed(2),
          );
        } else {
          totalPaidInstallments = double.parse(
            (result.totalPaidInstallments.toStringAsFixed(2)),
          );
        }
        print('sssssssssssssssssssssssssssssssssssssssssss$totalBeforeReturn');
        // Copy payment schedule
        state.paymentScheduleData.clear();
        for (var installment in result.installments) {
          state.paymentScheduleData.add({
            "type": installment.type,
            "value": installment.value,
            'valuePicked': true,
            "date": installment.date,
            'datePicked': true,
            "status": installment.status,
          });
        }

        // Copy items for return (preserve item IDs for stock restoration)
        widget.itemsSale.clear();
        widget.itemsPurchase.clear();
        for (var item in result.items) {
          state.returnItems.add({
            'name': item.name,
            'quantity': item.quantity,
            'price': item.price,
            'originalItem': true,
            'id': item.itemId ?? '',
            // FIX: Preserve item ID for stock restoration
          });
        }

        state.reCalculate = true;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              trParams('تم اختيار الفاتورة الأصلية: {p1}', {
                'p1': result.invoiceNumber,
              }),
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  Future<void> _selectOriginalInvoice2(bool isSelectionMode) async {
    state.returnItems.clear();
    late Invoice? result;
    if (!mounted) return;
    final result0 = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MyInvoicesPage(
          groupId: widget.groupId,
          isSelectionMode: isSelectionMode,
          customerId: widget.customerId,
          customerName: widget.name,
          isFromCustomerScreen: false,
        ),
        // settings: RouteSettings(name: '/MyInvoices'), // اختياري لتسمية المسار
      ),
    );
    if (result0 is! Map) return;
    result = result0['invoice'] as Invoice?;
    isEditMode = result0['isEditMode'] == true;
    if (result == null) return;
    if (result != null) {
      debugPrint('Selected original invoice: ${result.invoiceNumber}');
      setState(() {
        state.originalInvoiceId = result!.id;
        state.originalInvoiceNumber = result.invoiceNumber;

        // Auto-fill customer data from original invoice
        final customer = result.customer;
        state.nameController.text = customer.name ?? '';
        state.phoneController.text = customer.phone ?? '';
        state.addressController.text = customer.address ?? '';
        selectedFilter = result.type;
        state.selectedPaymentMethod = result.paymentMethod;
        state.discountController.text = result.summary.discountPercent
            .toString();
        state.taxController.text = result.summary.taxPercent.toString();
        // Copy payment schedule
        state.paymentScheduleData.clear();
        for (var installment in result.installments) {
          state.paymentScheduleData.add({
            "type": installment.type,
            "value": installment.value,
            'valuePicked': true,
            "date": installment.date,
            'datePicked': true,
            "status": installment.status,
          });
        }

        // Copy items for return (preserve item IDs for stock restoration)
        widget.itemsSale.clear();
        widget.itemsPurchase.clear();
        for (var item in result.items) {
          result.type == 'بيع'
              ? widget.itemsSale.add({
                  'name': item.name,
                  'quantity': item.quantity,
                  'price': item.price,
                  'originalItem': true,
                  /*  'id':
                item.itemId ??
                '', */
                  // FIX: Preserve item ID for stock restoration
                })
              : result.type == 'شراء'
              ? widget.itemsPurchase.add({
                  'name': item.name,
                  'quantity': item.quantity,
                  'price': item.price,
                  'originalItem': true,
                  /*  'id':
                item.itemId ??
                '', */
                  // FIX: Preserve item ID for stock restoration
                })
              : widget.itemsSale.add({
                  'name': item.name,
                  'quantity': item.quantity,
                  'price': item.price,
                  'originalItem': true,
                  /*  'id':
                item.itemId ??
                '', */
                  // FIX: Preserve item ID for stock restoration
                });
        }

        state.reCalculate = true;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              trParams('تم اختيار الفاتورة الأصلية: {p1}', {
                'p1': result.invoiceNumber,
              }),
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  Color _getBackgroundColor(String type) {
    switch (type) {
      case 'بيع':
        return AppColors.success;
      case 'شراء':
        return AppColors.primary;
      case 'صيانة':
        return AppColors.warning;
      case 'مرتجع':
        return AppColors.danger;
      case 'عرض سعر':
        return AppColors.secondary;
      default:
        return AppColors.background;
    }
  }

  String _getTypeHint(String type) {
    switch (type) {
      case 'بيع':
        return tr('عند حفظ الفاتورة، سيتم خصم الكميات من المخزون');
      case 'شراء':
        return tr('عند حفظ الفاتورة، سيتم إضافة الكميات إلى المخزون');
      case 'مرتجع':
        return tr('سيتم إعادة الكميات إلى المخزون عند الحفظ');
      case 'صيانة':
        return tr('إضافة بنود الصيانة يدوياً');
      case 'عرض سعر':
        return tr('عرض سعر - لا يؤثر على المخزون');
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedType = invoiceTypes.firstWhere(
      (t) => t.type == selectedFilter,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        state.loading = false;
        state.nameController.clear();
        state.addressController.clear();
        state.phoneController.clear();
        state.notesController.clear();
        state.taxController.text = '0';
        state.discountController.text = '0';
        widget.itemsSale.clear();
        widget.itemsPurchase.clear();
        state.selectedPaymentMethod = 'كاش';
        state.returnItems.clear();
        context.go('/workspace/${Uri.encodeComponent(widget.groupId)}');
      },
      child: Scaffold(
        backgroundColor: _getBackgroundColor(selectedFilter),
        floatingActionButton: !isEditMode
            ? FloatingActionButton.extended(
                onPressed: () async {
                  _resetForNewType(tr('بيع'));

                  _selectOriginalInvoice2(false);
                },
                backgroundColor: const Color.fromARGB(255, 115, 5, 117),
                foregroundColor: Colors.white,
                elevation: 6,
                icon: const Icon(Icons.receipt_long_rounded),
                label: Text(
                  tr('فواتيري'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              )
            : null,
        appBar: AppBar(
          title: Text(
            !isEditMode ? tr('تسجيل فاتورة جديدة') : tr('تعديل فاتورة'),
            style: const TextStyle(fontSize: 18),
          ),
          actions: [
            IconButton(
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => InvoiceSettingsPage(
                      groupId: widget.groupId,
                      isFromConstCustomers: false,
                      name: widget.name,
                      phone: widget.phone,
                      address: widget.address,
                      items: selectedFilter == 'بيع'
                          ? widget.itemsSale
                          : selectedFilter == 'شراء'
                          ? widget.itemsPurchase
                          : selectedFilter == 'عرض سعر'
                          ? []
                          : [],
                      customerId: widget.customerId,
                    ),
                  ),
                );
                if (result == true) _loadSettings();
              },
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          children: [
            // Filter Chips
            if (!isEditMode)
              Container(
                height: 80,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 16,
                ),
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: invoiceTypes.length,
                  itemBuilder: (context, index) {
                    final type = invoiceTypes[index];
                    final isSelected = type.type == selectedFilter;

                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        child: FilterChip(
                          avatar: Icon(
                            type.icon,
                            size: 18,
                            color: isSelected ? Colors.white : type.color,
                          ),
                          label: Text(type.title),
                          selected: isSelected,
                          selectedColor: type.color,
                          checkmarkColor: Colors.white,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textPrimary,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          backgroundColor: AppColors.surface,
                          side: const BorderSide(
                            color: AppColors.border,
                            width: 2,
                          ),
                          onSelected: (_) => _resetForNewType(type.type),
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Type hint
            if (_getTypeHint(selectedFilter).isNotEmpty && !isEditMode)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text(
                  _getTypeHint(selectedFilter),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

            // Return invoice selector
            if (selectedFilter == 'مرتجع' && !isEditMode)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('الفاتورة الأصلية'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (state.originalInvoiceNumber != null)
                            Text(
                              state.originalInvoiceNumber!,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        _selectOriginalInvoice(true);
                      },
                      icon: const Icon(Icons.search, color: Colors.white),
                      label: Text(
                        state.originalInvoiceId == null
                            ? tr('اختيار فاتورة')
                            : tr('تغيير'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color.fromARGB(
                          255,
                          12,
                          150,
                          155,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Invoice Content
            Expanded(
              child:
                  selectedFilter == 'مرتجع' &&
                      state.originalInvoiceNumber == null
                  ? SizedBox.shrink()
                  : InvoicePageDesign(
                      type: selectedFilter,
                      groupId: widget.groupId,
                      invoice: widget.invoice,
                      itemsSale: widget.itemsSale,
                      itemsPurchase: widget.itemsPurchase,
                      name: widget.name,
                      phone: widget.phone,
                      address: widget.address,
                      customerId: widget.customerId,
                      isFromConstCustomers: widget.isFromConstCustomers,
                      state: state,
                      invoiceType: selectedType,
                      isEditMode: isEditMode,
                      totalBeforeReturn: totalBeforeReturn,
                      totalPaidInstallments: totalPaidInstallments,
                      isFromStore: widget.isFormStore,
                      orderId: widget.orderId ?? '',
                      invoiceCreatorName: invoiceCreatorName,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 5: INVOICE DESIGN (Content Widget) ══════════════════════════════════
// ═══════════════════════════════════════════════════════════════════════════════

// Form controllers are owned by InvoiceState.
// Mutable form data is owned by InvoiceState.

class InvoicePageDesign extends StatefulWidget {
  final String type;
  final String groupId;
  final Invoice? invoice;
  final List<Map> itemsSale;
  final List<Map> itemsPurchase;
  final String name;
  final String phone;
  final String address;
  final String customerId;
  final bool isFromConstCustomers;
  final InvoiceState state;
  final InvoiceTypeModel invoiceType;
  final bool isEditMode;
  final double totalBeforeReturn;
  final double totalPaidInstallments;
  final bool isFromStore;
  final String orderId;
  final String invoiceCreatorName;

  const InvoicePageDesign({
    super.key,
    required this.type,
    required this.groupId,
    this.invoice,
    required this.itemsSale,
    required this.name,
    required this.phone,
    required this.address,
    required this.customerId,
    required this.isFromConstCustomers,
    required this.state,
    required this.invoiceType,
    required this.itemsPurchase,
    required this.isEditMode,
    required this.totalBeforeReturn,
    required this.totalPaidInstallments,
    required this.isFromStore,
    required this.orderId,
    required this.invoiceCreatorName,
  });

  @override
  State<InvoicePageDesign> createState() => _InvoicePageDesignState();
}

class _InvoicePageDesignState extends State<InvoicePageDesign> {
  final List<String> paymentMethods = ['كاش', 'آجل', 'تقسيط'];
  late double netTotal = 0.0;
  InvoiceState get state => widget.state;

  @override
  void initState() {
    super.initState();
    // Initialize controllers with customer data if coming from customers list
    if (widget.isFromConstCustomers || widget.isFromStore) {
      state.nameController.text = widget.name;
      state.phoneController.text = widget.phone;
      state.addressController.text = widget.address;
    }
    state.selectedPaymentMethod = 'كاش';
    // Initialize tax/discount from settings
    state.taxController.text = !widget.state.showTax
        ? '0'
        : state.taxController.text;
    state.discountController.text = !widget.state.showDiscount
        ? '0'
        : state.discountController.text;

    // Trigger initial calculation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _calculateTotals();
    });
  }

  @override
  void dispose() {
    state.installmentRateController.clear();
    state.downPaymentController.clear();
    state.numberOfInstallmentsController.clear();
    state.installmentPeriodController.clear();
    // Note: Global controllers are NOT disposed here to preserve state across rebuilds
    // They are reset in WillPopScope when leaving the page
    super.dispose();
  }

  /// Get current items list based on invoice type
  List<Map> get _currentItems {
    switch (widget.type) {
      case 'صيانة':
        return state.maintenanceItems;
      case 'شراء':
        return widget.itemsPurchase;
      case 'بيع':
        return widget.itemsSale;
      case 'مرتجع':
        return state.returnItems;
      case 'عرض سعر':
      default:
        return widget.itemsSale;
    }
  }

  int maxInvoicesPerMonth = 0;

  Future<void> getMaxInvoicesItems() async {
    final doc = await FirebaseFirestore.instance
        .collection('plans')
        .doc(planId)
        .get();

    final data = doc.data();

    if (!mounted) return;

    final rawLimit = data?['maxInvoicesPerMonth'] ?? data?['maxInvoices'];
    final limit = rawLimit is num ? rawLimit.toInt() : 0;
    setState(() => maxInvoicesPerMonth = limit);

    debugPrint('Max invoices: $maxInvoicesPerMonth');
  }

  int invoicesPerMonthCount = 0;
  Future<void> getInventoryItemsCount() async {
    try {
      final now = DateTime.now();

      // بداية الشهر الحالي
      final startOfMonth = DateTime(now.year, now.month, 1);

      // بداية الشهر التالي
      final startOfNextMonth = DateTime(now.year, now.month + 1, 1);

      final collection = FirebaseFirestore.instance
          .collection('invoices')
          .doc(widget.groupId)
          .collection('items');

      // دعم الفواتير القديمة التي خزّنت createdAt كنص والجديدة كـ Timestamp.
      final timestampCount = collection
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth),
          )
          .where('createdAt', isLessThan: Timestamp.fromDate(startOfNextMonth))
          .count()
          .get();
      final stringCount = collection
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: startOfMonth.toIso8601String(),
          )
          .where('createdAt', isLessThan: startOfNextMonth.toIso8601String())
          .count()
          .get();
      final results = await Future.wait([timestampCount, stringCount]);

      if (!mounted) return;

      setState(() {
        invoicesPerMonthCount =
            (results[0].count ?? 0) + (results[1].count ?? 0);
      });
      debugPrint('Invoices this month: $invoicesPerMonthCount');
    } catch (e) {
      debugPrint('Error counting monthly invoices: $e');
    }
  }

  Future<bool> _checkInvoicesLimit() async {
    try {
      // التعديل وعروض الأسعار لا ينشئان فاتورة شهرية جديدة.
      if (widget.isEditMode || widget.type == 'عرض سعر') return true;

      // انتظر تحميل الحد الأقصى والعدد الحالي
      await Future.wait([getMaxInvoicesItems(), getInventoryItemsCount()]);
      debugPrint('Checking invoice limit...');
      debugPrint('Maximum: $maxInvoicesPerMonth');
      debugPrint('Current: $invoicesPerMonthCount');
      if (!mounted) return false;

      // لو الحد الأقصى صفر أو أقل، امنع الإنشاء
      // إذا كان الصفر يعني عدم السماح بأي فواتير في نظامك
      if (maxInvoicesPerMonth <= 0 ||
          invoicesPerMonthCount >= maxInvoicesPerMonth) {
        AwesomeDialog(
          context: context,
          dismissOnTouchOutside: false,
          dialogType: DialogType.warning,
          title: tr('حد أقصى لعدد الفواتير'),
          desc: uid == creatorId
              ? tr(
                  'لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر. يرجى ترقية الخطة للمتابعة.',
                )
              : tr('لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر.'),
          btnOkText: uid == creatorId ? tr('ترقية الباقة') : tr('حسنا'),
          btnOkOnPress: uid == creatorId
              ? () async {
                  if (!mounted) return;
                  //  Navigator.pop(context);
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const FirestoreDynamicPlansPage(),
                    ),
                  );
                }
              : () {},
        ).show();

        return false;
      }

      return true;
    } catch (e) {
      debugPrint('Invoice limit check error: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('تعذر التحقق من حد الفواتير. حاول مرة أخرى.')),
          ),
        );
      }

      return false;
    }
  }

  /// Calculate all financial totals
  void _calculateTotals() {
    if (!mounted) return;

    setState(() {
      double sum = 0.0;

      switch (widget.type) {
        case 'صيانة':
          sum = state.maintenanceItems.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 1)),
          );
          break;
        case 'شراء':
          sum = widget.itemsPurchase.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 1)),
          );
          break;
        case 'عرض سعر':
        case 'بيع':
          sum = widget.itemsSale.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 1).abs()),
          );
          break;
        case 'مرتجع':
          sum = state.returnItems.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 0).abs()),
          );

          break;
      }

      widget.state.priceSumItems = sum;

      final discountPercent =
          double.tryParse(state.discountController.text) ?? 0;
      widget.state.discountValue =
          widget.state.priceSumItems * discountPercent / 100;

      final taxPercent = double.tryParse(state.taxController.text) ?? 0;
      widget.state.taxValue =
          (widget.state.priceSumItems - widget.state.discountValue) *
          taxPercent /
          100;

      final baseTotal = double.parse(
        (widget.state.priceSumItems +
                widget.state.taxValue -
                widget.state.discountValue)
            .toStringAsFixed(2),
      );
      final installmentRate = state.selectedPaymentMethod == 'كاش'
          ? 0.0
          : (double.tryParse(state.installmentRateController.text) ?? 0.0)
                .clamp(0.0, 200.0)
                .toDouble();
      final downPaymentAmount = state.selectedPaymentMethod == 'تقسيط'
          ? (double.tryParse(state.downPaymentController.text) ?? 0.0)
                .clamp(0.0, baseTotal)
                .toDouble()
          : 0.0;
      // الزيادة تُطبق على الجزء الذي سيتم تقسيطه فقط، وليس على الدفعة المقدمة.
      final installmentPrincipal = double.parse(
        (baseTotal - downPaymentAmount).toStringAsFixed(2),
      );
      final installmentFee = state.selectedPaymentMethod == 'كاش'
          ? 0.0
          : double.parse(
              (installmentPrincipal * installmentRate / 100).toStringAsFixed(2),
            );
      final finalTotal = double.parse(
        (baseTotal + installmentFee).toStringAsFixed(2),
      );
      widget.state.baseTotal = baseTotal;
      widget.state.installmentRate = installmentRate;
      widget.state.installmentFee = installmentFee;
      widget.state.downPaymentAmount = downPaymentAmount;
      widget.state.downPaymentPercent = baseTotal > 0
          ? (downPaymentAmount / baseTotal) * 100
          : 0.0;
      widget.state.finalTotal = finalTotal;
      widget.state.total = finalTotal;
      setState(() {
        netTotal = double.parse(
          (widget.totalBeforeReturn -
                  widget.totalPaidInstallments -
                  widget.state.total)
              .toStringAsFixed(2),
        );
      });
      widget.state.reCalculate = false;
    });
  }

  /// Show edit dialog for numeric fields
  void _showEditDialog({
    required String title,
    required String label,
    required TextEditingController controller,
    required TextInputType keyboardType,
    required VoidCallback onSave,
    String? suffix,
  }) {
    final tempController = TextEditingController(text: controller.text);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: tempController,
              keyboardType: keyboardType,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: label,
                suffixText: suffix,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onTap: () {
                tempController.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: tempController.text.length,
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              tr('إلغاء'),
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              controller.text = tempController.text;
              onSave();
              Navigator.pop(context);
            },
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
  }

  /// Reset all invoice data
  void _resetInvoice() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.danger),
            SizedBox(width: 8),
            Text(tr('تأكيد')),
          ],
        ),
        content: Text(tr('هل أنت متأكد من إعادة تعيين جميع بيانات الفاتورة؟')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                widget.state.resetPaymentSchedule();
                state.maintenanceItems.clear();
              });
              state.nameController.clear();
              state.addressController.clear();
              state.phoneController.clear();
              state.notesController.clear();
              state.taxController.text = widget.state.showTax ? '0' : '0';
              state.discountController.text = '0';
              widget.itemsSale.clear();
              widget.itemsPurchase.clear();
              state.selectedPaymentMethod = 'كاش';
              _resetInstallmentInputs();
              state.returnItems.clear();
              _calculateTotals();
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(tr('موافق'), style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  /// Get English title for invoice number generation
  String _getTitleEnglish(String type) {
    switch (type) {
      case 'بيع':
        return 'sale';
      case 'شراء':
        return 'purchase';
      case 'صيانة':
        return 'maintenance';
      case 'مرتجع':
        return 'return';
      case 'عرض سعر':
        return 'quote';
      default:
        return 'invoice';
    }
  }

  /// Build invoice data map for Firestore
  Map<String, dynamic> buildInvoiceData(
    String? reInvoiceId, {
    required String invoiceNumber,
  }) {
    final List<Map<String, dynamic>> items = [];

    switch (widget.type) {
      case 'صيانة':
        items.addAll(
          state.maintenanceItems.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1) * (item['price'] ?? 0),
              "isManual": true,
              'itemId': item['id'] ?? '',
            },
          ),
        );
        break;
      case 'شراء':
        items.addAll(
          widget.itemsPurchase.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1) * (item['price'] ?? 0),
              // [إصلاح M1] تكلفة الشراء على السطر — أساس المتوسط المرجّح
              // وتثبيت unitCost على الفاتورة وقت الحفظ
              "cost": item['cost'] ?? item['coast'] ?? 0.0,
              'itemId': item['id'] ?? '',
            },
          ),
        );
        break;
      case 'عرض سعر':
        items.addAll(
          widget.itemsSale.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1) * (item['price'] ?? 0),
              "isManual": item['isManual'] ?? false,
              'itemId': item['id'] ?? '',
            },
          ),
        );
        break;
      case 'مرتجع':
        items.addAll(
          state.returnItems.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1).abs() * (item['price'] ?? 0),
              "isReturn": true,
              'itemId':
                  item['id'] ?? '', // FIX: Include itemId for stock restoration
            },
          ),
        );
        break;
      default: // 'بيع'
        items.addAll(
          widget.itemsSale.map(
            (item) => {
              "name": item['name'],
              "quantity": (num.tryParse(item['quantity'].toString()) ?? 1.0)
                  .toDouble(),
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1.0).abs() * (item['price'] ?? 0),
              'itemId': item['id'] ?? '',
            },
          ),
        );
        print('Items for invoice: $items');
    }

    return {
      'reInvoiceId': reInvoiceId ?? '', // Include ID for edit mode
      "type": widget.type,
      'companyName': widget.state.companyName,
      'companyAddress': widget.state.companyAddress,
      'companyPhone': widget.state.companyPhone,
      'companyEmail': widget.state.companyEmail,
      'showLogo': widget.state.showLogo,
      'showAddress': widget.state.showAddress,
      'showPhone': widget.state.showPhone,
      'showEmail': widget.state.showEmail,
      'showNotes': widget.state.showNotes,
      'showTax': widget.state.showTax,
      'showDiscount': widget.state.showDiscount,
      "customer": {
        "id": widget.customerId,
        "name": state.nameController.text.isNotEmpty
            ? state.nameController.text
            : null,
        "phone": state.phoneController.text.isNotEmpty
            ? state.phoneController.text
            : null,
        "address": state.addressController.text.isNotEmpty
            ? state.addressController.text
            : null,
      },
      "items": items,
      "summary": {
        "subTotal": widget.state.priceSumItems,
        "discountPercent": double.tryParse(state.discountController.text) ?? 0,
        "discountValue": widget.state.discountValue,
        "taxPercent": double.tryParse(state.taxController.text) ?? 0,
        "taxValue": widget.state.taxValue,
        // الإجمالي المحاسبي قبل زيادة التقسيط؛ تستخدمه تقارير الأرباح.
        "total": widget.state.baseTotal,
      },
      "notes": state.notesController.text.isNotEmpty
          ? state.notesController.text
          : null,
      "date": widget.state.selectedDate.toIso8601String(),
      "invoiceNumber": invoiceNumber,
      "createdAt": Timestamp.fromDate(DateTime.now()),
      'paymentMethod': state.selectedPaymentMethod,
      'baseTotal': widget.state.baseTotal,
      'installmentRate': widget.state.installmentRate,
      'installmentFee': widget.state.installmentFee,
      'finalTotal': widget.state.finalTotal,
      'downPaymentPercent': widget.state.downPaymentPercent,
      'downPaymentAmount': widget.state.downPaymentAmount,
      'downPaymentValue': widget.state.downPaymentValue,
      'remainingAmount': widget.state.remainingAmount,
      'numberOfInstallments': widget.state.numberOfInstallments,
      'installmentPeriodDays': widget.state.installmentPeriodDays,
      'isPaid': state.selectedPaymentMethod == 'كاش' ? true : false,
      'isPending': state.selectedPaymentMethod == 'كاش' ? false : true,
      'isDelayed': false,
      'thereIsReturn': false,
      if (widget.type == 'مرتجع') ...{
        'originalInvoiceId': widget.state.originalInvoiceId,
        'originalInvoiceNumber': widget.state.originalInvoiceNumber,
        'type': 'مرتجع ${state.returnType}',
        'returnSummary': {
          'totalBeforeReturn': widget.totalBeforeReturn,
          'totalPaidInstallments': widget.totalPaidInstallments,
          // قيمة المرتجع المحاسبية قبل أي زيادة تمويلية.
          "total": widget.state.baseTotal,
          'netTotal': netTotal,
        },
      },
      if (widget.type == 'عرض سعر') 'isQuote': true,
    };
  }

  late String reInvoiceId = '';

  /// Saves the invoice, counter, stock, movements and return link atomically.
  /// The transaction prevents duplicate invoice numbers and concurrent returns.
  Future<void> saveInvoice() async {
    final firestore = FirebaseFirestore.instance;
    final invoicesRef = firestore.collection('invoices').doc(widget.groupId);
    final itemsCollection = invoicesRef.collection('items');
    final isEditing = widget.isEditMode && widget.invoice?.id != null;
    final invoiceDocRef = isEditing
        ? itemsCollection.doc(widget.invoice!.id)
        : itemsCollection.doc();
    reInvoiceId = invoiceDocRef.id;

    // [إصلاح M2 — تقرير المراجعة الثالثة] منع تعديل الكميات/البنود في
    // فاتورة بيع/شراء محفوظة: عمليات المخزون تُنفّذ عند الإنشاء فقط،
    // بينما يُعاد كتابة القيد عند التعديل — فأي تعديل كميات يخلق فرقاً
    // بين المخزون الفعلي وقيمة المخزون في الدفاتر. التعديل المقصود
    // للكميات: مرتجع، أو إلغاء الفاتورة وإعادة إصدارها. التعديل المسموح
    // للفاتورة المحفوظة: البيانات النصية (العميل/التاريخ/الملاحظات/طريقة الدفع).
    if (isEditing && (widget.type == 'بيع' || widget.type == 'شراء')) {
      final originalQty = <String, double>{};
      for (final it in widget.invoice!.items) {
        final id = (it.itemId ?? '').toString();
        if (id.isEmpty) continue;
        originalQty[id] = (originalQty[id] ?? 0) + it.quantity.abs();
      }
      final currentRows = widget.type == 'شراء'
          ? widget.itemsPurchase
          : widget.itemsSale;
      final currentQty = <String, double>{};
      for (final it in currentRows) {
        final id = (it['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final qty = ((it['quantity'] as num?)?.toDouble() ?? 0).abs();
        currentQty[id] = (currentQty[id] ?? 0) + qty;
      }
      final sameItems =
          originalQty.length == currentQty.length &&
          originalQty.entries.every(
            (e) => (currentQty[e.key] ?? -1) == e.value,
          );
      if (!sameItems) {
        throw StateError(
          tr(
            'لا يمكن تعديل كميات أو بنود فاتورة محفوظة — المخزون وقيدُها الأصلي مرتبطان بالكميات وقت الإصدار. '
            'استخدم مرتجعاً للإصلاح، أو ألغِ الفاتورة وأعد إصدارها بالكميات الصحيحة.',
          ),
        );
      }
    }

    // النظام المحاسبي: التحقق من التفعيل وجلب تكلفة الأصناف (COGS)
    // قبل المعاملة حتى لا تتأخر كتابة الفاتورة.
    // [إصلاح P0-1]: أي فشل في جلب التكلفة يُفشل الحفظ — لا يُبتلع —
    // لأن الفاتورة يجب أن تُرحّل بتكلفة صحيحة أو لا تُحفظ أصلاً.
    // [إصلاح P1 — تقرير المراجعة الثانية]: منع ترحيل فاتورة بيع فيها
    // أصناف مخزنية بتكلفة رسمية ناقصة (تُفشل الحفظ برسالة أسماء الأصناف)
    // — لا COGS ناقصة بعد اليوم.
    final accountingActive = await AccountingService.isInitializedSafe(
      widget.groupId,
    );
    Map<String, double> itemCosts = const {};
    ItemCostDetails? itemCostDetails;
    if (accountingActive) {
      final draftData = buildInvoiceData(reInvoiceId, invoiceNumber: '');
      final details = await AccountingService.fetchItemCostDetails(
        widget.groupId,
        draftData,
      );
      // منع صريح لترحيل بضاعة بتكلفة ناقصة (فشل مبكر برسالة واضحة)
      AccountingService.assertAllInventoryItemsHaveCosts(draftData, details);
      itemCosts = details.costs;
      itemCostDetails = details;
    }

    await firestore.runTransaction((transaction) async {
      final mainSnapshot = await transaction.get(invoicesRef);
      final currentNumber =
          (mainSnapshot.data()?['lastInvoiceNumber'] as num?)?.toInt() ??
          widget.state.lastInvoiceNumber;
      final nextNumber = currentNumber + 1;
      final generatedNumber = isEditing
          ? widget.invoice!.invoiceNumber
          : widget.type != 'مرتجع'
          ? '${_getTitleEnglish(widget.type)}-${DateTime.now().year}-$nextNumber'
          : 'return-${widget.state.originalInvoiceNumber ?? ''}';
      widget.state.generatedInvoiceNumber = generatedNumber;

      DocumentSnapshot<Map<String, dynamic>>? originalSnapshot;
      Map<String, dynamic>? originalData;
      final returnedById = <String, double>{};
      final originalRef =
          widget.type == 'مرتجع' &&
              widget.state.originalInvoiceId != null &&
              widget.state.originalInvoiceId!.isNotEmpty
          ? itemsCollection.doc(widget.state.originalInvoiceId)
          : null;
      if (originalRef != null) {
        originalSnapshot = await transaction.get(originalRef);
        if (!originalSnapshot.exists) {
          throw StateError('الفاتورة الأصلية غير موجودة.');
        }
        originalData = originalSnapshot.data();
        // يسمح بمرتجع جزئي؛ يتم التحقق من المتبقي لكل itemId
        // [حالة قبول 4] عبر دالة نقية مشتركة مع الاختبارات
        // (validateReturnQuantities في AccountingService).

        final originalItems = (originalData?['items'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .map((raw) => Map<String, dynamic>.from(raw))
            .toList();
        final previousReturned =
            originalData?['returnedQuantities'] as Map<String, dynamic>? ?? {};
        final returnedBefore = <String, double>{};
        for (final entry in previousReturned.entries) {
          returnedBefore[entry.key] = (entry.value as num?)?.toDouble() ?? 0.0;
        }
        // استدعاء الدالة النقية: ترمي عند تجاوز الكمية المتبقية
        returnedById.addAll(
          AccountingService.validateReturnQuantities(
            originalItems: originalItems,
            previouslyReturned: returnedBefore,
            requestedReturns: state.returnItems
                .map((raw) => Map<String, dynamic>.from(raw))
                .toList(),
          ),
        );
      }

      // All reads must happen before any transaction.set/update.
      // [إصلاح M1 — تقرير المراجعة الثالثة] لقطات المخزون تُحفظ هنا
      // (قراءة داخل المعاملة) وتُمرر لحركة المخزون لحساب المتوسط
      // المرجّح وتفحص الكميات السالبة عند إلغاء الشراء [إصلاح L1].
      final stockSnapshots = <String, Map<String, dynamic>>{};
      if (!isEditing && (widget.type == 'بيع' || widget.type == 'شراء')) {
        final stockItems = widget.type == 'شراء'
            ? widget.itemsPurchase
            : widget.itemsSale;
        for (final item in stockItems) {
          final itemId = (item['id'] ?? '').toString();
          final isNewPurchase =
              widget.type == 'شراء' && item['isNewlyAdded'] == true;
          if (itemId.isEmpty && !isNewPurchase) {
            throw StateError(
              trParams('الصنف {name} لا يحتوي على معرف مخزون.', {
                'name': item['name'] ?? '',
              }),
            );
          }
          if (itemId.isEmpty) continue;
          final stockRef = firestore
              .collection('inventory')
              .doc(widget.groupId)
              .collection('items')
              .doc(itemId);
          final stockSnapshot = await transaction.get(stockRef);
          if (!stockSnapshot.exists && !isNewPurchase) {
            throw StateError(
              trParams('الصنف {name} غير موجود في المخزون.', {
                'name': item['name'] ?? '',
              }),
            );
          }
          if (stockSnapshot.exists) {
            stockSnapshots[itemId] = stockSnapshot.data()!;
          }
          final requested = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
          final available =
              (stockSnapshot.data()?['quantity'] as num?)?.toDouble() ?? 0;
          if (widget.type == 'بيع' && available < requested) {
            throw StateError(
              trParams('الكمية المتاحة من {name} هي {qty} فقط.', {
                'name': item['name'] ?? '',
                'qty': available.toStringAsFixed(2),
              }),
            );
          }
        }
      }
      if (!isEditing && widget.type == 'مرتجع') {
        for (final item in state.returnItems) {
          final itemId = (item['id'] ?? '').toString();
          if (itemId.isEmpty) {
            throw StateError('لا يمكن تنفيذ المرتجع بدون itemId للصنف.');
          }
          final stockRef = firestore
              .collection('inventory')
              .doc(widget.groupId)
              .collection('items')
              .doc(itemId);
          final stockSnapshot = await transaction.get(stockRef);
          if (!stockSnapshot.exists) {
            throw StateError('صنف المرتجع غير موجود في المخزون.');
          }
          final requested = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
          final available =
              (stockSnapshot.data()?['quantity'] as num?)?.toDouble() ?? 0;
          if (state.returnType == 'شراء' && available < requested) {
            throw StateError('لا يمكن إرجاع كمية أكبر من المخزون المتاح.');
          }
        }
      }

      final dataFinal = buildInvoiceData(
        reInvoiceId,
        invoiceNumber: generatedNumber,
      );
      if (state.selectedPaymentMethod != 'كاش') {
        for (int i = 0; i < widget.state.paymentScheduleData.length; i++) {
          final payment = widget.state.paymentScheduleData[i];
          dataFinal['payment${i + 1}'] = {
            'type': payment['type'],
            'value': payment['value'],
            'date': (payment['date'] as DateTime).toIso8601String(),
            'status': payment['status'],
          };
        }
      }

      // [إصلاح M1 — تقرير المراجعة الثالثة] تثبيت تكلفة الوحدة على
      // سطر الفاتورة وقت الحفظ (unitCost): فاتورة البيع/المرتجع تخزن
      // تكلفة الصنف الرسمية الحالية، وفاتورة الشراء تخزن تكلفة الشراء
      // المدخلة — فلا يتغير COGS التاريخي لاحقاً عند تغير تكلفة الصنف
      // بالمتوسط المرجح، وتُقرأ computeCogs من السطر أولاً.
      if (widget.type == 'بيع' ||
          widget.type == 'مرتجع' ||
          widget.type == 'شراء') {
        final invoiceItems = (dataFinal['items'] as List<dynamic>? ?? [])
            .toList();
        final itemsWithCost = <Map<String, dynamic>>[];
        for (final raw in invoiceItems) {
          final item = Map<String, dynamic>.from(raw as Map);
          final lineId = (item['itemId'] ?? '').toString();
          if (widget.type == 'شراء') {
            final purchaseCost = AccountingService.round2(
              ((item['cost'] as num?)?.toDouble() ??
                  (item['coast'] as num?)?.toDouble() ??
                  0.0),
            );
            if (purchaseCost > 0) item['unitCost'] = purchaseCost;
          } else {
            final unitCost = itemCosts[lineId];
            if (unitCost != null && unitCost > 0) {
              item['unitCost'] = AccountingService.round2(unitCost);
            }
          }
          itemsWithCost.add(item);
        }
        dataFinal['items'] = itemsWithCost;
      }

      // النظام المحاسبي: ترحيل القيد داخل نفس معاملة الفاتورة.
      // [إصلاح P0-1 — ذرية كاملة]: فشل بناء/كتابة القيد أو كون تاريخ
      // الفاتورة على فترة مقفلة يُفشل معاملة الفاتورة وحركة المخزون
      // بالكامل — لا فاتورة بلا قيد بعد اليوم. الفواتير بلا قيد تُكتشف
      // فقط للبيانات التاريخية القديمة عبر شاشة "فحص الاتساق".
      //
      // [إصلاح N2 — تقرير v3 Update]: يجب استدعاء الترحيل **قبل أول
      // كتابة في المعاملة** — الدالة تقرأ القيد القديم (عند التعديل)
      // وسجل الإقفالات، والقراءة بعد أي كتابة تُرفض على الويب.
      if (accountingActive) {
        await AccountingService.postInvoiceEntryInTransaction(
          transaction,
          groupId: widget.groupId,
          invoiceId: reInvoiceId,
          invoiceData: dataFinal,
          itemCosts: itemCosts,
          itemCostDetails: itemCostDetails,
        );
      }

      transaction.set(invoiceDocRef, dataFinal);
      if (!isEditing) {
        transaction.set(invoicesRef, {
          'lastInvoiceNumber': nextNumber,
        }, SetOptions(merge: true));
      }

      if (originalRef != null && !isEditing) {
        transaction.update(originalRef, {
          'thereIsReturn': true,
          'returnedQuantities': returnedById,
          'returnIds': FieldValue.arrayUnion([reInvoiceId]),
        });
      }
      if (widget.orderId != '' && !isEditing) {
        final orderRef = firestore
            .collection('store_orders')
            .doc(widget.groupId)
            .collection('items')
            .doc(widget.orderId);
        transaction.update(orderRef, {'linkedInvoiceId': reInvoiceId});
      }

      if (!isEditing && (widget.type == 'بيع' || widget.type == 'شراء')) {
        _queueStockOperations(
          transaction,
          firestore,
          generatedNumber,
          stockSnapshots,
        );
      } else if (!isEditing && widget.type == 'مرتجع') {
        _queueReturnStockOperations(transaction, firestore, generatedNumber);
      }
      if (!isEditing) widget.state.lastInvoiceNumber = nextNumber;
    });
  }

  /// حركة المخزون داخل معاملة الفاتورة.
  ///
  /// [إصلاح M1 — تقرير المراجعة الثالثة] فاتورة الشراء لصنف موجود
  /// **تُحدّث تكلفة الصنف بمتوسط مرجح متحرك** داخل المعاملة نفسها:
  ///   التكلفة الجديدة = (الكمية القديمة × التكلفة القديمة + كمية الشراء × تكلفة الشراء) ÷ الكمية الكلية
  /// — بدل ترك التكلفة ثابتة مهما تغيرت أسعار الشراء، فتنحرف تكلفة
  /// المبيعات وهامش الربح. الأصناف الجديدة تُنشأ بتكلفة الشراء المدخلة.
  /// [stockSnapshots] بيانات الصنف المقروءة داخل المعاملة في خطوة
  /// التحقق أعلاه (لا قراءات جديدة بعد الكتابات).
  void _queueStockOperations(
    Transaction transaction,
    FirebaseFirestore firestore,
    String invoiceNumber,
    Map<String, Map<String, dynamic>> stockSnapshots,
  ) {
    final items = widget.type == 'شراء'
        ? widget.itemsPurchase
        : widget.itemsSale;
    for (final item in items) {
      final itemId = (item['id'] ?? '').toString();
      if (itemId.isEmpty) continue;
      final ref = firestore
          .collection('inventory')
          .doc(widget.groupId)
          .collection('items')
          .doc(itemId);
      final quantity = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
      if (widget.type == 'شراء' && item['isNewlyAdded'] == true) {
        transaction.set(ref, {
          'name': item['name'] ?? '',
          'sku': item['sku'] ?? '',
          'unit': item['unit'] ?? '',
          'location': item['location'] ?? '',
          'notes': item['notes'] ?? '',
          'createdAt': FieldValue.serverTimestamp(),
          'deleted': false,
          'price': item['price'] ?? 0.0,
          'cost':
              item['cost'] ??
              item['coast'] ??
              0.0, // [إصلاح P1-7] التكلفة الرسمية
          'coast':
              item['coast'] ?? item['cost'] ?? 0.0, // توافق مع الحقل القديم
          'isInStore': false,
          'quantity': FieldValue.increment(quantity),
          'isNewlyAdded': false,
        }, SetOptions(merge: true));
      } else if (widget.type == 'شراء') {
        // [إصلاح M1] متوسط مرجح متحرك لتكلفة الصنف بعد الشراء
        final snapshot = stockSnapshots[itemId] ?? const {};
        final oldQty = (snapshot['quantity'] as num?)?.toDouble() ?? 0.0;
        final oldCost =
            (snapshot['cost'] as num?)?.toDouble() ??
            (snapshot['coast'] as num?)?.toDouble() ??
            0.0;
        final purchaseCost =
            (item['cost'] as num?)?.toDouble() ??
            (item['coast'] as num?)?.toDouble() ??
            0.0;
        final totalQty = oldQty + quantity;
        if (totalQty > 0 && purchaseCost > 0) {
          final weightedCost = AccountingService.round2(
            ((oldQty * oldCost) + (quantity * purchaseCost)) / totalQty,
          );
          transaction.update(ref, {
            'quantity': FieldValue.increment(quantity),
            'cost': weightedCost, // المتوسط المرجح الجديد
            'coast': weightedCost, // توافق مع الحقل القديم
          });
        } else {
          transaction.update(ref, {'quantity': FieldValue.increment(quantity)});
        }
      } else {
        transaction.update(ref, {'quantity': FieldValue.increment(-quantity)});
      }
      transaction.set(ref.collection('movements').doc(), {
        'type': widget.type == 'شراء' ? 'in' : 'out',
        'qty': quantity,
        'unit': item['unit'] ?? 'unit',
        'note': widget.type == 'شراء'
            ? trParams('تمت الإضافة عن طريق فاتورة الشراء رقم {p1}', {
                'p1': invoiceNumber,
              })
            : 'تم الصرف عن طريق فاتورة البيع رقم $invoiceNumber',
        'createdBy': widget.invoiceCreatorName,
        'createdAt': FieldValue.serverTimestamp(),
        'invoiceId': reInvoiceId,
      });
    }
  }

  void _queueReturnStockOperations(
    Transaction transaction,
    FirebaseFirestore firestore,
    String invoiceNumber,
  ) {
    for (final item in state.returnItems) {
      final itemId = (item['id'] ?? '').toString();
      if (itemId.isEmpty) continue;
      final ref = firestore
          .collection('inventory')
          .doc(widget.groupId)
          .collection('items')
          .doc(itemId);
      final quantity = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
      final delta = state.returnType == 'شراء' ? -quantity : quantity;
      transaction.update(ref, {'quantity': FieldValue.increment(delta)});
      transaction.set(ref.collection('movements').doc(), {
        'type': state.returnType == 'شراء' ? 'out' : 'in',
        'qty': quantity,
        'unit': item['unit'] ?? 'unit',
        'note': 'تم تنفيذ المرتجع رقم $invoiceNumber',
        'createdBy': widget.invoiceCreatorName,
        'createdAt': FieldValue.serverTimestamp(),
        'invoiceId': reInvoiceId,
      });
    }
  }

  /// Get customer label based on invoice type
  String _getCustomerLabel() {
    switch (widget.type) {
      case 'شراء':
        return tr('اسم المورد');
      case 'صيانة':
        return tr('اسم العميل');
      default:
        return tr('اسم العميل');
    }
  }

  /// Add maintenance item dialog
  void _addMaintenanceItem() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          tr('إضافة بند صيانة'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: state.maintenanceDescController,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('وصف البند'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: state.maintenancePriceController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('السعر'),
                // suffixText: 'ج.م',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              if (state.maintenanceDescController.text.isNotEmpty &&
                  state.maintenancePriceController.text.isNotEmpty) {
                setState(() {
                  state.maintenanceItems.add({
                    'name': state.maintenanceDescController.text,
                    'price':
                        double.tryParse(
                          state.maintenancePriceController.text,
                        ) ??
                        0,
                    'quantity': 1,
                  });
                  state.maintenanceDescController.clear();
                  state.maintenancePriceController.clear();
                  _calculateTotals();
                });
                Navigator.pop(context);
              }
            },
            child: Text(tr('إضافة')),
          ),
        ],
      ),
    );
  }

  /// Show dialog for manual item entry
  void _showManualItemDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          tr('إضافة صنف يدوي'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('اسم الصنف'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('السعر'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('الكمية'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.isNotEmpty && priceCtrl.text.isNotEmpty) {
                setState(() {
                  widget.itemsSale.add({
                    'name': nameCtrl.text,
                    'price': double.tryParse(priceCtrl.text) ?? 0,
                    'quantity': double.tryParse(qtyCtrl.text) ?? 1.0,
                    'isManual': true,
                  });
                  _calculateTotals();
                });
                Navigator.pop(context);
              }
            },
            child: Text(tr('إضافة')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.state.loading
        ? const Center(
            child: CircularProgressIndicator(
              strokeWidth: 4,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
            ),
          )
        : Directionality(
            textDirection: LocaleController.instance.direction,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(),
                          const SizedBox(height: 20),
                          _buildInvoiceInfo(),
                          const Divider(height: 32),
                          _buildCustomerSection(),
                          const Divider(height: 32),
                          _buildItemsSection(),
                          const Divider(height: 32),
                          _buildTotalsSection(),
                          const Divider(height: 32),
                          if (widget.type == 'مرتجع') _buildTable(),
                          const Divider(height: 32),
                          if (widget.type == 'بيع' ||
                              widget.type == 'شراء' ||
                              widget.type == 'مرتجع')
                            _buildPaymentMethod(),

                          if ((state.selectedPaymentMethod == 'آجل' ||
                                  state.selectedPaymentMethod == 'تقسيط') &&
                              widget.type != 'عرض سعر') ...[
                            _buildDuePaymentsSection(),
                            const SizedBox(height: 20),
                          ],

                          _buildNotesSection(),
                          const SizedBox(height: 24),
                          _buildSaveButton(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          );
  }

  // ─── UI BUILDERS ───

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.invoiceType.color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            widget.invoiceType.icon,
            color: widget.invoiceType.color,
            size: 28,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.type != 'مرتجع'
                    ? widget.invoiceType.title
                    : 'return-${widget.state.originalInvoiceNumber ?? ''}',
                style: const TextStyle(
                  // fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                widget.type != 'مرتجع'
                    ? '${_getTitleEnglish(widget.type)}-${DateTime.now().year}-${widget.state.lastInvoiceNumber + 1}'
                    : '',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _resetInvoice,
          icon: const Icon(Icons.refresh, color: AppColors.danger),
          tooltip: tr('إعادة تعيين'),
        ),
      ],
    );
  }

  Widget _buildInvoiceInfo() {
    final formattedDate =
        '${widget.state.selectedDate.year}-'
        '${widget.state.selectedDate.month.toString().padLeft(2, '0')}-'
        '${widget.state.selectedDate.day.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildInfoItem(
              icon: Icons.calendar_today_outlined,
              label: tr('التاريخ'),
              value: formattedDate,
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: widget.state.selectedDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  builder: (context, child) => Theme(
                    data: Theme.of(context).copyWith(
                      colorScheme: const ColorScheme.light(
                        primary: AppColors.primary,
                      ),
                    ),
                    child: child!,
                  ),
                );
                if (picked != null) {
                  setState(() => widget.state.selectedDate = picked);
                }
              },
            ),
          ),
          Container(
            height: 40,
            width: 1,
            color: AppColors.divider,
            margin: const EdgeInsets.symmetric(horizontal: 16),
          ),
          Expanded(
            child: _buildInfoItem(
              icon: Icons.numbers_outlined,
              label: tr('رقم الفاتورة'),
              value: '${widget.state.lastInvoiceNumber + 1}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentMethod() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('طريقة الدفع'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: paymentMethods.map((method) {
              final isSelected = state.selectedPaymentMethod == method;
              return Expanded(
                child: InkWell(
                  onTap: () => setState(() {
                    widget.state.resetPaymentSchedule();
                    _resetInstallmentInputs();
                    state.selectedPaymentMethod = method;
                    // Reset payment schedule for new method
                    widget.state.paymentScheduleData = [
                      {
                        "type": "مدفوع",
                        "value": 0.0,
                        'valuePicked': false,
                        "date": DateTime.now(),
                        'datePicked': false,
                        "status": "تم",
                      },
                      {
                        "type": state.selectedPaymentMethod == 'آجل'
                            ? tr('مستحق')
                            : tr('قسط 1'),
                        "value": 0.0,
                        "valuePicked": false,
                        "date": DateTime.now().add(const Duration(days: 30)),
                        'datePicked': false,
                        "status": "!",
                      },
                    ];
                  }),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      method,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildCustomerSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _getCustomerLabel(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            if (widget.type != 'مرتجع')
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => CustomersSuppliers(
                        groupId: widget.groupId,
                        itemsSale: widget.itemsSale.isEmpty
                            ? []
                            : widget.itemsSale,
                        itemsPruchase: widget.itemsPurchase.isEmpty
                            ? []
                            : widget.itemsPurchase,
                        isFromInvoice: true,
                        invoiceType: widget.type,
                        isEditMode: widget.isEditMode,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.people_outline, size: 18),
                label: Text(tr('اختيار من القائمة')),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _buildTextField(
          controller: state.nameController,
          label: tr('الاسم'),
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          controller: state.phoneController,
          label: tr('رقم الهاتف'),
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          controller: state.addressController,
          label: tr('العنوان'),
          icon: Icons.location_on_outlined,
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      enabled: widget.type != 'مرتجع',
      keyboardType: keyboardType,
      textAlign: TextAlign.right,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 20),
      ),
    );
  }

  Widget _buildItemsSection() {
    final items = _currentItems;
    final bool isMaintenance = widget.type == 'صيانة';
    final bool isQuote = widget.type == 'عرض سعر';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isMaintenance
                  ? tr('بنود الصيانة')
                  : widget.type == 'مرتجع'
                  ? tr('الأصناف المرتجعة')
                  : tr('الأصناف'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: widget.type == 'مرتجع'
                    ? Colors.red
                    : AppColors.textPrimary,
              ),
            ),
            if (items.isNotEmpty)
              Text(
                '${items.length} ${isMaintenance ? 'بند' : 'صنف'}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        if (items.isNotEmpty)
          Text(
            tr('اسحب لليمين لحذف البند'),
            style: const TextStyle(
              color: Color.fromARGB(255, 129, 36, 52),
              fontSize: 12,
            ),
          ),
        const SizedBox(height: 12),

        if (items.isEmpty)
          _buildEmptyItemsState(isMaintenance)
        else
          _buildItemsList(items, isMaintenance),

        const SizedBox(height: 12),
        if (widget.type != 'مرتجع') _buildAddItemButton(isMaintenance, isQuote),
      ],
    );
  }

  Widget _buildEmptyItemsState(bool isMaintenance) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border, style: BorderStyle.solid),
        ),
        child: Column(
          children: [
            Icon(
              isMaintenance ? Icons.build_outlined : Icons.inventory_2_outlined,
              size: 48,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              isMaintenance ? tr('لا توجد بنود صيانة') : tr('لا توجد أصناف'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isMaintenance
                  ? tr('أضف بنود الصيانة')
                  : tr('أضف أصناف من المخزن'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemsList(List<Map> items, bool isMaintenance) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        final quantity = (item['quantity'] ?? 0).abs();
        final price = item['price'] ?? 0;
        final total = quantity * price;
        final bool isReturn =
            item['isReturn'] == true || (item['quantity'] ?? 0) < 0;
        // [إصلاح M2] بنود فاتورة بيع/شراء محفوظة لا تُحذف ولا تُعدّل —
        // كمياتها مرتبطة بحركة المخزون وقيودها الأصلي
        final bool lockItemRows =
            widget.isEditMode &&
            widget.invoice?.id != null &&
            !isMaintenance &&
            (widget.type == 'بيع' || widget.type == 'شراء') &&
            (item['id'] ?? '').toString().isNotEmpty;

        return Dismissible(
          key: ValueKey(
            '${widget.type}_${item['id'] ?? 'manual'}_${index}_${item.hashCode}',
          ),
          direction: lockItemRows
              ? DismissDirection.none
              : DismissDirection.endToStart,
          background: Container(
            color: AppColors.danger,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 16),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) {
            setState(() {
              if (isMaintenance) {
                state.maintenanceItems.removeAt(index);
              } else if (widget.type == 'شراء') {
                widget.itemsPurchase.removeAt(index);
              } else if (widget.type == 'مرتجع') {
                state.returnItems.removeAt(index);
              } else {
                widget.itemsSale.removeAt(index);
              }
              _calculateTotals();
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isReturn
                        ? AppColors.danger.withValues(alpha: 0.1)
                        : AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isMaintenance
                        ? Icons.build_outlined
                        : Icons.inventory_2_outlined,
                    color: isReturn ? AppColors.danger : AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['name'] ?? tr('بند غير معروف'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (!isMaintenance)
                        Text(
                          '$quantity × ${price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  total.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isReturn ? AppColors.danger : AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAddItemButton(bool isMaintenance, bool isQuote) {
    // [إصلاح M2 — تقرير المراجعة الثالثة] لا إضافة بنود جديدة لفاتورة
    // بيع/شراء محفوظة — إضافة/حذف بنود يغيّر الكميات المرتبطة بالمخزون
    // والقيد الأصلي. التصحيح بمرتجع أو إلغاء وإعادة إصدار.
    if (widget.isEditMode &&
        widget.invoice?.id != null &&
        !isMaintenance &&
        (widget.type == 'بيع' || widget.type == 'شراء')) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF59E0B)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              color: Color(0xFFB45309),
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr(
                  'بنود الفاتورة المحفوظة مُقفلة — لتصحيح الكميات استخدم مرتجعاً أو ألغِ الفاتورة وأعد إصدارها',
                ),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isMaintenance) {
      return OutlinedButton.icon(
        onPressed: _addMaintenanceItem,
        icon: const Icon(Icons.add_circle_outline),
        label: Text(tr('إضافة بند صيانة')),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
        ),
      );
    }

    if (isQuote) {
      return Column(
        children: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoreScreen(
                    groupId: widget.groupId,
                    isFromInvoice: true,
                    deletedItems: widget.state.total == 0.0,
                    invoiceType: widget.type,
                    customerId: widget.customerId,
                    isEditMode: widget.isEditMode,
                    itemsPurchase: widget.itemsPurchase,
                    itemsSale: widget.itemsSale,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.warehouse_outlined),
            label: Text(tr('اختيار من المخزن')),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _showManualItemDialog,
            icon: const Icon(Icons.edit_note),
            label: Text(tr('إضافة صنف يدوي')),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
        ],
      );
    }

    return OutlinedButton.icon(
      onPressed: widget.type == 'بيع'
          ? () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoreScreen(
                    groupId: widget.groupId,
                    isFromInvoice: true,
                    deletedItems: widget.state.total == 0.0,
                    invoiceType: widget.type,
                    customerId: widget.customerId,
                    isEditMode: widget.isEditMode,
                    itemsPurchase: widget.itemsPurchase,
                    itemsSale: widget.itemsSale,
                  ),
                ),
              );
            }
          : () async {
              await AwesomeDialog(
                dialogType: DialogType.question,
                context: context,
                title: tr('إضـــافة صنف'),
                btnOkText: tr('صنف مخزني'),
                btnCancelText: tr('صنف جديد'),
                btnOkColor: Colors.blueGrey,
                btnCancelColor: const Color.fromARGB(255, 8, 73, 126),
                btnOkOnPress: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StoreScreen(
                        groupId: widget.groupId,
                        isFromInvoice: true,
                        deletedItems: widget.state.total == 0.0,
                        invoiceType: widget.type,
                        customerId: widget.customerId,
                        isEditMode: widget.isEditMode,
                        itemsPurchase: widget.itemsPurchase,
                        itemsSale: widget.itemsSale,
                      ),
                    ),
                  );
                },
                btnCancelOnPress: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddInventoryItemScreen(
                        groupId: widget.groupId,
                        invoiceType: widget.type,
                        isFromInvoice: true,
                        customerId: widget.customerId,
                        isEditMode: widget.isEditMode,
                        itemsPurchase: widget.itemsPurchase,
                        isFromWarehouseScreen: false,
                      ),
                    ),
                  );
                },
              ).show();
            },
      icon: const Icon(Icons.add_circle_outline),
      label: Text(
        widget.type == 'بيع'
            ? tr('إختيـــار صنف من المخزن')
            : tr('إضـــافة صنف'),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 48),
      ),
    );
  }

  Widget _buildTotalsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          if (widget.state.showDiscount || widget.state.showTax)
            _buildTotalRow(tr('المجموع الفرعي'), widget.state.priceSumItems),
          const SizedBox(height: 8),
          if (widget.state.showDiscount)
            _buildEditableTotalRow(
              label: tr('الخصم'),
              controller: state.discountController,
              suffix: '%',
              calculatedValue: widget.state.discountValue,
              color: Colors.redAccent,
              onEdit: () => widget.type != 'مرتجع'
                  ? _showEditDialog(
                      title: tr('تعديل نسبة الخصم'),
                      label: tr('نسبة الخصم'),
                      controller: state.discountController,
                      keyboardType: TextInputType.number,
                      suffix: '%',
                      onSave: _calculateTotals,
                    )
                  : null,
            ),
          const SizedBox(height: 8),
          if (widget.state.showTax)
            _buildEditableTotalRow(
              label: tr('الضريبة'),
              controller: state.taxController,
              suffix: '%',
              calculatedValue: widget.state.taxValue,
              color: Colors.black,
              onEdit: () => widget.type != 'مرتجع'
                  ? _showEditDialog(
                      title: tr('تعديل نسبة الضريبة'),
                      label: tr('نسبة الضريبة'),
                      controller: state.taxController,
                      keyboardType: TextInputType.number,
                      suffix: '%',
                      onSave: _calculateTotals,
                    )
                  : null,
            ),
          if (widget.state.showDiscount || widget.state.showTax)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(),
            ),
          _buildTotalRow(
            tr('الإجمالي الكلي'),
            widget.state.total,
            isTotal: true,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildTotalRow(
    String label,
    double value, {
    bool isTotal = false,
    Color? color,
  }) {
    // FIX: Use post-frame callback safely with mounted check
    if (widget.state.reCalculate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _calculateTotals());
        }
      });
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? 16 : 14,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
            color: isTotal
                ? (color ?? AppColors.textPrimary)
                : AppColors.textSecondary,
          ),
        ),
        Text(
          value.toStringAsFixed(2),
          style: TextStyle(
            fontSize: isTotal ? 20 : 15,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
            color: isTotal
                ? (color ?? AppColors.textPrimary)
                : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildTable() {
    return Table(
      border: TableBorder.all(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(12),
      ),
      columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(1.5)},
      children: [
        // عنوان الجدول
        TableRow(
          decoration: BoxDecoration(color: Colors.blue.shade50),
          children: [
            _tableCell(tr('البيان'), isHeader: true),
            _tableCell(tr('القيمة'), isHeader: true),
          ],
        ),

        // الإجمالي الأصلي
        TableRow(
          children: [
            _tableCell(tr('إجمالي الفاتورة الأصلية')),
            _tableCell('${widget.totalBeforeReturn} ', color: Colors.green),
          ],
        ),
        // إجمالي المدفوع في الفاتورة الأصلية
        TableRow(
          children: [
            _tableCell(tr('إجمالي المدفوع في الفاتورة الأصلية')),
            _tableCell('${widget.totalPaidInstallments} ', color: Colors.red),
          ],
        ),
        // إجمالي المرتجع
        TableRow(
          children: [
            _tableCell(tr('إجمالي المرتجع')),
            _tableCell('${widget.state.total} ', color: Colors.red),
          ],
        ),

        // الصافي بعد المرتجع
        TableRow(
          decoration: BoxDecoration(color: Colors.green.shade50),
          children: [
            _tableCell(tr('الصافي بعد المرتجع'), isBold: true),
            _tableCell(
              '$netTotal ',
              isBold: true,
              color: netTotal < 0.0
                  ? const Color.fromARGB(255, 175, 28, 112)
                  : const Color.fromARGB(255, 6, 88, 9),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tableCell(
    String text, {
    bool isHeader = false,
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isHeader ? 16 : 14,
          fontWeight: isHeader || isBold ? FontWeight.bold : FontWeight.w500,
          color: color ?? Colors.black87,
        ),
      ),
    );
  }

  Widget _buildEditableTotalRow({
    required String label,
    required TextEditingController controller,
    required String suffix,
    required double calculatedValue,
    required VoidCallback? onEdit,
    required Color color,
  }) {
    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${controller.text}%',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              calculatedValue.toStringAsFixed(2),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _resetInstallmentInputs() {
    state.installmentRateController.text = '0';
    state.downPaymentController.text = '0';
    state.numberOfInstallmentsController.text = '1';
    state.installmentPeriodController.text = '30';
    widget.state.installmentRate = 0.0;
    widget.state.downPaymentPercent = 0.0;
    widget.state.downPaymentAmount = 0.0;
    widget.state.numberOfInstallments = 1;
    widget.state.installmentPeriodDays = 30;
  }

  void _applyPaymentSchedule() {
    final rate = (double.tryParse(state.installmentRateController.text) ?? 0.0)
        .clamp(0.0, 200.0)
        .toDouble();
    final downAmount =
        (double.tryParse(state.downPaymentController.text) ?? 0.0)
            .clamp(0.0, widget.state.baseTotal)
            .toDouble();
    final count = (int.tryParse(state.numberOfInstallmentsController.text) ?? 1)
        .clamp(1, 120)
        .toInt();
    final period = (int.tryParse(state.installmentPeriodController.text) ?? 30)
        .clamp(1, 365)
        .toInt();

    state.installmentRateController.text = rate.toStringAsFixed(2);
    state.downPaymentController.text = downAmount.toStringAsFixed(2);
    state.numberOfInstallmentsController.text = count.toString();
    state.installmentPeriodController.text = period.toString();

    widget.state.installmentRate = rate.toDouble();
    widget.state.downPaymentAmount = downAmount;
    widget.state.downPaymentPercent = widget.state.baseTotal > 0
        ? (downAmount / widget.state.baseTotal) * 100
        : 0.0;
    widget.state.numberOfInstallments = count;
    widget.state.installmentPeriodDays = period;

    _calculateTotals();

    // الدفع الآجل = دفعة مستحقة واحدة، بينما التقسيط فقط ينشئ عدة أقساط.
    if (state.selectedPaymentMethod == 'آجل') {
      widget.state.downPaymentPercent = 0.0;
      widget.state.downPaymentValue = 0.0;
      widget.state.remainingAmount = widget.state.total;
      widget.state.numberOfInstallments = 1;
      widget.state.paymentScheduleData = [
        {
          "type": "مدفوع",
          "value": 0.0,
          "valuePicked": true,
          "date": widget.state.selectedDate,
          "datePicked": true,
          "status": "تم",
        },
        {
          "type": "مستحق",
          "value": widget.state.total,
          "valuePicked": true,
          "date": widget.state.selectedDate.add(
            Duration(days: widget.state.installmentPeriodDays),
          ),
          "datePicked": true,
          "status": "!",
        },
      ];
      widget.state.paymentIndexes = [0, 1];
      setState(() {});
      return;
    }

    final total = widget.state.total;
    // الدفعة المقدمة تُحسب من الإجمالي الأساسي، ثم تُضاف الزيادة
    // إلى الرصيد المتبقي فقط.
    final downValue = downAmount;
    final remaining = double.parse((total - downValue).toStringAsFixed(2));
    final each = double.parse((remaining / count).toStringAsFixed(2));

    widget.state.downPaymentValue = downValue;
    widget.state.remainingAmount = remaining;
    widget.state.paymentScheduleData = [
      {
        "type": "مدفوع",
        "value": downValue,
        "valuePicked": true,
        "date": widget.state.selectedDate,
        "datePicked": true,
        "status": "تم",
      },
      ...List.generate(count, (index) {
        final value = index == count - 1
            ? double.parse((remaining - each * (count - 1)).toStringAsFixed(2))
            : each;
        return {
          "type": "قسط ${index + 1}",
          "value": value,
          "valuePicked": true,
          "date": widget.state.selectedDate.add(
            Duration(days: period * (index + 1)),
          ),
          "datePicked": true,
          "status": "!",
        };
      }),
    ];
    widget.state.paymentIndexes = List<int>.generate(
      widget.state.paymentScheduleData.length,
      (i) => i,
    );
    setState(() {});
  }

  Widget _buildInstallmentField({
    required String label,
    required TextEditingController controller,
    required String suffix,
    required TextInputType keyboardType,
  }) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textAlign: TextAlign.right,
        decoration: InputDecoration(labelText: label, suffixText: suffix),
        onTap: () {
          controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: controller.text.length,
          );
        },
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildPaymentCalculationSummary() {
    final base = widget.state.baseTotal;
    final fee = widget.state.installmentFee;
    final total = widget.state.total;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _paymentSummaryRow(tr('الإجمالي الأساسي'), base),
          if (widget.state.downPaymentAmount > 0)
            _paymentSummaryRow(
              tr('الدفعة المقدمة'),
              widget.state.downPaymentAmount,
            ),
          if (fee > 0) _paymentSummaryRow(tr('قيمة الزيادة'), fee),
          const Divider(),
          _paymentSummaryRow(
            tr('الإجمالي النهائي المطلوب'),
            total,
            emphasize: true,
          ),
        ],
      ),
    );
  }

  Widget _paymentSummaryRow(
    String label,
    double value, {
    bool emphasize = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: emphasize ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            trParams('{p1} جنيه', {'p1': value.toStringAsFixed(2)}),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: emphasize ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuePaymentsSection() {
    final isInstallment = state.selectedPaymentMethod == 'تقسيط';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('جدولة المدفوعات'),
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (state.selectedPaymentMethod != 'كاش') ...[
          Row(
            children: [
              _buildInstallmentField(
                label: tr('نسبة الزيادة'),
                controller: state.installmentRateController,
                suffix: '%',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              if (isInstallment) ...[
                const SizedBox(width: 8),
                _buildInstallmentField(
                  label: tr('الدفعة المقدمة'),
                  controller: state.downPaymentController,
                  suffix: '',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (isInstallment)
            Row(
              children: [
                _buildInstallmentField(
                  label: tr('عدد الأقساط'),
                  controller: state.numberOfInstallmentsController,
                  suffix: tr('قسط'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(width: 8),
                _buildInstallmentField(
                  label: tr('مدة القسط'),
                  controller: state.installmentPeriodController,
                  suffix: tr('يوم'),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _applyPaymentSchedule,
              icon: const Icon(Icons.autorenew_rounded, size: 21),
              label: Text(tr('تطبيق الإعدادات وإعادة حساب الأقساط')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 2,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildPaymentCalculationSummary(),
          const SizedBox(height: 12),
        ],
        CustomPaymentsTable(
          total: widget.type == 'مرتجع' ? netTotal : widget.state.total,
          paymentScheduleData: widget.state.paymentScheduleData,
          paymentIndexes: widget.state.paymentIndexes,
          paymentMethod: state.selectedPaymentMethod,
          onDataChanged: () => setState(() {}),
        ),
      ],
    );
  }

  Widget _buildNotesSection() {
    return TextField(
      controller: state.notesController,
      maxLines: 3,
      textAlign: TextAlign.right,
      decoration: InputDecoration(
        labelText: tr('ملاحظات'),
        alignLabelWithHint: true,
        prefixIcon: Padding(
          padding: EdgeInsets.only(bottom: 48),
          child: Icon(Icons.notes_outlined),
        ),
      ),
    );
  }

  Widget _buildSaveButton() {
    final bool hasItems = widget.type == 'صيانة'
        ? state.maintenanceItems.isNotEmpty
        : (widget.itemsSale.isNotEmpty ||
              widget.itemsPurchase.isNotEmpty ||
              state.returnItems.isNotEmpty);

    final bool isValid =
        hasItems &&
        (widget.type != 'مرتجع' || widget.state.originalInvoiceId != null);

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: isValid
            ? () async {
                try {
                  setState(() => widget.state.loading = true);
                  final canProceed = await _checkInvoicesLimit();
                  if (!canProceed) {
                    setState(() => widget.state.loading = false);
                    return;
                  }
                  int toCents(double value) => (value * 100).round();

                  // Recalculate the total only. Do not rebuild the schedule here,
                  // because the user may have edited one or more installments manually.
                  if (state.selectedPaymentMethod != 'كاش') {
                    _calculateTotals();
                  }

                  // Validate payment schedule sums
                  if (state.selectedPaymentMethod != 'كاش' &&
                      widget.type != 'عرض سعر') {
                    final sum = widget.state.paymentScheduleData.fold<double>(
                      0.0,
                      (sum, item) {
                        final value = item['value'];
                        return sum + (value is num ? value.toDouble() : 0.0);
                      },
                    );

                    final sumInCents = toCents(sum);
                    final totalInCents = toCents(widget.state.total);

                    if (sumInCents != totalInCents) {
                      final difference = (sum - widget.state.total).abs();
                      final isOver = sumInCents > totalInCents;
                      AwesomeDialog(
                        context: context,
                        dialogType: DialogType.error,
                        title: isOver
                            ? tr('مجموع الدفعات أكبر من الإجمالي')
                            : tr('مجموع الدفعات أقل من الإجمالي'),
                        desc: isOver
                            ? trParams(
                                'قم بتخفيض قيمة الدفعات بمقدار {p1} جنيه حتى يساوي المجموع الإجمالي النهائي.',
                                {'p1': difference.toStringAsFixed(2)},
                              )
                            : 'قم بزيادة قيمة الدفعات بمقدار ${difference.toStringAsFixed(2)} جنيه حتى يساوي المجموع الإجمالي النهائي.',
                        btnOkText: tr('حسنًا'),
                        btnOkOnPress: () {},
                      ).show();
                      setState(() => widget.state.loading = false);
                      return;
                    }
                  }
                  await saveInvoice();
                  setState(() => widget.state.loading = false);
                  if (!mounted) return;

                  await showCustomDialog(
                    context: context,
                    title: tr('تم الحفظ بنجاح'),
                    message: tr('اختر نوع طباعة الفاتورة'),
                  );

                  if (!mounted) return;

                  /*  Navigator.popUntil(
                    context,
                    ModalRoute.withName(WorkspaceHomeScreen.screenroute),
                  ); */
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          e is StateError
                              ? e.message.toString()
                              : '${tr('خطأ:')} $e',
                        ),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                  }
                  setState(() => widget.state.loading = false);
                }
              }
            : null,
        icon: const Icon(Icons.save_outlined, color: Colors.white),
        label: Text(
          widget.type == 'عرض سعر'
              ? tr('حفظ عرض السعر')
              : tr('حفظ وطباعة الفاتورة'),
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.success,
          disabledBackgroundColor: AppColors.border,
        ),
      ),
    );
  }

  Future<void> showCustomDialog({
    required BuildContext context,
    required String title,
    required String message,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        Future<void> finish({bool? thermal}) async {
          if (thermal == null) {
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            if (mounted) {
              context.go('/workspace/${Uri.encodeComponent(widget.groupId)}');
            }
            return;
          }

          try {
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            await _printMode(thermal);
            if (mounted) {
              context.go('/workspace/${Uri.encodeComponent(widget.groupId)}');
            }
          } catch (e) {
            if (mounted) {
              setState(() => widget.state.loading = false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    trParams('حدث خطأ أثناء الطباعة: {p1}', {'p1': e}),
                  ),
                ),
              );
            }
          }
        }

        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              ElevatedButton(
                onPressed: () => finish(thermal: true),
                child: Text(tr('حرارية')),
              ),
              ElevatedButton(
                onPressed: () => finish(thermal: false),
                child: const Text('A4'),
              ),
              TextButton(
                onPressed: () => finish(),
                child: Text(tr('بدون طباعة')),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _printMode(bool thermalInvoice) async {
    try {
      setState(() => widget.state.loading = true);
      // Prepare items for PDF
      List<Map<String, dynamic>> pdfItems = [];
      if (widget.type == 'صيانة') {
        pdfItems = state.maintenanceItems
            .map(
              (item) => {
                'name': item['name'],
                'quantity': item['quantity'] ?? 1,
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 1) * (item['price'] ?? 0),
              },
            )
            .toList();
      } else if (widget.type == 'شراء') {
        pdfItems = widget.itemsPurchase
            .map(
              (item) => {
                'name': item['name'] ?? '',
                'quantity': item['quantity'] ?? 0,
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 0) * (item['price'] ?? 0),
              },
            )
            .toList();
      } else if (widget.type == 'مرتجع') {
        // FIX: Use state.returnItems for PDF generation
        pdfItems = state.returnItems
            .map(
              (item) => {
                'name': item['name'] ?? '',
                'quantity': (item['quantity'] ?? 0).abs(),
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 0).abs() * (item['price'] ?? 0),
              },
            )
            .toList();
      } else {
        pdfItems = widget.itemsSale
            .map(
              (item) => {
                'name': item['name'] ?? '',
                'quantity': (item['quantity'] ?? 0).abs(),
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 0).abs() * (item['price'] ?? 0),
              },
            )
            .toList();
      }
      if (thermalInvoice == true) {
        final pdfBytes = await ThermalPrinterService.generateThermalPdf(
          invoiceType: widget.type,
          invoiceNumber:
              widget.state.generatedInvoiceNumber ??
              "${_getTitleEnglish(widget.type)}-${DateTime.now().year}-${widget.state.lastInvoiceNumber}",
          invoiceDate: widget.state.selectedDate,
          clientName: state.nameController.text,
          items: pdfItems,
          subtotal: widget.state.priceSumItems,
          discount: widget.state.discountValue,
          tax: widget.state.taxValue,
          total: widget.state.total,
          installmentRate: widget.state.installmentRate,
          installmentFee: widget.state.installmentFee,
          downPaymentAmount: widget.state.downPaymentAmount,
          notes: state.notesController.text.isNotEmpty
              ? state.notesController.text
              : null,
          companyName: widget.state.companyName,
          isQuote: widget.type == 'عرض سعر',
        );
        await ThermalPrinterService.printThermalPdf(pdfBytes);

        // المشاركة أصبحت إجراءً منفصلًا، ولا تتم تلقائيًا بعد الطباعة.
      } else {
        await InvoiceGenerator.generateProfessionalInvoice(
          invoiceType: widget.type,
          invoiceNumber:
              widget.state.generatedInvoiceNumber ??
              "${_getTitleEnglish(widget.type)}-${DateTime.now().year}-${widget.state.lastInvoiceNumber}",
          invoiceDate: widget.state.selectedDate,
          clientName: state.nameController.text,
          clientAddress: state.addressController.text,
          clientPhone: state.phoneController.text,
          items: pdfItems,
          subtotal: widget.state.priceSumItems,
          discount: widget.state.discountValue,
          tax: widget.state.taxValue,
          total: widget.state.total,
          installmentRate: widget.state.installmentRate,
          installmentFee: widget.state.installmentFee,
          downPaymentAmount: widget.state.downPaymentAmount,
          notes: state.notesController.text.isNotEmpty
              ? state.notesController.text
              : null,
          companyName: widget.state.companyName,
          companyAddress: widget.state.companyAddress,
          companyPhone: widget.state.companyPhone,
          companyEmail: widget.state.companyEmail,
          companyLogoPath: widget.state.companyLogoPath,
          isDue: state.selectedPaymentMethod == 'آجل',
          isInstallment: state.selectedPaymentMethod == 'تقسيط',
          dueDates: widget.state.paymentScheduleData,
          showAddress: widget.state.showAddress,
          showEmail: widget.state.showEmail,
          showDiscount: widget.state.showDiscount,
          showLogo: widget.state.showLogo,
          showNotes: widget.state.showNotes,
          showPhone: widget.state.showPhone,
          showTax: widget.state.showTax,
          isQuote: widget.type == 'عرض سعر',
          originalInvoiceNumber: widget.state.originalInvoiceNumber,
        );
      }

      setState(() => widget.state.loading = false);

      // Reset controllers
      state.nameController.clear();
      state.addressController.clear();
      state.phoneController.clear();
      state.notesController.clear();
      state.taxController.text = '0';
      state.discountController.text = '0';
      widget.itemsSale.clear();
      widget.itemsPurchase.clear();
      state.selectedPaymentMethod = 'كاش';
      _resetInstallmentInputs();
      state.returnItems.clear();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  widget.type == 'عرض سعر'
                      ? tr('تم حفظ عرض السعر')
                      : tr('تم حفظ الفاتورة بنجاح'),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trParams('خطأ: {p1}', {'p1': e})),
            backgroundColor: AppColors.danger,
          ),
        );
      }
      setState(() => widget.state.loading = false);
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 6: PAYMENTS TABLE (Refactored with proper data flow) ════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class CustomPaymentsTable extends StatefulWidget {
  final double total;
  final List<Map<String, dynamic>> paymentScheduleData;
  final List<int> paymentIndexes;
  final String? paymentMethod;
  final VoidCallback onDataChanged;

  const CustomPaymentsTable({
    super.key,
    required this.total,
    required this.paymentScheduleData,
    required this.paymentIndexes,
    required this.paymentMethod,
    required this.onDataChanged,
  });

  @override
  State<CustomPaymentsTable> createState() => _CustomPaymentsTableState();
}

class _CustomPaymentsTableState extends State<CustomPaymentsTable> {
  String formatDate(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  void editValue(int index) {
    final controller = TextEditingController(
      text: widget.paymentScheduleData[index]['value'].toString(),
    );
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          tr('تعديل القيمة'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.right,
            decoration: InputDecoration(labelText: tr('المبلغ')),
            onTap: () {
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            },
            validator: (value) {
              final parsed = double.tryParse(value ?? '0') ?? 0;
              if (parsed < 0) {
                return tr('المبلغ لا يمكن أن يكون سالبًا');
              }
              if (parsed > widget.total) {
                return tr('المبلغ يجب ألا يتجاوز الإجمالي');
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                setState(() {
                  final value = double.tryParse(controller.text) ?? 0;
                  widget.paymentScheduleData[index]['value'] = value;
                  widget.paymentScheduleData[index]['valuePicked'] = true;

                  // Auto-calculate remaining
                  double sum = widget.paymentScheduleData
                      .take(index + 1)
                      .fold(
                        0.0,
                        (sum, item) => sum + (item['value'] as num).toDouble(),
                      );
                  double remaining = widget.total - sum;

                  if (remaining > 0 &&
                      index < widget.paymentScheduleData.length - 1) {
                    for (
                      int i = index + 1;
                      i < widget.paymentScheduleData.length;
                      i++
                    ) {
                      widget.paymentScheduleData[i]['value'] =
                          remaining /
                          (widget.paymentScheduleData.length - index - 1);
                      widget.paymentScheduleData[i]['valuePicked'] = true;
                    }
                  }
                });
                widget.onDataChanged();
                Navigator.pop(context);
              }
            },
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
  }

  Future<void> pickDate(int index) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.paymentScheduleData[index]['date'] as DateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: AppColors.primary),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      setState(() {
        widget.paymentScheduleData[index]['date'] = picked;
        widget.paymentScheduleData[index]['datePicked'] = true;
      });

      if (widget.paymentScheduleData[0]['datePicked'] == true) {
        final otherIndexes = widget.paymentIndexes
            .where((item) => item != 0)
            .toList();
        for (var i in otherIndexes) {
          setState(() {
            widget.paymentScheduleData[i]['datePicked'] = true;
          });
        }
      }
      widget.onDataChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 16,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        tr('النوع'),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        tr('القيمة'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        tr('التاريخ'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        tr('الحالة'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),

              // Rows
              ...List.generate(widget.paymentScheduleData.length, (index) {
                final item = widget.paymentScheduleData[index];
                return Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            item['type'],
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          onTap: () => editValue(index),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            color: item['valuePicked']
                                ? Colors.transparent
                                : AppColors.primary.withValues(alpha: 0.05),
                            child: Text(
                              item['valuePicked']
                                  ? (item['value'] as double).toStringAsFixed(2)
                                  : tr('تعديل'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: item['valuePicked']
                                    ? AppColors.textPrimary
                                    : AppColors.primary,
                                fontWeight: item['valuePicked']
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          onTap: () => pickDate(index),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            color: item['datePicked']
                                ? Colors.transparent
                                : AppColors.primary.withValues(alpha: 0.05),
                            child: Text(
                              item['datePicked']
                                  ? formatDate(item['date'] as DateTime)
                                  : tr('تعديل'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: item['datePicked']
                                    ? AppColors.textPrimary
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          child: Icon(
                            item['status'] == 'تم'
                                ? Icons.check_circle
                                : Icons.pending,
                            color: item['status'] == 'تم'
                                ? AppColors.success
                                : AppColors.warning,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        if (widget.paymentMethod == 'تقسيط')
          TextButton(
            onPressed: () {
              setState(() {
                widget.paymentScheduleData.add({
                  "type": 'قسط ${widget.paymentScheduleData.length}',
                  "value": 0.0,
                  "valuePicked": false,
                  "date": DateTime.now().add(
                    Duration(days: 30 * (widget.paymentScheduleData.length)),
                  ),
                  'datePicked': false,
                  "status": "!",
                });
              });
              widget.paymentIndexes.add(widget.paymentIndexes.length);
              widget.onDataChanged();
            },
            child: Text(tr('إضافة قسط')),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ═══ SECTION 7: PDF GENERATOR (Corrected & Optimized) ════════════════════════════
// ═══════════════════════════════════════════════════════════════════════════════

class PdfTheme {
  const PdfTheme._();

  static const PdfColor primary = PdfColor.fromInt(0xFF2563EB);
  static const PdfColor primaryDark = PdfColor.fromInt(0xFF1D4ED8);
  static const PdfColor success = PdfColor.fromInt(0xFF10B981);
  static const PdfColor warning = PdfColor.fromInt(0xFFF59E0B);
  static const PdfColor danger = PdfColor.fromInt(0xFFEF4444);
  static const PdfColor info = PdfColor.fromInt(0xFF0EA5E9);
  static const PdfColor textPrimary = PdfColor.fromInt(0xFF1E293B);
  static const PdfColor textSecondary = PdfColor.fromInt(0xFF64748B);
  static const PdfColor background = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor surface = PdfColor.fromInt(0xFFFFFFFF);
  static const PdfColor border = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor headerBg = PdfColor.fromInt(0xFF1E293B);
}

class InvoiceTypeStyle {
  final String titleAr;
  final String titleEn;
  final PdfColor primaryColor;
  final PdfColor lightColor;
  final String badgeText;

  const InvoiceTypeStyle({
    required this.titleAr,
    required this.titleEn,
    required this.primaryColor,
    required this.lightColor,
    required this.badgeText,
  });
}

class InvoiceTypeStyles {
  const InvoiceTypeStyles._();

  static final Map<String, InvoiceTypeStyle> _styles = {
    'بيع': InvoiceTypeStyle(
      titleAr: 'فاتورة بيع',
      titleEn: 'SALE INVOICE',
      primaryColor: PdfTheme.success,
      lightColor: const PdfColor.fromInt(0xFFD1FAE5),
      badgeText: 'SALE',
    ),
    'شراء': InvoiceTypeStyle(
      titleAr: 'فاتورة شراء',
      titleEn: 'PURCHASE INVOICE',
      primaryColor: PdfTheme.primary,
      lightColor: const PdfColor.fromInt(0xFFDBEAFE),
      badgeText: 'PURCHASE',
    ),
    'صيانة': InvoiceTypeStyle(
      titleAr: 'فاتورة صيانة',
      titleEn: 'MAINTENANCE INVOICE',
      primaryColor: PdfTheme.warning,
      lightColor: const PdfColor.fromInt(0xFFFEF3C7),
      badgeText: 'MAINTENANCE',
    ),
    'مرتجع': InvoiceTypeStyle(
      titleAr: 'فاتورة مرتجع',
      titleEn: 'RETURN INVOICE',
      primaryColor: PdfTheme.danger,
      lightColor: const PdfColor.fromInt(0xFFFEE2E2),
      badgeText: 'RETURN',
    ),
    'عرض سعر': InvoiceTypeStyle(
      titleAr: 'عرض سعر',
      titleEn: 'QUOTATION',
      primaryColor: PdfTheme.info,
      lightColor: const PdfColor.fromInt(0xFFE0F2FE),
      badgeText: 'QUOTE',
    ),
  };

  static InvoiceTypeStyle get(String type) {
    return _styles[type] ?? _styles['بيع']!;
  }
}

/* // Helper widget for bullet points
pw.Widget _pdfBullet(PdfColor color, {double size = 8}) {
  return pw.Container(
    width: size,
    height: size,
    decoration: pw.BoxDecoration(
      color: color,
      borderRadius: pw.BorderRadius.circular(size / 2),
    ),
  );
}

// Helper widget for small labels
pw.Widget _pdfIconLabel(String label, PdfColor color, {double fontSize = 8}) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: pw.BoxDecoration(
      color: color,
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Text(
      label,
      style: pw.TextStyle(
        fontSize: fontSize,
        color: PdfColors.white,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );
} */

class InvoiceGenerator {
  const InvoiceGenerator._();

  static Future<Uint8List> generateProfessionalInvoice({
    required String invoiceType,
    required String invoiceNumber,
    required DateTime invoiceDate,
    required String clientName,
    required String clientAddress,
    required String clientPhone,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discount,
    required double tax,
    required double total,
    double installmentRate = 0.0,
    double installmentFee = 0.0,
    double downPaymentAmount = 0.0,
    required bool isDue,
    required bool isInstallment,
    List<Map<String, dynamic>>? dueDates,
    String? notes,
    String? companyName,
    String? companyAddress,
    String? companyPhone,
    String? companyEmail,
    String? companyLogoPath,
    bool? showLogo,
    bool? showAddress,
    bool? showPhone,
    bool? showEmail,
    bool? showNotes,
    bool? showTax,
    bool? showDiscount,
    bool isQuote = false,
    String? originalInvoiceNumber,
    bool shareOnly = false,
  }) async {
    final pdf = pw.Document();

    // Load fonts
    final arabicFont = await PdfGoogleFonts.cairoRegular();
    final arabicFontBold = await PdfGoogleFonts.cairoBold();

    // Load logo
    pw.MemoryImage? logoImage;
    if (companyLogoPath != null && File(companyLogoPath).existsSync()) {
      final bytes = await File(companyLogoPath).readAsBytes();
      logoImage = pw.MemoryImage(bytes);
    }

    // Get invoice style based on type
    final style = InvoiceTypeStyles.get(invoiceType);

    // Pre-calculate values
    final formattedDate =
        '${invoiceDate.year}-${invoiceDate.month.toString().padLeft(2, '0')}-${invoiceDate.day.toString().padLeft(2, '0')}';

    String paymentStatus;
    PdfColor paymentColor;
    if (isQuote) {
      paymentStatus = 'عرض سعر';
      paymentColor = PdfTheme.info;
    } else if (isInstallment) {
      paymentStatus = 'تقسيط';
      paymentColor = PdfTheme.warning;
    } else if (isDue) {
      paymentStatus = 'آجل';
      paymentColor = PdfTheme.warning;
    } else {
      paymentStatus = 'مدفوع';
      paymentColor = PdfTheme.success;
    }

    String clientLabel;
    if (invoiceType == 'شراء') {
      clientLabel = 'المورد';
    } else {
      clientLabel = 'العميل';
    }

    String footerText = '';
    if (isQuote) {
      footerText = 'عرض سعر صالح لمدة 15 يوماً';
    }

    // Table setup
    List<String> headers;
    Map<int, pw.Alignment> cellAlignments;
    List<List<dynamic>> tableData;

    if (invoiceType == 'صيانة') {
      headers = ['الإجمالي', 'السعر', 'البند'];
      cellAlignments = {
        0: pw.Alignment.center,
        1: pw.Alignment.center,
        2: pw.Alignment.centerRight,
      };
    } else {
      headers = ['الإجمالي', 'السعر', 'الكمية', 'الوصف'];
      cellAlignments = {
        0: pw.Alignment.center,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.centerRight,
      };
    }

    tableData = items.map((item) {
      final qty = (item['quantity'] ?? 0) as num;
      final price = (item['price'] ?? 0) as num;
      final itemTotal = qty * price;

      if (invoiceType == 'صيانة') {
        return [
          itemTotal.toStringAsFixed(2),
          price.toStringAsFixed(2),
          item['name']?.toString() ?? '',
        ];
      }
      return [
        itemTotal.toStringAsFixed(2),
        price.toStringAsFixed(2),
        qty.toString(),
        item['name']?.toString() ?? '',
      ];
    }).toList();

    // Helper function for consistent text styling
    pw.TextStyle textStyle({
      double fontSize = 10,
      PdfColor color = PdfTheme.textPrimary,
      pw.FontWeight fontWeight = pw.FontWeight.normal,
    }) {
      return pw.TextStyle(
        font: arabicFont,
        fontBold: arabicFontBold,
        fontSize: fontSize,
        color: color,
        fontWeight: fontWeight,
      );
    }

    pw.Widget summaryRow(
      String label,
      double value, {
      bool isTotal = false,
      bool isDiscount = false,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              label,
              style: textStyle(
                fontSize: isTotal ? 10 : 9,
                color: isTotal ? PdfTheme.textPrimary : PdfTheme.textSecondary,
                fontWeight: isTotal ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
            pw.Text(
              value.toStringAsFixed(2),
              style: textStyle(
                fontSize: isTotal ? 12 : 10,
                color: isDiscount
                    ? PdfTheme.danger
                    : (isTotal ? style.primaryColor : PdfTheme.textPrimary),
                fontWeight: isTotal ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      );
    }

    // ==================== BUILD PDF ====================
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFontBold),
          buildBackground: isQuote
              ? (context) => pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Watermark(
                    angle: 0.5,
                    child: pw.Opacity(
                      opacity: 0.06,
                      child: pw.Text(
                        'QUOTATION',
                        style: pw.TextStyle(
                          fontSize: 70,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfTheme.info,
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        build: (context) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // ═══ HEADER + BADGE + META ═══
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(16),
                  decoration: pw.BoxDecoration(
                    color: PdfTheme.headerBg,
                    borderRadius: const pw.BorderRadius.only(
                      topLeft: pw.Radius.circular(12),
                      topRight: pw.Radius.circular(12),
                    ),
                  ),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Invoice type badge
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: pw.BoxDecoration(
                          color: style.primaryColor,
                          borderRadius: pw.BorderRadius.circular(8),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            pw.Text(
                              style.titleAr,
                              style: textStyle(
                                fontSize: 14,
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.Text(
                              style.titleEn,
                              style: textStyle(
                                fontSize: 8,
                                color: PdfColors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      // Company info
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              companyName ?? tr('اسم الشركة'),
                              style: textStyle(
                                fontSize: 18,
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 6),
                            pw.Wrap(
                              spacing: 12,
                              children: [
                                if (companyPhone != null && showPhone != false)
                                  pw.Text(
                                    companyPhone,
                                    style: textStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey400,
                                    ),
                                  ),
                                if (companyAddress != null &&
                                    showAddress != false)
                                  pw.Text(
                                    companyAddress,
                                    style: textStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey400,
                                    ),
                                  ),
                                if (companyEmail != null && showEmail != false)
                                  pw.Text(
                                    companyEmail,
                                    style: textStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey400,
                                    ),
                                  ),
                              ],
                            ),
                            pw.SizedBox(height: 6),
                            pw.Row(
                              children: [
                                if (!isQuote && invoiceType != 'مرتجع')
                                  pw.Text(
                                    trParams('رقم: {p1}', {
                                      'p1': invoiceNumber,
                                    }),
                                    style: textStyle(
                                      fontSize: 9,
                                      color: PdfColors.white,
                                    ),
                                  ),
                                pw.SizedBox(width: 12),
                                if (!isQuote && invoiceType != 'مرتجع')
                                  pw.Container(
                                    padding: const pw.EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: pw.BoxDecoration(
                                      color: paymentColor,
                                      borderRadius: pw.BorderRadius.circular(4),
                                    ),
                                    child: pw.Text(
                                      paymentStatus,
                                      style: textStyle(
                                        fontSize: 8,
                                        color: PdfColors.white,
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Logo
                      if (logoImage != null && showLogo != false)
                        pw.Column(
                          children: [
                            pw.Container(
                              width: 50,
                              height: 50,
                              decoration: pw.BoxDecoration(
                                color: PdfColors.white,
                                borderRadius: pw.BorderRadius.circular(8),
                                border: pw.Border.all(
                                  color: PdfTheme.border,
                                  width: 0.5,
                                ),
                              ),
                              padding: const pw.EdgeInsets.all(4),
                              child: pw.Image(logoImage, fit: pw.BoxFit.fill),
                            ),
                            pw.Text(
                              trParams('التاريخ: {p1}', {'p1': formattedDate}),
                              style: textStyle(
                                fontSize: 9,
                                color: PdfColors.white,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // ═══ CLIENT SECTION ═══
                if (clientName.isNotEmpty)
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfTheme.border, width: 1),
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Row(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: pw.BoxDecoration(
                            color: style.lightColor,
                            borderRadius: pw.BorderRadius.circular(4),
                          ),
                          child: pw.Text(
                            clientLabel,
                            style: textStyle(
                              fontSize: 9,
                              color: style.primaryColor,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        pw.Text(
                          clientName,
                          style: textStyle(
                            fontSize: 13,
                            color: PdfTheme.textPrimary,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        pw.Expanded(
                          child: pw.Wrap(
                            spacing: 8,
                            children: [
                              if (clientAddress.isNotEmpty)
                                pw.Text(
                                  clientAddress,
                                  style: textStyle(
                                    fontSize: 8,
                                    color: PdfTheme.textSecondary,
                                  ),
                                ),
                              if (clientPhone.isNotEmpty)
                                pw.Text(
                                  clientPhone,
                                  style: textStyle(
                                    fontSize: 8,
                                    color: PdfTheme.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (originalInvoiceNumber != null)
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: pw.BoxDecoration(
                              color: PdfTheme.danger,
                              borderRadius: pw.BorderRadius.circular(4),
                            ),
                            child: pw.Text(
                              trParams('مرتجع من: {p1}', {
                                'p1': originalInvoiceNumber,
                              }),
                              style: textStyle(
                                fontSize: 8,
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                pw.SizedBox(height: 12),

                // ═══ ITEMS TABLE ═══
                pw.TableHelper.fromTextArray(
                  headers: headers,
                  headerStyle: textStyle(
                    fontSize: 10,
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  headerDecoration: pw.BoxDecoration(
                    color: style.primaryColor,
                    borderRadius: const pw.BorderRadius.only(
                      topLeft: pw.Radius.circular(8),
                      topRight: pw.Radius.circular(8),
                    ),
                  ),
                  headerHeight: 28,
                  cellHeight: 32,
                  cellStyle: textStyle(
                    fontSize: 9,
                    color: PdfTheme.textPrimary,
                  ),
                  cellAlignments: cellAlignments,
                  oddRowDecoration: const pw.BoxDecoration(
                    color: PdfTheme.background,
                  ),
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(
                      color: PdfTheme.border,
                      width: 0.5,
                    ),
                  ),
                  data: tableData,
                ),
                pw.SizedBox(height: 12),

                // ═══ SUMMARY ═══
                pw.Align(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Container(
                    width: 220,
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: PdfTheme.background,
                      borderRadius: pw.BorderRadius.circular(8),
                      border: pw.Border.all(color: PdfTheme.border, width: 1),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          tr('الملخص'),
                          style: textStyle(
                            fontSize: 10,
                            color: PdfTheme.textSecondary,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        summaryRow(tr('المجموع الأساسي:'), subtotal),
                        if (showDiscount != false && discount > 0)
                          summaryRow(tr('الخصم:'), discount, isDiscount: true),
                        if (showTax != false && tax > 0)
                          summaryRow(tr('الضريبة:'), tax),
                        if (installmentFee > 0)
                          summaryRow(tr('زيادة التقسيط:'), installmentFee),
                        if (downPaymentAmount > 0)
                          summaryRow(tr('الدفعة المقدمة:'), downPaymentAmount),
                        pw.Divider(
                          color: PdfTheme.border,
                          height: 10,
                          thickness: 0.5,
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(6),
                          decoration: pw.BoxDecoration(
                            color: style.lightColor,
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          child: summaryRow(
                            tr('الإجمالي:'),
                            total,
                            isTotal: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Payment schedule
                if (dueDates != null &&
                    dueDates.isNotEmpty &&
                    (isDue || isInstallment) &&
                    !isQuote)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(height: 12),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: pw.BoxDecoration(
                          color: style.lightColor,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          tr('المدفوعات'),
                          style: textStyle(
                            fontSize: 9,
                            color: style.primaryColor,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.TableHelper.fromTextArray(
                        headers: [
                          tr('الحالة'),
                          tr('التاريخ'),
                          tr('القيمة'),
                          tr('النوع'),
                        ],
                        headerStyle: textStyle(
                          fontSize: 9,
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold,
                        ),
                        headerDecoration: const pw.BoxDecoration(
                          color: PdfTheme.headerBg,
                        ),
                        headerHeight: 24,
                        cellHeight: 26,
                        headerAlignments: {
                          0: pw.Alignment.center,
                          1: pw.Alignment.center,
                          2: pw.Alignment.center,
                          3: pw.Alignment.center,
                        },
                        cellAlignment: pw.Alignment.center,
                        cellStyle: textStyle(
                          fontSize: 8,
                          color: PdfTheme.textPrimary,
                        ),
                        columnWidths: {
                          0: const pw.FlexColumnWidth(0.8),
                          1: const pw.FlexColumnWidth(1.2),
                          2: const pw.FlexColumnWidth(1),
                          3: const pw.FlexColumnWidth(1),
                        },
                        border: pw.TableBorder(
                          horizontalInside: pw.BorderSide(
                            color: PdfTheme.border,
                            width: 0.5,
                          ),
                        ),
                        data: dueDates.map((item) {
                          final date = item['date'] is DateTime
                              ? item['date'] as DateTime
                              : DateTime.parse(item['date'].toString());
                          final status = item['status']?.toString() ?? '';
                          final isPaid = status == 'تم';
                          return [
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: pw.BoxDecoration(
                                color: isPaid
                                    ? PdfTheme.success
                                    : PdfTheme.warning,
                                borderRadius: pw.BorderRadius.circular(4),
                              ),
                              child: pw.Text(
                                status,
                                style: textStyle(
                                  fontSize: 8,
                                  color: PdfColors.white,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ),
                            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                            '${(item['value'] ?? 0.0).toStringAsFixed(2)}',
                            item['type']?.toString() ?? '',
                          ];
                        }).toList(),
                      ),
                    ],
                  ),

                // Notes
                if (notes != null && notes.isNotEmpty && showNotes != false)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(height: 12),
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(10),
                        decoration: pw.BoxDecoration(
                          color: PdfTheme.background,
                          borderRadius: pw.BorderRadius.circular(8),
                          border: pw.Border.all(
                            color: PdfTheme.border,
                            width: 1,
                          ),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              tr('ملاحظات'),
                              style: textStyle(
                                fontSize: 10,
                                color: PdfTheme.textSecondary,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              notes,
                              style: textStyle(
                                fontSize: 9,
                                color: PdfTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                // ═══ FOOTER ═══
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 16),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfTheme.background,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              tr('شكراً لتعاملكم معنا'),
                              style: textStyle(
                                fontSize: 10,
                                color: PdfTheme.textPrimary,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Text(
                              footerText,
                              style: textStyle(
                                fontSize: 7,
                                color: PdfTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      /*  pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: invoiceNumber,
                        width: 40,
                        height: 40,
                      ), */
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final fileName = '${isQuote ? 'عرض_سعر' : 'فاتورة'}_$invoiceNumber.pdf';

    if (shareOnly) {
      // Share the generated A4 PDF without invoking the print dialog.
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    } else {
      // Keep the pre-existing behavior for invoice creation and print flows.
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => bytes,
        name: fileName,
      );
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    }

    return bytes;
  }
}

class ThermalPrinterService {
  // ═══════════════════════════════════════════════════
  // Generate thermal PDF - FIXED
  // ═══════════════════════════════════════════════════
  static Future<Uint8List> generateThermalPdf({
    required String invoiceType,
    required String invoiceNumber,
    required DateTime invoiceDate,
    required String clientName,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discount,
    required double tax,
    required double total,
    double installmentRate = 0.0,
    double installmentFee = 0.0,
    double downPaymentAmount = 0.0,
    String? companyName,
    String? notes,
    bool isQuote = false,
  }) async {
    final pdf = pw.Document();

    // ═══ FIXED: 80mm thermal roll width ═══
    // 80mm = 226.77 points (72 dpi)
    final rollWidth = 80.0 * 72.0 / 25.4;

    // ═══ FIXED: Load Arabic font with fallback ═══
    final arabicFont = await PdfGoogleFonts.cairoRegular();
    final arabicFontBold = await PdfGoogleFonts.cairoBold();

    final formattedDate =
        '${invoiceDate.year}-${invoiceDate.month.toString().padLeft(2, '0')}-${invoiceDate.day.toString().padLeft(2, '0')}';

    String paymentStatus = isQuote ? tr('عرض سعر') : tr('مدفوع');

    // Helper for text style
    pw.TextStyle style({
      double fontSize = 10,
      PdfColor color = PdfColors.black,
      pw.FontWeight weight = pw.FontWeight.normal,
    }) {
      return pw.TextStyle(
        font: arabicFont,
        fontBold: arabicFontBold,
        fontSize: fontSize,
        color: color,
        fontWeight: weight,
      );
    }

    pdf.addPage(
      pw.Page(
        // ═══ FIXED: Roll paper format ═══
        pageFormat: PdfPageFormat(rollWidth, double.infinity),
        margin: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        build: (context) {
          // ═══ FIXED: RTL Directionality ═══
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              // ═══ FIXED: Cross axis start (right alignment) ═══
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // ═══ HEADER ═══
                pw.Center(
                  child: pw.Text(
                    companyName ?? tr('اسم الشركة'),
                    style: style(fontSize: 16, weight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Center(
                  child: pw.Text(
                    '$invoiceType - $paymentStatus',
                    style: style(fontSize: 12, weight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    trParams('رقم: {p1}', {'p1': invoiceNumber}),
                    style: style(fontSize: 9),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    trParams('التاريخ: {p1}', {'p1': formattedDate}),
                    style: style(fontSize: 9),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Divider(thickness: 1),
                pw.SizedBox(height: 4),

                // ═══ CLIENT - FIXED: Right aligned ═══
                if (clientName.isNotEmpty) ...[
                  pw.Text(
                    trParams('العميل: {p1}', {'p1': clientName}),
                    style: style(fontSize: 10),
                    textAlign: pw.TextAlign.right,
                  ),
                  pw.SizedBox(height: 8),
                ],

                // ═══ ITEMS TABLE - FIXED: Better layout for thermal ═══
                // بدل Table نستخدم Column عشان التحكم أفضل
                ...items.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final qty = (item['quantity'] ?? 0) as num;
                  final price = (item['price'] ?? 0) as num;
                  final itemTotal = qty * price;
                  final name = item['name']?.toString() ?? '';

                  return pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 4),
                    decoration: pw.BoxDecoration(
                      border: pw.Border(
                        bottom: pw.BorderSide(
                          color: index < items.length - 1
                              ? PdfColors.grey400
                              : PdfColors.black,
                          width: index < items.length - 1 ? 0.5 : 1,
                        ),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        // Name on top
                        pw.Text(
                          name,
                          style: style(fontSize: 10),
                          textAlign: pw.TextAlign.right,
                        ),
                        pw.SizedBox(height: 2),
                        // Qty, Price, Total in row
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              '${qty.toString()} × ${price.toStringAsFixed(2)}',
                              style: style(
                                fontSize: 9,
                                color: PdfColors.grey700,
                              ),
                            ),
                            pw.Text(
                              itemTotal.toStringAsFixed(2),
                              style: style(
                                fontSize: 10,
                                weight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),

                pw.Divider(thickness: 1),
                pw.SizedBox(height: 4),

                // ═══ SUMMARY - FIXED: Right aligned ═══
                _summaryRow(tr('المجموع الأساسي:'), subtotal, style),
                if (discount > 0)
                  _summaryRow(
                    tr('الخصم:'),
                    -discount,
                    style,
                    color: PdfColors.red,
                  ),
                if (tax > 0) _summaryRow(tr('الضريبة:'), tax, style),
                if (installmentFee > 0)
                  _summaryRow(tr('زيادة التقسيط:'), installmentFee, style),
                if (downPaymentAmount > 0)
                  _summaryRow(tr('الدفعة المقدمة:'), downPaymentAmount, style),

                pw.Divider(thickness: 1),
                pw.SizedBox(height: 4),

                // Total bold
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      tr('الإجمالي النهائي:'),
                      style: style(fontSize: 12, weight: pw.FontWeight.bold),
                    ),
                    pw.Text(
                      total.toStringAsFixed(2),
                      style: style(fontSize: 12, weight: pw.FontWeight.bold),
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),

                // ═══ NOTES ═══
                if (notes != null && notes.isNotEmpty) ...[
                  pw.Divider(thickness: 0.5),
                  pw.Text(
                    tr('ملاحظات:'),
                    style: style(fontSize: 9, weight: pw.FontWeight.bold),
                  ),
                  pw.Text(notes, style: style(fontSize: 8)),
                  pw.SizedBox(height: 8),
                ],

                // ═══ FOOTER ═══
                pw.Divider(thickness: 1),
                pw.Center(
                  child: pw.Text(
                    tr('شكراً لتعاملكم معنا'),
                    style: style(fontSize: 11, weight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                /*    pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: invoiceNumber,
                    width: 50,
                    height: 50,
                  ),
                ), */
                // ═══ FIXED: Feed for cutting ═══
                pw.SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );

    return await pdf.save();
  }

  // ═══ FIXED: Summary row with proper RTL ═══
  static pw.Widget _summaryRow(
    String label,
    double value,
    pw.TextStyle Function({
      double fontSize,
      PdfColor color,
      pw.FontWeight weight,
    })
    style, {
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          // Label first (right side in RTL)
          pw.Text(label, style: style(fontSize: 10)),
          // Value second (left side in RTL)
          pw.Text(
            value.abs().toStringAsFixed(2),
            style: style(fontSize: 10, color: color ?? PdfColors.black),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════
  // Print Methods
  // ═══════════════════════════════════════════════════

  static Future<void> printThermalPdf(Uint8List pdfBytes) async {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: 'thermal_invoice.pdf',
    );
  }

  static Future<void> directPrintThermal({
    required Uint8List pdfBytes,
    String? printerUrl,
  }) async {
    Printer? selectedPrinter;

    if (printerUrl != null) {
      final printers = await Printing.listPrinters();
      selectedPrinter = printers.firstWhere(
        (p) => p.url == printerUrl,
        orElse: () => throw Exception('Printer not found: $printerUrl'),
      );
    }

    if (selectedPrinter == null) {
      throw StateError('لم يتم اختيار طابعة حرارية.');
    }
    await Printing.directPrintPdf(
      printer: selectedPrinter,
      onLayout: (PdfPageFormat format) async => pdfBytes,
      format: PdfPageFormat(80 * 72 / 25.4, double.infinity),
    );
  }

  static Future<void> shareToThermalPrinter(
    Uint8List pdfBytes,
    String fileName,
  ) async {
    await Printing.sharePdf(bytes: pdfBytes, filename: '$fileName.pdf');
  }
}
