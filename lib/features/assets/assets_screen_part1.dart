// [L2 — تقرير المراجعة الشاملة] جزء من مكتبة assets_screen.dart — نفس المكتبة (part of) بلا أي تغيير سلوكي.
// المحتوى منقول حرفياً من الملف الأصلي.
part of 'assets_screen.dart';

/// 🗑️ حذف جميع الأعمال
Future<void> deleteAllWorks(String groupId, String assetId) async {
  final worksRef = FirebaseFirestore.instance
      .collection('assets')
      .doc(groupId)
      .collection('items')
      .doc(assetId)
      .collection('works');

  final snapshot = await worksRef.get();

  for (final doc in snapshot.docs) {
    // حذف قيد الصيانة المحاسبي المرتبط بالعمل قبل حذف العمل نفسه
    await AccountingService.deleteMaintenanceEntry(groupId, doc.id);
    await doc.reference.delete();
  }
}

/// شاشة عرض الأصول فقط.
///
/// مسار البيانات:
/// assets/{groupId}/items
/// مع تصفية العناصر حسب الحقل site = siteName.
class ViewAssets extends StatelessWidget {
  const ViewAssets({super.key, required this.siteName, required this.groupId});

  final String groupId;
  final String siteName;

  CollectionReference<Map<String, dynamic>> get _itemsRef => FirebaseFirestore
      .instance
      .collection('assets')
      .doc(groupId)
      .collection('items');

  Query<Map<String, dynamic>> get _siteQuery =>
      _itemsRef.where('site', isEqualTo: siteName);

  String _text(
    Map<String, dynamic> data,
    String key, {
    String fallback = 'غير محدد',
  }) {
    final value = data[key];
    if (value == null || value.toString().trim().isEmpty) return fallback;
    if (key == 'status') {
      switch (value.toString()) {
        case 'active':
          return tr('نشط');
        case 'inactive':
          return tr('غير نشط');
        case 'maintenance':
          return tr('تحت الصيانة');
        default:
          return fallback;
      }
    }
    return value.toString();
  }

