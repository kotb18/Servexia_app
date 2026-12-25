import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:maintenance/features/workspace/home_screen.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/features/workspace/workspace_screen.dart';

/// ==================== خدمة الاشتراكات والدفع ====================
///
/// [إصلاح H2 — تقرير المراجعة الثالثة] كان التفعيل يتم محلياً من
/// التطبيق (_activateSubscriptionForTesting) بلا تحقق من Google Play
/// — يستطيع مستخدم تقني رفع باقته بنفسه، والقواعد كانت تسمح له
/// بتعديل حقول الباقة في مستنده.
///
/// الآن مسار واحد فقط: بعد الشراء يُرسل معرف المنتج ورمز الشراء
/// (purchaseToken) إلى Cloud Function «verifyGooglePlayPurchase»
/// التي تتحقق من الرمز عبر Google Play Developer API ثم تكتب حقول
/// الباقة في users/{uid} وgroups — والقواعد تمنع العميل كتابة هذه
/// الحقول إطلاقاً (انظر firestore.rules — [إصلاح H2]).
///
/// إن فشل التحقق **لا تُكتمل** عملية الشراء في المتجر (completePurchase
/// لن يُستدعى) فتعيد Google Play تسليم حدث الشراء لاحقاً (عند فتح
/// التطبيق أو "استعادة المشتريات") — لا اشتراك بلا تحقق.
class BillingService extends ChangeNotifier {
  BillingService({
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
    InAppPurchase? inAppPurchase,
  }) : _functions = functions ?? FirebaseFunctions.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _iap = inAppPurchase ?? InAppPurchase.instance;

  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;
  final InAppPurchase _iap;

  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  final Map<String, ProductDetails> _products = {};
  final Map<String, bool> _pendingPurchasePeriods = {};

  bool isAvailable = false;
  bool isLoading = false;
  bool isPurchasePending = false;
  String? errorMessage;

  List<ProductDetails> get products => _products.values.toList(growable: false);

  ProductDetails? productFor(String productId) => _products[productId];

