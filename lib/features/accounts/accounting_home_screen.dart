import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/features/accounts/accounts_dashboard_page.dart';
import 'package:maintenance/features/accounts/backup_screen.dart';
import 'package:maintenance/features/accounts/balance_sheet_screen.dart';
import 'package:maintenance/features/accounts/branch_comparison_screen.dart';
import 'package:maintenance/features/accounts/branch_service.dart';
import 'package:maintenance/features/accounts/branches_screen.dart';
import 'package:maintenance/features/accounts/chart_of_accounts_screen.dart';
import 'package:maintenance/features/accounts/checks_screen.dart';
import 'package:maintenance/features/accounts/closing_screen.dart';
import 'package:maintenance/features/accounts/consistency_screen.dart';
import 'package:maintenance/features/accounts/audit_log_screen.dart';
import 'package:maintenance/features/accounts/income_statement_screen.dart';
import 'package:maintenance/features/accounts/installments_screen.dart';
import 'package:maintenance/features/accounts/journal_screen.dart';
import 'package:maintenance/features/accounts/ledger_screen.dart';
import 'package:maintenance/features/accounts/maintenance_screen.dart';
import 'package:maintenance/features/accounts/reconciliation_screen.dart';
import 'package:maintenance/features/accounts/recurring_screen.dart';
import 'package:maintenance/features/accounts/reports_center_screen.dart';
import 'package:maintenance/features/accounts/trial_balance_screen.dart';
import 'package:maintenance/features/accounts/vouchers_screen.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

/// الشاشة الرئيسية للنظام المحاسبي — بوابة الدخول لكل الوحدات.
/// عند أول تشغيل تعرض شاشة إعداد دليل الحسابات والأرصدة الافتتاحية.
class AccountingHomeScreen extends StatefulWidget {
  final String groupId;

  const AccountingHomeScreen({super.key, required this.groupId});

  static const String screenroute = '/accounting';

  @override
  State<AccountingHomeScreen> createState() => _AccountingHomeScreenState();
}

class _AccountingHomeScreenState extends State<AccountingHomeScreen> {
  bool _checking = true;
  bool _initialized = false;
  String _workspaceName = '';
  LinkageContext? _linkage; // حالة ترابط الفروع بالمجموعة الرئيسية

  String get _groupId => widget.groupId;

  // [تحسين تكلفة Firestore] عدّادات الإحصاءات بـ count() التجميعي:
  // قراءة إحصاء واحدة (فهرسية) بدل تحميل كل مستندات القيود والحسابات
  // عبر بثّين كاملين — الرقم نفسه تماماً بتكلفة أقل بمراتب.
  // تُحسب مرة عند فتح الشاشة وتُعاد عند إعادة فتحها.
  late final Future<int> _entriesCountFuture =
      AccountingService.entriesRef(_groupId).count().get().then(
            (s) => s.count ?? 0,
          );
  late final Future<int> _accountsCountFuture =
      AccountingService.accountsRef(_groupId).count().get().then(
            (s) => s.count ?? 0,
          );

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    try {
      final initialized = await AccountingService.isInitialized(_groupId);
      String name = '';
      try {
        final groupDoc = await FirebaseFirestore.instance
            .collection('groups')
            .doc(_groupId)
            .get();
        name = (groupDoc.data()?['name'] ?? '').toString();
      } catch (e) {
   // [إصلاح L4] لم يُبتلع الفشل بصمت — يُسجل على الأقل
   AppLog.e('silent catch in accounting_home_screen.dart', e);
 }
      // حالة الترابط مع الفروع (لا توقف الشاشة إن فشلت)
      LinkageContext? linkage;
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
        linkage = await BranchService.getLinkageContext(_groupId, uid);
      } catch (e) {
   // [إصلاح L4] لم يُبتلع الفشل بصمت — يُسجل على الأقل
   AppLog.e('silent catch in accounting_home_screen.dart', e);
 }
      if (!mounted) return;
      setState(() {
        _initialized = initialized;
        _workspaceName = name;
        _linkage = linkage;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _checking = false);
      _showError(tr('حدث خطأ في تحميل بيانات النظام المحاسبي'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        body: SafeArea(
          child: _checking
              ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
              : !_initialized
              ? AccountingSetupWizard(
                  groupId: _groupId,
                  workspaceName: _workspaceName,
                  onDone: () {
                    setState(() {
                      _initialized = true;
                    });
                  },
                )
              : _buildDashboard(),
        ),
      ),
    );
  }

