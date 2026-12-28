import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:maintenance/features/store/inventory_item_model.dart';
import 'package:maintenance/features/store/inventory_store_service.dart';
import 'package:maintenance/features/store/store_cart_service.dart';
import 'package:maintenance/features/store/store_model.dart';
import 'package:maintenance/features/store/store_product_detail_screen.dart';
import 'package:maintenance/features/store/store_service.dart';
import 'package:maintenance/core/utils/platform_image.dart';
import 'package:maintenance/core/utils/responsive.dart';
import 'package:maintenance/features/auth/sign_in_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// ═══════════════════════════════════════════════════════════════════════════
/// 🏪 DYNAMIC STORE HOME SCREEN
/// ═══════════════════════════════════════════════════════════════════════════
/// - يقرأ إعدادات المتجر من Firestore (لون، اسم، وصف، تواصل، شحن)
/// - يطبّق اللون الأساسي ديناميكياً على كل الواجهة
/// - 💎 وجو احترافي في الـ AppBar + البانر مع Fallback ذكي
/// ═══════════════════════════════════════════════════════════════════════════

class StoreHomeScreen extends StatefulWidget {
  final String groupId;
  final bool isPreview;
  final String? customerId;

  const StoreHomeScreen({
    super.key,
    required this.groupId,
    required this.isPreview,
    this.customerId,
  });

  @override
  State<StoreHomeScreen> createState() => _StoreHomeScreenState();
}

class _StoreHomeScreenState extends State<StoreHomeScreen> {
  final _service = InventoryStoreService();
  final _storeService = StoreService();
  final _searchController = TextEditingController();

  StoreModel? _store;
  bool _isLoadingStore = true;
  String _searchQuery = '';
  bool _isSearchFocused = false;

  Stream<QuerySnapshot<Map<String, dynamic>>>? _productsStream;
  String? _productsStreamKey;

  /// لا ننشئ اشتراكًا جديدًا إلا عند تغير المتجر أو البحث.
  Stream<QuerySnapshot<Map<String, dynamic>>> _products() {
    final key = '${widget.groupId}|$_searchQuery';
    if (_productsStreamKey != key) {
      _productsStreamKey = key;
      _productsStream = _service
          .getStoreItemsQuery(
            widget.groupId,
            searchQuery: _searchQuery.isEmpty ? null : _searchQuery,
          )
          .snapshots();
    }
    return _productsStream!;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadStoreData();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// ─── جلب بيانات المتجر الكاملة ───
  Future<void> _loadStoreData() async {
    try {
      final storeId = widget.groupId.trim();

      debugPrint('🔵 Loading storeId: $storeId');

      final store = await _storeService.getStoreById(storeId);

      debugPrint('🟢 Store loaded: ${store != null}');

      if (!mounted) return;

      setState(() {
        _store = store;
        _isLoadingStore = false;
      });
    } catch (e, stack) {
      debugPrint('🔴 Store loading error: $e');
      debugPrintStack(stackTrace: stack);

      if (!mounted) return;

      setState(() {
        _store = null;
        _isLoadingStore = false;
      });
    }
  }

  /// ─── Helpers ───
  Color get primaryColor => _store != null
      ? _hexToColor(_store!.primaryColor)
      : const Color(0xFF2196F3);

  Color get primaryColorLight => primaryColor.withValues(alpha: 0.1);
  Color get primaryColorDark => HSLColor.fromColor(primaryColor)
      .withLightness(
        (HSLColor.fromColor(primaryColor).lightness - 0.15).clamp(0.0, 1.0),
      )
      .toColor();

  String get storeName => _store?.name ?? tr('متجر');
  String? get storeDescription => _store?.description;
  String? get phone => _store?.phone;
  String? get phoneCode => _store?.phoneCode;
  String? get whatsapp => _store?.whatsapp;
  String? get whatsCode => _store?.whatsCode;
  String? get email => _store?.email;
  double get shippingFee => _store?.shippingFee ?? 0.0;
  bool get isClothes => _store?.isClothes ?? false;
  String? get deviceToken => _store?.deviceToken;
  String? get logoUrl => _store?.logoUrl;
  String? get activityType => _store?.activityType;

  String _generateStoreLink() {
    const baseUrl = 'https://servexia-2498k.web.app';
    return '$baseUrl/shop/${widget.groupId}';
  }

  Future<void> _copyLinkToClipboard() async {
    await Clipboard.setData(ClipboardData(text: _generateStoreLink()));
    if (!mounted) return;
    _showSnackBar(tr('✓ تم نسخ رابط المتجر'), isSuccess: true);
  }

  Future<void> _shareStoreLink() async {
    await Share.share(
      'تفضل بزيارة متجر "$storeName" 🛒\n${_generateStoreLink()}',
      subject: storeName,
    );
  }

  void _showSnackBar(String message, {bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        backgroundColor: isSuccess
            ? Colors.green.shade700
            : Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _goToMyOrders() {
    if (FirebaseAuth.instance.currentUser == null) {
      _showSnackBar(tr('⚠ يجب تسجيل الدخول أولاً لعرض طلباتك'));
      return;
    }
    context.push(
      Uri(
        path: '/shop/${Uri.encodeComponent(widget.groupId)}/orders',
        queryParameters: {'customerId': FirebaseAuth.instance.currentUser!.uid},
      ).toString(),
    );
  }

  void _openCart() {
    context.push(
      Uri(
        path: '/shop/${Uri.encodeComponent(widget.groupId)}/cart',
        queryParameters: {
          'shippingFee': shippingFee.toString(),
          'deviceToken': deviceToken ?? '',
        },
      ).toString(),
    );
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// ─── BUILD ───
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;

    if (_isLoadingStore) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: primaryColor, strokeWidth: 3),
        ),
      );
    }

