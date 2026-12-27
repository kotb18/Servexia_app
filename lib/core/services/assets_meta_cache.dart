import 'package:maintenance/core/services/live_collection_cache.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// كاش مشترك لبيانات الأصول (المواقع / الأماكن / أسماء المعدات / أرقامها).
///
/// [تحسين تكلفة Firestore — بلا أي تغيير في المنطق]
/// كانت كل قائمة منسدلة في شاشات (الأصول / إضافة مهمة / التقارير)
/// تفتح استريم منفصل يقرأ كل مستندات مجموعة الأصول:
/// - شاشة الأصول: ٥ استريمات كاملة (قائمة المواقع + ٤ قوائم منسدلة).
/// - شاشة إضافة مهمة: ٤ استريمات كاملة.
/// - شاشة التقارير: ٣ استريمات كاملة.
/// أي ما يصل إلى ١٢ قراءة كاملة للمجموعة في كل مرة تُفتح فيها الشاشات.
///
/// الآن: **استريم واحد مشترك لكل مجموعة لكل جلسة تطبيق** تُشتق منه
/// كل القوائم محلياً بلا أي قراءات إضافية — نفس الخيارات المُعرضة
/// تماماً (تغطية كاملة للمواقع والأماكن حتى القديمة منها).
class AssetsMetaCache extends ChangeNotifier {
  AssetsMetaCache._(this.groupId);

  /// معرّف المجموعة (الفرع) التي تنتمي إليه الأصول.
  final String groupId;

  static final Map<String, AssetsMetaCache> _instances = {};

  /// المثيل المشترك للمجموعة — يُنشأ مرة واحدة ويبقى حياً طوال جلسة
  /// التطبيق، فتُقرأ مجموعة الأصول مرة واحدة فقط لكل جلسة (بدلاً من
  /// كل مرة تُفتح فيها شاشة).
  factory AssetsMetaCache.of(String groupId) {
    LiveCollectionCache.watchAuth();
    final existing = _instances[groupId];
    if (existing != null) {
      existing._ensureListening();
      return existing;
    }
    final created = AssetsMetaCache._(groupId);
    _instances[groupId] = created;
    created._ensureListening();
    return created;
  }

  static void clearAll() {
    for (final cache in _instances.values) {
      cache._subscription?.cancel();
      cache._subscription = null;
    }
    _instances.clear();
  }

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  /// مستندات الأصول الحالية (آخر لقطة من الاستريم المشترك).
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs = const [];

  /// هل وصلت أول لقطة بيانات؟ (قبلها تُعرض مؤشرات التحميل كالسابق).
  bool _ready = false;

  bool get isReady => _ready;
  bool get isLoading => !_ready;
  int get loadedCount => _docs.length;

  void _ensureListening() {
    if (_subscription != null) return;
    _subscription = FirebaseFirestore.instance
        .collection('assets')
        .doc(groupId)
        .collection('items')
        .snapshots()
        .listen(
          (snapshot) {
            _docs = snapshot.docs;
            _ready = true;
            notifyListeners();
          },
          onError: (Object error) {
            debugPrint('AssetsMetaCache stream error: $error');
            // إلغاء المستمع الفاشل حتى تُعاد المحاولة عند الفتح التالي.
            _subscription?.cancel();
            _subscription = null;
            // في حال فشل الاستريم نعرض القوائم فارغة (كما كانت الشاشات
            // تعرضها سابقاً عند غياب البيانات) مع بقاء الكاش قابلاً
            // لإعادة المحاولة عند إعادة بناء الشاشة.
            _ready = true;
            notifyListeners();
          },
        );
  }

  /// كل المستندات المحمّلة (للاستخدامات التي تحتاج بيانات المستند كاملة).
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs =>
      List.unmodifiable(_docs);

  List<String> _distinctValues(
    String field, {
    bool Function(Map<String, dynamic> data)? where,
  }) {
    final values = <String>{};
    for (final doc in _docs) {
      final data = doc.data();
      if (where != null && !where(data)) continue;
      final value = data[field];
      if (value is String && value.trim().isNotEmpty) {
        values.add(value);
      }
    }
    final list = values.toList()..sort();
    return list;
  }

  /// كل المواقع الموجودة (بدون تكرار، مرتبة أبجدياً).
  List<String> sites() => _distinctValues('site');

  /// أماكن موقع معين (بدون تكرار، مرتبة).
  List<String> locationsOf(String? site) {
    if (site == null) return const [];
    return _distinctValues(
      'location',
      where: (data) => data['site'] == site,
    );
  }

  /// أسماء المعدات في موقع ومكان معينين (بدون تكرار، مرتبة).
  List<String> assetNamesOf(String? site, String? location) {
    if (site == null || location == null) return const [];
    return _distinctValues(
      'name',
      where: (data) =>
          data['site'] == site && data['location'] == location,
    );
  }

  /// مستندات المعدات المطابقة للموقع/المكان/الاسم المحددين —
  /// نفس نتيجة الاستعلام المتسلسل القديم تماماً لكن بلا أي قراءة.
  List<QueryDocumentSnapshot<Map<String, dynamic>>> assetsOf(
    String? site, {
    String? location,
    String? name,
  }) {
    if (site == null) return const [];
    return _docs.where((doc) {
      final data = doc.data();
      if (data['site'] != site) return false;
      if (location != null && data['location'] != location) return false;
      if (name != null && data['name'] != name) return false;
      return true;
    }).toList();
  }

  @override
  void dispose() {
    // الكاش المشترك يبقى حياً طوال الجلسة عمداً — لا نلغي الاستريم
    // حتى لا تُعاد قراءة المجموعة كاملة عند كل فتح شاشة.
    // (يُترك الاستريم مفتوحاً؛ لا يتم استدعاء dispose إلا عند إغلاق
    // التطبيق، وتنظيف الاشتراك يتم تلقائياً مع إنهاء العملية.)
    super.dispose();
  }
}
