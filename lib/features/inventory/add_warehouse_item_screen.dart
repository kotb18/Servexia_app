import 'dart:convert';
// ضع products_ar_fr.dart في نفس مجلد هذا الملف، أو عدّل مسار الاستيراد.
import 'package:maintenance/features/inventory/products_screen.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:maintenance/features/subscription/plan_selection_page.dart';
import 'package:maintenance/features/workspace/home_screen.dart';
import 'package:maintenance/features/invoices/invoice_page.dart';
import 'package:maintenance/features/workspace/workspace_screen.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class AddInventoryItemScreen extends StatefulWidget {
  final String groupId;
  final bool isFromInvoice;
  final String invoiceType;
  final String customerId;
  final bool isEditMode;
  final List itemsPurchase;
  final List<Map> itemsSale;
  final String customerName;
  final String customerPhone;
  final String customerAddress;
  final bool isFromConstCustomers;
  final bool isFromWorkSpace;
  final bool isFromWarehouseScreen;

  const AddInventoryItemScreen({
    super.key,
    required this.groupId,
    required this.isFromInvoice,
    required this.invoiceType,
    required this.customerId,
    required this.isEditMode,
    required this.itemsPurchase,
    this.itemsSale = const [],
    this.customerName = '',
    this.customerPhone = '',
    this.customerAddress = '',
    this.isFromConstCustomers = false,
    this.isFromWorkSpace = false,
    required this.isFromWarehouseScreen,
  });

  static const String screenroute = 'addInventoryItem';

  @override
  State<AddInventoryItemScreen> createState() => _AddInventoryItemScreenState();
}

class _AddInventoryItemScreenState extends State<AddInventoryItemScreen> {
  static const Color _primary = Color(0xFF1769E0);
  static const Color _ink = Color(0xFF172B4D);
  static const Color _canvas = Color(0xFFF4F7FC);

  final _formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final skuController = TextEditingController();
  final qtyController = TextEditingController();
  final unitController = TextEditingController();
  final locationController = TextEditingController();
  final notesController = TextEditingController();
  final coastController = TextEditingController();
  final priceController = TextEditingController();

  List<String> units = [];
  List<String> locations = [];
  bool showUnits = false;
  bool showLocations = false;
  bool loading = false;
  bool generatingSku = false;
  bool? isWeighted;
  bool _skuSelectedOnce = false;
  bool _isApplyingCatalogProduct = false;

