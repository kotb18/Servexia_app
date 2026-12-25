import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:maintenance/features/accounts/accounts_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// صفحة أرصدة جهات التعامل (العملاء / الموردين) محسوبة من الفواتير.
///
/// تبويبان:
/// - العملاء (لنا): من عليهم مستحقات للمنشأة.
/// - الموردون (علينا): من لهم مستحقات على المنشأة.
class BalancesPage extends StatefulWidget {
  /// الأرقام المحسوبة مسبقاً من لوحة الحسابات
  final BranchAccounts accounts;

  /// التبويب الافتراضي: true = العملاء، false = الموردون
  final bool showCustomers;

  /// عنوان النطاق (اسم الفرع أو «كل الفروع»)
  final String scopeTitle;

  /// [إصلاح M6] معرف المجموعة لحساب مطابقة الأستاذ — فارغ = لا مطابقة
  /// (للعرض الموحد متعدد الفروع حيث لا أستاذ واحد)
  final String groupIdForReconciliation;

  const BalancesPage({
    super.key,
    required this.accounts,
    this.showCustomers = true,
    this.scopeTitle = '',
    this.groupIdForReconciliation = '',
  });

  @override
  State<BalancesPage> createState() => _BalancesPageState();
}

class _BalancesPageState extends State<BalancesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // [إصلاح M6] مطابقة الأستاذ: يُحسب عند فتح الصفحة (مرة واحدة)
  Future<List<LedgerReconciliationRow>>? _reconciliationFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.showCustomers ? 0 : 1,
    );
    if (widget.groupIdForReconciliation.isNotEmpty) {
      final service = AccountsService();
      _reconciliationFuture =
          service.reconcilePartiesWithLedger(
        widget.groupIdForReconciliation,
        widget.accounts,
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<PartyBalance> _filter(List<PartyBalance> list) {
    if (_searchQuery.isEmpty) return list;
    final q = _searchQuery.toLowerCase();
    return list
        .where(
          (b) =>
              b.name.toLowerCase().contains(q) ||
              b.phone.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.accounts;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF1E3A8A),
        title: Text(
          tr('الأرصدة والمستحقات'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          tabs: [
            Tab(
              icon: const Icon(Icons.people_outline, size: 18),
              text: trParams('العملاء (لنا) — {p1}', {
                'p1': a.totalCustomersDebt.toStringAsFixed(2),
              }),
            ),
            Tab(
              icon: const Icon(Icons.local_shipping_outlined, size: 18),
              text: trParams('الموردون (علينا) — {p1}', {
                'p1': a.totalSuppliersDebt.toStringAsFixed(2),
              }),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // شريط البحث
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: tr('ابحث بالاسم أو الهاتف'),
                hintStyle: TextStyle(color: Colors.grey[400]),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF1E3A8A)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),

          // عنوان النطاق
          if (widget.scopeTitle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.storefront_outlined,
                    size: 16,
                    color: Color(0xFF1E3A8A),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      trParams('النطاق: {p1}', {'p1': widget.scopeTitle}),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // [إصلاح M6] بطاقة مطابقة الأستاذ — تطابق رصيد الحساب الرقابي
          // في الدفاتر مع المجموع المحسوب من الفواتير
          if (widget.groupIdForReconciliation.isNotEmpty)
            _buildReconciliationCard(),

          // القوائم
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildList(_filter(a.customerBalances), true),
                _buildList(_filter(a.supplierBalances), false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<PartyBalance> balances, bool isCustomer) {
    if (balances.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCustomer ? Icons.people_outline : Icons.local_shipping_outlined,
              size: 64,
              color: Colors.grey[300],
            ),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isNotEmpty
                  ? tr('لم يتم العثور على نتائج')
                  : tr('لا توجد بيانات'),
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: balances.length,
      itemBuilder: (context, index) {
        final b = balances[index];
        return _buildBalanceCard(b, isCustomer);
      },
    );
  }

  Widget _buildBalanceCard(PartyBalance b, bool isCustomer) {
    final mainColor = isCustomer ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final fullyPaid = b.remaining <= 0.009;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            // الصف الأول: الاسم والهاتف والمتبقي
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: mainColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isCustomer ? Icons.person : Icons.storefront,
                    size: 18,
                    color: mainColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      if (b.phone.isNotEmpty)
                        Text(
                          b.phone,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      tr('المتبقي'),
                      style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                    ),
                    Text(
                      b.remaining.toStringAsFixed(2),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: fullyPaid ? const Color(0xFF10B981) : mainColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            // الصف الثاني: الأرقام التفصيلية
            Row(
              children: [
                Expanded(
                  child: _miniStat(
                    label: tr('عدد الفواتير'),
                    value: b.invoicesCount.toString(),
                  ),
                ),
                Expanded(
                  child: _miniStat(
                    label: tr('إجمالي التعاملات'),
                    value: b.totalDealt.toStringAsFixed(2),
                  ),
                ),
                Expanded(
                  child: _miniStat(
                    label: tr('المحصل'),
                    value: b.collected.toStringAsFixed(2),
                  ),
                ),
              ],
            ),
            // شارة المتأخر
            if (b.overdue > 0) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 14,
                      color: Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      trParams('متأخر: {p1}', {
                        'p1': b.overdue.toStringAsFixed(2),
                      }),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // شارة سداد كامل
            if (fullyPaid) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    size: 14,
                    color: Color(0xFF10B981),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tr('سداد كامل'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _miniStat({required String label, required String value}) {
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, color: Colors.grey[500]),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2937),
          ),
        ),
      ],
    );
  }

  // ================================================================
  // [إصلاح M6 — تقرير المراجعة الثالثة] بطاقة مطابقة الأستاذ:
  // الرصيد في الحساب الرقابي (1103/2101) من دفتر الأستاذ مقابل
  // المجموع المحسوب من الفواتير — الفرق الجوهري يستوجب المراجعة
  // (سندات عامة غير مرتبطة بفاتورة مثلاً).
  // ================================================================
  Widget _buildReconciliationCard() {
    final fmt = NumberFormat('#,##0.00', 'en_US');
    return FutureBuilder<List<LedgerReconciliationRow>>(
      future: _reconciliationFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final rows = snap.data ?? const <LedgerReconciliationRow>[];
        if (rows.isEmpty) return const SizedBox.shrink();
        final hasDiff = rows.any((r) => r.hasMaterialDifference);

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: hasDiff ? const Color(0xFFFFFBEB) : const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasDiff
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFF10B981),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    hasDiff
                        ? Icons.warning_amber_rounded
                        : Icons.verified_rounded,
                    size: 16,
                    color: hasDiff
                        ? const Color(0xFFB45309)
                        : const Color(0xFF047857),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tr('مطابقة الأستاذ (الفواتير ↔ الدفاتر)'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: hasDiff
                          ? const Color(0xFF92400E)
                          : const Color(0xFF065F46),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...rows.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Text(
                          r.label,
                          style: const TextStyle(fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          '${tr('الدفاتر')}: ${fmt.format(r.ledgerBalance)}',
                          style: const TextStyle(fontSize: 10.5),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          '${tr('الفواتير')}: ${fmt.format(r.invoicesBalance)}',
                          style: const TextStyle(fontSize: 10.5),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          '${tr('الفرق')}: ${fmt.format(r.difference)}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: r.hasMaterialDifference
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (hasDiff) ...[
                const SizedBox(height: 6),
                Text(
                  tr(
                      'هناك فرق يستوجب المراجعة — راجع السندات العامة غير المرتبطة بفواتير'),
                  style: const TextStyle(
                      fontSize: 10, color: Color(0xFF92400E)),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
