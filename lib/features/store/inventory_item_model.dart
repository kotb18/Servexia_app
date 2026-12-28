import 'package:cloud_firestore/cloud_firestore.dart';

class InventoryItemModel {
  final String sku;
  final String name;
  final double quantity;
  final String unit;
  final String? location;
  final String? notes;
  final double price; // سعر البيع الأصلي في المخزون
  final double coast; // تكلفة الشراء (حقل قديم — للتوافق)

  /// [إصلاح P1-7] التكلفة الرسمية: الحقل cost أولاً ثم coast التاريخي.
  /// لا رجوع لسعر البيع أبداً في الحسابات الرسمية.
  double get cost => _cost;
  final double _cost;
  final bool deleted;
  final bool isInStore; // هل ظاهر في المتجر؟
  final double? storePrice; // سعر البيع في المتجر (اختياري)
  final String? storeDescription;
  final List<String> imagesList;
  final List<String>? colors;
  final List<String>? sizes;
  final DateTime createdAt;

  InventoryItemModel({
    required this.sku,
    required this.name,
    required this.quantity,
    required this.unit,
    this.location,
    this.notes,
    required this.price,
    required this.coast,
    this.deleted = false,
    this.isInStore = false,
    this.storePrice,
    this.storeDescription,
    this.imagesList = const [],
    required this.createdAt,
    required this.colors,
    required this.sizes,
    required double cost,
  }) : _cost = cost;

  factory InventoryItemModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    List<String> readStringList(dynamic value) {
      if (value is String) {
        final cleaned = value.trim();
        return cleaned.isEmpty ? <String>[] : <String>[cleaned];
      }
      if (value is Iterable) {
        return value
            .whereType<String>()
            .map((entry) => entry.trim())
            .where((entry) => entry.isNotEmpty)
            .toList(growable: false);
      }
      return <String>[];
    }

    final images = readStringList(data['imagesList']);

    return InventoryItemModel(
      sku: data['sku'] ?? '',
      name: data['name'] ?? '',
      quantity: (data['quantity'] ?? 0).toDouble(),
      unit: data['unit'] ?? '',
      location: data['location'],
      notes: data['notes'],
      price: (data['price'] ?? 0).toDouble(),
      cost: ((data['cost'] as num?) ?? (data['coast'] as num?) ?? 0).toDouble(),
      coast: ((data['coast'] as num?) ?? (data['cost'] as num?) ?? 0)
          .toDouble(),
      deleted: data['deleted'] ?? false,
      isInStore: data['isInStore'] ?? false,
      storePrice: data['storePrice']?.toDouble(),
      storeDescription: data['storeDescription'],
      // Older app versions may store a single image as a string, not a list.
      imagesList: images.isNotEmpty ? images : readStringList(data['imageUrl']),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      colors: readStringList(data['colors']),
      sizes: readStringList(data['sizes']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sku': sku,
      'name': name,
      'quantity': quantity,
      'unit': unit,
      'location': location,
      'notes': notes,
      'price': price,
      'cost': cost, // [إصلاح P1-7] الحقل الرسمي للتكلفة
      'coast': coast, // توافق مع الحقل القديم
      'deleted': deleted,
      'isInStore': isInStore,
      'storePrice': storePrice,
      'storeDescription': storeDescription,
      'imagesList': imagesList,
      'createdAt': Timestamp.fromDate(createdAt),
      'colors': colors,
      'sizes': sizes,
    };
  }

  /// السعر الفعلي للمتجر: لو في storePrice يستخدمه، لو لا يستخدم price
  double get effectiveStorePrice => storePrice ?? price;

  /// هل المنتج متاح للشراء؟
  bool get isAvailable => quantity > 0.0 && !deleted && isInStore;

  /// هل في خصم؟ (سعر المتجر أقل من سعر المخزون)
  bool get hasDiscount => storePrice != null && storePrice! < price;

  /// نسبة الخصم
  double? get discountPercentage => hasDiscount
      ? ((price - storePrice!) / price * 100).roundToDouble()
      : null;

  /// هل المنتج متوفر في المخزون؟
  bool get isInStock => quantity > 0.0 && !deleted;
}
