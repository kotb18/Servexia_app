import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/audit_service.dart';
import 'package:maintenance/features/accounts/monthly_totals_service.dart';

/// ==================== إهلاك الأصول الثابتة ====================
/// [إصلاح ملاحظة 4.3 — الأصول والصيانة]
///
/// كان النظام يسجل تكلفة الصيانة كمصروف فحسب، دون إهلاك للأصول ولا
/// تمييز بين مصروف صيانة وإضافة رأسمالية. هذه الخدمة تضيف:
///
///  1. **الإهلاك الشهري بالقسط الثابت** (Straight-Line):
///     قيد شهري: مدين مصروف إهلاك الأصول (5207) — دائن مجمع إهلاك
///     الأصول (1209). معرف القيد ثابت `depr_{assetId}_{year}_{month}`
///     فلا يتكرر إهلاك نفس الشهر لنفس الأصل أبداً (idempotent).
///
///  2. **بيانات الأصل المحاسبية**: عند الأصل حقول اختيارية:
///     purchaseCost (تكلفة الشراء) — usefulLifeYears (العمر الإنتاجي)
///     — salvageValue (القيمة التخريدية) — depreciationAccountId
///     (حساب الأصل: 1201 أثاث / 1202 أجهزة / 1203 سيارات).
///
///  3. **الإضافة الرأسمالية** في الصيانة: علم `isCapitalized` على عمل
///     الصيانة يحول القيد من "مدين مصروف صيانة" إلى "مدين حساب الأصل"
///     (إضافة رأسمالية تطيل عمر الأصل) بدل تحميلها على مصروفات الفترة.
///
///  4. **بيع الأصل**: [disposeAsset] يقفل حساب الأصل ومجمع إهلاكه
///     ويعترف بالربح/الخسارة في إيرادات أخرى (4103).
class AssetDepreciationService {
  /// [إصلاح M5 — تقرير المراجعة الثالثة] دالة نقية لحساب قسط الإهلاك
  /// الشهري مع سقف التراكم — قابلة للاختبار مباشرة:
  ///  - القسط = (التكلفة − الخردة) ÷ (العمر بالسنوات × 12)
  ///  - **السقف**: لا يتجاوز المتبقي = التكلفة القابلة للإهلاك −
  ///    المجمع الحالي — آخر دفعة تُكمل السقف بالضبط.
  ///  - ترجع 0 إن اكتمل الإهلاك أو كانت البيانات غير مهيأة.
  static double monthlyDepreciationAmount({
    required double cost,
    required double salvage,
    required double lifeYears,
    double alreadyAccumulated = 0,
  }) {
    if (cost <= 0 || lifeYears <= 0) return 0;
    final monthly = AccountingService.round2(
        (cost - salvage) / (lifeYears * 12));
    if (monthly <= 0) return 0;
    final depreciableBase = AccountingService.round2(cost - salvage);
    final remaining =
        AccountingService.round2(depreciableBase - alreadyAccumulated);
    if (remaining <= 0) return 0;
    return monthly > remaining ? remaining : monthly;
  }

