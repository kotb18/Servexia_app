import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== النظام المحاسبي ====================
/// موديلات البيانات: الحسابات، القيود، وسطور القيود.
/// التصميم يعتمد على أن كود الحساب هو نفسه معرف المستند (doc id)
/// حتى تستطيع القيود التلقائية المرجعية للأكواد الثابتة بدون قراءات إضافية.

/// أنواع الحسابات الخمسة الأساسية
class AccountType {
  static const String asset = 'asset'; // الأصول
  static const String liability = 'liability'; // الخصوم
  static const String equity = 'equity'; // حقوق الملكية
  static const String revenue = 'revenue'; // الإيرادات
  static const String expense = 'expense'; // المصروفات

  static const Map<String, String> labels = {
    asset: 'أصول',
    liability: 'خصوم',
    equity: 'حقوق ملكية',
    revenue: 'إيرادات',
    expense: 'مصروفات',
  };

  static String label(String type) => labels[type] ?? 'غير محدد';

  /// هل الحساب طبيعته المدينة؟ (الأصول والمصروفات)
  static bool isDebitNature(String type) =>
      type == asset || type == expense;
}

/// أكواد الحسابات النظامية التي تستخدمها القيود التلقائية للفواتير
class AccCodes {
  static const String cash = '1101'; // النقدية بالصندوق
  static const String bank = '1102'; // النقدية بالبنك
  static const String receivables = '1103'; // العملاء (المدينون)
  static const String inventory = '1104'; // المخزون
  static const String purchaseTax = '1105'; // ضريبة المشتريات
  static const String checks = '1106'; // شيكات تحت التحصيل
  static const String payables = '2101'; // الموردون (الدائنون)
  static const String salesTax = '2102'; // ضريبة المبيعات
  static const String checksPayable = '2104'; // شيكات مستحقة الدفع
  static const String retainedEarnings = '3102'; // الأرباح المحتجزة
  static const String salesRevenue = '4101'; // إيرادات المبيعات
  static const String financeRevenue = '4102'; // إيرادات تمويلية (زيادة التقسيط)
  static const String otherRevenue = '4103'; // إيرادات أخرى (فروق التسوية)
  static const String cogs = '5101'; // تكلفة المبيعات
  static const String maintenanceExpense = '5204'; // مصروفات صيانة
  static const String financeExpense = '5205'; // مصروفات فوائد وتمويل
  static const String generalExpense = '5206'; // مصروفات عمومية وإدارية أخرى
  static const String depreciationExpense = '5207'; // مصروف إهلاك الأصول
  static const String accumulatedDepreciation = '1209'; // مجمع إهلاك الأصول (حساب مقابل للأصول)

  static const Map<String, String> names = {
    cash: 'النقدية بالصندوق',
    bank: 'النقدية بالبنك',
    receivables: 'العملاء (المدينون)',
    inventory: 'المخزون',
    purchaseTax: 'ضريبة المشتريات',
    checks: 'شيكات تحت التحصيل',
    payables: 'الموردون (الدائنون)',
    salesTax: 'ضريبة المبيعات',
    checksPayable: 'شيكات مستحقة الدفع',
    retainedEarnings: 'الأرباح المحتجزة',
    salesRevenue: 'إيرادات المبيعات',
    financeRevenue: 'إيرادات تمويلية (زيادة التقسيط)',
    otherRevenue: 'إيرادات أخرى',
    cogs: 'تكلفة المبيعات',
    maintenanceExpense: 'مصروفات صيانة',
    financeExpense: 'مصروفات فوائد وتمويل',
    generalExpense: 'مصروفات عمومية وإدارية أخرى',
    depreciationExpense: 'مصروف إهلاك الأصول',
    accumulatedDepreciation: 'مجمع إهلاك الأصول',
  };

  static String name(String code) =>
      names[code] ?? '${tr('حساب')} $code';
}

