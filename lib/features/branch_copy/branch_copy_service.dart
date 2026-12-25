import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// نتيجة عملية النسخ بين الفرعين
class BranchCopyResult {
  int total; // إجمالي ما كان مطلوباً نسخه
  int copied; // ما تم نسخه بنجاح
  int skipped; // ما تم تخطيه (موجود مسبقاً / لا يقبل النسخ)
  int failed; // ما فشل نسخه
  List<String> notes; // رسائل توضيحية بالعربية

  BranchCopyResult({
    this.total = 0,
    this.copied = 0,
    this.skipped = 0,
    this.failed = 0,
    List<String>? notes,
  }) : notes = notes ?? [];

  bool get allSkipped => total > 0 && skipped == total && failed == 0;
  bool get hasFailures => failed > 0;
}

/// أنواع البيانات التي يمكن نسخها بين الفروع
enum BranchCopyType {
  inventoryItems,
  assets,
  tasks,
  members,
  customersSuppliers,
  invoices,
}

/// خدمة نسخ البيانات (الأصناف المخزنية / الأصول / المهام / الأعضاء /
/// العملاء والموردين / الفواتير)
/// من فرع إلى فرع آخر مملوك لنفس المستخدم.
///
/// بنية Firestore المعتمدة داخل النظام:
/// - inventory/{groupId}/items/{sku}                + movements + settings/sku_sequence
/// - assets/{groupId}/items/{assetId}               + numberIndex + works
/// - tasks/{groupId}/items/{taskId}
/// - teams/{groupId}/members/{uid}                  + faceEmbedding + employees_permissions
/// - customersSuppliers/{groupId}/persons/{docId}
/// - invoices/{groupId}/items/{invoiceId}           + lastInvoiceNumber على المستند الأب
class BranchCopyService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// أقصى عدد عمليات في الدفعة الواحدة (حد Firestore 500)
  static const int _batchLimit = 400;

  String get _currentUid => FirebaseAuth.instance.currentUser!.uid;

  String get _currentUserName =>
      FirebaseAuth.instance.currentUser?.displayName ?? tr('غير معروف');

  // ═══════════════════════════════════════════════════════════
  //  أدوات مساعدة عامة
  // ═══════════════════════════════════════════════════════════

  /// هل المستخدم الحالي هو مالك (صاحب) هذا الفرع؟
  Future<bool> isBranchOwner(String groupId) async {
    try {
      if (groupId.isEmpty) return false;
      final doc = await _db.collection('groups').doc(groupId).get();
      return (doc.data()?['adminId'] ?? '') == _currentUid;
    } catch (_) {
      return false;
    }
  }

  /// جلب الفروع (المجموعات) المملوكة للمستخدم الحالي عدا الفرع الحالي.
  Future<List<Map<String, dynamic>>> getOwnedBranches(
    String excludeGroupId,
  ) async {
    final snapshot = await _db
        .collection('groups')
        .where('adminId', isEqualTo: _currentUid)
        .get();

    final branches = <Map<String, dynamic>>[];
    for (final doc in snapshot.docs) {
      if (doc.id == excludeGroupId) continue;
      final data = doc.data();
      branches.add({
        'groupId': doc.id,
        'name': data['name'] ?? tr('فرع بدون اسم'),
        'area': data['area'] ?? '',
        'purpose': data['purpose'] ?? '',
        'membersCount': (data['members'] as List?)?.length ?? 0,
        'createdAt': data['createdAt'],
      });
    }

    // الأحدث أولاً
    branches.sort((a, b) {
      final aTime = a['createdAt'];
      final bTime = b['createdAt'];
      if (aTime is Timestamp && bTime is Timestamp) {
        return bTime.compareTo(aTime);
      }
      return 0;
    });

    return branches;
  }

  /// قراءة حد الخطة الخاص بالفرع الهدف.
  /// الفرع الهدف مملوك للمستخدم الحالي، لذا نقرأ الحد من مستند المستخدم
  /// ثم من مستند الخطة المرتبط به.
  Future<int?> _planLimitForOwnedBranch(String limitField) async {
    try {
      final userDoc = await _db.collection('users').doc(_currentUid).get();
      final userData = userDoc.data();

      // الحد المخزن مباشرة في مستند المستخدم (تحدّثه خدمة الاشتراكات)
      final directLimit = (userData?[limitField] as num?)?.toInt();
      if (directLimit != null && directLimit > 0) return directLimit;

      // وإلا من مستند الخطة
      final planId = userData?['id'] as String?;
      if (planId != null && planId.isNotEmpty) {
        final planDoc = await _db.collection('plans').doc(planId).get();
        final planLimit = (planDoc.data()?[limitField] as num?)?.toInt();
        if (planLimit != null && planLimit > 0) return planLimit;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// أعلى رقم موجود ضمن أكواد أصناف الفرع الهدف
  int _highestSkuNumber(QuerySnapshot<Map<String, dynamic>> snapshot) {
    var highest = 0;
    final digitsOnly = RegExp(r'^\d+$');
    for (final doc in snapshot.docs) {
      final rawSku = (doc.data()['sku'] ?? doc.id).toString().trim();
      if (!digitsOnly.hasMatch(rawSku)) continue;
      final number = int.tryParse(rawSku);
      if (number != null && number > highest) highest = number;
    }
    return highest;
  }

  /// توليد كود صنف جديد في الفرع الهدف عبر معاملة على العداد
  /// (نفس منطق addAwarehouseItem._fillNextSku).
  Future<String> _allocateSku(
    String targetGroupId,
    int highestExistingNumber,
  ) async {
    final counterRef = _db
        .collection('inventory')
        .doc(targetGroupId)
        .collection('settings')
        .doc('sku_sequence');

    final nextNumber = await _db.runTransaction<int>((transaction) async {
      final counterSnapshot = await transaction.get(counterRef);
      final lastNumber =
          (counterSnapshot.data()?['lastNumber'] as num?)?.toInt() ?? 0;
      final next =
          (lastNumber > highestExistingNumber
              ? lastNumber
              : highestExistingNumber) +
          1;
      transaction.set(counterRef, {
        'lastNumber': next,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return next;
    });

    return nextNumber.toString();
  }

  /// زيادة الرقم التسلسلي لرقم الأصل: GENERATOR-001 → GENERATOR-002
  String _incrementAssetNumber(String number) {
    final match = RegExp(r'^(.*?)(\d+)$').firstMatch(number.trim());
    if (match == null) return '${number.trim()}-2';
    final prefix = match.group(1)!;
    final digits = match.group(2)!;
    final next = (int.tryParse(digits) ?? 1) + 1;
    return '$prefix${next.toString().padLeft(digits.length, '0')}';
  }

  /// معرّف فهرس رقم الأصل (نفس منطق addAsset)
  String _assetIndexId(String number) =>
      base64Url.encode(utf8.encode(number.trim()));

  // ═══════════════════════════════════════════════════════════
  //  1) نسخ الأصناف المخزنية
  // ═══════════════════════════════════════════════════════════

  /// جلب بيانات صنف مخزني واحد من فرع معين.
  /// تُستخدم لعرض خيارات تعديل الكمية والمخزن قبل نسخ صنف مفرد.
  Future<Map<String, dynamic>?> getInventoryItem(
    String groupId,
    String sku,
  ) async {
    try {
      final doc = await _db
          .collection('inventory')
          .doc(groupId)
          .collection('items')
          .doc(sku)
          .get();
      if (!doc.exists) return null;
      final data = doc.data()!;
      if (data['deleted'] == true) return null;
      return {
        'sku': doc.id,
        'name': data['name']?.toString() ?? '',
        'quantity': (data['quantity'] as num?)?.toDouble() ?? 0.0,
        'unit': data['unit']?.toString() ?? '',
        'location': data['location']?.toString() ?? '',
      };
    } catch (_) {
      return null;
    }
  }

  /// نسخ أصناف مخزنية من فرع إلى فرع آخر.
  /// [skus] = null يعني نسخ كل الأصناف غير المحذوفة.
  /// [quantityOverride] و [locationOverride] تُطبّقان على الأصناف المنسوخة
  /// (تُستخدمان عند نسخ صنف مفرد بعد تعديل الكمية/المخزن في نافذة الخيارات)،
  /// وإلا تُنسخ الأصناف بنفس كمياتها ومواقعها كما هي.
  Future<BranchCopyResult> copyInventoryItems({
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? skus,
    double? quantityOverride,
    String? locationOverride,
    void Function(int done, int total)? onProgress,
  }) async {
    final result = BranchCopyResult();
    final notes = result.notes;

    try {
      // ── جلب الأصناف من الفرع المصدر ──
      final sourceSnap = await _db
          .collection('inventory')
          .doc(sourceGroupId)
          .collection('items')
          .get();

      var docs = sourceSnap.docs
          .where((d) => d.data()['deleted'] != true)
          .toList();
      if (skus != null) {
        docs = docs.where((d) => skus.contains(d.id)).toList();
      }

      result.total = docs.length;
      if (docs.isEmpty) {
        notes.add('لا توجد أصناف مخزنية للنسخ في هذا الفرع.');
        return result;
      }

      // ── فحص حد الخطة على الفرع الهدف ──
      final limit = await _planLimitForOwnedBranch('maxInventoryItems');
      if (limit != null) {
        final targetSnap = await _db
            .collection('inventory')
            .doc(targetGroupId)
            .collection('items')
            .get();
        final targetCount = targetSnap.docs.length;
        if (targetCount + docs.length > limit) {
          throw Exception(
            'الحد الأقصى للأصناف المخزنية في خطتك هو $limit صنف، '
            'والفرع الهدف يحتوي حالياً على $targetCount صنف. '
            'قم بترقية خطتك أو احذف بعض الأصناف ثم حاول مرة أخرى.',
          );
        }
      }

      // ── الأكواد الموجودة في الفرع الهدف ──
      final targetSnap = await _db
          .collection('inventory')
          .doc(targetGroupId)
          .collection('items')
          .get();
      final existingSkus = targetSnap.docs.map((d) => d.id).toSet();
      final highestExisting = _highestSkuNumber(targetSnap);

      // ── تنفيذ النسخ على دفعات ──
      var batch = _db.batch();
      var ops = 0;
      var done = 0;

      for (final doc in docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          final sourceSku = doc.id;

          // الاحتفاظ بنفس الكود إن كان متاحاً، وإلا توليد كود جديد
          String targetSku;
          if (!existingSkus.contains(sourceSku)) {
            targetSku = sourceSku;
          } else {
            targetSku = await _allocateSku(targetGroupId, highestExisting);
          }
          existingSkus.add(targetSku);

          data['sku'] = targetSku;

          // تطبيق تعديلات الكمية/المخزن (نسخ صنف مفرد) إن وُجدت
          if (quantityOverride != null) {
            data['quantity'] = quantityOverride;
          }
          final targetLocation = locationOverride?.trim();
          if (targetLocation != null && targetLocation.isNotEmpty) {
            data['location'] = targetLocation;
          }

          data['createdAt'] = FieldValue.serverTimestamp();
          data['isNewlyAdded'] = false;
          data.remove('deleted');

          final itemRef = _db
              .collection('inventory')
              .doc(targetGroupId)
              .collection('items')
              .doc(targetSku);

          batch.set(itemRef, data);

          // حركة إدخال افتتاحية توثق عملية النسخ
          batch.set(itemRef.collection('movements').doc(), {
            'type': 'in',
            'qty': (data['quantity'] as num?)?.toDouble() ?? 0,
            'unit': data['unit'] ?? '',
            'note': 'نسخ الصنف من فرع آخر',
            'createdBy': _currentUserName,
            'createdAt': FieldValue.serverTimestamp(),
            'price': (data['price'] as num?)?.toDouble() ?? 0,
            // [إصلاح P1-7] نسخ التكلفة الرسمية + القديمة معاً
            'cost': (data['cost'] as num?)?.toDouble() ??
                (data['coast'] as num?)?.toDouble() ??
                0,
            'coast': (data['coast'] as num?)?.toDouble() ??
                (data['cost'] as num?)?.toDouble() ??
                0,
          });

          ops += 2;
          result.copied++;

          if (ops >= _batchLimit) {
            await batch.commit();
            batch = _db.batch();
            ops = 0;
          }
        } catch (_) {
          result.failed++;
        } finally {
          done++;
          onProgress?.call(done, docs.length);
        }
      }

      if (ops > 0) await batch.commit();
    } catch (e) {
      result.failed = result.total - result.copied - result.skipped;
      if (result.failed < 0) result.failed = 0;
      notes.add(e.toString().replaceFirst('Exception: ', ''));
    }

    return result;
  }

  // ═══════════════════════════════════════════════════════════
  //  2) نسخ الأصول والمعدات
  // ═══════════════════════════════════════════════════════════

  /// نسخ أصول من فرع إلى فرع آخر مع الحفاظ على تفرد رقم الأصل
  /// في الفرع الهدف (فهرس numberIndex + معاملة، نفس منطق addAsset).
  /// [assetIds] = null يعني نسخ كل الأصول.
  Future<BranchCopyResult> copyAssets({
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? assetIds,
    void Function(int done, int total)? onProgress,
  }) async {
    final result = BranchCopyResult();
    final notes = result.notes;

    try {
      var docs = (await _db
              .collection('assets')
              .doc(sourceGroupId)
              .collection('items')
              .get())
          .docs;
      if (assetIds != null) {
        docs = docs.where((d) => assetIds.contains(d.id)).toList();
      }

      result.total = docs.length;
      if (docs.isEmpty) {
        notes.add('لا توجد أصول للنسخ في هذا الفرع.');
        return result;
      }

      // ── فحص حد الخطة على الفرع الهدف ──
      final limit = await _planLimitForOwnedBranch('maxAssets');
      if (limit != null) {
        final targetCount = (await _db
                .collection('assets')
                .doc(targetGroupId)
                .collection('items')
                .get())
            .docs
            .length;
        if (targetCount + docs.length > limit) {
          throw Exception(
            'الحد الأقصى لعدد الأصول في خطتك هو $limit، '
            'والفرع الهدف يحتوي حالياً على $targetCount أصل. '
            'قم بترقية خطتك أو احذف بعض الأصول ثم حاول مرة أخرى.',
          );
        }
      }

      // ضمان وجود المستند الأب للفرع الهدف
      await _db
          .collection('assets')
          .doc(targetGroupId)
          .set({'groupId': targetGroupId}, SetOptions(merge: true));

      // خريطة الأرقام المستخدمة في الفرع الهدف
      final targetItemsSnap = await _db
          .collection('assets')
          .doc(targetGroupId)
          .collection('items')
          .get();
      final usedNumbers = targetItemsSnap.docs
          .map((d) => d.data()['number']?.toString().trim() ?? '')
          .where((n) => n.isNotEmpty)
          .toSet();

      var done = 0;
      for (final doc in docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());

          // الاحتفاظ بنفس الرقم إن كان متاحاً، وإلا توليد الرقم التالي
          var candidate = (data['number'] ?? '').toString().trim();
          if (candidate.isEmpty) candidate = 'ASSET-1';
          var attempts = 0;
          while (usedNumbers.contains(candidate) && attempts < 50) {
            candidate = _incrementAssetNumber(candidate);
            attempts++;
          }
          if (usedNumbers.contains(candidate)) {
            result.skipped++;
            notes.add('تعذر توليد رقم متاح للأصل "${data['name'] ?? ''}".');
            continue;
          }
          usedNumbers.add(candidate);

          final assetRef = _db
              .collection('assets')
              .doc(targetGroupId)
              .collection('items')
              .doc();
          final indexRef = _db
              .collection('assets')
              .doc(targetGroupId)
              .collection('numberIndex')
              .doc(_assetIndexId(candidate));

          await _db.runTransaction((transaction) async {
            final indexSnapshot = await transaction.get(indexRef);
            if (indexSnapshot.exists) {
              throw Exception(tr('رقم الأصل مستخدم بالفعل في الفرع الهدف'));
            }
            transaction.set(indexRef, {
              'number': candidate,
              'assetId': assetRef.id,
              'createdAt': FieldValue.serverTimestamp(),
            });
            transaction.set(assetRef, {
              'id': assetRef.id,
              'site': data['site'] ?? '',
              'location': data['location'] ?? '',
              'name': data['name'] ?? '',
              'model': data['model'] ?? '',
              'number': candidate,
              'createdAt': FieldValue.serverTimestamp(),
              'status': 'active',
            });
          });

          result.copied++;
        } catch (_) {
          result.failed++;
        } finally {
          done++;
          onProgress?.call(done, docs.length);
        }
      }

      // ملاحظة: لا يتم نسخ سجل أعمال الصيانة السابق لأنه تاريخ يخص الفرع المصدر
    } catch (e) {
      result.failed = result.total - result.copied - result.skipped;
      if (result.failed < 0) result.failed = 0;
      notes.add(e.toString().replaceFirst('Exception: ', ''));
    }

    return result;
  }

  // ═══════════════════════════════════════════════════════════
  //  3) نسخ المهام
  // ═══════════════════════════════════════════════════════════

  /// نسخ مهام من فرع إلى فرع آخر مع إعادة الربط:
  /// - الأصول المرتبطة تُنسخ تلقائياً إلى الفرع الهدف إن لم تكن موجودة
  ///   (وإن وُجد أصل بنفس الرقم يتم اعتماده بدلاً من تكراره).
  /// - المهمة تُربط بالأعضاء الموجودين فعلياً في الفرع الهدف فقط.
  /// [taskIds] = null يعني نسخ كل المهام.
  Future<BranchCopyResult> copyTasks({
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? taskIds,
    void Function(int done, int total)? onProgress,
  }) async {
    final result = BranchCopyResult();
    final notes = result.notes;

    try {
      var docs = (await _db
              .collection('tasks')
              .doc(sourceGroupId)
              .collection('items')
              .get())
          .docs;
      if (taskIds != null) {
        docs = docs.where((d) => taskIds.contains(d.id)).toList();
      }

      result.total = docs.length;
      if (docs.isEmpty) {
        notes.add('لا توجد مهام للنسخ في هذا الفرع.');
        return result;
      }

      // ضمان وجود المستند الأب في الفرع الهدف
      await _db
          .collection('tasks')
          .doc(targetGroupId)
          .set({'groupId': targetGroupId}, SetOptions(merge: true));

      // ── دمج قوالب المهام الثابتة (constTasks) مع الفرع الهدف دون تكرار ──
      try {
        final sourceParent =
            await _db.collection('tasks').doc(sourceGroupId).get();
        final constTasks = sourceParent.data()?['constTasks'] as List? ?? [];
        if (constTasks.isNotEmpty) {
          final targetParent =
              await _db.collection('tasks').doc(targetGroupId).get();
          final targetTitles = (targetParent.data()?['constTasks'] as List? ?? [])
              .whereType<Map>()
              .map((m) => m['title']?.toString() ?? '')
              .toSet();
          final toAdd = constTasks
              .whereType<Map>()
              .where((m) => !targetTitles.contains(m['title']?.toString() ?? ''))
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
          if (toAdd.isNotEmpty) {
            await _db.collection('tasks').doc(targetGroupId).update({
              'constTasks': FieldValue.arrayUnion(toAdd),
            });
            notes.add(
              'تم دمج ${toAdd.length} قالب من قوالب المهام الثابتة مع الفرع الهدف.',
            );
          }
        }
      } catch (_) {
        // دمج القوالب ليس حرجاً — نتابع نسخ المهام
      }

      // ── بيانات الفرع الهدف المطلوبة لإعادة الربط ──
      final targetAssetsSnap = await _db
          .collection('assets')
          .doc(targetGroupId)
          .collection('items')
          .get();
      // خريطة: رقم الأصل → بيانات الأصل في الفرع الهدف
      final targetAssetsByNumber = <String, Map<String, dynamic>>{};
      for (final d in targetAssetsSnap.docs) {
        final number = d.data()['number']?.toString().trim() ?? '';
        if (number.isNotEmpty) {
          targetAssetsByNumber[number] = {'id': d.id, ...d.data()};
        }
      }

      final targetMembersSnap = await _db
          .collection('teams')
          .doc(targetGroupId)
          .collection('members')
          .get();
      // خريطة: معرّف المستخدم → بيانات العضو في الفرع الهدف
      final targetMembersById = <String, Map<String, dynamic>>{};
      for (final d in targetMembersSnap.docs) {
        targetMembersById[d.id] = d.data();
      }

      // الأرقام المستخدمة في الفرع الهدف (لتوليد أرقام جديدة عند نسخ الأصول)
      final usedNumbers = targetAssetsSnap.docs
          .map((d) => d.data()['number']?.toString().trim() ?? '')
          .where((n) => n.isNotEmpty)
          .toSet();

      // ضمان وجود مستند الأب للأصول في الفرع الهدف
      await _db
          .collection('assets')
          .doc(targetGroupId)
          .set({'groupId': targetGroupId}, SetOptions(merge: true));

      var done = 0;
      for (final doc in docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());

          // ── إعادة ربط الأصول المرتبطة بالمهمة ──
          final sourceAssetIds = List<String>.from(data['assetIds'] ?? []);
          final sourceAssetMaps = (data['assets'] as List? ?? [])
              .whereType<Map>()
              .map((a) => Map<String, dynamic>.from(a))
              .toList();

          final newAssetIds = <String>[];
          final newAssetMaps = <Map<String, dynamic>>[];

          for (final assetId in sourceAssetIds) {
            // جلب بيانات الأصل من الفرع المصدر
            final srcAssetDoc = await _db
                .collection('assets')
                .doc(sourceGroupId)
                .collection('items')
                .doc(assetId)
                .get();
            if (!srcAssetDoc.exists) continue;

            final srcAsset = srcAssetDoc.data()!;
            final srcNumber = (srcAsset['number'] ?? '').toString().trim();

            Map<String, dynamic> targetAsset;
            if (srcNumber.isNotEmpty &&
                targetAssetsByNumber.containsKey(srcNumber)) {
              // موجود مسبقاً في الفرع الهدف → اعتماده
              targetAsset = targetAssetsByNumber[srcNumber]!;
            } else {
              // نسخ الأصل إلى الفرع الهدف برقم متاح
              var candidate = srcNumber.isEmpty ? 'ASSET-1' : srcNumber;
              var attempts = 0;
              while (usedNumbers.contains(candidate) && attempts < 50) {
                candidate = _incrementAssetNumber(candidate);
                attempts++;
              }
              if (usedNumbers.contains(candidate)) continue;

              final assetRef = _db
                  .collection('assets')
                  .doc(targetGroupId)
                  .collection('items')
                  .doc();
              final indexRef = _db
                  .collection('assets')
                  .doc(targetGroupId)
                  .collection('numberIndex')
                  .doc(_assetIndexId(candidate));

              await _db.runTransaction((transaction) async {
                transaction.set(indexRef, {
                  'number': candidate,
                  'assetId': assetRef.id,
                  'createdAt': FieldValue.serverTimestamp(),
                });
                transaction.set(assetRef, {
                  'id': assetRef.id,
                  'site': srcAsset['site'] ?? '',
                  'location': srcAsset['location'] ?? '',
                  'name': srcAsset['name'] ?? '',
                  'model': srcAsset['model'] ?? '',
                  'number': candidate,
                  'createdAt': FieldValue.serverTimestamp(),
                  'status': 'active',
                });
              });

              targetAsset = {
                'id': assetRef.id,
                'number': candidate,
                'site': srcAsset['site'] ?? '',
                'location': srcAsset['location'] ?? '',
                'name': srcAsset['name'] ?? '',
              };
              usedNumbers.add(candidate);
              targetAssetsByNumber[candidate] = targetAsset;
            }

            newAssetIds.add(targetAsset['id'].toString());
            newAssetMaps.add({
              'assetId': targetAsset['id'],
              'site': targetAsset['site'] ?? '',
              'location': targetAsset['location'] ?? '',
              'name': targetAsset['name'] ?? '',
              'number': targetAsset['number'] ?? '',
            });
          }

          // إن لم تتوفر خرائط أصول جاهزة (بيانات قديمة) نعتمد المعرّفات الجديدة
          if (newAssetMaps.isEmpty && sourceAssetMaps.isNotEmpty) {
            for (final assetId in newAssetIds) {
              newAssetMaps.add({'assetId': assetId});
            }
          }

          data['assets'] = newAssetMaps;
          data['assetIds'] = newAssetIds;

          // ── إعادة ربط الأعضاء المكلفين بالمهمة ──
          final assignedTo = (data['assignedTo'] as List? ?? [])
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
          final newAssignedTo = <Map<String, dynamic>>[];
          for (final m in assignedTo) {
            final memberId = m['id']?.toString() ?? '';
            final targetMember = targetMembersById[memberId];
            if (targetMember != null) {
              newAssignedTo.add({
                'id': memberId,
                'name': targetMember['name'] ?? m['name'] ?? '',
                'job': targetMember['job'] ?? m['job'] ?? '',
              });
            }
          }
          data['assignedTo'] = newAssignedTo;

          // ── إنشاء المهمة في الفرع الهدف ──
          final taskRef = _db
              .collection('tasks')
              .doc(targetGroupId)
              .collection('items')
              .doc();
          data['id'] = taskRef.id;
          data['status'] = 'pending';
          data['comments'] = [];
          data['createdAt'] = FieldValue.serverTimestamp();

          await taskRef.set(data);
          result.copied++;
        } catch (_) {
          result.failed++;
        } finally {
          done++;
          onProgress?.call(done, docs.length);
        }
      }
    } catch (e) {
      result.failed = result.total - result.copied - result.skipped;
      if (result.failed < 0) result.failed = 0;
      notes.add(e.toString().replaceFirst('Exception: ', ''));
    }

    return result;
  }

  // ═══════════════════════════════════════════════════════════
  //  4) نسخ الأعضاء
  // ═══════════════════════════════════════════════════════════

  /// نسخ أعضاء من فرع إلى فرع آخر يملكه المستخدم الحالي:
  /// - إنشاء مستند العضو في teams/{target}/members/{uid} بحالة معتمد مباشرة.
  /// - إضافة المعرّف إلى مصفوفة members في مستند الفرع الهدف.
  /// - نسخ بصمة الوجه (faceEmbedding) وصلاحيات الموظف إن وُجدت.
  /// [memberIds] = null يعني نسخ كل الأعضاء المعتمدين.
  Future<BranchCopyResult> copyMembers({
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? memberIds,
    void Function(int done, int total)? onProgress,
  }) async {
    final result = BranchCopyResult();
    final notes = result.notes;

    try {
      // ── أعضاء الفرع المصدر (المعتمدون فقط) ──
      var sourceDocs = (await _db
              .collection('teams')
              .doc(sourceGroupId)
              .collection('members')
              .where('confirm', isEqualTo: true)
              .get())
          .docs;
      if (memberIds != null) {
        sourceDocs = sourceDocs.where((d) => memberIds.contains(d.id)).toList();
      }

      result.total = sourceDocs.length;
      if (sourceDocs.isEmpty) {
        notes.add('لا يوجد أعضاء معتمدون للنسخ في هذا الفرع.');
        return result;
      }

      // ── بيانات الفرع الهدف ──
      final targetGroupDoc =
          await _db.collection('groups').doc(targetGroupId).get();
      final targetAdminId = targetGroupDoc.data()?['adminId'] ?? '';

      final targetMembersSnap = await _db
          .collection('teams')
          .doc(targetGroupId)
          .collection('members')
          .get();
      final existingTargetMemberIds =
          targetMembersSnap.docs.map((d) => d.id).toSet();
      final confirmedTargetCount = targetMembersSnap.docs
          .where((d) => d.data()['confirm'] == true)
          .length;

      // ── فحص حد الخطة على الفرع الهدف ──
      final limit = await _planLimitForOwnedBranch('maxMembers');
      var allowed = sourceDocs.length;
      if (limit != null) {
        allowed = limit - confirmedTargetCount;
        if (allowed <= 0) {
          throw Exception(
            'الحد الأقصى لعدد الأعضاء في خطتك هو $limit عضو، '
            'والفرع الهدف يحتوي حالياً على $confirmedTargetCount عضو معتمد. '
            'قم بترقية خطتك ثم حاول مرة أخرى.',
          );
        }
      }

      // ضمان وجود المستندات الأب
      await _db
          .collection('teams')
          .doc(targetGroupId)
          .set({'groupId': targetGroupId}, SetOptions(merge: true));
      await _db
          .collection('employees_permissions')
          .doc(targetGroupId)
          .set({'groupId': targetGroupId}, SetOptions(merge: true));

      var batch = _db.batch();
      var ops = 0;
      var done = 0;
      final addedMemberIds = <String>[];

      for (final doc in sourceDocs) {
        try {
          final memberId = doc.id;
          final memberData = Map<String, dynamic>.from(doc.data());

          // تخطي: مالك الفرع الهدف أو عضو موجود فيه مسبقاً
          if (memberId == targetAdminId ||
              existingTargetMemberIds.contains(memberId)) {
            result.skipped++;
            notes.add(
              '"${memberData['name'] ?? memberId}" موجود بالفعل في الفرع الهدف.',
            );
            // finally تتكفل بتحديث عداد التقدم
            continue;
          }

          // احترام حد الخطة
          if (limit != null && result.copied >= allowed) {
            result.skipped++;
            notes.add(
              'تم الوصول للحد الأقصى لعدد الأعضاء في خطتك ($limit عضو).',
            );
            // finally تتكفل بتحديث عداد التقدم
            continue;
          }

          // ── مستند العضو في الفرع الهدف (معتمد مباشرة) ──
          final memberRef = _db
              .collection('teams')
              .doc(targetGroupId)
              .collection('members')
              .doc(memberId);

          final newMemberData = Map<String, dynamic>.from(memberData);
          newMemberData['id'] = memberId;
          newMemberData['confirm'] = true;
          newMemberData['joinedAt'] = FieldValue.serverTimestamp();
          batch.set(memberRef, newMemberData);
          ops++;

          // ── نسخ بصمة الوجه إن وُجدت ──
          final faceDoc = await _db
              .collection('faceEmbedding')
              .doc(sourceGroupId)
              .collection('users')
              .doc(memberId)
              .get();
          if (faceDoc.exists) {
            batch.set(
              _db
                  .collection('faceEmbedding')
                  .doc(targetGroupId)
                  .collection('users')
                  .doc(memberId),
              {
                ...faceDoc.data()!,
                'updatedAt': FieldValue.serverTimestamp(),
              },
            );
            ops++;
          }

          // ── نسخ صلاحيات الموظف إن وُجدت ──
          final permDoc = await _db
              .collection('employees_permissions')
              .doc(sourceGroupId)
              .collection('items')
              .doc(memberId)
              .get();
          if (permDoc.exists) {
            batch.set(
              _db
                  .collection('employees_permissions')
                  .doc(targetGroupId)
                  .collection('items')
                  .doc(memberId),
              {
                ...permDoc.data()!,
                'employeeId': memberId,
                'updatedAt': FieldValue.serverTimestamp(),
              },
            );
            ops++;
          }

          addedMemberIds.add(memberId);
          result.copied++;

          if (ops >= _batchLimit) {
            await batch.commit();
            batch = _db.batch();
            ops = 0;
          }
        } catch (_) {
          result.failed++;
        } finally {
          done++;
          onProgress?.call(done, sourceDocs.length);
        }
      }

      // إضافة المعرّفات لمصفوفة members في مستند الفرع الهدف (عملية واحدة)
      if (addedMemberIds.isNotEmpty) {
        batch.update(
          _db.collection('groups').doc(targetGroupId),
          {'members': FieldValue.arrayUnion(addedMemberIds)},
        );
        ops++;
      }

      if (ops > 0) await batch.commit();
    } catch (e) {
      result.failed = result.total - result.copied - result.skipped;
      if (result.failed < 0) result.failed = 0;
      notes.add(e.toString().replaceFirst('Exception: ', ''));
    }

    return result;
  }

  // ═══════════════════════════════════════════════════════════
  //  5) نسخ العملاء والموردين
  // ═══════════════════════════════════════════════════════════

  /// مفتاح مطابقة جهة التعامل (الاسم + الهاتف) لكشف التكرار.
  String _partyKey(String name, String phone) =>
      '${name.trim().toLowerCase()}|${phone.trim()}'.toLowerCase();

  /// جلب خريطة جهات التعامل الموجودة في الفرع الهدف
  /// (مفتاح المطابقة ← معرّف المستند).
  Future<Map<String, String>> _targetPartyKeys(String targetGroupId) async {
    final snap = await _db
        .collection('customersSuppliers')
        .doc(targetGroupId)
        .collection('persons')
        .get();
    final keys = <String, String>{};
    for (final doc in snap.docs) {
      final d = doc.data();
      keys[_partyKey(
        d['name']?.toString() ?? '',
        d['phone']?.toString() ?? '',
      )] = doc.id;
    }
    return keys;
  }

  /// نسخ عملاء وموردين من فرع إلى فرع آخر.
  /// - جهة التعامل المطابقة (نفس الاسم والهاتف) في الفرع الهدف تُتخطى.
  /// - [partyIds] = null يعني نسخ كل الجهات.
  Future<BranchCopyResult> copyCustomersSuppliers({
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? partyIds,
    void Function(int done, int total)? onProgress,
  }) async {
    final result = BranchCopyResult();
    final notes = result.notes;

    try {
      var docs = (await _db
              .collection('customersSuppliers')
              .doc(sourceGroupId)
              .collection('persons')
              .get())
          .docs;
      if (partyIds != null) {
        docs = docs.where((d) => partyIds.contains(d.id)).toList();
      }

      result.total = docs.length;
      if (docs.isEmpty) {
        notes.add('لا يوجد عملاء أو موردون للنسخ في هذا الفرع.');
        return result;
      }

      // ضمان وجود المستند الأب للفرع الهدف
      await _db.collection('customersSuppliers').doc(targetGroupId).set(
        {'lastUpdate': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );

      // جهات التعامل الموجودة مسبقاً في الفرع الهدف
      final existingKeys = await _targetPartyKeys(targetGroupId);

      var batch = _db.batch();
      var ops = 0;
      var done = 0;

      for (final doc in docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          final name = data['name']?.toString() ?? '';
          final phone = data['phone']?.toString() ?? '';

          // تخطي الموجود مسبقاً بنفس الاسم والهاتف
          if (existingKeys.containsKey(_partyKey(name, phone))) {
            result.skipped++;
            // finally تتكفل بتحديث عداد التقدم
            continue;
          }

          final personData = Map<String, dynamic>.from(data);
          personData
            ..remove('id')
            ..['copiedFromBranchId'] = sourceGroupId
            ..['createdAt'] = FieldValue.serverTimestamp();

          batch.set(
            _db
                .collection('customersSuppliers')
                .doc(targetGroupId)
                .collection('persons')
                .doc(),
            personData,
          );

          existingKeys[_partyKey(name, phone)] = 'pending';
          ops++;
          result.copied++;

          if (ops >= _batchLimit) {
            await batch.commit();
            batch = _db.batch();
            ops = 0;
          }
        } catch (_) {
          result.failed++;
        } finally {
          done++;
          onProgress?.call(done, docs.length);
        }
      }

      if (ops > 0) await batch.commit();
    } catch (e) {
      result.failed = result.total - result.copied - result.skipped;
      if (result.failed < 0) result.failed = 0;
      notes.add(e.toString().replaceFirst('Exception: ', ''));
    }

    return result;
  }

  // ═══════════════════════════════════════════════════════════
  //  6) نسخ الفواتير
  // ═══════════════════════════════════════════════════════════

  /// بادئة رقم الفاتورة حسب نوعها (نفس منطق invoicePage)
  String _invoiceNumberPrefix(String type) {
    switch (type) {
      case 'بيع':
        return 'sale';
      case 'شراء':
        return 'purchase';
      case 'صيانة':
        return 'maintenance';
      case 'عرض سعر':
        return 'quote';
      default:
        return 'invoice';
    }
  }

  /// عدد فواتير الفرع الهدف المنشأة في الشهر الحالي
  /// (Timestamp + النص القديم، بنفس منطق invoicePage).
  Future<int> _targetInvoicesThisMonth(String targetGroupId) async {
    final now = DateTime.now();
    final startOfMonth = DateTime(now.year, now.month, 1);
    final startOfNextMonth = DateTime(now.year, now.month + 1, 1);

    final collection =
        _db.collection('invoices').doc(targetGroupId).collection('items');

    final results = await Future.wait([
      collection
          .where('createdAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth))
          .where('createdAt', isLessThan: Timestamp.fromDate(startOfNextMonth))
          .count()
          .get(),
      collection
          .where('createdAt',
              isGreaterThanOrEqualTo: startOfMonth.toIso8601String())
          .where('createdAt', isLessThan: startOfNextMonth.toIso8601String())
          .count()
          .get(),
    ]);

    return (results[0].count ?? 0) + (results[1].count ?? 0);
  }

  /// نسخ جهة تعامل إلى الفرع الهدف إن لم تكن موجودة
  /// وإرجاع معرّفها هناك (لإعادة ربط الفواتير المنسوخة بها).
  ///
  /// [targetKeys] خريطة جهات الفرع الهدف (مفتاح الاسم+الهاتف ← المعرّف)
  /// تُحمَّل مرة واحدة قبل الحلقة وتُحدَّث مع كل نسخة جديدة لتجنب
  /// قراءة المجموعة كاملة لكل فاتورة.
  Future<String?> _ensurePartyInTarget({
    required String sourceGroupId,
    required String targetGroupId,
    required Map<String, String> targetKeys,
    required Map<String, String> partyIdCache,
    String? partyId,
    String? fallbackName,
    String? fallbackPhone,
  }) async {
    try {
      // مطابقة سريعة من الذاكرة (معرّف المصدر ← معرّف الهدف)
      final cacheKey = partyId != null && partyId.isNotEmpty
          ? partyId
          : null;
      if (cacheKey != null) {
        final cached = partyIdCache[cacheKey];
        if (cached != null) return cached;
      }

      Map<String, dynamic>? sourceParty;
      if (partyId != null && partyId.isNotEmpty) {
        final doc = await _db
            .collection('customersSuppliers')
            .doc(sourceGroupId)
            .collection('persons')
            .doc(partyId)
            .get();
        if (doc.exists) sourceParty = doc.data();
      }

      final name = sourceParty?['name']?.toString() ?? fallbackName ?? '';
      final phone = sourceParty?['phone']?.toString() ?? fallbackPhone ?? '';

      // البحث في الفرع الهدف بنفس الاسم والهاتف
      final matchKey = _partyKey(name, phone);
      final existingId = targetKeys[matchKey];
      if (existingId != null && existingId.isNotEmpty) {
        if (cacheKey != null) partyIdCache[cacheKey] = existingId;
        return existingId;
      }

      // لا شيء لنسخه بدون اسم
      if (name.trim().isEmpty) return null;

      // نسخ جهة التعامل إلى الفرع الهدف
      final newRef = _db
          .collection('customersSuppliers')
          .doc(targetGroupId)
          .collection('persons')
          .doc();
      await newRef.set({
        ...sourceParty ?? const <String, dynamic>{},
        'name': name,
        'phone': phone,
        'address': sourceParty?['address'] ?? '',
        'type': sourceParty?['type'] ?? 'customer',
        'notes': sourceParty?['notes'] ?? '',
        'copiedFromBranchId': sourceGroupId,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // تحديث الخرائط لتفادي أي تكرار لاحق
      targetKeys[matchKey] = newRef.id;
      if (cacheKey != null) partyIdCache[cacheKey] = newRef.id;
      return newRef.id;
    } catch (_) {
      return null;
    }
  }

  /// نسخ فواتير من فرع إلى فرع آخر مع الحفاظ على تسلسل أرقام الفواتير
  /// في الفرع الهدف وإعادة ربط جهات التعامل والأصناف:
  /// - تُولَّد أرقام فواتير جديدة من عدّاد الفرع الهدف (lastInvoiceNumber)
  ///   داخل معاملة واحدة تحجز الأرقام مسبقاً (بنفس صيغة invoicePage).
  /// - جهة التعامل المرتبطة تُنسخ إلى الفرع الهدف إن لم تكن موجودة
  ///   ويُحدَّث معرّفها داخل الفاتورة المنسوخة.
  /// - أصناف الفاتورة تُحتفظ بأسمائها وكمياتها وأسعارها؛ ويُربط الصنف
  ///   بمخزون الفرع الهدف فقط إذا وُجد صنف بنفس الكود، وإلا يُفرَّغ
  ///   معرّف المخزون (النسخ لا ينفذ حركات مخزنية ولا يغير الكميات).
  /// - فواتير المرتجع تُتخطى لأنها مرتبطة بفاتورتها الأصلية في الفرع المصدر.
  /// - تاريخ الإنشاء يصبح تاريخ النسخ (لأغراض حد الخطة الشهري) ويُحتفظ
  ///   بالتاريخ التجاري الأصلي في حقل date، مع توثيق مصدر النسخة.
  /// [invoiceIds] = null يعني نسخ كل الفواتير غير المرتجعة.
  Future<BranchCopyResult> copyInvoices({
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? invoiceIds,
    void Function(int done, int total)? onProgress,
  }) async {
    final result = BranchCopyResult();
    final notes = result.notes;

    try {
      var docs = (await _db
              .collection('invoices')
              .doc(sourceGroupId)
              .collection('items')
              .get())
          .docs;
      if (invoiceIds != null) {
        docs = docs.where((d) => invoiceIds.contains(d.id)).toList();
      }

      // استبعاد فواتير المرتجع (مرتبطة بفاتورة أصلية في الفرع المصدر)
      final returnCount =
          docs.where((d) => d.data()['type'] == 'مرتجع').length;
      docs = docs.where((d) => d.data()['type'] != 'مرتجع').toList();
      if (returnCount > 0) {
        notes.add(
          'تم تخطي $returnCount فاتورة مرتجع لأنها مرتبطة بفواتيرها الأصلية في الفرع المصدر.',
        );
      }

      result.total = docs.length;
      if (docs.isEmpty) {
        if (returnCount == 0) notes.add('لا توجد فواتير للنسخ في هذا الفرع.');
        return result;
      }

      // ── فحص حد الخطة الشهري على الفرع الهدف ──
      final limit = await _planLimitForOwnedBranch('maxInvoicesPerMonth');
      if (limit != null) {
        final targetCount = await _targetInvoicesThisMonth(targetGroupId);
        if (targetCount + docs.length > limit) {
          throw Exception(
            'الحد الأقصى لعدد الفواتير شهرياً في خطتك هو $limit فاتورة، '
            'والفرع الهدف أنشأ هذا الشهر $targetCount فاتورة بالفعل. '
            'قم بترقية خطتك أو انسخ عدداً أقل ثم حاول مرة أخرى.',
          );
        }
      }

      // ── حجز أرقام الفواتير من عدّاد الفرع الهدف في معاملة واحدة ──
      final invoicesRef = _db.collection('invoices').doc(targetGroupId);
      final firstReservedNumber =
          await _db.runTransaction<int>((transaction) async {
        final parentSnapshot = await transaction.get(invoicesRef);
        final lastNumber =
            (parentSnapshot.data()?['lastInvoiceNumber'] as num?)?.toInt() ?? 0;
        final first = lastNumber + 1;
        transaction.set(
          invoicesRef,
          {'lastInvoiceNumber': lastNumber + docs.length},
          SetOptions(merge: true),
        );
        return first;
      });

      // ── بيانات إعادة الربط ──
      // أكواد الأصناف الموجودة في مخزون الفرع الهدف
      final targetInventorySkus = (await _db
              .collection('inventory')
              .doc(targetGroupId)
              .collection('items')
              .get())
          .docs
          .map((d) => d.id)
          .toSet();

      // ذاكرة مؤقتة لمعرّفات جهات التعامل المنسوخة (معرّف المصدر ← الهدف)
      final partyIdCache = <String, String>{};
      // جهات التعامل الموجودة في الفرع الهدف (تُحمَّل مرة واحدة)
      final targetPartyKeys = await _targetPartyKeys(targetGroupId);

      var batch = _db.batch();
      var ops = 0;
      var done = 0;
      var nextNumber = firstReservedNumber;

      for (final doc in docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          final invoiceRef = _db
              .collection('invoices')
              .doc(targetGroupId)
              .collection('items')
              .doc();

          // رقم فاتورة جديد بصيغة الفرع الهدف
          final type = data['type']?.toString() ?? tr('بيع');
          data['invoiceNumber'] =
              '${_invoiceNumberPrefix(type)}-${DateTime.now().year}-$nextNumber';
          nextNumber++;

          // معرّفات جديدة وقطع الروابط بمرتجعات الفرع المصدر
          data['reInvoiceId'] = invoiceRef.id;
          data['thereIsReturn'] = false;
          data.remove('originalInvoiceId');
          data.remove('originalInvoiceNumber');
          data.remove('returnSummary');

          // تاريخ الإنشاء = تاريخ النسخ (حد الخطة الشهري)،
          // ويبقى التاريخ التجاري الأصلي في date.
          data['createdAt'] = FieldValue.serverTimestamp();
          data['copiedFromBranchId'] = sourceGroupId;
          data['copiedFromInvoiceId'] = doc.id;

          // ── إعادة ربط جهة التعامل ──
          final customer = data['customer'];
          if (customer is Map) {
            final newCustomer = Map<String, dynamic>.from(customer);
            final sourcePartyId = newCustomer['id']?.toString() ?? '';
            final targetPartyId = await _ensurePartyInTarget(
              sourceGroupId: sourceGroupId,
              targetGroupId: targetGroupId,
              targetKeys: targetPartyKeys,
              partyIdCache: partyIdCache,
              partyId: sourcePartyId.isNotEmpty ? sourcePartyId : null,
              fallbackName: newCustomer['name']?.toString(),
              fallbackPhone: newCustomer['phone']?.toString(),
            );
            newCustomer['id'] = targetPartyId ?? '';
            data['customer'] = newCustomer;
          }

          // ── إعادة ربط أصناف الفاتورة بمخزون الفرع الهدف ──
          final items = data['items'];
          if (items is List) {
            data['items'] = items.map((raw) {
              if (raw is! Map) return raw;
              final item = Map<String, dynamic>.from(raw);
              final itemId = item['itemId']?.toString() ?? '';
              if (itemId.isEmpty) return item;
              // يبقى الربط فقط إن وُجد صنف بنفس الكود في مخزن الفرع الهدف
              if (!targetInventorySkus.contains(itemId)) {
                item['itemId'] = '';
              }
              return item;
            }).toList();
          }

          batch.set(invoiceRef, data);
          ops++;
          result.copied++;

          if (ops >= _batchLimit) {
            await batch.commit();
            batch = _db.batch();
            ops = 0;
          }
        } catch (_) {
          result.failed++;
        } finally {
          done++;
          onProgress?.call(done, docs.length);
        }
      }

      if (ops > 0) await batch.commit();
    } catch (e) {
      result.failed = result.total - result.copied - result.skipped;
      if (result.failed < 0) result.failed = 0;
      notes.add(e.toString().replaceFirst('Exception: ', ''));
    }

    return result;
  }

  /// تنفيذ النسخ حسب النوع المطلوب
  Future<BranchCopyResult> copyByType({
    required BranchCopyType type,
    required String sourceGroupId,
    required String targetGroupId,
    List<String>? ids,
    double? quantityOverride,
    String? locationOverride,
    void Function(int done, int total)? onProgress,
  }) {
    switch (type) {
      case BranchCopyType.inventoryItems:
        return copyInventoryItems(
          sourceGroupId: sourceGroupId,
          targetGroupId: targetGroupId,
          skus: ids,
          quantityOverride: quantityOverride,
          locationOverride: locationOverride,
          onProgress: onProgress,
        );
      case BranchCopyType.assets:
        return copyAssets(
          sourceGroupId: sourceGroupId,
          targetGroupId: targetGroupId,
          assetIds: ids,
          onProgress: onProgress,
        );
      case BranchCopyType.tasks:
        return copyTasks(
          sourceGroupId: sourceGroupId,
          targetGroupId: targetGroupId,
          taskIds: ids,
          onProgress: onProgress,
        );
      case BranchCopyType.members:
        return copyMembers(
          sourceGroupId: sourceGroupId,
          targetGroupId: targetGroupId,
          memberIds: ids,
          onProgress: onProgress,
        );
      case BranchCopyType.customersSuppliers:
        return copyCustomersSuppliers(
          sourceGroupId: sourceGroupId,
          targetGroupId: targetGroupId,
          partyIds: ids,
          onProgress: onProgress,
        );
      case BranchCopyType.invoices:
        return copyInvoices(
          sourceGroupId: sourceGroupId,
          targetGroupId: targetGroupId,
          invoiceIds: ids,
          onProgress: onProgress,
        );
    }
  }
}
