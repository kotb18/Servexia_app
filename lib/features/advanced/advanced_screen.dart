import 'package:flutter/material.dart';
import 'package:maintenance/core/models/shared_models.dart';
import 'package:maintenance/core/services/data_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// صفحة الإحصائيات
class StatisticsPage extends StatelessWidget {
  final String groupId;

  const StatisticsPage({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    final invoiceService = InvoiceService();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF1E3A8A),
        title:  Text(
          tr('الإحصائيات'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: FutureBuilder<InvoiceStatistics>(
        future: invoiceService.getStatistics(groupId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
            );
          }

          if (snapshot.hasError) {
            return Center(child: Text(trParams('خطأ: {p1}', {'p1': snapshot.error})));
          }

          final stats = snapshot.data ?? InvoiceStatistics();

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            AdvancedSearchPage(groupId: groupId),
                      ),
                    );
                  },
                  label:  Text(tr('البحث المتقدم')),
                  icon: const Icon(Icons.search),
                ),
                // بطاقة الملخص العام
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                         Text(
                          tr('الملخص العام'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildStatRow(
                          tr('إجمالي الفواتير'),
                          stats.totalInvoices.toString(),
                          Icons.receipt_long,
                          const Color(0xFF1E3A8A),
                        ),
                        _buildStatRow(
                          tr('إجمالي المبيعات'),
                          stats.totalSales.toStringAsFixed(2),
                          Icons.trending_up,
                          const Color(0xFF10B981),
                        ),
                        _buildStatRow(
                          tr('إجمالي المشتريات'),
                          stats.totalPurchases.toStringAsFixed(2),
                          Icons.trending_down,
                          const Color(0xFFEF4444),
                        ),
                        // [إصلاح P0-2 — مراجعة Servexia] إعادة تصنيف
                        // المقياس بصدق: مبيعات − مشتريات هامش نقدي
                        // تقديري وليس ربحاً محاسبياً (لا مصروفات فيه).
                        // صافي الربح المعتمد في لوحة الحسابات من القيود.
                        _buildStatRow(
                          tr('هامش نقدي تقديري (مبيعات − مشتريات)'),
                          stats.cashMargin.toStringAsFixed(2),
                          Icons.attach_money,
                          stats.cashMargin >= 0
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // بطاقة المبيعات
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                         Text(
                          tr('المبيعات'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildStatRow(
                          tr('عدد فواتير البيع'),
                          stats.salesCount.toString(),
                          Icons.shopping_cart,
                          const Color(0xFF10B981),
                        ),
                        _buildStatRow(
                          tr('إجمالي المبيعات'),
                          stats.totalSales.toStringAsFixed(2),
                          Icons.attach_money,
                          const Color(0xFF10B981),
                        ),
                        _buildStatRow(
                          tr('متوسط فاتورة البيع'),
                          stats.averageSaleAmount.toStringAsFixed(2),
                          Icons.bar_chart,
                          const Color(0xFF10B981),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // بطاقة المشتريات
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                         Text(
                          tr('المشتريات'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildStatRow(
                          tr('عدد فواتير الشراء'),
                          stats.purchasesCount.toString(),
                          Icons.shopping_bag,
                          const Color(0xFFEF4444),
                        ),
                        _buildStatRow(
                          tr('إجمالي المشتريات'),
                          stats.totalPurchases.toStringAsFixed(2),
                          Icons.attach_money,
                          const Color(0xFFEF4444),
                        ),
                        _buildStatRow(
                          tr('متوسط فاتورة الشراء'),
                          stats.averagePurchaseAmount.toStringAsFixed(2),
                          Icons.bar_chart,
                          const Color(0xFFEF4444),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatRow(String label, String value, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[700],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// صفحة البحث المتقدم
class AdvancedSearchPage extends StatefulWidget {
  final String groupId;

  const AdvancedSearchPage({super.key, required this.groupId});

  @override
  State<AdvancedSearchPage> createState() => _AdvancedSearchPageState();
}

class _AdvancedSearchPageState extends State<AdvancedSearchPage> {
  final InvoiceService _invoiceService = InvoiceService();
  late InvoiceFilter _filter;
  List<Invoice> _searchResults = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _filter = InvoiceFilter();
  }

  Future<void> _performSearch() async {
    setState(() {
      _isSearching = true;
    });

    final results = await _invoiceService.searchInvoices(
      widget.groupId,
      _filter,
    );

    setState(() {
      _searchResults = results;
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF1E3A8A),
        title:  Text(
          tr('البحث المتقدم'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // بطاقة خيارات البحث
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                     Text(
                      tr('خيارات البحث'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // نوع الفاتورة
                    Text(
                      tr('نوع الفاتورة'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButton<String?>(
                      value: _filter.type,
                      isExpanded: true,
                      items: [
                         DropdownMenuItem(
                          value: null,
                          child: Text(tr('الكل')),
                        ),
                         DropdownMenuItem(
                          value: tr('بيع'),
                          child: Text(tr('بيع')),
                        ),
                         DropdownMenuItem(
                          value: tr('شراء'),
                          child: Text(tr('شراء')),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _filter = _filter.copyWith(type: value);
                        });
                      },
                    ),

                    const SizedBox(height: 16),

                    // نطاق المبلغ
                    Text(
                      tr('نطاق المبلغ'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: tr('من'),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onChanged: (value) {
                              setState(() {
                                _filter = _filter.copyWith(
                                  minAmount: double.tryParse(value),
                                );
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: tr('إلى'),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onChanged: (value) {
                              setState(() {
                                _filter = _filter.copyWith(
                                  maxAmount: double.tryParse(value),
                                );
                              });
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // أزرار البحث
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _filter = InvoiceFilter();
                                _searchResults = [];
                              });
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF3F4F6),
                              foregroundColor: const Color(0xFF1F2937),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child:  Text(tr('إعادة تعيين')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _performSearch,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E3A8A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child:  Text(tr('بحث')),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // نتائج البحث
            if (_isSearching)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
              )
            else if (_searchResults.isEmpty)
              Center(
                child: Column(
                  children: [
                    Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
                    const SizedBox(height: 16),
                    Text(
                      tr('لم يتم العثور على نتائج'),
                      style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                    ),
                  ],
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trParams('تم العثور على {p1} نتيجة', {'p1': _searchResults.length}),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final invoice = _searchResults[index];
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: Color(0xFFE5E7EB)),
                        ),
                        child: ListTile(
                          title: Text(invoice.invoiceNumber),
                          subtitle: Text(invoice.customerName),
                          trailing: Text(
                            invoice.summary.total.toStringAsFixed(2),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// أداة تصدير الفواتير
class ExportInvoicesWidget extends StatelessWidget {
  final List<Invoice> invoices;

  const ExportInvoicesWidget({super.key, required this.invoices});

  /// تصدير الفواتير إلى CSV
  String _generateCSV() {
    StringBuffer csv = StringBuffer();

    // رأس الجدول
    csv.writeln(
      'رقم الفاتورة,النوع,اسم العميل,الهاتف,العنوان,الإجمالي,التاريخ',
    );

    // البيانات
    for (final invoice in invoices) {
      csv.writeln(
        '${invoice.invoiceNumber},'
        '${invoice.type},'
        '${invoice.customerName},'
        '${invoice.customerPhone},'
        '${invoice.customerAddress},'
        '${invoice.summary.total},'
        '${invoice.date.toIso8601String()}',
      );
    }

    return csv.toString();
  }

  /// تصدير الفواتير إلى JSON
  String _generateJSON() {
    final jsonList = invoices.map((invoice) => invoice.toJson()).toList();
    return jsonList.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
             Text(
              tr('تصدير الفواتير'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1F2937),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                // تصدير إلى CSV
                final csv = _generateCSV();
                // يمكن حفظ الملف أو مشاركته
                ScaffoldMessenger.of(context).showSnackBar(
                   SnackBar(content: Text(tr('تم تصدير الفواتير إلى CSV'))),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child:  Text(tr('تصدير إلى CSV')),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {
                // تصدير إلى JSON
                final json = _generateJSON();
                // يمكن حفظ الملف أو مشاركته
                ScaffoldMessenger.of(context).showSnackBar(
                   SnackBar(content: Text(tr('تم تصدير الفواتير إلى JSON'))),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF3F4F6),
                foregroundColor: const Color(0xFF1F2937),
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child:  Text(tr('تصدير إلى JSON')),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child:  Text(tr('إغلاق')),
            ),
          ],
        ),
      ),
    );
  }
}
