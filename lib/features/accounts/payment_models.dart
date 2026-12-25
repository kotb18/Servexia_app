import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ==================== نماذج العمليات المالية ====================
/// السندات (قبض/صرف/تحويل) — الشيكات — القيود المتكررة — إقفال الفترات.
/// تُستخدم مع PaymentService في payment_service.dart.

/// أنواع السندات
class VoucherType {
  static const String receipt = 'receipt'; // سند قبض (تحصيل من عميل)
  static const String payment = 'payment'; // سند صرف (سداد لمورد/مصروف)
  static const String transfer = 'transfer'; // تحويل بين الخزائن/البنوك

  static String label(String type) {
    switch (type) {
      case receipt:
        return tr('سند قبض');
      case payment:
        return tr('سند صرف');
      case transfer:
        return tr('سند تحويل');
    }
    return type;
  }
}

/// طرق استلام/دفع السند
class VoucherMethod {
  static const String cash = 'cash'; // نقداً من/إلى الصندوق
  static const String bank = 'bank'; // تحويل/إيداع بنكي

  static String label(String method) =>
      method == bank ? tr('تحويل بنكي') : tr('نقداً');
}

/// حالة الشيك
class CheckStatus {
  static const String pending = 'pending'; // باليد / لم يُحصّل بعد
  static const String deposited = 'deposited'; // مُودع بالبنك
  static const String collected = 'collected'; // محصّل
  static const String bounced = 'bounced'; // مرتد
  static const String cancelled = 'cancelled'; // ملغى

  static String label(String status) {
    switch (status) {
      case pending:
        return tr('باليد');
      case deposited:
        return tr('مودع بالبنك');
      case collected:
        return tr('محصّل');
      case bounced:
        return tr('مرتد');
      case cancelled:
        return tr('ملغى');
    }
    return status;
  }
}

/// نوع الشيك
class CheckDirection {
  static const String received = 'received'; // شيك وارد من عميل
  static const String issued = 'issued'; // شيك صادر لمورد

  static String label(String d) =>
      d == issued ? tr('شيك صادر') : tr('شيك وارد');
}

/// تكرار القيود الدورية
class RecurringFrequency {
  static const String daily = 'daily';
  static const String weekly = 'weekly';
  static const String monthly = 'monthly';
  static const String yearly = 'yearly';

  static String label(String f) {
    switch (f) {
      case daily:
        return tr('يومي');
      case weekly:
        return tr('أسبوعي');
      case monthly:
        return tr('شهري');
      case yearly:
        return tr('سنوي');
    }
    return f;
  }

  /// حساب الموعد التالي
  static DateTime next(DateTime current, String frequency) {
    switch (frequency) {
      case daily:
        return current.add(const Duration(days: 1));
      case weekly:
        return current.add(const Duration(days: 7));
      case monthly:
        final d = DateTime(current.year, current.month + 1, current.day);
        return d;
      case yearly:
        return DateTime(current.year + 1, current.month, current.day);
    }
    return current.add(const Duration(days: 30));
  }
}

DateTime _parseDate(Object? v, [DateTime? fallback]) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v) ?? (fallback ?? DateTime.now());
  return fallback ?? DateTime.now();
}

/// موديل السند (قبض/صرف/تحويل)
class VoucherModel {
  final String id;
  final String voucherNumber; // رقم السند التسلسلي
  final String type; // VoucherType
  final DateTime date;
  final String partyName; // اسم العميل/المورد (فارغ للتحويل)
  final String partyId; // معرف العميل/المورد إن وجد
  final String partyType; // 'customer' | 'supplier' | 'other' | ''
  final double amount;
  final String method; // VoucherMethod
  final String cashAccountCode; // الحساب النقدي/البنكي المقبوض/المدفوع منه
  final String counterAccountCode; // الحساب المقابل (تحويل إلى/من)
  final String invoiceId; // ربط اختياري بفاتورة
  final String installmentNote; // وصف القسط المحصّل إن وجد
  final String notes;
  final String entryId; // معرف القيد المحاسبي المرتبط
  final String createdByName;
  final DateTime createdAt;