  Future<void> init() async {
    if (_purchaseSubscription != null) return;

    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      isAvailable = await _iap.isAvailable();

      if (!isAvailable) {
        errorMessage = tr('Google Play Billing غير متاح حاليًا.');
        return;
      }

      _purchaseSubscription = _iap.purchaseStream.listen(
        _onPurchaseUpdated,
        onError: (Object error) {
          errorMessage = tr('حدث خطأ في خدمة الدفع.');
          debugPrint('Billing stream error: $error');
          notifyListeners();
        },
      );
    } catch (error, stackTrace) {
      errorMessage = tr('تعذر تهيئة الاشتراك.');
      debugPrint('Billing init error: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadProducts(Iterable<String> productIds) async {
    final ids = productIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();

    if (ids.isEmpty || !isAvailable) return;

    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final response = await _iap.queryProductDetails(ids);

      _products
        ..clear()
        ..addEntries(
          response.productDetails.map(
            (product) => MapEntry(product.id, product),
          ),
        );

      if (response.error != null) {
        errorMessage = response.error!.message;
        debugPrint('Product query error: ${response.error}');
      }

      if (response.notFoundIDs.isNotEmpty) {
        debugPrint('Products not found: ${response.notFoundIDs}');
      }
    } catch (error, stackTrace) {
      errorMessage = tr('تعذر تحميل أسعار الاشتراكات.');
      debugPrint('Load products error: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> buySubscription(String productId, bool isYearly) async {
    final product = productFor(productId);

    if (product == null) {
      errorMessage = tr('هذا الاشتراك غير متاح حاليًا.');
      notifyListeners();
      return false;
    }

    if (_auth.currentUser == null) {
      errorMessage = tr('يجب تسجيل الدخول قبل شراء الاشتراك.');
      notifyListeners();
      return false;
    }

    isPurchasePending = true;
    errorMessage = null;
    _pendingPurchasePeriods[productId] = isYearly;
    notifyListeners();

    try {
      final purchaseParam = PurchaseParam(productDetails: product);
      final started = await _iap.buyNonConsumable(purchaseParam: purchaseParam);

      if (!started) {
        _pendingPurchasePeriods.remove(productId);
        isPurchasePending = false;
        notifyListeners();
      }

      return started;
    } catch (error) {
      _pendingPurchasePeriods.remove(productId);
      isPurchasePending = false;
      errorMessage = tr('تعذر بدء عملية الشراء.');
      debugPrint('Buy error: $error');
      notifyListeners();
      return false;
    }
  }

  Future<void> restorePurchases() async {
    if (!isAvailable) return;

    try {
      await _iap.restorePurchases();
    } catch (error, stackTrace) {
      errorMessage = tr('تعذر استعادة المشتريات.');
      debugPrint('Restore purchases error: $error');
      debugPrintStack(stackTrace: stackTrace);
      notifyListeners();
    }
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      var canCompletePurchase =
          purchase.status == PurchaseStatus.error ||
          purchase.status == PurchaseStatus.canceled;

      try {
        switch (purchase.status) {
          case PurchaseStatus.pending:
            isPurchasePending = true;
            debugPrint('عملية الشراء قيد الانتظار...');
            break;

          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            await _handleSuccessfulPurchase(purchase);
            isPurchasePending = false;
            _pendingPurchasePeriods.remove(purchase.productID);
            canCompletePurchase = true;
            break;

          case PurchaseStatus.error:
            isPurchasePending = false;
            _pendingPurchasePeriods.remove(purchase.productID);
            errorMessage = purchase.error?.message ?? tr('فشل إتمام الشراء.');
            debugPrint('Purchase error: ${purchase.error}');
            break;

          case PurchaseStatus.canceled:
            isPurchasePending = false;
            _pendingPurchasePeriods.remove(purchase.productID);
            debugPrint('تم إلغاء عملية الشراء.');
            break;
        }
      } catch (error, stackTrace) {
        // [إصلاح H2] فشل التحقق الخادمي: الشراء **لا يُكتمل** —
        // سيُعاد تسليم حدث الشراء من Google Play لاحقاً حتى ينجح
        // التحقق (لا اشتراك بلا تحقق، ولا خسارة للدفع).
        isPurchasePending = false;
        errorMessage =
            tr(
              'تعذر التحقق من الشراء لدى Google Play — سيُعاد التحقق تلقائياً. تفاصيل: ',
            ) +
            error.toString();
        debugPrint('Purchase verification error: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        if (canCompletePurchase && purchase.pendingCompletePurchase) {
          try {
            await _iap.completePurchase(purchase);
          } catch (error, stackTrace) {
            debugPrint('Complete purchase error: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
        }
        notifyListeners();
      }
    }
  }

  /// [إصلاح H2] التحقق الخادمي: إرسال رمز الشراء إلى Cloud Function
  /// «verifyGooglePlayPurchase» — الدالة تتحقق لدى Google Play
  /// Developer API ثم تكتب حقول الباقة (العميل لا يكتبها أبداً).
  Future<void> _handleSuccessfulPurchase(PurchaseDetails purchase) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('لا يوجد مستخدم مسجل الدخول.');
    }

    final purchaseToken =
        purchase.verificationData.serverVerificationData.isNotEmpty
        ? purchase.verificationData.serverVerificationData
        : purchase.verificationData.localVerificationData;

    if (purchaseToken.isEmpty) {
      throw StateError('رمز التحقق من الشراء غير متوفر — لا يمكن التفعيل.');
    }

    final callable = _functions.httpsCallable(
      'verifyGooglePlayPurchase',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
    );
    final result = await callable.call(<String, dynamic>{
      'productId': purchase.productID,
      'purchaseToken': purchaseToken,
    });

    // تحديث حالة الواجهة من استجابة الخادم الموثوقة
    final data = Map<String, dynamic>.from(result.data as Map);
    if (data['planId'] != null) {
      planId = data['planId'].toString();
    }
    debugPrint(
      'Subscription verified: plan=${data['planId']} '
      'expiry=${data['expiredAt']}',
    );
  }

  @override
  void dispose() {
    _purchaseSubscription?.cancel();
    _purchaseSubscription = null;
    super.dispose();
  }
}