  /// ترتيب الأصول بعد جلبها من Firestore:
  /// 1) تجميع الأصول التي في نفس المكان معًا.
  /// 2) ترتيب اسم الأصل داخل المكان.
  /// 3) عند تشابه اسم الأصل، ترتيب الرقم من الأصغر إلى الأكبر.
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _sortAssets(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final sortedDocs = docs.toList();

    String textValue(Map<String, dynamic> data, String key) {
      final value = data[key];
      return value?.toString().trim().toLowerCase() ?? '';
    }

    int? numericAssetNumber(dynamic value) {
      if (value is num) return value.toInt();
      final text = value?.toString().trim() ?? '';
      if (text.isEmpty) return null;

      final directNumber = int.tryParse(text);
      if (directNumber != null) return directNumber;

      // يدعم أرقامًا مثل: AST-002 أو أصل 12.
      final match = RegExp(r'\d+').firstMatch(text);
      return match == null ? null : int.tryParse(match.group(0)!);
    }

    sortedDocs.sort((a, b) {
      final aData = a.data();
      final bData = b.data();

      // المكان أولًا حتى تكون كل أصول المكان الواحد متجاورة.
      final locationCompare = textValue(
        aData,
        'location',
      ).compareTo(textValue(bData, 'location'));
      if (locationCompare != 0) return locationCompare;

      // ثم اسم الأصل لتجميع الأصول ذات الاسم المتشابه.
      final nameCompare = textValue(
        aData,
        'name',
      ).compareTo(textValue(bData, 'name'));
      if (nameCompare != 0) return nameCompare;

      // ثم الرقم تصاعديًا كرقم وليس كنص: 2 قبل 10.
      final aNumber = numericAssetNumber(aData['number']);
      final bNumber = numericAssetNumber(bData['number']);
      if (aNumber != null && bNumber != null && aNumber != bNumber) {
        return aNumber.compareTo(bNumber);
      }
      if (aNumber != null && bNumber == null) return -1;
      if (aNumber == null && bNumber != null) return 1;

      // ترتيب ثابت عند تساوي كل الحقول السابقة.
      return a.id.compareTo(b.id);
    });

    return sortedDocs;
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _loadAssets() async {
    final snapshot = await _siteQuery.get();
    return _sortAssets(snapshot.docs);
  }

  Future<void> _makePdf(BuildContext context, {required bool share}) async {
    try {
      final docs = await _loadAssets();
      if (docs.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
             SnackBar(content: Text(tr('لا توجد أصول لإنشاء ملف PDF'))),
          );
        }
        return;
      }

      // الخط الافتراضي في package:pdf لا يحتوي على الحروف العربية.
      // أضف ملفات Cairo إلى assets/fonts في المشروع كما هو موضح في الرد.
      final arabicRegular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
      );
      final arabicBold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/ElMessiri-Bold.ttf'),
      );
      final pdf = pw.Document();
      final rows = docs.map((doc) {
        final data = doc.data();
        return [
          _text(data, 'status'),
          _text(data, 'model'),
          _text(data, 'location'),
          _text(data, 'number', fallback: tr('بدون رقم')),
          _text(data, 'name', fallback: tr('بدون اسم')),
        ];
      }).toList();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: arabicRegular, bold: arabicBold),
          build: (_) => [
            pw.Header(level: 0, child: pw.Text(trParams('تقرير أصول الموقع: {p1}', {'p1': siteName}))),
            pw.SizedBox(height: 12),
            pw.Text(trParams('عدد الأصول: {p1}', {'p1': docs.length})),
            pw.SizedBox(height: 16),
            pw.Table.fromTextArray(
              headers:  [
                tr('الحالة'),
                tr('الموديل'),
                tr('المكان'),
                tr('الرقم'),
                tr('اسم الأصل'),
              ],
              data: rows,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.blue100,
              ),
              cellAlignment: pw.Alignment.centerRight,
              cellPadding: const pw.EdgeInsets.all(6),
              border: pw.TableBorder.all(color: PdfColors.grey400),
            ),
          ],
        ),
      );

      final bytes = await pdf.save();
      if (share) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'assets_${siteName.replaceAll(RegExp(r'\s+'), '_')}.pdf',
        );
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trParams('تعذر إنشاء ملف PDF: {p1}', {'p1': error})),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  bool _matchesSearch(Map<String, dynamic> data, String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return true;

    const searchableFields = [
      'name',
      'number',
      'location',
      'type',
      'status',
      'serialNumber',
      'model',
      'manufacturer',
    ];

    return searchableFields.any((field) {
      final value = data[field]?.toString().toLowerCase() ?? '';
      return value.contains(normalizedQuery);
    });
  }

  Widget _buildSearchableBody() {
    var searchText = '';
    final searchController = TextEditingController();

    return StatefulBuilder(
      builder: (context, setLocalState) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: searchController,
                //  textDirection: TextDirection.RTL,
                onChanged: (value) {
                  setLocalState(() => searchText = value);
                },
                decoration: InputDecoration(
                  hintText: tr('ابحث باسم الأصل أو الرقم أو المكان...'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchText.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr('مسح البحث'),
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            searchController.clear();
                            setLocalState(() => searchText = '');
                          },
                        ),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFF1E88E5),
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _siteQuery.snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _MessageState(
                      icon: Icons.error_outline,
                      title: tr('تعذر تحميل الأصول'),
                      subtitle: snapshot.error.toString(),
                      action: ElevatedButton.icon(
                        onPressed: () => (context as Element).markNeedsBuild(),
                        icon: const Icon(Icons.refresh),
                        label:  Text(tr('إعادة المحاولة')),
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final sortedDocs = _sortAssets(
                    snapshot.data?.docs ?? const [],
                  );
                  final docs = sortedDocs
                      .where((doc) => _matchesSearch(doc.data(), searchText))
                      .toList();

                  if (docs.isEmpty) {
                    return _MessageState(
                      icon: searchText.trim().isEmpty
                          ? Icons.inventory_2_outlined
                          : Icons.search_off,
                      title: searchText.trim().isEmpty
                          ? tr('لا توجد أصول')
                          : tr('لا توجد نتائج مطابقة'),
                      subtitle: searchText.trim().isEmpty
                          ? trParams('لا توجد أصول مسجلة في موقع {p1}', {'p1': siteName})
                          : tr('جرّب البحث باسم أو رقم أصل آخر'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                    itemCount: docs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _AssetCard(
                      data: docs[index].data(),
                      documentId: docs[index].id,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(trParams('أصول {p1}', {'p1': siteName})),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E88E5),
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: tr('رجوع'),
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            tooltip: tr('تحديث'),
            icon: const Icon(Icons.refresh),
            onPressed: () => (context as Element).markNeedsBuild(),
          ),
        ],
      ),
      body: _buildSearchableBody(),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: FloatingActionButton.extended(
                  heroTag: 'previewAssetsPdf',
                  onPressed: () => _makePdf(context, share: false),
                  backgroundColor: const Color(0xFF1E88E5),
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.picture_as_pdf),
                  label:  Text(tr('معاينة PDF')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FloatingActionButton.extended(
                  heroTag: 'shareAssetsPdf',
                  onPressed: () => _makePdf(context, share: true),
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.share),
                  label:  Text(tr('مشاركة PDF')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssetCard extends StatelessWidget {
  const _AssetCard({required this.data, required this.documentId});

  final Map<String, dynamic> data;
  final String documentId;

  String _value(String key, {String fallback = 'غير محدد'}) {
    final value = data[key];
    if (value == null || value.toString().trim().isEmpty) return fallback;
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final name = _value('name', fallback: tr('أصل بدون اسم'));
    final number = _value('number', fallback: tr('بدون رقم'));
    final location = _value('location');
    //  final type = _value('type');
    final status = _value('status');
    // final serialNumber = _value('serialNumber');
    final model = _value('model');
    final manufacturer = _value('manufacturer');

    return InkWell(
      onTap: () {
        Navigator.pop(context, {
          'site': data['site'] ?? '',
          'location': data['location'] ?? '',
          'name': name,
          'id': documentId,
        });
      },
      child: Card(
        elevation: 2,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E88E5).withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.precision_manufacturing_outlined,
                      color: Color(0xFF1E88E5),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          trParams('رقم الأصل: {p1}', {'p1': number}),
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                  if (data['status'] != null)
                    _StatusChip(
                      status: status == 'active'
                          ? tr('نشط')
                          : status == 'inactive'
                          ? tr('غير نشط')
                          : tr('تحت الصيانة'),
                    ),
                ],
              ),
              const Divider(height: 24),
              _InfoRow(
                icon: Icons.place_outlined,
                label: tr('المكان'),
                value: location,
              ),
              /*  _InfoRow(
                icon: Icons.category_outlined,
                label: tr('النوع'),
                value: type,
              ),
                _InfoRow(
                icon: Icons.confirmation_number_outlined,
                label: tr('الرقم التسلسلي'),
                value: serialNumber,
              ), */
              _InfoRow(
                icon: Icons.settings_outlined,
                label: tr('الموديل'),
                value: model,
              ),
              _InfoRow(
                icon: Icons.business_outlined,
                label: tr('الشركة المصنعة'),
                value: manufacturer,
              ),
              const SizedBox(height: 8),
              Text(
                trParams('معرّف المستند: {p1}', {'p1': documentId}),
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
          Expanded(child: Text(value, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(status),
      labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      backgroundColor: status == 'نشط'
          ? const Color.fromARGB(255, 122, 238, 132)
          : status == 'غير نشط'
          ? const Color.fromARGB(255, 243, 97, 97)
          : const Color.fromARGB(255, 201, 173, 61),
      side: BorderSide(color: Colors.green.shade200),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
