import 'package:flutter/material.dart';
import 'package:maintenance/features/accounts/accounts_service.dart';
import 'package:maintenance/features/accounts/balances_page.dart';
import 'package:maintenance/features/advanced/advanced_screen.dart';
import 'package:maintenance/features/invoices/customers_suppliers_screen.dart';
import 'package:maintenance/features/invoices/my_invoices_screen.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// لوحة الحسابات الرئيسية — يفتحها زر «الحسابات» في مساحة العمل.
///
/// تعرض صورة مالية مترابطة للفرع الحالي أو لكل الفروع المملوكة
/// للمستخدم: صافي المبيعات والمشتريات، الربح المقدر، التدفق النقدي،
/// وأرصدة العملاء والموردين، مع مقارنة الفروع.
class AccountsDashboardPage extends StatefulWidget {
  final String groupId;
  final String branchName;

  const AccountsDashboardPage({
    super.key,
    required this.groupId,
    this.branchName = '',
  });

  @override
  State<AccountsDashboardPage> createState() => _AccountsDashboardPageState();
}

class _AccountsDashboardPageState extends State<AccountsDashboardPage> {
  final AccountsService _service = AccountsService();

  OwnerAccounts? _ownerAccounts;
  bool _loading = true;
  String? _error;
  bool _showAllBranches = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getOwnerAccounts(
        widget.groupId,
        currentBranchName: widget.branchName,
      );
      if (!mounted) return;
      setState(() {
        _ownerAccounts = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// الأرقام المعروضة حسب نطاق العرض (الفرع الحالي أو الكل)
  BranchAccounts get _view {
    final owner = _ownerAccounts!;
    return _showAllBranches ? owner.combined : owner.current;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF1E3A8A),
        title: Text(
          tr('الحسابات'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: tr('تحديث'),
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _load,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Color(0xFF1E3A8A)),
            const SizedBox(height: 16),
            Text(
              tr('جاري تحميل الحسابات…'),
              style: TextStyle(color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    if (_error != null || _ownerAccounts == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
            const SizedBox(height: 16),
            Text(
              tr('تعذر تحميل الحسابات'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: Text(tr('إعادة المحاولة')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    final owner = _ownerAccounts!;
    final view = _view;

    return RefreshIndicator(
      color: const Color(0xFF1E3A8A),
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // ── نطاق العرض: هذا الفرع / كل فروعي ──
          if (owner.hasMultipleBranches) ...[
            _buildScopeSelector(owner),
            const SizedBox(height: 16),
          ] else if (widget.branchName.isNotEmpty) ...[
            _buildBranchLabel(),
            const SizedBox(height: 16),
          ],

          // ── الملخص المالي ──
          _buildSummaryCard(view),
          const SizedBox(height: 16),

          // ── التدفق النقدي ──
          _buildCashFlowCard(view),
          const SizedBox(height: 16),

          // ── الأرصدة والمستحقات ──
          _buildBalancesCard(view),
          const SizedBox(height: 16),

          // ── مقارنة الفروع ──
          if (_showAllBranches && owner.hasMultipleBranches) ...[
            _buildBranchesComparison(owner),
            const SizedBox(height: 16),
          ],

          // ── إجراءات سريعة ──
          _buildQuickActions(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// شريط اختيار نطاق العرض
  Widget _buildScopeSelector(OwnerAccounts owner) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildScopeChip(
              label: tr('هذا الفرع'),
              selected: !_showAllBranches,
              onTap: () => setState(() => _showAllBranches = false),
            ),
          ),
          Expanded(
            child: _buildScopeChip(
              label: trParams('كل فروعي ({p1})', {
                'p1': owner.branches.length.toString(),
              }),
              selected: _showAllBranches,
              onTap: () => setState(() => _showAllBranches = true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1E3A8A) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFF1E3A8A),
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  /// اسم الفرع الحالي
  Widget _buildBranchLabel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E3A8A).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF1E3A8A).withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.storefront_outlined,
            color: Color(0xFF1E3A8A),
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.branchName,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E3A8A),
              ),
            ),
          ),
          Text(
            tr('بيانات مالية لهذا الفرع فقط'),
            style: TextStyle(fontSize: 11, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  /// بطاقة الملخص المالي
  Widget _buildSummaryCard(BranchAccounts a) {
    // [إصلاح P0-2 — مراجعة Servexia] صافي الربح المعتمد يُحسب من دفتر
    // اليومية (إيرادات − تكلفة مبيعات − مصروفات تشغيلية) عند تفعيل
    // النظام المحاسبي. المقياس القديم (مبيعات − مشتريات) يُعرض بوصفه
    // "هامشاً نقدياً تقديرياً" فقط لأنه ليس ربحاً محاسبياً.
    final accProfit = a.accountingNetProfit;
    final profit = a.preferredProfit;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(tr('الملخص المالي'), Icons.insights_outlined),
          const SizedBox(height: 16),
          _buildStatRow(
            tr('صافي المبيعات'),
            a.netSales.toStringAsFixed(2),
            Icons.trending_up,
            const Color(0xFF10B981),
            sub: trParams('({p1} فاتورة)', {
              'p1': a.salesCount.toString(),
            }),
          ),
          _buildStatRow(
            tr('صافي المشتريات'),
            a.netPurchases.toStringAsFixed(2),
            Icons.trending_down,
            const Color(0xFFEF4444),
            sub: trParams('({p1} فاتورة)', {
              'p1': a.purchasesCount.toString(),
            }),
          ),
          if (a.saleReturnsTotal > 0)
            _buildStatRow(
              tr('مرتجعات المبيعات'),
              a.saleReturnsTotal.toStringAsFixed(2),
              Icons.assignment_return,
              Colors.orange,
            ),
          if (a.purchaseReturnsTotal > 0)
            _buildStatRow(
              tr('مرتجعات المشتريات'),
              a.purchaseReturnsTotal.toStringAsFixed(2),
              Icons.assignment_return_outlined,
              Colors.deepOrange,
            ),
          const Divider(height: 24),
          if (accProfit != null) ...[
            _buildStatRow(
              tr('صافي الربح المحاسبي (من القيود)'),
              accProfit.netProfit.toStringAsFixed(2),
              Icons.account_balance_wallet_rounded,
              accProfit.netProfit >= 0
                  ? const Color(0xFF10B981)
                  : const Color(0xFFEF4444),
              isBold: true,
              sub: trParams(
                'إيرادات {r} − تكلفة مبيعات {c} − مصروفات {e}',
                {
                  'r': accProfit.totalRevenues.toStringAsFixed(0),
                  'c': accProfit.costOfSales.toStringAsFixed(0),
                  'e': accProfit.operatingExpenses.toStringAsFixed(0),
                },
              ),
            ),
            _buildStatRow(
              tr('هامش نقدي تقديري (مبيعات − مشتريات)'),
              a.estimatedProfit.toStringAsFixed(2),
              Icons.price_check_outlined,
              a.estimatedProfit >= 0
                  ? const Color(0xFF10B981)
                  : const Color(0xFFEF4444),
            ),
          ] else
            _buildStatRow(
              tr('هامش نقدي تقديري (مبيعات − مشتريات)'),
              profit.toStringAsFixed(2),
              Icons.account_balance_wallet_rounded,
              profit >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
              isBold: true,
              sub: tr('فعّل النظام المحاسبي لصافي ربح محاسبي معتمد'),
            ),
          _buildStatRow(
            tr('إجمالي الفواتير'),
            a.invoicesCount.toString(),
            Icons.receipt_long,
            const Color(0xFF1E3A8A),
          ),
        ],
      ),
    );
  }

  /// بطاقة التدفق النقدي وطرق الدفع
  Widget _buildCashFlowCard(BranchAccounts a) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(tr('التدفق النقدي'), Icons.payments_outlined),
          const SizedBox(height: 16),
          _buildStatRow(
            tr('نقدي (كاش)'),
            a.cashTotal.toStringAsFixed(2),
            Icons.money,
            const Color(0xFF10B981),
          ),
          _buildStatRow(
            tr('آجل'),
            a.deferredTotal.toStringAsFixed(2),
            Icons.schedule,
            const Color(0xFFF59E0B),
          ),
          _buildStatRow(
            tr('تقسيط'),
            a.installmentTotal.toStringAsFixed(2),
            Icons.calendar_month,
            const Color(0xFF6366F1),
            sub: trParams('محصل {p1} من {p2} قسط', {
              'p1': a.paidInstallmentsCount.toString(),
              'p2': a.installmentsCount.toString(),
            }),
          ),
          if (a.overdueInstallments > 0)
            _buildStatRow(
              tr('أقساط متأخرة'),
              a.overdueInstallments.toStringAsFixed(2),
              Icons.warning_amber_rounded,
              const Color(0xFFEF4444),
              sub: trParams('({p1} قسط)', {
                'p1': a.overdueInstallmentsCount.toString(),
              }),
            ),
          const Divider(height: 24),
          _buildStatRow(
            tr('إجمالي المحصل'),
            a.totalCollected.toStringAsFixed(2),
            Icons.check_circle_outline,
            const Color(0xFF10B981),
            isBold: true,
          ),
          _buildStatRow(
            tr('إجمالي المستحق'),
            a.totalOutstanding.toStringAsFixed(2),
            Icons.hourglass_bottom,
            const Color(0xFFEF4444),
            isBold: true,
          ),
        ],
      ),
    );
  }

