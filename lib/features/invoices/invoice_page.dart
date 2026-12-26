// ignore_for_file: file_names

import 'dart:io';

import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:maintenance/features/subscription/plan_selection_page.dart';
import 'package:maintenance/features/inventory/add_warehouse_item_screen.dart';
import 'package:maintenance/features/invoices/customers_suppliers_screen.dart';
import 'package:maintenance/features/workspace/home_screen.dart';
import 'package:maintenance/features/invoices/invoice_settings_screen.dart';
import 'package:maintenance/core/models/shared_models.dart';
import 'package:maintenance/features/invoices/my_invoices_screen.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/inventory/warehouse_screen.dart';
import 'package:maintenance/features/workspace/workspace_screen.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';
import 'package:maintenance/core/utils/responsive.dart';

// [L2 — تقرير المراجعة الشاملة] التقسيم إلى
// ملفات part داخل نفس المكتبة — بلا أي تغيير سلوكي:
part 'invoice_page_part1.dart';
part 'invoice_page_part2.dart';
part 'invoice_page_part3.dart';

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

  /// [إصلاح P0-4 — مراجعة Servexia] الفاتورة قيد التعديل: تُحدد من
  /// "فواتيري" ← اختيار فاتورة، وتُمرر لـ InvoicePageDesign وsaveInvoice
  /// ليُحفظ التعديل على المستند نفسه بدل إنشاء فاتورة جديدة مكررة.
  Invoice? editInvoice;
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
          // [إصلاح P0-1 — مراجعة Servexia] المدفوع فعلياً على الفاتورة
          // الأصلية = الدفعة المقدمة + الأقساط المحصلة (وليس الأقساط
          // وحدها) — يعتمد عليه قيد المرتجع لتوزيع الاسترداد بين
          // الصندوق (المقبوض فعلاً) ومديونية العميل (غير المقبوض).
          totalPaidInstallments = double.parse(
            (result.downPaymentAmount + result.totalPaidInstallments)
                .toStringAsFixed(2),
          );
        }
        // [إصلاح P0-1 — مراجعة Servexia] لا يُنسخ جدول أقساط الفاتورة
        // الأصلية إلى مستند المرتجع: قيم الجدول تساوي إجمالي الأصل،
        // وحفظها على المرتجع (خصوصاً الجزئي) يفشل تحقق مجموع الدفعات
        // أو يخزّن أقساطاً وهمية على مستند لا يحتمل أقساطاً. جدول
        // الأقساط يبقى ملك الفاتورة الأصلية وحدها.
        state.paymentScheduleData.clear();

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
      // [إصلاح P0-4 — مراجعة Servexia] رفض تعديل المرتجعات: تعديل
      // المرتجع يستلزم إعادة حساب returnedQuantities على الفاتورة
      // الأصلية داخل المعاملة (غير مدعوم حالياً) — البديل الصحيح:
      // إلغاء المرتجع ثم إصدار مرتجع جديد.
      if (result.type == 'مرتجع' ||
          result.type == 'مرتجع بيع' ||
          result.type == 'مرتجع شراء') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr(
                'تعديل المرتجعات غير مدعوم — ألغِ المرتجع ثم أصدر مرتجعاً جديداً بالكميات الصحيحة.',
              )),
              backgroundColor: Colors.orange.shade700,
            ),
          );
        }
        return;
      }
      debugPrint('Selected original invoice: ${result.invoiceNumber}');
      setState(() {
        // [إصلاح P0-4 — مراجعة Servexia] حفظ الفاتورة المختارة للتعديل:
        // قبل هذا الإصلاح لم يصل كائن الفاتورة أبداً إلى saveInvoice
        // (widget.invoice كان دائماً null لأن المستدعين لا يمررونه)
        // فكان \"التعديل\" ينشئ فاتورة جديدة بقيد جديد وينفذ خصم
        // المخزون مرة ثانية — تكرار كامل للإيراد وCOGS والمخزون.
        // الآن يُحفظ المستند نفسه ويُعاد كتابة القيد auto_{invoiceId}
        // نفسه (مع عكس أثر القديم من المجاميع الشهرية).
        editInvoice = result;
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

        // Copy items for edit — [إصلاح P0-4 — مراجعة Servexia]:
        // (1) كانت معرفات الأصناف معطلة بالتعليق فيفشل حارس M2
        //     (منع تغيير الكميات) دائماً ويمنع الحفظ — التعديل لا
        //     يعيد تنفيذ عمليات المخزون فالحفاظ على المعرفات إلزامي
        //     لمقارنة الكميات الأصلية بالحالية.
        // (2) بنود الصيانة كانت تُنسخ لقائمة البيع فلا تظهر في
        //     النموذج — مسارها الصحيح maintenanceItems.
        widget.itemsSale.clear();
        widget.itemsPurchase.clear();
        state.maintenanceItems.clear();
        for (var item in result.items) {
          if (result.type == 'صيانة') {
            state.maintenanceItems.add({
              'name': item.name,
              'quantity': item.quantity,
              'price': item.price,
              'id': item.itemId ?? '',
            });
          } else if (result.type == 'شراء') {
            widget.itemsPurchase.add({
              'name': item.name,
              'quantity': item.quantity,
              'price': item.price,
              'cost': item.price,
              'originalItem': true,
              'id': item.itemId ?? '',
            });
          } else {
            widget.itemsSale.add({
              'name': item.name,
              'quantity': item.quantity,
              'price': item.price,
              'originalItem': true,
              'id': item.itemId ?? '',
            });
          }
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
        state.maintenanceItems.clear();
        state.selectedPaymentMethod = 'كاش';
        state.returnItems.clear();
        // [إصلاح P0-4] مغادرة الصفحة تنهي وضع التعديل بالكامل
        editInvoice = null;
        isEditMode = false;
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
        body: PageContainer(
          maxWidth: 900,
          child: Column(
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
                      // [إصلاح P0-4] تمرير فاتورة التعديل الفعلية —
                      // بدل widget.invoice الذي لا يمرره أي مستدعٍ
                      // فيبقى مسار التعديل ميتاً وينشئ فواتير مكررة.
                      invoice: editInvoice ?? widget.invoice,
                      itemsSale: widget.itemsSale,
                      itemsPurchase: widget.itemsPurchase,
                      name: widget.name,
                      phone: widget.phone,
                      address: widget.address,
                      customerId: widget.customerId,
                      isFromConstCustomers: widget.isFromConstCustomers,
                      isFromWorkSpace: widget.isFromWorkSpace,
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
  final bool isFromWorkSpace;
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
    required this.isFromWorkSpace,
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