  VoucherModel({
    required this.id,
    required this.voucherNumber,
    required this.type,
    required this.date,
    this.partyName = '',
    this.partyId = '',
    this.partyType = '',
    required this.amount,
    this.method = VoucherMethod.cash,
    required this.cashAccountCode,
    this.counterAccountCode = '',
    this.invoiceId = '',
    this.installmentNote = '',
    this.notes = '',
    this.entryId = '',
    this.createdByName = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory VoucherModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return VoucherModel(
      id: doc.id,
      voucherNumber: (d['voucherNumber'] ?? '').toString(),
      type: (d['type'] ?? VoucherType.receipt).toString(),
      date: _parseDate(d['date']),
      partyName: (d['partyName'] ?? '').toString(),
      partyId: (d['partyId'] ?? '').toString(),
      partyType: (d['partyType'] ?? '').toString(),
      amount: (d['amount'] as num?)?.toDouble() ?? 0.0,
      method: (d['method'] ?? VoucherMethod.cash).toString(),
      cashAccountCode: (d['cashAccountCode'] ?? '').toString(),
      counterAccountCode: (d['counterAccountCode'] ?? '').toString(),
      invoiceId: (d['invoiceId'] ?? '').toString(),
      installmentNote: (d['installmentNote'] ?? '').toString(),
      notes: (d['notes'] ?? '').toString(),
      entryId: (d['entryId'] ?? '').toString(),
      createdByName: (d['createdByName'] ?? '').toString(),
      createdAt: _parseDate(d['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'voucherNumber': voucherNumber,
        'type': type,
        'date': date.toIso8601String(),
        'partyName': partyName,
        'partyId': partyId,
        'partyType': partyType,
        'amount': amount,
        'method': method,
        'cashAccountCode': cashAccountCode,
        'counterAccountCode': counterAccountCode,
        'invoiceId': invoiceId,
        'installmentNote': installmentNote,
        'notes': notes,
        'entryId': entryId,
        'createdByName': createdByName,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

/// موديل الشيك
class CheckModel {
  final String id;
  final String checkNumber;
  final String direction; // CheckDirection
  final String partyName;
  final String partyId;
  final double amount;
  final DateTime dueDate; // تاريخ الاستحقاق
  final String bankName;
  final String status; // CheckStatus
  final String notes;
  final String createdByName;
  final DateTime createdAt;

  CheckModel({
    required this.id,
    required this.checkNumber,
    required this.direction,
    this.partyName = '',
    this.partyId = '',
    required this.amount,
    required this.dueDate,
    this.bankName = '',
    this.status = CheckStatus.pending,
    this.notes = '',
    this.createdByName = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory CheckModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return CheckModel(
      id: doc.id,
      checkNumber: (d['checkNumber'] ?? '').toString(),
      direction: (d['direction'] ?? CheckDirection.received).toString(),
      partyName: (d['partyName'] ?? '').toString(),
      partyId: (d['partyId'] ?? '').toString(),
      amount: (d['amount'] as num?)?.toDouble() ?? 0.0,
      dueDate: _parseDate(d['dueDate']),
      bankName: (d['bankName'] ?? '').toString(),
      status: (d['status'] ?? CheckStatus.pending).toString(),
      notes: (d['notes'] ?? '').toString(),
      createdByName: (d['createdByName'] ?? '').toString(),
      createdAt: _parseDate(d['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'checkNumber': checkNumber,
        'direction': direction,
        'partyName': partyName,
        'partyId': partyId,
        'amount': amount,
        'dueDate': dueDate.toIso8601String(),
        'bankName': bankName,
        'status': status,
        'notes': notes,
        'createdByName': createdByName,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

/// موديل القيد المتكرر (مصروف/إيراد دوري)
class RecurringEntryModel {
  final String id;
  final String name;
  final String frequency; // RecurringFrequency
  final DateTime nextDate; // موعد التشغيل القادم
  final DateTime? lastRunAt;
  final double amount;
  final String debitCode; // الحساب المدين (مصروف عادةً)
  final String creditCode; // الحساب الدائن (صندوق/بنك عادةً)
  final String description; // وصف القيد المتولد
  final bool active;
  final String createdByName;
  final DateTime createdAt;

  RecurringEntryModel({
    required this.id,
    required this.name,
    required this.frequency,
    required this.nextDate,
    this.lastRunAt,
    required this.amount,
    required this.debitCode,
    required this.creditCode,
    this.description = '',
    this.active = true,
    this.createdByName = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory RecurringEntryModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return RecurringEntryModel(
      id: doc.id,
      name: (d['name'] ?? '').toString(),
      frequency: (d['frequency'] ?? RecurringFrequency.monthly).toString(),
      nextDate: _parseDate(d['nextDate']),
      lastRunAt: d['lastRunAt'] == null ? null : _parseDate(d['lastRunAt']),
      amount: (d['amount'] as num?)?.toDouble() ?? 0.0,
      debitCode: (d['debitCode'] ?? '').toString(),
      creditCode: (d['creditCode'] ?? '').toString(),
      description: (d['description'] ?? '').toString(),
      active: d['active'] ?? true,
      createdByName: (d['createdByName'] ?? '').toString(),
      createdAt: _parseDate(d['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'frequency': frequency,
        'nextDate': nextDate.toIso8601String(),
        'lastRunAt': lastRunAt?.toIso8601String(),
        'amount': amount,
        'debitCode': debitCode,
        'creditCode': creditCode,
        'description': description,
        'active': active,
        'createdByName': createdByName,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

/// موديل إقفال الفترة المالية
class PeriodCloseModel {
  final String id;
  final String periodName; // مثال: "ديسمبر 2026"
  final DateTime closeDate; // تاريخ نهاية الفترة (مقفلة حتى هذا التاريخ)
  final double totalRevenues;
  final double totalExpenses;
  final double netIncome; // صافي الربح (أو الخسارة بالسالب)
  final int entriesIncluded; // عدد القيود حتى تاريخ الإقفال
  final String closedByName;
  final DateTime closedAt;

  // [إصلاح P0 — تقرير المراجعة الثانية] سجل الحالات الدائم:
  // الإقفال لا يُحذف أبداً؛ يُعكس بحالة معكوسة موثقة مع قيد عكسي.
  final String status; // 'closed' | 'reversed'
  final String closingEntryId; // معرف قيد الإقفال
  final DateTime? reversedAt;
  final String reversedBy;
  final String reversalReason;
  final String reversalEntryId; // معرف القيد العكسي

  PeriodCloseModel({
    required this.id,
    required this.periodName,
    required this.closeDate,
    required this.totalRevenues,
    required this.totalExpenses,
    required this.netIncome,
    required this.entriesIncluded,
    this.closedByName = '',
    DateTime? closedAt,
    this.status = 'closed',
    this.closingEntryId = '',
    this.reversedAt,
    this.reversedBy = '',
    this.reversalReason = '',
    this.reversalEntryId = '',
  }) : closedAt = closedAt ?? DateTime.now();

  bool get isProfit => netIncome >= 0;

  /// [إصلاح P0] هل عُكس هذا الإقفال؟ (الفترة مفتوحة من جديد)
  bool get isReversed => status == 'reversed';

  factory PeriodCloseModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return PeriodCloseModel(
      id: doc.id,
      periodName: (d['periodName'] ?? '').toString(),
      closeDate: _parseDate(d['closeDate']),
      totalRevenues: (d['totalRevenues'] as num?)?.toDouble() ?? 0.0,
      totalExpenses: (d['totalExpenses'] as num?)?.toDouble() ?? 0.0,
      netIncome: (d['netIncome'] as num?)?.toDouble() ?? 0.0,
      entriesIncluded: (d['entriesIncluded'] as num?)?.toInt() ?? 0,
      closedByName: (d['closedByName'] ?? '').toString(),
      closedAt: _parseDate(d['closedAt']),
      status: (d['status'] ?? 'closed').toString(),
      closingEntryId: (d['closingEntryId'] ?? '').toString(),
      reversedAt: d['reversedAt'] == null ? null : _parseDate(d['reversedAt']),
      reversedBy: (d['reversedBy'] ?? '').toString(),
      reversalReason: (d['reversalReason'] ?? '').toString(),
      reversalEntryId: (d['reversalEntryId'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'periodName': periodName,
        'closeDate': closeDate.toIso8601String(),
        'totalRevenues': totalRevenues,
        'totalExpenses': totalExpenses,
        'netIncome': netIncome,
        'entriesIncluded': entriesIncluded,
        'closedByName': closedByName,
        'closedAt': Timestamp.fromDate(closedAt),
        'status': status,
        'closingEntryId': closingEntryId,
        if (reversedAt != null)
          'reversedAt': Timestamp.fromDate(reversedAt!),
        'reversedBy': reversedBy,
        'reversalReason': reversalReason,
        'reversalEntryId': reversalEntryId,
      };
}
