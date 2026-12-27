import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:maintenance/core/services/assets_meta_cache.dart';

/// كاش حي للبحث المحلي: يقرأ كل نتائج الاستعلام عند أول بحث فقط، ثم
/// يظل مستمعاً فلا تُفوتر بعدها إلا المستندات المتغيرة (ما عدا إعادة
/// الاتصال بعد انقطاع طويل أو إعادة تشغيل التطبيق).
///
/// البحث يغطي كل المستندات كما كان، دون أي حد أو تقسيم.
class LiveCollectionCache<T> extends ChangeNotifier {
  LiveCollectionCache._(this._query, this._parse) {
    _listen();
  }

  final Query<Map<String, dynamic>> _query;
  final T Function(QueryDocumentSnapshot<Map<String, dynamic>>) _parse;

  static final Map<String, LiveCollectionCache<dynamic>> _instances = {};
  static StreamSubscription<User?>? _authSubscription;
  static String? _uid;

  static LiveCollectionCache<T> of<T>(
    String key,
    Query<Map<String, dynamic>> query,
    T Function(QueryDocumentSnapshot<Map<String, dynamic>>) parse,
  ) {
    watchAuth();
    return _instances.putIfAbsent(
          key,
          () => LiveCollectionCache<T>._(query, parse),
        )
        as LiveCollectionCache<T>;
  }

  /// عند تسجيل الخروج أو تبديل الحساب تُغلق كل المستمعات وتُمسح البيانات.
  static void watchAuth() {
    if (_authSubscription != null) return;
    _uid = FirebaseAuth.instance.currentUser?.uid;
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user?.uid == _uid) return;
      _uid = user?.uid;
      for (final cache in _instances.values) {
        cache._cancel();
      }
      _instances.clear();
      AssetsMetaCache.clearAll();
    });
  }

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  List<T> _items = <T>[];
  bool _ready = false;
  Object? _error;

  List<T> get items => _items;
  bool get isReady => _ready;
  Object? get error => _error;

  void _listen() {
    _error = null;
    _subscription = _query.snapshots().listen(
      (snapshot) {
        try {
          _items = snapshot.docs.map(_parse).toList();
          _ready = true;
          _error = null;
        } catch (e) {
          _error = e;
        }
        notifyListeners();
      },
      onError: (Object e) {
        _cancel();
        _ready = false;
        _items = <T>[];
        _error = e;
        notifyListeners();
      },
    );
  }

  void retry() {
    _cancel();
    _listen();
    notifyListeners();
  }

  void _cancel() {
    _subscription?.cancel();
    _subscription = null;
  }
}