  Widget _buildDashboard() {
    return Column(
      children: [
        _buildHeader(),
        Expanded(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStatsRow(),
                  const SizedBox(height: 20),
                  // [إضافة مركز التقارير والتحليلات] — مؤشرات ورسوم بيانية
                  // وتصدير PDF شامل في مكان واحد.
                  _buildSectionHeader(tr('التقارير والتحليلات')),
                  _buildWideCard(_ModuleCard(
                    icon: Icons.insights_rounded,
                    title: tr('مركز التقارير والتحليلات'),
                    subtitle: tr(
                        'مؤشرات ورسوم بيانية للفترات مع تصدير PDF شامل'),
                    color: const Color(0xFF7C3AED),
                    onTap: () => _push(
                      ReportsCenterScreen(
                          groupId: _groupId, workspaceName: _workspaceName),
                    ),
                  )),
                  const SizedBox(height: 20),
                  _buildSectionHeader(tr('العمليات المحاسبية')),
                  _buildCardsGrid(),
                  const SizedBox(height: 8),
                  _buildSectionHeader(tr('الحركة المالية')),
                  _buildOperationsGrid(),
                  const SizedBox(height: 8),
                  _buildSectionHeader(tr('تقارير المجموعة والفروع')),
                  _buildGroupReportsGrid(),
                  const SizedBox(height: 8),
                  _buildSectionHeader(tr('الأدوات')),
                  _buildToolsGrid(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF42A5F5), Color(0xFF1E88E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x471E88E5),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('النظام المحاسبي'),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_workspaceName.isNotEmpty)
                      Text(
                        _workspaceName,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    if (_linkage != null && _linkage!.isBranch)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${tr('فرع تابع لـ:')} ${_linkage!.mainGroupName}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ),
                    if (_linkage != null && _linkage!.hasBranches)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${tr('مجموعة رئيسية —')} ${_linkage!.branches.length} فرع مرتبط',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.account_balance,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: AccountingService.rootRef(_groupId).snapshots(),
      builder: (context, rootSnapshot) {
        return FutureBuilder<List<int>>(
          future: Future.wait([_entriesCountFuture, _accountsCountFuture]),
          builder: (context, countsSnapshot) {
            final entriesCount = countsSnapshot.data?[0] ?? 0;
            final accountsCount = countsSnapshot.data?[1] ?? 0;
            return Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    icon: Icons.receipt_long_rounded,
                    value: '$entriesCount',
                    label: tr('قيود اليومية'),
                    color: const Color(0xFF10B981),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    icon: Icons.account_tree_rounded,
                    value: '$accountsCount',
                    label: tr('حساب في الدليل'),
                    color: const Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    icon: Icons.verified_rounded,
                    value: tr('متوازن'),
                    label: tr('ميزان المراجعة'),
                    color: const Color(0xFFF59E0B),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172033),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 12),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF286EBD),
          ),
        ),
      ),
    );
  }

  Widget _buildCardsGrid() {
    final cards = [
      _ModuleCard(
        icon: Icons.account_tree_rounded,
        title: tr('دليل الحسابات'),
        subtitle: tr('الشجرة المحاسبية الكاملة'),
        color: const Color(0xFF2563EB),
        onTap: () => _push(ChartOfAccountsScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.receipt_long_rounded,
        title: tr('قيود اليومية'),
        subtitle: tr('قيود يدوية وتلقائية من الفواتير'),
        color: const Color(0xFF10B981),
        onTap: () => _push(JournalScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.menu_book_rounded,
        title: tr('دفتر الأستاذ'),
        subtitle: tr('حركة أي حساب بالتفصيل'),
        color: const Color(0xFF7C3AED),
        onTap: () => _push(LedgerScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.balance_rounded,
        title: tr('ميزان المراجعة'),
        subtitle: tr('أرصدة كل الحسابات مع PDF'),
        color: const Color(0xFFEA580C),
        onTap: () => _push(TrialBalanceScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.assessment_rounded,
        title: tr('قائمة الدخل'),
        subtitle: tr('الأرباح والخسائر مع هامش الربح'),
        color: const Color(0xFF059669),
        onTap: () => _push(IncomeStatementScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.account_balance_rounded,
        title: tr('الميزانية العمومية'),
        subtitle: tr('الأصول والخصوم وحقوق الملكية'),
        color: const Color(0xFF1D4ED8),
        onTap: () => _push(BalanceSheetScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.groups_rounded,
        title: tr('أرصدة العملاء والموردين'),
        subtitle: tr('ملخص مالي من الفواتير والتدفق النقدي'),
        color: const Color(0xFF0891B2),
        onTap: () => _push(
          AccountsDashboardPage(groupId: _groupId, branchName: _workspaceName),
        ),
      ),
    ];

    return GridView.count(
      crossAxisCount: MediaQuery.of(context).size.width > 700 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
      childAspectRatio: 0.90,
      children: cards.map(_buildModuleCard).toList(),
    );
  }

  /// تقارير الترابط بين المجموعة الرئيسية وفروعها
  Widget _buildGroupReportsGrid() {
    final cards = [
      _ModuleCard(
        icon: Icons.compare_arrows_rounded,
        title: tr('مقارنة الفروع'),
        subtitle: tr('الأداء الموحد لكل فرع في جدول واحد مع PDF'),
        color: const Color(0xFF7C3AED),
        onTap: () => _push(BranchComparisonScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.hub_rounded,
        title: tr('إدارة الفروع وربطها'),
        subtitle: tr('اربط مجموعاتك كفروع وشاهد القوائم الموحدة'),
        color: const Color(0xFF0F9D91),
        onTap: () => _push(BranchesScreen(groupId: _groupId)),
      ),
    ];

    return Column(children: cards.map(_buildWideCard).toList());
  }

  /// الحركة المالية: السندات والأقساط والشيكات والقيود المتكررة
  Widget _buildOperationsGrid() {
    final cards = [
      _ModuleCard(
        icon: Icons.receipt_long_rounded,
        title: tr('سندات القبض والصرف'),
        subtitle: tr('قبض من العملاء وصرف للموردين وتحويل بين الخزائن'),
        color: const Color(0xFF0F9D91),
        onTap: () => _push(VouchersScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.calendar_month_rounded,
        title: tr('أقساط العملاء والموردين'),
        subtitle: tr('تحصيل وسداد الدفعات مع قيودها تلقائياً'),
        color: const Color(0xFF0891B2),
        onTap: () => _push(InstallmentsScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.receipt_rounded,
        title: tr('إدارة الشيكات'),
        subtitle: tr('شيكات واردة وصادرة وتحصيل وارتداد'),
        color: const Color(0xFF7C3AED),
        onTap: () => _push(ChecksScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.autorenew_rounded,
        title: tr('المتكررة'),
        subtitle: tr('مصروفات وإيرادات دورية تُرحّل في مواعيدها'),
        color: const Color(0xFF059669),
        onTap: () => _push(RecurringScreen(groupId: _groupId)),
      ),
    ];

    return GridView.count(
      crossAxisCount: MediaQuery.of(context).size.width > 700 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
      childAspectRatio: 0.90,
      children: cards.map(_buildModuleCard).toList(),
    );
  }

  Widget _buildToolsGrid() {
    final cards = [
      _ModuleCard(
        icon: Icons.balance_rounded,
        title: tr('تسوية الصندوق والبنوك'),
        subtitle: tr('مطابقة الرصيد الدفتري بالفعلي وقيود الفروق'),
        color: const Color(0xFF2563EB),
        onTap: () => _push(ReconciliationScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.lock_clock_rounded,
        title: tr('إقفال الفترات'),
        subtitle: tr('إقفال سنوي/شهري وترحيل الأرباح وقفل التواريخ'),
        color: const Color(0xFF1D4ED8),
        onTap: () => _push(ClosingScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.health_and_safety_rounded,
        title: tr('فحص وإصلاح القيود'),
        subtitle: tr('اكتشاف الفواتير غير المرحّلة وإعادة معالجتها'),
        color: const Color(0xFFEA580C),
        onTap: () => _push(MaintenanceScreen(groupId: _groupId)),
      ),
      // [إصلاح خطة 1-4] شاشة فحص الاتساق: فواتير بلا قيود + قيود بلا
      // مستندات + طلبات متجر غير منفذة + أصناف بلا تكلفة رسمية
      _ModuleCard(
        icon: Icons.fact_check_rounded,
        title: tr('فحص الاتساق المحاسبي'),
        subtitle: tr('فواتير بلا قيود وقيود بلا مستندات وطلبات متجر بلا ترحيل'),
        color: const Color(0xFF0F766E),
        onTap: () => _push(ConsistencyScreen(groupId: _groupId)),
      ),
      // [إصلاح خطة 8] سجل التدقيق الدائم للعمليات الحساسة
      _ModuleCard(
        icon: Icons.shield_outlined,
        title: tr('سجل التدقيق'),
        subtitle: tr('أثر دائم لكل تعديل حساب وإلغاء فاتورة وتسوية وإقفال واستعادة'),
        color: const Color(0xFF334155),
        onTap: () => _push(AuditLogScreen(groupId: _groupId)),
      ),
      _ModuleCard(
        icon: Icons.backup_rounded,
        title: tr('النسخ الاحتياطي'),
        subtitle: tr('نسخ واستعادة وتصدير البيانات'),
        color: const Color(0xFF0F9D91),
        onTap: () => _push(BackupScreen(groupId: _groupId)),
      ),
    ];

    return Column(children: cards.map(_buildWideCard).toList());
  }

  Widget _buildWideCard(_ModuleCard card) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [card.color, card.color.withValues(alpha: 0.75)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: card.color.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: card.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Icon(card.icon, color: Colors.white, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        card.subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.white70),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModuleCard(_ModuleCard card) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: card.onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: card.color.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(card.icon, color: card.color, size: 26),
                ),
                const SizedBox(height: 8),
                Text(
                  card.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172033),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  card.subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    height: 1.15,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _push(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  }
}

class _ModuleCard {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  _ModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });
}

/// ==================== شاشة الإعداد الأولي ====================
/// تظهر مرة واحدة عند أول فتح للنظام المحاسبي:
/// إنشاء دليل الحسابات الافتراضي + إدخال الأرصدة الافتتاحية اختيارياً.
class AccountingSetupWizard extends StatefulWidget {
  final String groupId;
  final String workspaceName;
  final VoidCallback onDone;

  const AccountingSetupWizard({
    super.key,
    required this.groupId,
    required this.workspaceName,
    required this.onDone,
  });

  @override
  State<AccountingSetupWizard> createState() => _AccountingSetupWizardState();
}

class _AccountingSetupWizardState extends State<AccountingSetupWizard> {
  bool _creating = false;
  bool _showOpeningForm = false;
  final Map<String, TextEditingController> _debitControllers = {};
  final Map<String, TextEditingController> _creditControllers = {};
  List<AccountModel> _leafAccounts = [];

  String get _userName {
    final user = FirebaseAuth.instance.currentUser;
    return user?.displayName ?? user?.email ?? '';
  }

  @override
  void initState() {
    super.initState();
    _leafAccounts = defaultChartOfAccounts().where((a) => a.isLeaf).toList();
    for (final account in _leafAccounts) {
      _debitControllers[account.code] = TextEditingController();
      _creditControllers[account.code] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final c in _debitControllers.values) {
      c.dispose();
    }
    for (final c in _creditControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _totalDebit => AccountingService.round2(
    _leafAccounts.fold<double>(
      0,
      (sum, a) => sum + (double.tryParse(_debitControllers[a.code]!.text) ?? 0),
    ),
  );

  double get _totalCredit => AccountingService.round2(
    _leafAccounts.fold<double>(
      0,
      (sum, a) =>
          sum + (double.tryParse(_creditControllers[a.code]!.text) ?? 0),
    ),
  );

  bool get _isBalanced =>
      (_totalDebit - _totalCredit).abs() < 0.009 && _totalDebit > 0;

  Future<void> _initialize({required bool withOpening}) async {
    if (withOpening && !_isBalanced) {
      _showError(
        '${tr('الأرصدة الافتتاحية غير متوازنة: الفرق =')} ${_format((_totalDebit - _totalCredit).abs())}',
      );
      return;
    }

    setState(() => _creating = true);
    try {
      final lines = <JournalLineModel>[];
      if (withOpening) {
        for (final account in _leafAccounts) {
          final debit =
              double.tryParse(_debitControllers[account.code]!.text) ?? 0;
          final credit =
              double.tryParse(_creditControllers[account.code]!.text) ?? 0;
          if (debit > 0 || credit > 0) {
            lines.add(
              JournalLineModel(
                code: account.code,
                name: account.name,
                debit: debit,
                credit: credit,
              ),
            );
          }
        }
      }

      await AccountingService.initializeChart(
        widget.groupId,
        openingLines: lines,
        createdByName: _userName,
      );
      if (!mounted) return;
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      _showError('${tr('حدث خطأ أثناء الإعداد:')} $e');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  String _format(double v) => v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_creating,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF42A5F5), Color(0xFF1E88E5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.rocket_launch_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                  SizedBox(height: 12),
                  Text(
                    tr('أهلاً بك في النظام المحاسبي'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    tr(
                      'خطوة واحدة ويجهز النظام: هننشأ دليل حسابات احترافي جاهز، وقيود فواتير البيع والشراء هتتسجل تلقائياً من دلوقتي.',
                    ),
                    style: TextStyle(color: Colors.white70, fontSize: 13.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _buildInfoCard(),
            const SizedBox(height: 16),
            _buildStartZeroButton(),
            const SizedBox(height: 12),
            _buildOpeningToggle(),
            if (_showOpeningForm) ...[
              const SizedBox(height: 8),
              _buildOpeningForm(),
            ],
            const SizedBox(height: 24),
            if (_creating)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, color: Color(0xFF286EBD)),
              SizedBox(width: 8),
              Text(
                tr('هيتنشأ معاك:'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...[
            'دليل حسابات هرمي كامل (أصول، خصوم، حقوق ملكية، إيرادات، مصروفات).',
            'ترحيل تلقائي لقيود فواتير البيع والشراء والمرتجعات.',
            'دفتر أستاذ وميزان مراجعة بتصدير PDF.',
            'نسخ احتياطية سحابية وخارجية لبياناتك المحاسبية.',
          ].map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 6, right: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF10B981),
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      line,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStartZeroButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton.icon(
        onPressed: _creating ? null : () => _initialize(withOpening: false),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text(
          tr('البدء بأرصدة صفرية (التاريخ يبدأ من النهاردة)'),
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF1E88E5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildOpeningToggle() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: _creating
            ? null
            : () => setState(() => _showOpeningForm = !_showOpeningForm),
        icon: Icon(
          _showOpeningForm ? Icons.expand_less : Icons.expand_more,
          color: const Color(0xFF0F9D91),
        ),
        label: Text(
          tr('إدخال أرصدة افتتاحية (للانتقال من دفتر قديم)'),
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF0F9D91),
          side: const BorderSide(color: Color(0xFF0F9D91), width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildOpeningForm() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: Color(0xFFF0FDFA),
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Text(
              tr(
                'اكتب الرصيد الافتتاحي لكل حساب (مدين أو دائن — ليس الاثنين معاً). لازم مجموع المدين يساوي مجموع الدائن.',
              ),
              style: TextStyle(fontSize: 12.5, color: Color(0xFF0F766E)),
            ),
          ),
          ..._leafAccounts.map(_buildOpeningRow),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${tr('إجمالي المدين:')} ${_format(_totalDebit)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF059669),
                      ),
                    ),
                    Text(
                      '${tr('إجمالي الدائن:')} ${_format(_totalCredit)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      _isBalanced || _totalDebit == 0
                          ? Icons.check_circle_rounded
                          : Icons.error_outline_rounded,
                      size: 18,
                      color: _isBalanced || _totalDebit == 0
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _totalDebit == 0
                            ? tr('لم تدخل أرصدة بعد')
                            : _isBalanced
                            ? tr('الأرصدة متوازنة ✓')
                            : '${tr('غير متوازنة — الفرق:')} ${_format((_totalDebit - _totalCredit).abs())}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _isBalanced || _totalDebit == 0
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _creating || !_isBalanced
                        ? null
                        : () => _initialize(withOpening: true),
                    icon: const Icon(Icons.save_rounded),
                    label: Text(
                      tr('إنشاء النظام بالأرصدة الافتتاحية'),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0F9D91),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOpeningRow(AccountModel account) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              '${account.code} — ${account.name}',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF334155)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: TextField(
                controller: _debitControllers[account.code],
                enabled: !_creating,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textAlign: TextAlign.center,
                decoration: _inputDecoration(tr('مدين')),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _creditControllers[account.code],
              enabled: !_creating,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.center,
              decoration: _inputDecoration(tr('دائن')),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
    );
  }
}