/// موديل الحساب
class AccountModel {
  final String code;
  final String name;
  final String parentCode; // '' للجذور
  final String type; // AccountType
  final bool isLeaf; // الحساب الفرعي النهائي الذي تُقيّد عليه العمليات
  final bool isActive;
  final bool isSystem; // حساب نظامي لا يمكن حذفه (تستخدمه القيود التلقائية)
  final DateTime createdAt;

  AccountModel({
    required this.code,
    required this.name,
    required this.parentCode,
    required this.type,
    required this.isLeaf,
    this.isActive = true,
    this.isSystem = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  String get typeLabel => AccountType.label(type);

  /// طبيعة الحساب: مدين أم دائن
  bool get isDebitNature => AccountType.isDebitNature(type);

  factory AccountModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return AccountModel(
      code: (d['code'] ?? doc.id).toString(),
      name: (d['name'] ?? '').toString(),
      parentCode: (d['parentCode'] ?? '').toString(),
      type: (d['type'] ?? AccountType.asset).toString(),
      isLeaf: d['isLeaf'] ?? true,
      isActive: d['isActive'] ?? true,
      isSystem: d['isSystem'] ?? false,
      createdAt: d['createdAt'] is Timestamp
          ? (d['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'code': code,
        'name': name,
        'parentCode': parentCode,
        'type': type,
        'isLeaf': isLeaf,
        'isActive': isActive,
        'isSystem': isSystem,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

/// سطر القيد (حساب + مدين + دائن)
class JournalLineModel {
  final String code;
  final String name;
  final double debit;
  final double credit;

  JournalLineModel({
    required this.code,
    required this.name,
    this.debit = 0,
    this.credit = 0,
  });

  Map<String, dynamic> toMap() => {
        'code': code,
        'name': name,
        'debit': debit,
        'credit': credit,
      };

  factory JournalLineModel.fromMap(Map<String, dynamic> json) =>
      JournalLineModel(
        code: (json['code'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        debit: (json['debit'] as num?)?.toDouble() ?? 0.0,
        credit: (json['credit'] as num?)?.toDouble() ?? 0.0,
      );
}

/// مصادر القيود
class EntrySource {
  static const String manual = 'manual'; // قيد يدوي
  static const String opening = 'opening'; // قيد الأرصدة الافتتاحية
  static const String auto = 'auto'; // قيد تلقائي من فاتورة
  static const String maintenance = 'maintenance'; // قيد تلقائي من تكلفة صيانة
  static const String voucher = 'voucher'; // سند قبض/صرف/تحويل
  static const String check = 'check'; // شيك
  static const String recurring = 'recurring'; // قيد متكرر
  static const String reconciliation = 'reconciliation'; // تسوية صندوق/بنك
  static const String closing = 'closing'; // إقفال فترة مالية
  static const String storeOrder = 'storeOrder'; // تلقائي (طلب متجر إلكتروني)
  static const String cancellation = 'cancellation'; // إلغاء/عكس فاتورة مرحّلة
  static const String depreciation = 'depreciation'; // إهلاك أصول ثابتة
  static const String reversal = 'reversal'; // عكس قيد (إقفال/استعادة/إبطال موثق)

  static const Map<String, String> labels = {
    manual: 'قيد يدوي',
    opening: 'قيد افتتاحي',
    auto: 'تلقائي (فاتورة)',
    maintenance: 'تلقائي (صيانة)',
    voucher: 'سند',
    check: 'شيك',
    recurring: 'متكرر',
    reconciliation: 'تسوية',
    closing: 'إقفال',
    storeOrder: 'تلقائي (طلب متجر)',
    cancellation: 'إلغاء (عكس فاتورة)',
    depreciation: 'إهلاك',
  };

  static String label(String source) => labels[source] ?? source;
}

/// موديل القيد
class JournalEntryModel {
  final String id;
  final int entryNumber; // رقم تسلسلي للقيود اليدوية والافتتاحية
  final String reference; // مرجع (رقم الفاتورة للقيود التلقائية)
  final DateTime date;
  final String description;
  final String source; // EntrySource
  final String invoiceType; // بيع / شراء / مرتجع بيع / مرتجع شراء
  final String invoiceId;
  final bool isAutoEntry;
  final List<JournalLineModel> lines;
  final double totalDebit;
  final double totalCredit;
  final DateTime createdAt;
  final String createdByName;

  /// [إصلاح H1 — تقرير المراجعة الثالثة] معرّف القيد الأصلي الذي عكسه
  /// هذا القيد (يُكتب في قيود المصدر reversal). يُستخدم لتمييز
  /// "عكس قيد الإقفال" حتى يُستبعد مع قيد الإقفال نفسه من قائمة
  /// الدخل وتقارير الأداء — وإلا ظهر الربح صفراً أو مضاعفاً.
  final String reversalOf;

  JournalEntryModel({
    required this.id,
    required this.entryNumber,
    required this.reference,
    required this.date,
    required this.description,
    required this.source,
    this.invoiceType = '',
    this.invoiceId = '',
    this.isAutoEntry = false,
    required this.lines,
    required this.totalDebit,
    required this.totalCredit,
    required this.createdAt,
    this.createdByName = '',
    this.reversalOf = '',
  });

  /// هل هذا القيد عكس قيد إقفال؟
  /// قيد الإقفال معرّفه يبدأ بـ closing_ (مثل closing_{closingId})،
  /// وعكسه يُكتب بمعرّف reversal_{closing_...} وحقل reversalOf يشير إليه.
  bool get isReversalOfClosing =>
      source == EntrySource.reversal && reversalOf.startsWith('closing_');

  bool get isBalanced =>
      (totalDebit - totalCredit).abs() < 0.009 && totalDebit > 0;

  factory JournalEntryModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    final lines = (d['lines'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((l) => JournalLineModel.fromMap(Map<String, dynamic>.from(l)))
        .toList();
    DateTime parseDate(Object? v, DateTime fallback) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? fallback;
      return fallback;
    }

    return JournalEntryModel(
      id: doc.id,
      entryNumber: (d['entryNumber'] as num?)?.toInt() ?? 0,
      reference: (d['reference'] ?? '').toString(),
      date: parseDate(d['date'], DateTime.now()),
      description: (d['description'] ?? '').toString(),
      source: (d['source'] ?? EntrySource.manual).toString(),
      invoiceType: (d['invoiceType'] ?? '').toString(),
      invoiceId: (d['invoiceId'] ?? '').toString(),
      isAutoEntry: d['isAutoEntry'] ?? false,
      lines: lines,
      totalDebit: (d['totalDebit'] as num?)?.toDouble() ?? 0.0,
      totalCredit: (d['totalCredit'] as num?)?.toDouble() ?? 0.0,
      createdAt: parseDate(d['createdAt'], DateTime.now()),
      createdByName: (d['createdByName'] ?? '').toString(),
      reversalOf: (d['reversalOf'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'entryNumber': entryNumber,
        'reference': reference,
        'date': date.toIso8601String(),
        'description': description,
        'source': source,
        'invoiceType': invoiceType,
        'invoiceId': invoiceId,
        'isAutoEntry': isAutoEntry,
        'lines': lines.map((l) => l.toMap()).toList(),
        'totalDebit': totalDebit,
        'totalCredit': totalCredit,
        'createdAt': Timestamp.fromDate(createdAt),
        'createdByName': createdByName,
      };
}

/// الدليل الافتراضي للحسابات الذي يُنشأ عند أول تفعيل للنظام المحاسبي
List<AccountModel> defaultChartOfAccounts() {
  AccountModel acc(
    String code,
    String name,
    String parentCode,
    String type,
    bool isLeaf, {
    bool isSystem = false,
  }) =>
      AccountModel(
        code: code,
        name: name,
        parentCode: parentCode,
        type: type,
        isLeaf: isLeaf,
        isSystem: isSystem,
      );

  return [
    // ===== 1 الأصول =====
    acc('1', 'الأصول', '', AccountType.asset, false),
    acc('11', 'الأصول المتداولة', '1', AccountType.asset, false),
    acc('1101', 'النقدية بالصندوق', '11', AccountType.asset, true,
        isSystem: true),
    acc('1102', 'النقدية بالبنك', '11', AccountType.asset, true),
    acc('1103', 'العملاء (المدينون)', '11', AccountType.asset, true,
        isSystem: true),
    acc('1104', 'المخزون', '11', AccountType.asset, true, isSystem: true),
    acc('1105', 'ضريبة المشتريات', '11', AccountType.asset, true,
        isSystem: true),
    acc('1106', 'شيكات تحت التحصيل', '11', AccountType.asset, true,
        isSystem: true),
    acc('12', 'الأصول الثابتة', '1', AccountType.asset, false),
    acc('1201', 'أثاث ومفروشات', '12', AccountType.asset, true),
    acc('1202', 'أجهزة ومعدات', '12', AccountType.asset, true),
    acc('1203', 'سيارات ووسائل نقل', '12', AccountType.asset, true),
    // حساب مقابل للأصول: رصيده دائن (يظهر بالسالب ضمن الأصول)
    acc('1209', 'مجمع إهلاك الأصول', '12', AccountType.asset, true,
        isSystem: true),
    // ===== 2 الخصوم =====
    acc('2', 'الخصوم', '', AccountType.liability, false),
    acc('21', 'الخصوم المتداولة', '2', AccountType.liability, false),
    acc('2101', 'الموردون (الدائنون)', '21', AccountType.liability, true,
        isSystem: true),
    acc('2102', 'ضريبة المبيعات', '21', AccountType.liability, true,
        isSystem: true),
    acc('2103', 'مصروفات مستحقة', '21', AccountType.liability, true),
    acc('2104', 'شيكات مستحقة الدفع', '21', AccountType.liability, true,
        isSystem: true),
    acc('22', 'خصوم طويلة الأجل', '2', AccountType.liability, false),
    acc('2201', 'قروض طويلة الأجل', '22', AccountType.liability, true),
    // ===== 3 حقوق الملكية =====
    acc('3', 'حقوق الملكية', '', AccountType.equity, false),
    acc('3101', 'رأس المال', '3', AccountType.equity, true),
    acc('3102', 'الأرباح المحتجزة', '3', AccountType.equity, true),
    // ===== 4 الإيرادات =====
    acc('4', 'الإيرادات', '', AccountType.revenue, false),
    acc('41', 'إيرادات النشاط', '4', AccountType.revenue, false),
    acc('4101', 'إيرادات المبيعات', '41', AccountType.revenue, true,
        isSystem: true),
    acc('4102', 'إيرادات تمويلية (زيادة التقسيط)', '41', AccountType.revenue,
        true,
        isSystem: true),
    acc('4103', 'إيرادات أخرى', '41', AccountType.revenue, true),
    // ===== 5 المصروفات =====
    acc('5', 'المصروفات والتكاليف', '', AccountType.expense, false),
    acc('51', 'تكلفة النشاط', '5', AccountType.expense, false),
    acc('5101', 'تكلفة المبيعات', '51', AccountType.expense, true),
    acc('52', 'المصروفات العمومية والإدارية', '5', AccountType.expense,
        false),
    acc('5201', 'مصروفات إيجار', '52', AccountType.expense, true),
    acc('5202', 'رواتب وأجور', '52', AccountType.expense, true),
    acc('5203', 'كهرباء ومياه واتصالات', '52', AccountType.expense, true),
    acc('5204', 'مصروفات صيانة', '52', AccountType.expense, true,
        isSystem: true),
    acc('5205', 'مصروفات فوائد وتمويل', '52', AccountType.expense, true,
        isSystem: true),
    acc('5206', 'مصروفات عمومية وإدارية أخرى', '52', AccountType.expense,
        true),
    acc('5207', 'مصروف إهلاك الأصول', '52', AccountType.expense, true,
        isSystem: true),
  ];
}