  /// بطاقة الأرصدة والمستحقات
  Widget _buildBalancesCard(BranchAccounts a) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(tr('الأرصدة والمستحقات'), Icons.balance),
          const SizedBox(height: 16),
          // العملاء
          _buildBalanceRow(
            title: tr('لنا عند العملاء'),
            value: a.totalCustomersDebt,
            overdue: a.overdueCustomersDebt,
            icon: Icons.people_outline,
            color: const Color(0xFF10B981),
            onTap: () => _openBalances(showCustomers: true),
          ),
          const SizedBox(height: 12),
          // الموردون
          _buildBalanceRow(
            title: tr('علينا للموردين'),
            value: a.totalSuppliersDebt,
            overdue: a.overdueSuppliersDebt,
            icon: Icons.local_shipping_outlined,
            color: const Color(0xFFEF4444),
            onTap: () => _openBalances(showCustomers: false),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceRow({
    required String title,
    required double value,
    required double overdue,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  if (overdue > 0)
                    Text(
                      trParams('منها متأخرة: {p1}', {
                        'p1': overdue.toStringAsFixed(2),
                      }),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr('عرض التفاصيل'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 14,
                      color: Color(0xFF1E3A8A),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// مقارنة الفروع (في وضع «كل فروعي»)
  Widget _buildBranchesComparison(OwnerAccounts owner) {
    // [إصلاح P0-2] الترتيب بالربح المحاسبي عند توفره وإلا بالتقديري
    final anyAccounting = owner.branches.any((b) => b.hasAccountingProfit);
    final branches = [...owner.branches]
      ..sort(
        (a, b) => b.preferredProfit.compareTo(a.preferredProfit),
      );

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(tr('مقارنة الفروع'), Icons.compare_arrows),
          const SizedBox(height: 8),
          Text(
            anyAccounting
                ? tr('ترتيب الفروع حسب صافي الربح المحاسبي')
                : tr('ترتيب الفروع حسب الهامش النقدي التقديري'),
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < branches.length; i++)
            _buildBranchComparisonRow(
              branches[i],
              i + 1,
              isCurrent: branches[i].groupId == widget.groupId,
            ),
        ],
      ),
    );
  }

  Widget _buildBranchComparisonRow(
    BranchAccounts branch,
    int rank, {
    required bool isCurrent,
  }) {
    final profit = branch.preferredProfit;
    final profitLabel = branch.hasAccountingProfit
        ? tr('صافي الربح المحاسبي')
        : tr('هامش نقدي تقديري');
    final profitColor =
        profit >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrent
            ? const Color(0xFF1E3A8A).withValues(alpha: 0.06)
            : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isCurrent
              ? const Color(0xFF1E3A8A).withValues(alpha: 0.4)
              : const Color(0xFFE5E7EB),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Text(
              rank.toString(),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E3A8A),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        branch.branchName.isNotEmpty
                            ? branch.branchName
                            : tr('فرع بدون اسم'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                    ),
                    if (isCurrent) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E3A8A),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          tr('الحالي'),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${tr('صافي المبيعات')}: ${branch.netSales.toStringAsFixed(2)} • $profitLabel: ${profit.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                tr('صافي الربح'),
                style: TextStyle(fontSize: 10, color: Colors.grey[500]),
              ),
              Text(
                profit.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: profitColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// إجراءات سريعة
  Widget _buildQuickActions() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(tr('إجراءات سريعة'), Icons.bolt_outlined),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildQuickAction(
                  label: tr('فواتيري'),
                  icon: Icons.receipt_long_outlined,
                  color: const Color(0xFF1E3A8A),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MyInvoicesPage(
                        groupId: widget.groupId,
                        isSelectionMode: false,
                        customerId: '',
                        customerName: '',
                        isFromCustomerScreen: false,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickAction(
                  label: tr('الإحصائيات'),
                  icon: Icons.bar_chart_outlined,
                  color: const Color(0xFF10B981),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StatisticsPage(groupId: widget.groupId),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildQuickAction(
                  label: tr('البحث المتقدم'),
                  icon: Icons.manage_search_outlined,
                  color: const Color(0xFF6366F1),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          AdvancedSearchPage(groupId: widget.groupId),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickAction(
                  label: tr('العملاء والموردين'),
                  icon: Icons.people_outline,
                  color: const Color(0xFFF59E0B),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomersSuppliers(
                        groupId: widget.groupId,
                        isFromInvoice: false,
                        invoiceType: '',
                        itemsSale: [],
                        itemsPruchase: [],
                        isEditMode: false,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAction({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openBalances({required bool showCustomers}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BalancesPage(
          accounts: _view,
          showCustomers: showCustomers,
          scopeTitle: _showAllBranches ? tr('كل الفروع') : widget.branchName,
        ),
      ),
    );
  }

  // ── عناصر مشتركة بنفس تنسيق التطبيق ──

  Widget _card({required Widget child}) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }

  Widget _cardTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF1E3A8A)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2937),
          ),
        ),
      ],
    );
  }

  Widget _buildStatRow(
    String label,
    String value,
    IconData icon,
    Color color, {
    String? sub,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (sub != null)
                        Text(
                          sub,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[500],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: isBold ? 16 : 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