  CollectionReference<Map<String, dynamic>> get _itemsRef => FirebaseFirestore
      .instance
      .collection('inventory')
      .doc(widget.groupId)
      .collection('items');

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
    _fillNextSku();
  }

  @override
  void dispose() {
    nameController.dispose();
    skuController.dispose();
    qtyController.dispose();
    unitController.dispose();
    locationController.dispose();
    notesController.dispose();
    coastController.dispose();
    priceController.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    try {
      final results = await Future.wait([
        _itemsRef.orderBy('unit').limit(100).get(),
        _itemsRef.orderBy('location').limit(100).get(),
      ]);
      final unitSet = <String>{};
      final locationSet = <String>{};
      for (final doc in results[0].docs) {
        final value = doc.data()['unit']?.toString().trim() ?? '';
        if (value.isNotEmpty) unitSet.add(value);
      }
      for (final doc in results[1].docs) {
        final value = doc.data()['location']?.toString().trim() ?? '';
        if (value.isNotEmpty) locationSet.add(value);
      }
      if (!mounted) return;
      setState(() {
        units = unitSet.toList()..sort();
        locations = locationSet.toList()..sort();
      });
    } catch (_) {
      // The form remains usable even if suggestions cannot be loaded.
    }
  }

  Future<void> _fillNextSku() async {
    if (generatingSku || !mounted) return;
    setState(() => generatingSku = true);
    try {
      final snapshot = await _itemsRef.get();
      var highestExistingNumber = 0;
      final digitsOnly = RegExp(r'^\d+$');

      for (final item in snapshot.docs) {
        final rawSku = (item.data()['sku'] ?? item.id).toString().trim();
        if (!digitsOnly.hasMatch(rawSku)) continue;
        final number = int.tryParse(rawSku);
        if (number != null && number > highestExistingNumber) {
          highestExistingNumber = number;
        }
      }

      final counterRef = FirebaseFirestore.instance
          .collection('inventory')
          .doc(widget.groupId)
          .collection('settings')
          .doc('sku_sequence');

      final nextNumber = await FirebaseFirestore.instance.runTransaction<int>((
        transaction,
      ) async {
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

      if (!mounted) return;
      // Do not overwrite a code the user has already entered.
      if (skuController.text.trim().isEmpty) {
        setState(() => skuController.text = nextNumber.toString());
      }
    } catch (e) {
      if (mounted) {
        _showSnack(tr('تعذر توليد كود الصنف. يمكنك إدخاله يدويًا.'));
      }
    } finally {
      if (mounted) setState(() => generatingSku = false);
    }
  }

  double _number(String value) {
    final normalized = value.trim().replaceAll(',', '.');
    return double.tryParse(normalized) ?? 0.0;
  }

  String _normalizedBarcode(String value) {
    // الباركود يُحفظ كنص حتى لا نفقد الأصفار الموجودة في بدايته.
    return value.trim().replaceAll(RegExp(r'[^0-9]'), '');
  }

  String _localizedCatalogValue(dynamic value) {
    if (value is! Map) return value?.toString().trim() ?? '';
    final languageCode = Localizations.localeOf(context).languageCode;
    final localized = value[languageCode]?.toString().trim() ?? '';
    if (localized.isNotEmpty) return localized;
    final arabic = value['ar']?.toString().trim() ?? '';
    if (arabic.isNotEmpty) return arabic;
    return value['en']?.toString().trim() ?? '';
  }

  Future<Map<String, dynamic>?> _findCatalogProduct(String barcode) async {
    final normalized = _normalizedBarcode(barcode);
    if (normalized.isEmpty) return null;
    // [إصلاح L1] الكتالوج يُحمَّل من JSON قبل البحث (مرة واحدة لكل جلسة)
    await ensureProductsCatalogLoaded();
    for (final product in products) {
      final productBarcode = _normalizedBarcode(
        product['barcode']?.toString() ?? '',
      );
      if (productBarcode == normalized) return product;
    }
    return null;
  }

  void _applyProductByBarcode(String barcode, {bool showResult = false}) {
    if (_isApplyingCatalogProduct) return;
    _findCatalogProduct(barcode).then((product) {
      _applyCatalogProduct(product, barcode, showResult: showResult);
    });
  }

  void _applyCatalogProduct(
    Map<String, dynamic>? product,
    String barcode, {
    bool showResult = false,
  }) {
    if (product == null) {
      if (showResult) {
        _showSnack(tr('لم يتم العثور على المنتج في قائمة المنتجات'));
      }
      return;
    }

    final name = _localizedCatalogValue(product['name']);
    final unit = _localizedCatalogValue(product['unit']);
    final brand = _localizedCatalogValue(product['brand']);
    final size = product['size']?.toString().trim() ?? '';
    final catalogNotes = [
      if (brand.isNotEmpty) '${tr('العلامة التجارية')}: $brand',
      if (size.isNotEmpty) '${tr('الحجم')}: $size',
    ].join(' • ');

    _isApplyingCatalogProduct = true;
    setState(() {
      if (name.isNotEmpty) nameController.text = name;
      if (unit.isNotEmpty && unitController.text.trim().isEmpty) {
        unitController.text = unit;
      }
      if (catalogNotes.isNotEmpty && notesController.text.trim().isEmpty) {
        notesController.text = catalogNotes;
      }
      skuController.text = barcode.trim();
    });
    _isApplyingCatalogProduct = false;

    if (showResult) {
      _showSnack(tr('تم العثور على المنتج وتعبئة بياناته تلقائيًا'));
    }
  }

  int maxInventoryItems = 0;
  Future<int?> getMaxInventoryItems() async {
    final currentPlanId = planId;
    if (currentPlanId == null || currentPlanId.trim().isEmpty) {
      _showSnack(
        tr('تعذر تحديد خطتك الحالية. أعد تسجيل الدخول وحاول مرة أخرى.'),
      );
      return null;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('plans')
          .doc(currentPlanId)
          .get();
      final data = doc.data();
      if (!doc.exists || data == null) {
        if (mounted) _showSnack(tr('لم يتم العثور على بيانات الخطة الحالية.'));
        return null;
      }

      final limit = (data['maxInventoryItems'] as num?)?.toInt() ?? 0;
      if (mounted) {
        setState(() => maxInventoryItems = limit);
      }
      return limit;
    } catch (e) {
      debugPrint('تعذر تحميل حد الأصناف: $e');
      if (mounted) _showSnack(tr('تعذر تحميل بيانات الخطة. حاول مرة أخرى.'));
      return null;
    }
  }

  int inventoryItemsCount = 0;
  Future<int?> getInventoryItemsCount() async {
    try {
      // count() التجميعي بدل قراءة كل الأصناف للتحقق من حد الخطة.
      final snapshot = await _itemsRef.count().get();
      final count = snapshot.count ?? 0;
      if (mounted) setState(() => inventoryItemsCount = count);
      return count;
    } catch (e) {
      debugPrint('تعذر تحميل عدد الأصناف: $e');
      if (mounted) _showSnack(tr('تعذر التحقق من عدد الأصناف. حاول مرة أخرى.'));
      return null;
    }
  }

  Future<void> saveItem() async {
    if (!widget.isFromInvoice) {
      final maxItems = await getMaxInventoryItems();
      if (!mounted || maxItems == null) return;
      final currentCount = await getInventoryItemsCount();
      if (!mounted || currentCount == null) return;
      if (currentCount >= maxItems) {
        await AwesomeDialog(
          context: context,
          dialogType: DialogType.warning,
          title: tr('حد أقصى لعدد الأصناف'),
          desc: uid == creatorId
              ? trParams(
                  'لقد وصلت إلى الحد الأقصى لعدد الأصناف المسموح به في خطتك الحالية ({p1} صنف). الرجاء ترقية خطتك لإضافة المزيد من الأصناف.',
                  {'p1': maxInventoryItems},
                )
              : 'لقد وصلت إلى الحد الأقصى لعدد الأصناف المخزنية المسموح بها.',
          btnOkText: tr('حسنًا'),
          btnOkOnPress: uid == creatorId
              ? () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const FirestoreDynamicPlansPage(),
                    ),
                  );
                }
              : () {},
        ).show();
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      showUnits = false;
      showLocations = false;
    });

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final sku = skuController.text.trim();
    if (!RegExp(r'^\d+$').hasMatch(sku)) {
      _showError(tr('كود الصنف يجب أن يتكون من أرقام فقط'));
      return;
    }

    final quantity = _number(qtyController.text);
    final cost = _number(coastController.text);
    final price = _number(priceController.text);

    if (widget.isFromInvoice) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => InvoicePage(
            groupId: widget.groupId,
            isEditMode: widget.isEditMode,
            itemsSale: widget.invoiceType == 'شراء'
                ? widget.itemsSale
                : [
                    {
                      'id': sku,
                      'isInventoryItem': false,
                      'name': nameController.text.trim(),
                      'sku': sku,
                      'quantity': quantity,
                      'unit': unitController.text.trim(),
                      'location': locationController.text.trim(),
                      'notes': notesController.text.trim(),
                      'createdAt': FieldValue.serverTimestamp(),
                      'price': price,
                      'cost': cost,
                      'coast': cost,
                      'isInStore': false,
                      'imagesList': [],
                      'isNewlyAdded': true,
                      'isWeighted': isWeighted ?? false,
                    },
                    ...widget.itemsSale,
                  ],
            itemsPurchase: widget.invoiceType == 'شراء'
                ? <Map<dynamic, dynamic>>[
                    <dynamic, dynamic>{
                      'id': sku,
                      'isInventoryItem': false,
                      'name': nameController.text.trim(),
                      'sku': sku,
                      'quantity': quantity,
                      'unit': unitController.text.trim(),
                      'location': locationController.text.trim(),
                      'notes': notesController.text.trim(),
                      'createdAt': FieldValue.serverTimestamp(),
                      'price': price,
                      'cost': cost,
                      'coast': cost,
                      'isInStore': false,
                      'imagesList': [],
                      'isNewlyAdded': true,
                      'isWeighted': isWeighted ?? false,
                    },
                    ...widget.itemsPurchase.map<Map<dynamic, dynamic>>(
                      (item) => Map<dynamic, dynamic>.from(item as Map),
                    ),
                  ]
                : widget.itemsPurchase
                      .map<Map<dynamic, dynamic>>(
                        (item) => Map<dynamic, dynamic>.from(item as Map),
                      )
                      .toList(),
            isFormStore: false,
            name: widget.customerName,
            phone: widget.customerPhone,
            address: widget.customerAddress,
            customerId: widget.customerId,
            isFromConstCustomers: widget.isFromConstCustomers,
            isFromWorkSpace: widget.isFromWorkSpace,
            type: widget.invoiceType,
          ),
        ),
      );
      return;
    }

    setState(() => loading = true);
    try {
      final docRef = _itemsRef.doc(sku);
      final existingItem = await docRef.get();

      if (existingItem.exists) {
        if (mounted) setState(() => loading = false);
        _showError(tr('يوجد صنف آخر بنفس الكود، الرجاء استخدام كود مختلف'));
        return;
      }

      // Save the item and its opening movement atomically.
      final batch = FirebaseFirestore.instance.batch();
      batch.set(docRef, {
        'name': nameController.text.trim(),
        'sku': sku,
        'quantity': quantity,
        'unit': unitController.text.trim(),
        'location': locationController.text.trim(),
        'notes': notesController.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
        'price': price,
        'cost': cost, // [إصلاح P1-7] الحقل الرسمي للتكلفة
        'coast': cost, // توافق مع الحقل القديم
        'isInStore': false,
        'imagesList': [],
        'isNewlyAdded': false,
        'isWeighted': isWeighted ?? false,
      });

      final movementRef = docRef.collection('movements').doc();
      batch.set(movementRef, {
        'type': 'in',
        'qty': quantity,
        'unit': unitController.text.trim(),
        'note': notesController.text.trim(),
        'createdBy':
            FirebaseAuth.instance.currentUser?.displayName ?? tr('غير معروف'),
        'createdAt': FieldValue.serverTimestamp(),
        'price': price,
        'cost': cost, // [إصلاح P1-7] الحقل الرسمي للتكلفة
        'coast': cost, // توافق مع الحقل القديم
      });
      await batch.commit();

      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        _showError(tr('تعذر حفظ الصنف. تأكد من الاتصال وحاول مرة أخرى.'));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _showError(String message) {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.error,
      title: tr('خطأ'),
      desc: message,
      btnOkText: tr('حسنًا'),
      btnOkOnPress: () {},
    ).show();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  T? _getDynamicValue<T>(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (!data.containsKey(key) || data[key] == null) continue;
      final value = data[key];
      if (T == String) return value.toString() as T;
      if (T == double) return double.tryParse(value.toString()) as T?;
      if (T == int) return int.tryParse(value.toString()) as T?;
      if (value is T) return value;
    }
    return null;
  }

  Future<void> _scanCode() async {
    final scanResult = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const QrScanScreen()),
    );
    if (!mounted || scanResult == null) return;

    final raw = (scanResult['raw'] ?? '').toString().trim();
    if (raw.isEmpty) {
      _showError(tr('لم يتم قراءة أي بيانات'));
      return;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final name =
            _getDynamicValue<String>(decoded, [
              'name',
              'title',
              'product_name',
            ]) ??
            '';
        final barcode =
            _getDynamicValue<String>(decoded, [
              'barcode',
              'upc',
              'ean',
              'sku',
              'code',
            ]) ??
            '';
        final price =
            _getDynamicValue<double>(decoded, [
              'price',
              'unit_price',
              'item_price',
            ]) ??
            0.0;

        setState(() {
          if (name.isNotEmpty) nameController.text = name;
          if (barcode.isNotEmpty) skuController.text = barcode;
          // [إصلاح P1-7] سعر المسح الضوئي هو سعر البيع → حقل السعر فقط.
          // يُمنع تعبئة التكلفة من سعر البيع.
          if (price > 0) priceController.text = price.toString();
        });
        if (barcode.isNotEmpty)
          _applyProductByBarcode(barcode, showResult: true);
        return;
      }
    } catch (_) {
      // Raw value may be a barcode or plain text rather than JSON.
    }

    if (RegExp(r'^[0-9]+$').hasMatch(raw)) {
      setState(() => skuController.text = raw);
      _applyProductByBarcode(raw, showResult: true);
    } else if (raw.startsWith('http')) {
      _showSnack(
        tr('تمت قراءة رابط وليس باركود رقميًا؛ أدخل كود الصنف يدويًا'),
      );
    } else {
      setState(() => nameController.text = raw);
      _showSnack(tr('تم ملء الاسم من الكود؛ راجع البيانات قبل الحفظ'));
    }
  }

  Future<void> _showChoices({
    required String title,
    required List<String> values,
    required TextEditingController controller,
    required bool isUnit,
  }) async {
    final searchController = TextEditingController();
    final searchFocusNode = FocusNode();
    String query = '';
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void closeSheet([String? value]) {
              searchFocusNode.unfocus();
              Navigator.pop(sheetContext, value);
            }

            final filtered = values
                .where((e) => e.toLowerCase().contains(query.toLowerCase()))
                .toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * .72,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(26),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD8E0EC),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: closeSheet,
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TextField(
                          controller: searchController,
                          focusNode: searchFocusNode,
                          onChanged: (value) =>
                              setSheetState(() => query = value),
                          decoration: InputDecoration(
                            hintText: tr('بحث...'),
                            prefixIcon: const Icon(Icons.search_rounded),
                            filled: true,
                            fillColor: _canvas,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            ...filtered.map(
                              (value) => ListTile(
                                leading: Icon(
                                  isUnit
                                      ? Icons.straighten_rounded
                                      : Icons.location_on_outlined,
                                  color: _primary,
                                ),
                                title: Text(value),
                                trailing: controller.text == value
                                    ? const Icon(
                                        Icons.check_circle_rounded,
                                        color: _primary,
                                      )
                                    : null,
                                onTap: () => closeSheet(value),
                              ),
                            ),
                            if (query.trim().isNotEmpty &&
                                !values.contains(query.trim()))
                              ListTile(
                                leading: const Icon(
                                  Icons.add_circle_outline,
                                  color: _primary,
                                ),
                                title: Text(
                                  trParams('استخدام "{p1}"', {'p1': query}),
                                ),
                                subtitle: Text(tr('إضافة قيمة جديدة')),
                                onTap: () => closeSheet(query.trim()),
                              ),
                            if (filtered.isEmpty && query.trim().isEmpty)
                              Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(tr('لا توجد اختيارات محفوظة بعد')),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    searchController.dispose();
    searchFocusNode.dispose();

    if (!mounted || selected == null || selected.trim().isEmpty) return;
    setState(() {
      controller.text = selected.trim();
      if (isUnit) {
        showUnits = false;
        if (!units.contains(selected.trim())) units.add(selected.trim());
      } else {
        showLocations = false;
        if (!locations.contains(selected.trim()))
          locations.add(selected.trim());
      }
    });
  }

  InputDecoration _decoration(
    String label,
    IconData icon, {
    String? hint,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _primary, size: 21),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFFAFBFE),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      labelStyle: const TextStyle(color: Color(0xFF66758B), fontSize: 13),
      hintStyle: const TextStyle(color: Color(0xFF9AA7B8), fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE1E8F2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE1E8F2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE05252)),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboard = TextInputType.text,
    String? hint,
    String? Function(String?)? validator,
    bool selectAllOnce = false,
    Widget? suffix,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      validator: validator,
      onChanged: onChanged,
      textInputAction: TextInputAction.next,
      onTap: () {
        if (selectAllOnce && !_skuSelectedOnce) {
          _skuSelectedOnce = true;
          controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: controller.text.length,
          );
        }
      },
      decoration: _decoration(label, icon, hint: hint, suffix: suffix),
    );
  }

  Widget _section({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFEAF0F7)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0B19365C),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: _primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFF8290A4),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _gap([double height = 14]) => SizedBox(height: height);

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(primary: _primary),
        scaffoldBackgroundColor: _canvas,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          centerTitle: false,
        ),
      ),
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('إضافة صنف مخزني'),
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 3),
              Text(
                tr('أدخل بيانات الصنف لإضافته إلى المخزون'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.normal,
                  color: Color(0xFF8190A5),
                ),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsetsDirectional.only(end: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: IconButton(
                tooltip: tr('مسح باركود'),
                onPressed: loading ? null : _scanCode,
                icon: const Icon(Icons.qr_code_scanner_rounded),
              ),
            ),
          ],
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xFFEAF0F7)),
          ),
        ),
        body: Form(
          key: _formKey,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1459C7), Color(0xFF287CF0)],
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x251765D8),
                          blurRadius: 18,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Icon(
                            Icons.inventory_2_outlined,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('بيانات صنف جديد'),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                tr('املأ الحقول المطلوبة ثم احفظ البيانات'),
                                style: TextStyle(
                                  color: Color(0xFFDDEAFF),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: loading ? null : _scanCode,
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: .14,
                            ),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.document_scanner_outlined),
                        ),
                      ],
                    ),
                  ),
                  _section(
                    title: tr('بيانات الصنف'),
                    subtitle: tr('الاسم والكود والأسعار'),
                    icon: Icons.widgets_outlined,
                    children: [
                      _field(
                        controller: nameController,
                        label: tr('اسم الصنف'),
                        hint: tr('اكتب اسم الصنف هنا'),
                        icon: Icons.inventory_2_outlined,
                        validator: (v) => v == null || v.trim().isEmpty
                            ? tr('اسم الصنف مطلوب')
                            : null,
                      ),
                      _gap(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                              controller: skuController,
                              label: tr('كود الصنف (SKU)'),
                              hint: tr('أرقام فقط'),
                              icon: Icons.qr_code_2_rounded,
                              keyboard: TextInputType.number,
                              selectAllOnce: true,
                              onChanged: (value) {
                                if (!_isApplyingCatalogProduct &&
                                    value.trim().length >= 8) {
                                  _applyProductByBarcode(value);
                                }
                              },
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? tr('الكود مطلوب')
                                  : null,
                              suffix: generatingSku
                                  ? const Padding(
                                      padding: EdgeInsets.all(14),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            height: 56,
                            width: 54,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF2FF),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: IconButton(
                              tooltip: tr('توليد كود جديد'),
                              onPressed: (loading || generatingSku)
                                  ? null
                                  : _fillNextSku,
                              icon: const Icon(Icons.autorenew_rounded),
                              color: _primary,
                            ),
                          ),
                        ],
                      ),
                      _gap(),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              controller: coastController,
                              label: tr('التكلفة'),
                              hint: '0.00',
                              icon: Icons.payments_outlined,
                              keyboard: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return null;
                                if (_number(v) < 0)
                                  return tr('لا يمكن أن تكون سالبة');
                                if (double.tryParse(v.replaceAll(',', '.')) ==
                                    null) {
                                  return tr('أدخل رقمًا صحيحًا');
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _field(
                              controller: priceController,
                              label: tr('سعر البيع'),
                              hint: '0.00',
                              icon: Icons.sell_outlined,
                              keyboard: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return tr('السعر مطلوب');
                                }
                                if (double.tryParse(v.replaceAll(',', '.')) ==
                                    null) {
                                  return tr('أدخل رقمًا صحيحًا');
                                }
                                if (_number(v) < 0)
                                  return tr('لا يمكن أن يكون سالبًا');
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  _section(
                    title: tr('المخزون والموقع'),
                    subtitle: tr('الكمية ووحدة القياس ومكان التخزين'),
                    icon: Icons.warehouse_outlined,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _canvas,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE5ECF5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.scale_outlined, color: _primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('صنف يباع بالوزن'),
                                    style: TextStyle(
                                      color: _ink,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    tr('لتحديد طبيعة الصنف عند قراءة الباركود'),
                                    style: TextStyle(
                                      color: Color(0xFF8290A4),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: isWeighted ?? false,
                              activeColor: _primary,
                              onChanged: (value) =>
                                  setState(() => isWeighted = value),
                            ),
                          ],
                        ),
                      ),
                      _gap(),
                      _field(
                        controller: qtyController,
                        label: tr('الكمية الافتتاحية'),
                        hint: tr('أدخل الكمية'),
                        icon: Icons.numbers_rounded,
                        keyboard: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return tr('الكمية مطلوبة');
                          }
                          if (double.tryParse(v.replaceAll(',', '.')) == null) {
                            return tr('أدخل كمية رقمية صحيحة');
                          }
                          if (_number(v) < 0)
                            return tr('الكمية لا يمكن أن تكون سالبة');
                          return null;
                        },
                      ),
                      _gap(),
                      _field(
                        controller: unitController,
                        label: tr('وحدة القياس'),
                        hint: tr('عدد، قطعة، كيلو، متر...'),
                        icon: Icons.straighten_rounded,
                        validator: (v) => v == null || v.trim().isEmpty
                            ? tr('وحدة القياس مطلوبة')
                            : null,
                        suffix: IconButton(
                          tooltip: tr('اختيار وحدة'),
                          onPressed: () => _showChoices(
                            title: tr('اختيار وحدة القياس'),
                            values: units,
                            controller: unitController,
                            isUnit: true,
                          ),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                      ),
                      _gap(),
                      _field(
                        controller: locationController,
                        label: tr('الموقع / المخزن'),
                        hint: tr('المستودع الرئيسي'),
                        icon: Icons.location_on_outlined,
                        validator: (v) => v == null || v.trim().isEmpty
                            ? tr('الموقع مطلوب')
                            : null,
                        suffix: IconButton(
                          tooltip: tr('اختيار موقع'),
                          onPressed: () => _showChoices(
                            title: tr('اختيار الموقع'),
                            values: locations,
                            controller: locationController,
                            isUnit: false,
                          ),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                      ),
                    ],
                  ),
                  _section(
                    title: tr('ملاحظات إضافية'),
                    subtitle: tr('أي تفاصيل تحتاج الرجوع إليها لاحقًا'),
                    icon: Icons.notes_rounded,
                    children: [
                      TextFormField(
                        controller: notesController,
                        minLines: 3,
                        maxLines: 5,
                        maxLength: 500,
                        decoration: _decoration(
                          tr('ملاحظات'),
                          Icons.edit_note_rounded,
                          hint: tr('اكتب ملاحظات عن الصنف أو التخزين...'),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 58,
                    child: ElevatedButton(
                      onPressed: loading ? null : saveItem,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        foregroundColor: Colors.white,
                        elevation: 3,
                        disabledBackgroundColor: const Color(0xFF9CB9E8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(17),
                        ),
                      ),
                      child: loading
                          ? const SizedBox(
                              width: 23,
                              height: 23,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.save_rounded),
                                const SizedBox(width: 10),
                                Text(
                                  widget.isFromInvoice
                                      ? tr('إضافة الصنف للفاتورة')
                                      : tr('حفظ الصنف'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      tr('Servexia • إدارة مخزونك بسهولة'),
                      style: TextStyle(color: Color(0xFF98A5B7), fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  late final MobileScannerController controller;
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool isProcessing = false;

  @override
  void initState() {
    super.initState();
    controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (isProcessing || !mounted) return;
    final barcode = capture.barcodes.isNotEmpty ? capture.barcodes.first : null;
    final rawValue = barcode?.rawValue?.trim();
    if (rawValue == null || rawValue.isEmpty) return;

    isProcessing = true;
    try {
      await controller.stop();
      try {
        await _audioPlayer.play(AssetSource('sounds/beep.mp3'));
      } catch (audioError) {
        // صوت التأكيد اختياري؛ لا ينبغي أن يمنع إرجاع نتيجة المسح.
        debugPrint('تعذر تشغيل صوت المسح: $audioError');
      }
      if (!mounted) return;
      Navigator.pop(context, {'raw': rawValue, 'format': barcode?.format.name});
    } catch (e) {
      debugPrint('خطأ أثناء قراءة الكود: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('حدث خطأ أثناء قراءة الكود'))),
        );
      }
      isProcessing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(tr('مسح باركود / QR')),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: controller,
            builder: (context, state, child) {
              return IconButton(
                tooltip: tr('تشغيل / إيقاف الفلاش'),
                onPressed: () => controller.toggleTorch(),
                icon: Icon(
                  state.torchState == TorchState.on
                      ? Icons.flash_on_rounded
                      : Icons.flash_off_rounded,
                ),
              );
            },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: controller, onDetect: _onDetect),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 36,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                tr('وجّه الكاميرا نحو باركود أو QR الخاص بالصنف'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