    if (_store == null) {
      return Scaffold(
        appBar: AppBar(title:  Text(tr('خطأ'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 70, color: Colors.red),
                const SizedBox(height: 16),
                 Text(
                  tr('تعذر تحميل بيانات المتجر'),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(
                  'Store ID: ${widget.groupId}',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: _loadStoreData,
                  child:  Text(tr('إعادة المحاولة')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FB),
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(isMobile),
          SliverToBoxAdapter(
            child: PageContainer(
              maxWidth: Breakpoints.contentMaxWidth,
              child: _buildStoreHeader(isMobile),
            ),
          ),
          SliverToBoxAdapter(
            child: PageContainer(
              maxWidth: Breakpoints.compactMaxWidth,
              child: _buildSearchSection(isMobile),
            ),
          ),
          if (!widget.isPreview && isMobile)
            SliverToBoxAdapter(child: _buildQuickActionBar()),
          _buildProductsGrid(),
          SliverToBoxAdapter(child: SizedBox(height: isMobile ? 120 : 40)),
        ],
      ),
      floatingActionButton: (!widget.isPreview && isMobile)
          ? FloatingActionButton.extended(
              onPressed: _openCart,
              backgroundColor: primaryColor,
              icon: const Icon(
                Icons.shopping_bag_outlined,
                color: Colors.white,
              ),
              label:  Text(tr('السلة'), style: TextStyle(color: Colors.white)),
            )
          : null,
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 💎 LOGO WIDGET (مستخدم في AppBar + البانر)
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildStoreLogo({required double size, double borderRadius = 12}) {
    final hasLogo = logoUrl != null && logoUrl!.isNotEmpty;

    return Hero(
      tag: hasLogo ? logoUrl! : 'store_logo_${widget.groupId}',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: hasLogo ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(borderRadius),
          border: hasLogo
              ? Border.all(color: primaryColor.withValues(alpha: 0.15))
              : null,
          gradient: hasLogo
              ? null
              : LinearGradient(
                  colors: [primaryColor, primaryColorDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
          boxShadow: [
            BoxShadow(
              color: primaryColor.withValues(alpha: hasLogo ? 0.15 : 0.3),
              blurRadius: size * 0.2,
              offset: Offset(0, size * 0.07),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: hasLogo
              ? WebImage(
                  src: logoUrl!,
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                )
              : Center(
                  child: Text(
                    storeName.isNotEmpty ? storeName[0] : 'M',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: size * 0.48,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 🎯 SLIVER APP BAR
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildSliverAppBar(bool isMobile) {
    return SliverAppBar(
      pinned: true,
      floating: true,
      elevation: 0,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      expandedHeight: isMobile ? 0 : 80,
      title: Row(
        children: [
          // 💎 الوجو في الـ AppBar
          _buildStoreLogo(size: 42, borderRadius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  storeName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                if (storeDescription != null && storeDescription!.isNotEmpty)
                  Text(
                    storeDescription!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (!widget.isPreview && !isMobile)
          _buildAppBarAction(
            icon: Icons.receipt_long_outlined,
            tooltip: tr('طلباتي'),
            onTap: _goToMyOrders,
          ),
        _buildAppBarAction(
          icon: Icons.share_outlined,
          tooltip: tr('مشاركة المتجر'),
          onTap: () => _showShareBottomSheet(),
        ),
        if (!widget.isPreview && !isMobile)
          _buildAppBarAction(
            icon: Icons.shopping_cart_outlined,
            tooltip: tr('السلة'),
            onTap: _openCart,
          ),
        const SizedBox(width: 8),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: Colors.grey.shade200, height: 1),
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 🏪 STORE HEADER (Banner)
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildStoreHeader(bool isMobile) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [primaryColor, primaryColorDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // زخارف خلفية
            Positioned(
              left: -30,
              top: -30,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              right: -20,
              bottom: -40,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // 💎 الوجو الكبير في البانر

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              storeName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                activityType ?? tr('متجر عام'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildStoreLogo(
                        size: isMobile ? 64 : 80,
                        borderRadius: isMobile ? 18 : 22,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (storeDescription != null && storeDescription!.isNotEmpty)
                    Text(
                      storeDescription!,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      if (phone != null && phone!.isNotEmpty)
                        _buildContactChip(
                          icon: Icons.phone,
                          label: phone!.replaceFirst(phoneCode ?? '', '0'),
                          onTap: () => _launchUrl('tel:${phone ?? ''}'),
                        ),
                      if (whatsapp != null && whatsapp!.isNotEmpty)
                        _buildContactChip(
                          icon: Icons.chat_bubble_outline,
                          label: tr('واتساب'),
                          onTap: () {
                            final String message =
                                trParams('اهلا {p1} اريد الاستفسار عن منتج', {'p1': storeName});

                            _launchUrl(
                              'https://wa.me/${whatsapp ?? ''}?text=${Uri.encodeComponent(message)}',
                            );
                          },
                        ),
                      if (email != null && email!.isNotEmpty)
                        _buildContactChip(
                          icon: Icons.email_outlined,
                          label: email!,
                          onTap: () => _launchUrl('mailto:$email'),
                        ),
                      _buildContactChip(
                        icon: Icons.local_shipping_outlined,
                        label: trParams('شحن: {p1}', {'p1': shippingFee.toStringAsFixed(0)}),
                        onTap: null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactChip({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(25),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 🔍 SEARCH SECTION
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildSearchSection(bool isMobile) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Focus(
        onFocusChange: (hasFocus) =>
            setState(() => _isSearchFocused = hasFocus),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          textDirection: TextDirection.rtl,
          decoration: InputDecoration(
            hintText: trParams('ابحث في منتجات {p1}...', {'p1': storeName}),
            hintTextDirection: TextDirection.rtl,
            hintStyle: TextStyle(color: Colors.grey.shade500),
            prefixIcon: Icon(Icons.search, color: Colors.grey.shade500),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.clear, color: Colors.grey.shade500),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: _isSearchFocused ? primaryColor : Colors.grey.shade200,
                width: _isSearchFocused ? 2 : 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: primaryColor, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
        ),
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// ⚡ QUICK ACTIONS (Mobile)
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildQuickActionBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _buildQuickActionButton(
              icon: Icons.shopping_bag_outlined,
              label: tr('السلة'),
              onTap: _openCart,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildQuickActionButton(
              icon: Icons.receipt_long_outlined,
              label: tr('طلباتي'),
              onTap: _goToMyOrders,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildQuickActionButton(
              icon: Icons.share_outlined,
              label: tr('مشاركة'),
              onTap: _shareStoreLink,
            ),
          ),
        ],
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 🛍️ PRODUCTS GRID
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildProductsGrid() {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.crossAxisExtent > 1200
            ? 5
            : constraints.crossAxisExtent > 900
            ? 4
            : constraints.crossAxisExtent > 600
            ? 3
            : 2;

        return SliverToBoxAdapter(
          child: PageContainer(
            maxWidth: Breakpoints.contentMaxWidth,
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              key: ValueKey(_searchQuery),
              stream: _products(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  debugPrint('🔴 Store products error: ${snapshot.error}');
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text('${snapshot.error}')),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) return _buildEmptyState();
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    childAspectRatio: 0.60,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: docs.length,
                  itemBuilder: (context, index) => _buildProductCard(
                    InventoryItemModel.fromFirestore(docs[index]),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 🃏 PRODUCT CARD
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildProductCard(InventoryItemModel item) {
    final hasDesc = item.storeDescription?.trim().isNotEmpty == true;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        context.push(
          Uri(
            path:
                '/shop/${Uri.encodeComponent(widget.groupId)}/product/${Uri.encodeComponent(item.sku)}',
            queryParameters: {
              'deviceToken': deviceToken ?? '',
              'isPreview': widget.isPreview.toString(),
            },
          ).toString(),
        );
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade100),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ═══════════════════════════════════════
              // IMAGE
              // ═══════════════════════════════════════
              Expanded(
                flex: 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      child: item.imagesList.isNotEmpty
                          ? IgnorePointer(
                              child: WebImage(
                                src: item.imagesList.first,
                                width: double.infinity,
                                height: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            )
                          : IgnorePointer(child: _buildPlaceholder()),
                    ),

                    // ═══════════════════════════════════════
                    // DISCOUNT
                    // ═══════════════════════════════════════
                    if (item.hasDiscount)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.red.shade600,
                                  Colors.red.shade400,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.red.withValues(alpha: 0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              '-${item.discountPercentage?.toInt()}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),

                    // ═══════════════════════════════════════
                    // OUT OF STOCK
                    // ═══════════════════════════════════════
                    if (!item.isInStock)
                      IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(16),
                            ),
                          ),
                          child:  Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.hide_image,
                                  color: Colors.white70,
                                  size: 32,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  tr('غير متوفر'),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // ═══════════════════════════════════════
              // INFO
              // ═══════════════════════════════════════
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ═══════════════════════════════════════
                      // NAME
                      // ═══════════════════════════════════════
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Color(0xFF1F2937),
                          height: 1.3,
                        ),
                      ),

                      // ═══════════════════════════════════════
                      // DESCRIPTION
                      // ═══════════════════════════════════════
                      if (hasDesc) ...[
                        const SizedBox(height: 4),
                        Expanded(
                          child: Text(
                            item.storeDescription!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.2,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ),
                      ] else
                        const Spacer(),

                      // ═══════════════════════════════════════
                      // PRICE + CART
                      // ═══════════════════════════════════════
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // PRICE
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.effectiveStorePrice.toStringAsFixed(2),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: primaryColor,
                                  ),
                                ),
                                if (item.hasDiscount)
                                  Text(
                                    item.price.toStringAsFixed(2),
                                    style: TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                      color: Colors.grey.shade500,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          // ADD TO CART
                          if (item.isInStock) _buildAddToCartButton(item),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddToCartButton(InventoryItemModel item) {
    return Material(
      color: primaryColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => _addToCart(item, 1),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(
              colors: [primaryColor, primaryColorDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(
            Icons.add_shopping_cart,
            color: Colors.white,
            size: 18,
          ),
        ),
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 📤 SHARE BOTTOM SHEET
  /// ═══════════════════════════════════════════════════════════════════════
  void _showShareBottomSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              trParams('مشاركة "{p1}"', {'p1': storeName}),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1F2937),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('شارك المتجر مع عملائك وأصدقائك'),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _generateStoreLink(),
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                        fontFamily: 'monospace',
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.copy, color: primaryColor),
                    onPressed: () {
                      Navigator.pop(context);
                      _copyLinkToClipboard();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _shareStoreLink();
                },
                icon: const Icon(Icons.share),
                label:  Text(
                  tr('مشاركة اللينك'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  tr('إلغاء'),
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ═══════════════════════════════════════════════════════════════════════
  /// 🔧 HELPERS
  /// ═══════════════════════════════════════════════════════════════════════
  Widget _buildAppBarAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: Colors.transparent,
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Icon(icon, color: primaryColor, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: primaryColorLight,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: primaryColor, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: Colors.grey.shade100,
      child: Center(
        child: Icon(
          Icons.image_outlined,
          size: 48,
          color: Colors.grey.shade300,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 72,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 20),
          Text(
            _searchQuery.isNotEmpty
                ? trParams('لا توجد نتائج لـ "{p1}"', {'p1': _searchQuery})
                : tr('لا توجد منتجات متاحة'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? tr('جرب البحث بكلمات مختلفة')
                : tr('سيتم عرض المنتجات هنا بمجرد إضافتها'),
            style: TextStyle(color: Colors.grey.shade600),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _addToCart(InventoryItemModel product, int quantity) async {
    if (FirebaseAuth.instance.currentUser == null) {
      final result = await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => Login(fromCheckout: true)),
      );

      if (result == true && product.sizes!.isEmpty && product.colors!.isEmpty) {
        _addToCart(product, quantity);
      } else if (result == true &&
          (product.sizes!.isNotEmpty || product.colors!.isNotEmpty)) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoreProductDetailScreen(
              item: product,
              groupId: widget.groupId,
              isPreview: widget.isPreview,
              shippingFee: shippingFee,
              deviceToken: deviceToken!,
            ),
          ),
        );
      }
      return;
    }

    if (product.sizes!.isNotEmpty && product.colors!.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StoreProductDetailScreen(
            item: product,
            groupId: widget.groupId,
            isPreview: widget.isPreview,
            shippingFee: shippingFee,
            deviceToken: deviceToken!,
          ),
        ),
      );
      return;
    }

    final cart = StoreCartService();
    await cart.loadCart(widget.groupId);
    cart.addToCart(product, quantity: quantity);
    cart.saveCart(widget.groupId);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(trParams('✓ تمت إضافة "{p1}" إلى السلة', {'p1': product.name})),
        duration: const Duration(seconds: 2),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Color _hexToColor(String hex) {
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  }
}