  /// حساب إهلاك شهري واحد لأصل: يُرجع مبلغ الإهلاك أو 0.
  /// [depreciate] لا يفشل إن كان الإهلاك صفراً أو الأصل غير مهيأ.
  ///
  /// [إصلاح M5 — تقرير المراجعة الثالثة] كانت الدالة تُهلك أي شهر
  /// يُطلب حتى بعد انتهاء العمر أو قبل تاريخ الشراء، بلا فحص لقفل
  /// الفترة، وقيد الإهلاك وتحديث مجمع الإهلاك على الأصل كانا
  /// عمليتين منفصلتين. الآن:
  ///  1. **سقف التراكم**: لا إهلاك بعد أن يصل مجمع الإهلاك إلى
  ///     (التكلفة − القيمة التخريدية) — وآخر دفعة تُكمل السقف بالضبط.
  ///  2. **بدء من تاريخ الشراء**: أي شهر قبله يُتجاهل (رجوع 0).
  ///  3. **فحص القفل داخل المعاملة**: شهر في فترة مقفلة يُرفض
  ///     بـ LockedPeriodException.
  ///  4. **ذرية كاملة**: القيد + تحديث مجمع الإهلاك على الأصل في
  ///     معاملة واحدة — مع معرف القيد الثابت (idempotency) القائم.
  static Future<double> depreciateAssetForMonth({
    required String groupId,
    required String assetId,
    required int year,
    required int month,
    String performedByName = '',
  }) async {
    final firestore = FirebaseFirestore.instance;
    final assetRef = firestore
        .collection('assets')
        .doc(groupId)
        .collection('items')
        .doc(assetId);

    final entryId = 'depr_${assetId}_$year'
        '${month.toString().padLeft(2, '0')}';
    final entryRef = AccountingService.entriesRef(groupId).doc(entryId);
    // تاريخ القيد: يوم 28 من الشهر المطلوب (اتساقاً مع الصيغة الحالية)
    final entryDate = DateTime(year, month, 28);

    double result = 0;
    await firestore.runTransaction((transaction) async {
      final assetSnap = await transaction.get(assetRef);
      if (!assetSnap.exists) return; // أصل غير موجود: لا شيء
      final data = assetSnap.data()!;

      final cost = (data['purchaseCost'] as num?)?.toDouble() ??
          (data['cost'] as num?)?.toDouble() ??
          0.0;
      final salvage = (data['salvageValue'] as num?)?.toDouble() ?? 0.0;
      final lifeYears = (data['usefulLifeYears'] as num?)?.toDouble() ?? 0.0;
      if (cost <= 0 || lifeYears <= 0) return; // أصل غير مهيأ للإهلاك

      // [إصلاح M5] حساب القسط + سقف التراكم عبر الدالة النقية المشتركة
      final alreadyAccumulated =
          (data['accumulatedDepreciation'] as num?)?.toDouble() ?? 0.0;
      final amount = monthlyDepreciationAmount(
        cost: cost,
        salvage: salvage,
        lifeYears: lifeYears,
        alreadyAccumulated: alreadyAccumulated,
      );
      if (amount <= 0) return; // اكتمل الإهلاك — لا شيء بعد اليوم

      // (1) [إصلاح M5] لا إهلاك قبل تاريخ الشراء: الشهر المطلوب يجب
      // أن يكون بعد (أو في) شهر الشراء — وإلا يُتجاهل بصمت.
      final purchaseDateRaw = data['purchaseDate'] ?? data['createdAt'];
      DateTime? purchaseDate;
      if (purchaseDateRaw is Timestamp) {
        purchaseDate = purchaseDateRaw.toDate();
      } else if (purchaseDateRaw is String) {
        purchaseDate = DateTime.tryParse(purchaseDateRaw);
      }
      if (purchaseDate != null &&
          DateTime(year, month).isBefore(
              DateTime(purchaseDate.year, purchaseDate.month))) {
        return; // شهر قبل الشراء: لا إهلاك
      }

      // (2) [إصلاح M5] معرف القيد الثابت: لا إهلاك مرتين لنفس الشهر
      final existing = await transaction.get(entryRef);
      if (existing.exists) {
        result = (existing.data()?['totalDebit'] as num?)?.toDouble() ?? 0.0;
        return;
      }

      // (4) [إصلاح M5] فحص الفترة المقفلة داخل المعاملة نفسها
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, entryDate);

      // حساب الأصل (1201/1202/1203) لحساب مجمع الإهلاك المرتبط بالتقرير
      final assetAccount = (data['depreciationAccountId'] ?? '').toString();

      // قيد الإهلاك: مدين مصروف الإهلاك — دائن مجمع الإهلاك
      final lines = [
        JournalLineModel(
          code: AccCodes.depreciationExpense,
          name: AccCodes.name(AccCodes.depreciationExpense),
          debit: amount,
          credit: 0,
        ),
        JournalLineModel(
          code: AccCodes.accumulatedDepreciation,
          name: AccCodes.name(AccCodes.accumulatedDepreciation),
          debit: 0,
          credit: amount,
        ),
      ];

      transaction.set(entryRef, {
        'entryNumber': 0,
        'reference': 'إهلاك ${data['name'] ?? assetId} — $year/'
            '${month.toString().padLeft(2, '0')}',
        'date': entryDate.toIso8601String(),
        'description': 'إهلاك شهري — ${(data['name'] ?? '').toString()}'
            '${assetAccount.isEmpty ? '' : ' (حساب الأصل $assetAccount)'}',
        'source': EntrySource.depreciation,
        'invoiceType': '',
        'invoiceId': '',
        'assetId': assetId,
        'isAutoEntry': true,
        'lines': lines.map((l) => l.toMap()).toList(),
        'totalDebit': amount,
        'totalCredit': amount,
        'createdAt': FieldValue.serverTimestamp(),
        'createdByName': performedByName,
      });

      // (5) [إصلاح M5] تحديث مجمع الإهلاك على الأصل داخل المعاملة
      // نفسها — القيد والتحديث معاً أو لا شيء
      transaction.set(assetRef, {
        'accumulatedDepreciation': FieldValue.increment(amount),
        'lastDepreciationAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // (6) [إصلاح M7] المجاميع الشهرية داخل معاملة الإهلاك نفسها
      await MonthlyTotalsService.applyLinesInTransaction(
          transaction, groupId, entryDate, lines);

      result = amount;
    });

    return result;
  }

  /// تشغيل إهلاك كل أصول المجموعة لشهر محدد (زر شهري واحد).
  /// يُرجع عدد الأصول المُهلكة وإجمالي الإهلاك.
  static Future<Map<String, dynamic>> runMonthlyDepreciation({
    required String groupId,
    required int year,
    required int month,
    String performedByName = '',
  }) async {
    // ضمان وجود الحسابات النظامية (5207 و1209) في الدليل
    await AccountingService.ensureSystemAccounts(groupId);

    final assetsSnap = await FirebaseFirestore.instance
        .collection('assets')
        .doc(groupId)
        .collection('items')
        .get();

    var count = 0;
    var total = 0.0;
    for (final doc in assetsSnap.docs) {
      final amount = await depreciateAssetForMonth(
        groupId: groupId,
        assetId: doc.id,
        year: year,
        month: month,
        performedByName: performedByName,
      );
      if (amount > 0) {
        count++;
        total += amount;
      }
    }
    total = AccountingService.round2(total);

    if (count > 0) {
      await AuditService.log(
        groupId,
        action: 'depreciation_run',
        details: 'تشغيل إهلاك $year/'
            '${month.toString().padLeft(2, '0')}: $count أصل بإجمالي '
            '${total.toStringAsFixed(2)}'
            '${performedByName.isEmpty ? '' : ' — بواسطة: $performedByName'}',
        affectedIds: {'period': '$year-${month.toString().padLeft(2, '0')}'},
      );
    }
    return {'assets': count, 'total': total};
  }

  /// بيع/تخريد أصل: يقفل تكلفته ومجمع إهلاكه ويعترف بالفرق.
  /// [salePrice] صفر تعني تخرداً بلا مقابل.
  static Future<void> disposeAsset({
    required String groupId,
    required String assetId,
    required double salePrice,
    required String reason,
    String performedByName = '',
  }) async {
    final assetDoc = await FirebaseFirestore.instance
        .collection('assets')
        .doc(groupId)
        .collection('items')
        .doc(assetId)
        .get();
    if (!assetDoc.exists) {
      throw StateError('الأصل غير موجود.');
    }
    final data = assetDoc.data()!;
    final cost = (data['purchaseCost'] as num?)?.toDouble() ??
        (data['cost'] as num?)?.toDouble() ??
        0.0;
    final accumulated = (data['accumulatedDepreciation'] as num?)
            ?.toDouble() ??
        0.0;
    final assetAccount = (data['depreciationAccountId'] ?? '').toString();

    final netBookValue = AccountingService.round2(cost - accumulated);
    final gainLoss = AccountingService.round2(salePrice - netBookValue);

    final lines = <JournalLineModel>[];
    // مدين: النقدية المحصلة + مجمع الإهلاك
    if (salePrice > 0) {
      lines.add(JournalLineModel(
          code: AccCodes.cash,
          name: AccCodes.name(AccCodes.cash),
          debit: salePrice,
          credit: 0));
    }
    if (accumulated > 0) {
      lines.add(JournalLineModel(
          code: AccCodes.accumulatedDepreciation,
          name: AccCodes.name(AccCodes.accumulatedDepreciation),
          debit: accumulated,
          credit: 0));
    }
    // دائن: حساب الأصل بتكلفته كاملة
    if (cost > 0) {
      lines.add(JournalLineModel(
          code: assetAccount.isEmpty ? AccCodes.accumulatedDepreciation : assetAccount,
          name: assetAccount.isEmpty
              ? AccCodes.name(AccCodes.accumulatedDepreciation)
              : AccCodes.name(assetAccount),
          debit: 0,
          credit: cost));
    }
    // الفرق: ربح (دائن إيرادات أخرى) أو خسارة (مدين مصروف عمومي)
    if (gainLoss.abs() >= 0.009) {
      if (gainLoss > 0) {
        lines.add(JournalLineModel(
            code: AccCodes.otherRevenue,
            name: AccCodes.name(AccCodes.otherRevenue),
            debit: 0,
            credit: gainLoss));
      } else {
        lines.add(JournalLineModel(
            code: AccCodes.generalExpense,
            name: AccCodes.name(AccCodes.generalExpense),
            debit: -gainLoss,
            credit: 0));
      }
    }

    final totalDebit =
        AccountingService.round2(lines.fold<double>(0, (s, l) => s + l.debit));
    final totalCredit =
        AccountingService.round2(lines.fold<double>(0, (s, l) => s + l.credit));
    if ((totalDebit - totalCredit).abs() >= 0.009) {
      throw StateError('قيد التخريد غير متوازن — راجع بيانات الأصل.');
    }
    if (lines.isEmpty) return;

    // [إصلاح M5 — تقرير المراجعة الثالثة] القيد ووسم الأصل وفحص القفل
    // في **معاملة واحدة** — كانا عمليتين منفصلتين كما في الإهلاك.
    final firestore = FirebaseFirestore.instance;
    final entryId = 'disposal_${assetId}';
    await firestore.runTransaction((transaction) async {
      await AccountingService.assertDateNotLockedInTransaction(
          transaction, groupId, DateTime.now());

      transaction.set(AccountingService.entriesRef(groupId).doc(entryId), {
        'entryNumber': 0,
        'reference': 'تخريد ${(data['name'] ?? assetId).toString()}',
        'date': DateTime.now().toIso8601String(),
        'description': 'بيع/تخريد أصل "${(data['name'] ?? '').toString()}" — '
            'صافي القيمة الدفترية: ${netBookValue.toStringAsFixed(2)} — '
            'السبب: $reason',
        'source': EntrySource.depreciation,
        'invoiceType': '',
        'invoiceId': '',
        'assetId': assetId,
        'isAutoEntry': true,
        'lines': lines.map((l) => l.toMap()).toList(),
        'totalDebit': totalDebit,
        'totalCredit': totalCredit,
        'createdAt': FieldValue.serverTimestamp(),
        'createdByName': performedByName,
      });

      // وسم الأصل كمخرد — داخل المعاملة نفسها
      transaction.set(assetDoc.reference, {
        'isDisposed': true,
        'disposedAt': FieldValue.serverTimestamp(),
        'disposalPrice': salePrice,
        'disposalReason': reason,
      }, SetOptions(merge: true));

      // [إصلاح M7] المجاميع الشهرية داخل معاملة التخريد
      await MonthlyTotalsService.applyLinesInTransaction(
          transaction, groupId, DateTime.now(), lines);
    });

    await AuditService.log(
      groupId,
      action: 'asset_disposed',
      details: 'تخريد الأصل "${(data['name'] ?? '').toString()}" بسعر '
          '${salePrice.toStringAsFixed(2)} — صافي القيمة الدفترية '
          '${netBookValue.toStringAsFixed(2)} — السبب: $reason'
          '${performedByName.isEmpty ? '' : ' — بواسطة: $performedByName'}',
      affectedIds: {'asset': assetId, 'entry': entryId},
    );
  }

  /// [إصلاح 4.3] هل عمل الصيانة إضافة رأسمالية؟
  /// عمل صيانة بعلم isCapitalized يُقيّد على حساب الأصل نفسه بدل
  /// مصروف الصيانة — راجع buildMaintenanceEntryData.
  static bool isCapitalized(Map<String, dynamic> workData) =>
      workData['isCapitalized'] == true;

  /// حساب الأصل المرتبط بعمل صيانة رأسمالية
  static String capitalizationAccount(Map<String, dynamic> workData) =>
      (workData['depreciationAccountId'] ??
              workData['assetAccountId'] ??
              '1202')
          .toString();
}
