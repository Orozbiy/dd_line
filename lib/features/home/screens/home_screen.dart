import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/theme/app_colors.dart';
import '../../../config/theme/app_text_styles.dart';
import '../../../config/theme/dd_design.dart';
import '../../../core/app_localizations.dart';
import '../../../core/seller_session_service.dart';
import '../../../core/supabase_client.dart';
import '../../../core/utils/favorites_manager.dart';
import '../../../core/utils/color_names.dart';
import '../../../data/models/product_model.dart';
import '../../chat/models/chat_model.dart';
import '../../chat/screens/chat_list_screen.dart';
import '../../chat/services/chat_service.dart';
import '../../home/widgets/app_end_drawer.dart';
import '../../map/screens/map_screen.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../product_detail/screens/product_detail_screen.dart';
import '../../seller/screens/seller_dashboard_screen.dart';
import '../../seller/screens/seller_entrance_screen.dart';
import '../../seller/screens/seller_login_screen.dart';
import '../../settings/screens/settings_screen.dart';
import '../constants/home_colors.dart';
import '../screens/favorites_screen.dart';
import '../utils/product_repository.dart';
import '../widgets/category_list.dart';
import '../widgets/equal_height_row.dart';
import '../widgets/filter_bottom_sheet.dart';
import '../widgets/home_background.dart';
// ignore: duplicate_import
import '../widgets/home_bottom_nav.dart';
import '../widgets/product_card.dart';
import '../widgets/search_bar_widget.dart';

// ══════════════════════════════════════════════════════
// TAB индекстери
// ══════════════════════════════════════════════════════

// ══════════════════════════════════════════════════════
// COSMIC DARK — түс константалары
// ══════════════════════════════════════════════════════

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ProductModel> allProducts = [];
  List<ProductModel> displayedProducts = [];
  bool _isLoading = true;

  String _searchQuery = '';
  String _selectedCategoryId = '';
  final fav = FavoritesManager();

  int _currentTab = tabHome;

  // Табдар биринчи жолу ачылганда гана курулат (же фондо жайлап даярдалат) —
  // баары бир учурда курулуп, тиркеме жайыраак ачылып калбашы үчүн.
  final Set<int> _builtTabs = {tabHome};

  int _favCount = 0;
  int _totalUnreadChat = 0;
  StreamSubscription<List<ChatModel>>? _chatSub;

  int _offset = 0;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  static const int _pageSize = ProductRepository.pageSize;

  bool _isNearbyMode = false;
  bool _hasUnread = false;
  bool _isLocating = false;
  bool _isSearchMode = false;
  Timer? _debounce;
  final TextEditingController _searchController = TextEditingController();
  List<ProductModel> _searchResults = [];

  ProductFilterMode _filterMode = ProductFilterMode.all;

  FilterOptions _filter = FilterOptions(
    priceRange: const RangeValues(0, 100000),
    selectedSizes: [],
    sortBy: 'default',
  );

  // ── Lalafo-стиль скролл ──
  // Логотип (DD Online) жашынат/чыгат
  // Search+CategoryList дайыма туруктуу
  final ScrollController _scrollController = ScrollController();
  double _lastScrollOffset = 0;
  bool _titleVisible = true;
  bool _navVisible = true;
  double _navBottomPadding = 12;

  // DD Online блогу көрүнөбү

  // DD Online блогунун бийиктиги: toolbar(52px)
  static const double _titleBarHeight = 75.0;
  // Sticky header'дин чыныгы бийиктиги (категория ачылганда өзгөрөт)
  final GlobalKey _headerKey = GlobalKey();
  double? _headerH;

  void _measureHeader() {
    final box = _headerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final h = box.size.height;
    if (_headerH == null || (_headerH! - h).abs() > 0.5) {
      setState(() => _headerH = h);
    }
  }

  int get _filterCount {
    int c = 0;
    if (_filter.priceRange.start > 0 || _filter.priceRange.end < 100000) c++;
    if (_filter.selectedSizes.isNotEmpty) c++;
    if (_filter.selectedColors.isNotEmpty) c++;
    if (_filter.sortBy != 'default') c++;
    if (_filter.pricingType != 'all') c++;
    if (_filter.onlyPromotion) c++;
    return c;
  }

  @override
  void initState() {
    super.initState();
    _loadProducts(); // ← бул бар
    _warmUpTabs();
    _favCount = fav.count;
    _checkUnread();
    fav.addListener(_onFavChanged);
    _subscribeChatUnread();

    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bottom = MediaQuery.of(context).padding.bottom;
      setState(() => _navBottomPadding = bottom > 0 ? bottom : 12);
    });
  }

  // ══════════════════════════════════════════════════════
  // LALAFO SCROLL ЛОГИКАСЫ
  // Ылдый скролл → DD Online жашынат
  // Жогору скролл → DD Online кайтат
  // ══════════════════════════════════════════════════════
  void _onScroll() {
    final current = _scrollController.offset;
    final delta = current - _lastScrollOffset;
    _lastScrollOffset = current;

    // Эгер эң жогоруда болсо — логотип дайыма көрүнсүн
    if (current <= 0) {
      if (!_titleVisible) setState(() => _titleVisible = true);
      if (!_navVisible) setState(() => _navVisible = true);
      return;
    }

    if (delta > 2) {
      if (_titleVisible) setState(() => _titleVisible = false);
      if (_navVisible) setState(() => _navVisible = false);
    } else if (delta < -2) {
      if (!_titleVisible) setState(() => _titleVisible = true);
      if (!_navVisible) setState(() => _navVisible = true);
    }
  }

  void _subscribeChatUnread() {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    _chatSub = ChatService().buyerChatsStream(user.id).listen((chats) {
      if (!mounted) return;
      final total = chats.fold<int>(0, (sum, c) => sum + c.buyerUnread);
      setState(() => _totalUnreadChat = total);
    });
  }

  void _onFavChanged() {
    if (mounted) setState(() => _favCount = fav.count);
  }

  Future<void> _checkUnread() async {
    try {
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) return;
      final all = await supabase
          .from('admin_notifications')
          .select('id')
          .isFilter('seller_id', null);
      if ((all as List).isEmpty) return;
      final allIds = all.map((r) => r['id'] as String).toSet();
      final reads = await supabase
          .from('notification_reads')
          .select('notification_id')
          .eq('user_id', userId);
      final readIds =
          (reads as List).map((r) => r['notification_id'] as String).toSet();
      final hasUnread = allIds.any((id) => !readIds.contains(id));
      if (mounted) setState(() => _hasUnread = hasUnread);
    } catch (_) {}
  }

  @override
  void dispose() {
    fav.removeListener(_onFavChanged);
    _debounce?.cancel();
    _chatSub?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // Башкы бет ачылып, биринчи кадрлар чыккандан кийин калган табдарды
  // (Карта — талап боюнча гана) бирден фондо даярдайт: тез кирүү үчүн.
  void _warmUpTabs() {
    const order = <List<int>>[
      [tabFavorites, 1400],
      [tabSettings, 2000],
      [tabChat, 2600],
    ];
    for (final item in order) {
      final tab = item[0];
      Future.delayed(Duration(milliseconds: item[1]), () {
        if (!mounted || _builtTabs.contains(tab)) return;
        setState(() => _builtTabs.add(tab));
      });
    }
  }

  // Бир таб: курулмаган болсо бош; жашыруун болсо анимациялары токтойт
  Widget _tabSlot(int tab, Widget Function() build) {
    final active = _currentTab == tab;
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: _builtTabs.contains(tab) ? build() : const SizedBox.shrink(),
      ),
    );
  }

  void _switchTab(int tab) {
    if (_currentTab == tab) return;
    setState(() {
      _builtTabs.add(tab);
      _currentTab = tab;
      _navVisible = true;
      _titleVisible = true;
    });
  }

  Future<void> _loadProducts({bool refresh = false}) async {
    if (refresh) ProductRepository.instance.refreshSeed();
    setState(() {
      _isLoading = true;
      _isNearbyMode = false;
      _isSearchMode = false;
      _offset = 0;
      _hasMore = true;
    });
    try {
      final products = await ProductRepository.instance.fetchProducts(
        offset: 0,
        categoryId: _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
      );
      products.shuffle();
      _hasMore = products.length == _pageSize;
      _offset = products.length;
      if (mounted) {
        setState(() {
          allProducts = List.from(products);
          displayedProducts = List.from(products);
          _isLoading = false;
        });
        _applyFilters();
      }
    } catch (e) {
      debugPrint('❌ loadProducts: $e');
      if (mounted)
        setState(() {
          allProducts = [];
          displayedProducts = [];
          _isLoading = false;
        });
    }
  }

  Future<void> _loadNewest() async {
    setState(() {
      _isLoading = true;
      _isNearbyMode = false;
      _isSearchMode = false;
      _offset = 0;
      _hasMore = true;
    });
    try {
      final products = await ProductRepository.instance.fetchNewest(
        categoryId: _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
        limit: _pageSize,
        offset: 0,
      );
      _hasMore = ProductRepository.instance.lastRawCount >= _pageSize;
      _offset = ProductRepository.instance.lastRawCount;
      if (mounted)
        setState(() {
          allProducts = products;
          displayedProducts = List.from(products);
          _isLoading = false;
        });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadPopular() async {
    setState(() {
      _isLoading = true;
      _isNearbyMode = false;
      _isSearchMode = false;
      _offset = 0;
      _hasMore = false;
    });
    try {
      final products = await ProductRepository.instance.fetchPopular(
        categoryId: _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
        limit: _pageSize,
      );
      if (mounted)
        setState(() {
          allProducts = products;
          displayedProducts = List.from(products);
          _isLoading = false;
        });
    } catch (e) {
      debugPrint('❌ loadPopular: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onFilterModeChanged(ProductFilterMode mode) {
    setState(() => _filterMode = mode);
    switch (mode) {
      case ProductFilterMode.newest:
        _loadNewest();
        break;
      case ProductFilterMode.popular:
        _loadPopular();
        break;
      case ProductFilterMode.all:
        _loadProducts(refresh: true);
        break;
    }
  }

  Future<void> _loadMoreProducts() async {
    if (_isLoadingMore ||
        !_hasMore ||
        _isLoading ||
        _isNearbyMode ||
        _isSearchMode) return;
    _isLoadingMore = true;
    try {
      List<ProductModel> newProducts;
      if (_filterMode == ProductFilterMode.newest) {
        newProducts = await ProductRepository.instance.fetchNewest(
          categoryId:
              _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
          limit: _pageSize,
          offset: _offset,
        );
      } else if (_filterMode == ProductFilterMode.popular) {
        newProducts = await ProductRepository.instance.fetchPopular(
          categoryId:
              _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
          limit: _pageSize,
          offset: _offset,
        );
      } else {
        newProducts = await ProductRepository.instance.fetchProducts(
          offset: _offset,
          categoryId:
              _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
        );
        newProducts.shuffle();
      }
      if (_filterMode == ProductFilterMode.all) {
        _hasMore = newProducts.length == _pageSize;
        _offset += newProducts.length;
      } else {
        final raw = ProductRepository.instance.lastRawCount;
        _hasMore = raw >= _pageSize;
        _offset += raw;
      }
      if (newProducts.isNotEmpty && mounted) {
        allProducts.addAll(newProducts);
        _applyFilters();
      }
    } catch (e) {
      debugPrint('loadMore KATA: $e');
    } finally {
      _isLoadingMore = false;
    }
  }

  Future<void> _loadNearbyProducts() async {
    if (_searchQuery.isNotEmpty) {
      _searchController.clear();
      _searchQuery = '';
      _debounce?.cancel();
    }
    setState(() => _isLocating = true);
    final position = await ProductRepository.instance.getCurrentPosition();
    if (position == null) {
      if (mounted) {
        setState(() => _isLocating = false);
        final loc = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(loc.get('nearby_error')),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ));
      }
      return;
    }
    setState(() {
      _isLoading = true;
      _isNearbyMode = true;
      _isSearchMode = false;
      _hasMore = false;
      _filterMode = ProductFilterMode.all;
    });
    try {
      final products = await ProductRepository.instance.fetchProductsNearby(
        lat: position.latitude,
        lng: position.longitude,
        categoryId: _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
      );
      setState(() {
        allProducts = products;
        displayedProducts = List.from(products);
        _isLoading = false;
        _isLocating = false;
      });
      _applyFilters();
    } catch (e) {
      debugPrint('❌ loadNearbyProducts: $e');
      setState(() {
        _isLoading = false;
        _isLocating = false;
      });
    }
  }

  void _onSearchChanged(String q) {
    _searchQuery = q;
    _debounce?.cancel();
    if (q.trim().isEmpty) {
      setState(() => _isSearchMode = false);
      _loadProducts();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      if (!mounted) return;
      setState(() {
        _isLoading = true;
        _isSearchMode = true;
        _isNearbyMode = false;
        _hasMore = false;
      });
      try {
        final results = await ProductRepository.instance.searchProducts(
          query: q,
          categoryId:
              _selectedCategoryId.isNotEmpty ? _selectedCategoryId : null,
        );
        if (!mounted) return;
        _searchResults = results;
        setState(() {
          displayedProducts = List.from(results);
          _isLoading = false;
        });
        _applyFilters();
      } catch (e) {
        debugPrint('❌ searchProducts: $e');
        if (!mounted) return;
        setState(() {
          displayedProducts = [];
          _isLoading = false;
        });
      }
    });
  }

  void _onSearchClear() {
    _searchQuery = '';
    _debounce?.cancel();
    setState(() => _isSearchMode = false);
    switch (_filterMode) {
      case ProductFilterMode.newest:
        _loadNewest();
        break;
      case ProductFilterMode.popular:
        _loadPopular();
        break;
      case ProductFilterMode.all:
        _loadProducts();
        break;
    }
  }

  void _applyFilters() {
    List<ProductModel> source;
    if (_isSearchMode) {
      source = List.from(_searchResults);
    } else {
      source = List.from(allProducts);
    }
    List<ProductModel> result = source;

    // Баа фильтри
    result = result
        .where((p) =>
            p.price >= _filter.priceRange.start &&
            p.price <= _filter.priceRange.end)
        .toList();

    // Размер фильтри — товардын sizes тизмесинде дал келсе
    if (_filter.selectedSizes.isNotEmpty) {
      result = result.where((p) {
        if (p.sizes.isEmpty) return false;
        return _filter.selectedSizes.any((s) =>
            p.sizes.any((ps) => ps.trim().toLowerCase() == s.trim().toLowerCase()));
      }).toList();
    }

    // Түс фильтри — түс эки тилде тең бирдей ачкыч менен салыштырылат
    if (_filter.selectedColors.isNotEmpty) {
      result = result.where((p) {
        if (p.colors.isEmpty) return false;
        final keys = p.colors.map(ColorNames.keyOf).toSet();
        return _filter.selectedColors.any(keys.contains);
      }).toList();
    }

    // Дүң/чекене фильтри
    if (_filter.pricingType != 'all') {
      result = result.where((p) => p.pricingType == _filter.pricingType).toList();
    }

    // Акция фильтри
    if (_filter.onlyPromotion) {
      result = result.where((p) => p.hasPromotion).toList();
    }

    // Сорттоо
    switch (_filter.sortBy) {
      case 'price_asc':
        result.sort((a, b) => a.price.compareTo(b.price));
        break;
      case 'price_desc':
        result.sort((a, b) => b.price.compareTo(a.price));
        break;
      case 'rating':
        result.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
        break;
      case 'popular':
        result.sort((a, b) => b.viewsCount.compareTo(a.viewsCount));
        break;
      case 'newest':
        result.sort((a, b) => (b.createdAt ?? DateTime(0))
            .compareTo(a.createdAt ?? DateTime(0)));
        break;
      default:
        if (_isNearbyMode)
          result.sort((a, b) => (a.distanceKm ?? double.infinity)
              .compareTo(b.distanceKm ?? double.infinity));
        break;
    }
    setState(() => displayedProducts = result);
  }

  // ══════════════════════════════════════════════════════
  // ЖҮКТӨП АЛ БАННЕРИ — Play Store + App Store
  // ══════════════════════════════════════════════════════
  static const String _playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.dd.online';
  static const String _appStoreUrl =
      'https://apps.apple.com/kg/app/dd-online/id6830260768?l=ru';

  Future<void> _openStore(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // ignore: unused_element
  Widget _buildDownloadBanner(bool isDark) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1A1A2E), const Color(0xFF16213E)]
              : [const Color(0xFFF0F4FF), const Color(0xFFE8F0FE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color:
              isDark ? DD.accent.withOpacity(0.3) : DD.accent.withOpacity(0.15),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: DD.accent.withOpacity(isDark ? 0.15 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(
          children: [
            // Башкы текст
            ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                colors: [DD.accent2, DD.accent],
              ).createShader(bounds),
              child: const Text(
                'DD Online',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Колдонмону жүктөп ал',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),
            // Баскычтар
            Row(
              children: [
                // Google Play
                Expanded(
                  child: _StoreButton(
                    onTap: () => _openStore(_playStoreUrl),
                    icon: _GooglePlayIcon(),
                    label: 'Google Play',
                    sublabel: 'жүктөп ал',
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                // App Store
                Expanded(
                  child: _StoreButton(
                    onTap: () => _openStore(_appStoreUrl),
                    icon:
                        const Icon(Icons.apple, color: Colors.white, size: 28),
                    label: 'App Store',
                    sublabel: 'жүктөп ал',
                    isDark: isDark,
                    isApple: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _resetFilters() {
    setState(() {
      _filter = FilterOptions(
          priceRange: const RangeValues(0, 100000),
          selectedSizes: [],
          selectedColors: [],
          sortBy: 'default',
          pricingType: 'all',
          onlyPromotion: false);
    });
    _applyFilters();
  }

  /// Товарлардан уникалуу размерлер алат
  List<String> get _availableSizes {
    final allSizes = <String>{};
    for (final p in allProducts) {
      for (final s in p.sizes) {
        if (s.trim().isNotEmpty) allSizes.add(s.trim());
      }
    }
    final list = allSizes.toList();
    // Сандарды (36,37...) алдыга, андан соң тамгаларды (S,M,L...)
    list.sort((a, b) {
      final aNum = double.tryParse(a);
      final bNum = double.tryParse(b);
      if (aNum != null && bNum != null) return aNum.compareTo(bNum);
      if (aNum != null) return -1;
      if (bNum != null) return 1;
      return a.compareTo(b);
    });
    return list;
  }

  /// Товарлардан уникалуу түстөр (эки тилде тең бирдей ачкыч менен)
  List<String> get _availableColors {
    final keys = <String>{};
    for (final p in allProducts) {
      for (final c in p.colors) {
        if (c.trim().isEmpty) continue;
        keys.add(ColorNames.keyOf(c));
      }
    }
    return keys.toList()..sort();
  }

  void _openFilter() {
    FilterBottomSheet.show(
      context,
      initialOptions: _filter,
      availableSizes: _availableSizes,
      availableColors: _availableColors,
      onApply: (opts) {
        _filter = opts;
        _applyFilters();
      },
    );
  }

  String _filterModeLabel(AppLocalizations loc) {
    switch (_filterMode) {
      case ProductFilterMode.newest:
        return loc.get('newest');
      case ProductFilterMode.popular:
        return loc.get('popular');
      case ProductFilterMode.all:
        return '';
    }
  }

  Widget _glassButton({
    required Widget child,
    required VoidCallback onTap,
    bool active = false,
    Color? activeColor,
    double padding = 13,
    double radius = 18,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = activeColor ?? DD.accent;
    return _IosBtn(
      onTap: onTap,
      active: active,
      activeColor: color,
      padding: EdgeInsets.all(padding),
      radius: radius,
      isDark: isDark,
      child: child,
    );
  }

  // ══════════════════════════════════════════════════════
  // NAVBAR
  // ══════════════════════════════════════════════════════

  // ══════════════════════════════════════════════════════
  // HOME TAB мазмуну
  // ══════════════════════════════════════════════════════
  Widget _buildHomeTab(AppLocalizations loc, bool isDark) {
    final filterIconColor = isDark ? AppColors.grey400 : AppColors.grey600;
    final dividerColor =
        isDark ? HomeColors.cardBorder : const Color(0xFFEEEEEE);
    final appBarColor = isDark ? HomeColors.card : Colors.white;

    // ── Search + CategoryList бийиктиги (туруктуу sticky блок) ──
    // search(44+8padding) + divider(1) + pills(52) = ~105
    const double _searchCatH = 105.0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measureHeader();
    });

    return _HomeBodySlider(
      onOpenPanel: () => openSidePanel(context),
      child: Stack(
        children: [
          // ════════════════════════════════════════════
          // СКРОЛЛ МАЗМУН — CustomScrollView
          // ════════════════════════════════════════════
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels >= n.metrics.maxScrollExtent - 300)
                _loadMoreProducts();
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () async {
                if (_isNearbyMode) {
                  await _loadNearbyProducts();
                } else {
                  switch (_filterMode) {
                    case ProductFilterMode.newest:
                      await _loadNewest();
                      break;
                    case ProductFilterMode.popular:
                      await _loadPopular();
                      break;
                    case ProductFilterMode.all:
                      await _loadProducts(refresh: true);
                      break;
                  }
                }
              },
              color: DD.accent,
              displacement: 80,
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // ── Жогоруда бош орун (sticky header бийиктиги) ──
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: _headerH ??
                          (_titleVisible
                              ? _titleBarHeight + _searchCatH
                              : _searchCatH),
                    ),
                  ),

                  // ── Баскычтар сабы ──
                  // ── Баскычтар сабы — маалымат болгондо гана ──
                  if (_isSearchMode ||
                      _isNearbyMode ||
                      (_filterMode != ProductFilterMode.all && !_isLoading) ||
                      _filterCount > 0)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 15, 14, 10),
                        child: Row(
                          children: [
                            if (_isSearchMode && !_isLoading)
                              Flexible(
                                child: Text(
                                  '${displayedProducts.length} ${loc.get('results')}',
                                  style: AppTextStyles.bodyMedium.copyWith(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            if (_isNearbyMode && !_isLoading)
                              Flexible(
                                child: Text(
                                  '📍 ${displayedProducts.length} ${loc.get('nearby_count')}',
                                  style: AppTextStyles.bodyMedium.copyWith(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            if (_filterMode != ProductFilterMode.all &&
                                !_isSearchMode &&
                                !_isNearbyMode &&
                                !_isLoading)
                              Flexible(
                                child: Text(
                                  '${_filterModeLabel(loc)} · ${displayedProducts.length} шт',
                                  style: AppTextStyles.bodyMedium.copyWith(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            const Spacer(),
                            if (_filterCount > 0) ...[
                              const SizedBox(width: 8),
                              _IosLabelBtn(
                                onTap: _resetFilters,
                                icon: Icons.close,
                                label: loc.get('filter_reset'),
                                color: AppColors.error,
                                isDark: isDark,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  // ── Товарлар ──
                  if (_isLoading)
                    SliverFillRemaining(
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CircularProgressIndicator(
                                color: DD.accent, strokeWidth: 3),
                            const SizedBox(height: 16),
                            Text(loc.get('loading'),
                                style: const TextStyle(
                                    color: AppColors.grey500, fontSize: 14)),
                          ],
                        ),
                      ),
                    )
                  else if (displayedProducts.isEmpty)
                    SliverFillRemaining(
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('🔍', style: TextStyle(fontSize: 48)),
                            const SizedBox(height: 12),
                            Text(
                              _isSearchMode
                                  ? '"$_searchQuery" — ${loc.get('no_products')}'
                                  : loc.get('no_products'),
                              style: AppTextStyles.bodyMedium
                                  .copyWith(color: AppColors.grey500),
                              textAlign: TextAlign.center,
                            ),
                            if (_isSearchMode) ...[
                              const SizedBox(height: 8),
                              Text(loc.get('search_empty'),
                                  style: AppTextStyles.bodySmall
                                      .copyWith(color: AppColors.grey400)),
                            ],
                          ],
                        ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(10, 15, 10, 12),
                      // SliverGrid childAspectRatio колдонбойбуз — ал бардык
                      // картага бирдей бекитилген бийиктик берип, астында
                      // боштук калтырат. EqualHeightRow ар бир катардын
                      // бийиктигин ошол катардагы эң узун картага ылайыктайт.
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, rowIndex) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: EqualHeightRow(
                                spacing: 9,
                                children: [
                                  for (var col = 0; col < 2; col++)
                                    rowIndex * 2 + col <
                                            displayedProducts.length
                                        ? RepaintBoundary(
                                            key: ValueKey(displayedProducts[
                                                    rowIndex * 2 + col]
                                                .id),
                                            child: ProductCard(
                                              product: displayedProducts[
                                                  rowIndex * 2 + col],
                                              onTap: () => Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      ProductDetailScreen(
                                                          product:
                                                              displayedProducts[
                                                                  rowIndex * 2 +
                                                                      col]),
                                                ),
                                              ).then((_) => setState(() {})),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                ],
                              ),
                            );
                          },
                          childCount: (displayedProducts.length / 2).ceil(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ════════════════════════════════════════════
          // STICKY HEADER — экрандын жогору жагында туруктуу
          // ════════════════════════════════════════════
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                WidgetsBinding.instance.addPostFrameCallback(
                    (_) => mounted ? _measureHeader() : null);
                return true;
              },
              child: SizeChangedLayoutNotifier(
                key: _headerKey,
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(24)),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      color: appBarColor.withOpacity(0.75),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // ── DD Online блогу — анимация менен жашынат/чыгат ──
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOut,
                            height: _titleVisible ? _titleBarHeight : 0,
                            clipBehavior: Clip.hardEdge,
                            decoration: const BoxDecoration(),
                            child: SizedBox(
                              height: _titleBarHeight,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 20),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    // Дүкөн баскычы
                                    GestureDetector(
                                      onTap: () async {
                                        final uid = await SellerSessionService
                                            .instance
                                            .getSavedUid();
                                        if (!context.mounted) return;
                                        if (uid != null && uid.isNotEmpty) {
                                          await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    SellerDashboardScreen(
                                                        uid: uid),
                                              ));
                                        } else {
                                          await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    (supabase.auth.currentUser?.email
                                                                ?.endsWith('@dd-online-seller.local') ??
                                                            false)
                                                        ? const SellerLoginScreen()
                                                        : const SellerEntranceScreen(),
                                              ));
                                        }
                                        if (mounted) setState(() {});
                                      },
                                      child: Container(
                                        margin: const EdgeInsets.fromLTRB(
                                            8, 6, 4, 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 17, vertical: 11),
                                        decoration: BoxDecoration(
                                          color: DD.accent,
                                          borderRadius:
                                              BorderRadius.circular(DD.rPill),
                                          boxShadow: [
                                            BoxShadow(
                                              color: DD.accent.withOpacity(
                                                  isDark ? 0.35 : 0.30),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                              spreadRadius: -2,
                                            ),
                                          ],
                                        ),
                                        child: Text(loc.get('shop'),
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15)),
                                      ),
                                    ),
                                    // DD Online логотипи
                                    Expanded(
                                      child: GestureDetector(
                                        child: Center(
                                          child: ShaderMask(
                                            shaderCallback: (bounds) =>
                                                const LinearGradient(
                                              colors: [DD.accent2, DD.accent],
                                              begin: Alignment.centerLeft,
                                              end: Alignment.centerRight,
                                            ).createShader(bounds),
                                            child: const Text('DD Online',
                                                style: TextStyle(
                                                    fontSize: 26,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                    letterSpacing: -0.8)),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Коңгуроо
                                    GestureDetector(
                                      onTap: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                  builder: (_) =>
                                                      const NotificationsScreen()))
                                          .then((_) => _checkUnread()),
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(right: 12),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            Icon(Icons.notifications_outlined,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                                    .withOpacity(0.8),
                                                size: 26),
                                            if (_hasUnread)
                                              Positioned(
                                                top: 0,
                                                right: 0,
                                                child: Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration:
                                                      const BoxDecoration(
                                                          color:
                                                              AppColors.error,
                                                          shape:
                                                              BoxShape.circle),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // ── Search + баскычтар (дайыма туруктуу) ──
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                            child: Row(
                              children: [
                                Expanded(
                                    child: SearchBarWidget(
                                        controller: _searchController,
                                        onChanged: _onSearchChanged,
                                        onClear: _onSearchClear)),
                                const SizedBox(width: 8),
                                _glassButton(
                                  active: _isNearbyMode,
                                  onTap: _isLocating
                                      ? () {}
                                      : (_isNearbyMode
                                          ? () => _loadProducts(refresh: true)
                                          : _loadNearbyProducts),
                                  child: _isLocating
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2, color: DD.accent))
                                      : Icon(Icons.near_me_rounded,
                                          color: _isNearbyMode
                                              ? Colors.white
                                              : filterIconColor,
                                          size: 22),
                                ),
                                const SizedBox(width: 8),
                                _glassButton(
                                  active: _filterCount > 0,
                                  onTap: _openFilter,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Icon(Icons.tune_rounded,
                                          color: _filterCount > 0
                                              ? Colors.white
                                              : filterIconColor,
                                          size: 22),
                                      if (_filterCount > 0)
                                        Positioned(
                                          top: -6,
                                          right: -6,
                                          child: Container(
                                            width: 15,
                                            height: 15,
                                            decoration: const BoxDecoration(
                                                color: AppColors.error,
                                                shape: BoxShape.circle),
                                            child: Center(
                                                child: Text('$_filterCount',
                                                    style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.bold))),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: dividerColor),
                          const SizedBox(height: 6),

                          // ── CategoryList (дайыма туруктуу) ──
                          CategoryList(
                            onCategorySelected: (id) {
                              setState(() => _selectedCategoryId = id);
                              if (_isSearchMode && _searchQuery.isNotEmpty) {
                                _onSearchChanged(_searchQuery);
                              } else if (_isNearbyMode) {
                                _loadNearbyProducts();
                              } else {
                                _onFilterModeChanged(_filterMode);
                              }
                            },
                            onFilterModeChanged: _onFilterModeChanged,
                          ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ), // ← Container
                  ), // ← BackdropFilter
                ),
              ), // ← SizeChangedLayoutNotifier
            ), // ← NotificationListener
          ), // ← ClipRect
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════
  // BUILD
  // ══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (_currentTab != tabHome) {
          setState(() => _currentTab = tabHome);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            HomeBackground(isDark: isDark),

            // ── Мазмун ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              bottom: 0,
              child: Stack(
                children: [
                  Offstage(
                    offstage: _currentTab != tabHome,
                    child: _buildHomeTab(loc, isDark),
                  ),
                  _tabSlot(tabChat, () => const ChatListScreen(isSeller: false)),
                  _tabSlot(tabMap, () => const MapScreen()),
                  _tabSlot(tabFavorites, () => const FavoritesScreen()),
                  _tabSlot(tabSettings, () => const SettingsScreen()),
                ],
              ),
            ),

            // ── Калкып турган меню баскычы ──
            if (_currentTab == tabHome)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                right: 16,
                bottom: _navVisible
                    ? HomeBottomNav.navHeight + _navBottomPadding + 16
                    : 32,
                child: _MenuFab(onTap: () => openSidePanel(context)),
              ),

            // ── Navbar ──

            HomeBottomNav(
              currentTab: _currentTab,
              isVisible: _navVisible,
              totalUnreadChat: _totalUnreadChat,
              favCount: _favCount,
              bottomPadding: _navBottomPadding,
              onTabSelected: _switchTab,
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// _HomeBodySlider
// ══════════════════════════════════════════════════════
class _HomeBodySlider extends StatefulWidget {
  final Widget child;
  final VoidCallback onOpenPanel;
  const _HomeBodySlider({required this.child, required this.onOpenPanel});

  @override
  State<_HomeBodySlider> createState() => _HomeBodySliderState();
}

class _HomeBodySliderState extends State<_HomeBodySlider>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  double _progress = 0.0;
  bool _isDragging = false;
  static const double _openThreshold = 0.3;
  static const double _velocityThreshold = 500.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    _isDragging = true;
    _ctrl.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;
    final sw = MediaQuery.of(context).size.width;
    if (details.delta.dx < 0) {
      setState(() {
        _progress = (_progress - details.delta.dx / sw).clamp(0.0, 1.0);
        _ctrl.value = _progress;
      });
    }
  }

  void _onDragEnd(DragEndDetails details) {
    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0;
    if (_progress > _openThreshold || velocity < -_velocityThreshold) {
      _ctrl
          .animateTo(1.0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic)
          .then((_) {
        if (!mounted) return;
        setState(() => _progress = 0.0);
        _ctrl.value = 0.0;
        widget.onOpenPanel();
      });
    } else {
      _ctrl
          .animateTo(0.0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic)
          .then((_) {
        if (!mounted) return;
        setState(() => _progress = 0.0);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      behavior: HitTestBehavior.translucent,
      child: widget.child,
    );
  }
}

class RouteAwareSlide extends StatelessWidget {
  final Widget child;
  const RouteAwareSlide({super.key, required this.child});
  @override
  Widget build(BuildContext context) => child;
}

// ══════════════════════════════════════════════════════
// КАЛКЫП ТУРГАН МАБ БАСКЫЧ
// ══════════════════════════════════════════════════════
class _MenuFab extends StatefulWidget {
  final VoidCallback onTap;
  const _MenuFab({required this.onTap});

  @override
  State<_MenuFab> createState() => _MenuFabState();
}

class _MenuFabState extends State<_MenuFab> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 80),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                DD.accent2.withOpacity(0.90),
                DD.accent.withOpacity(0.90),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(DD.rPill),
            boxShadow: [
              BoxShadow(
                color: DD.accent.withOpacity(0.45),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(Icons.chevron_right_rounded,
              color: Colors.white, size: 32),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// iOS стил баскычтары
// ══════════════════════════════════════════════════════
class _IosBtn extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool active;
  final Color activeColor;
  final EdgeInsets padding;
  final double radius;
  final bool isDark;

  const _IosBtn({
    required this.child,
    required this.onTap,
    required this.active,
    required this.activeColor,
    required this.padding,
    required this.radius,
    required this.isDark,
  });

  @override
  State<_IosBtn> createState() => _IosBtnState();
}

class _IosBtnState extends State<_IosBtn> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.active
        ? widget.activeColor
        : (widget.isDark
            ? HomeColors.btnBg.withOpacity(0.55)
            : Colors.white.withOpacity(0.55));

    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 80),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: widget.active
                ? [
                    BoxShadow(
                        color: widget.activeColor.withOpacity(0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                        spreadRadius: -2)
                  ]
                : widget.isDark
                    ? []
                    : [
                        BoxShadow(
                            color: Colors.black.withOpacity(0.09),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                            spreadRadius: -2),
                        BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 3,
                            offset: const Offset(0, 1)),
                      ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _IosLabelBtn extends StatefulWidget {
  final VoidCallback? onTap;
  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;

  const _IosLabelBtn({
    required this.onTap,
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
  });

  @override
  State<_IosLabelBtn> createState() => _IosLabelBtnState();
}

class _IosLabelBtnState extends State<_IosLabelBtn> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? HomeColors.btnBg : Colors.white;

    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 80),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(45),
            boxShadow: widget.isDark
                ? [
                    BoxShadow(
                        color: HomeColors.glow1.withOpacity(0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 2))
                  ]
                : [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.09),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                        spreadRadius: -2),
                    BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 3,
                        offset: const Offset(0, 1)),
                  ],
            border: widget.isDark
                ? Border.all(color: HomeColors.btnBorder, width: 0.8)
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, color: widget.color, size: 14),
              const SizedBox(width: 5),
              Text(widget.label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: widget.color)),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// МАГАЗИН БАСКЫЧЫ (Play Store / App Store)
// ══════════════════════════════════════════════════════
class _StoreButton extends StatefulWidget {
  final VoidCallback onTap;
  final Widget icon;
  final String label;
  final String sublabel;
  final bool isDark;
  final bool isApple;

  const _StoreButton({
    required this.onTap,
    required this.icon,
    required this.label,
    required this.sublabel,
    required this.isDark,
    this.isApple = false,
  });

  @override
  State<_StoreButton> createState() => _StoreButtonState();
}

class _StoreButtonState extends State<_StoreButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 80),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: widget.isApple
                  ? [const Color(0xFF1C1C1E), const Color(0xFF3A3A3C)]
                  : [const Color(0xFF1A73E8), const Color(0xFF0D47A1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: (widget.isApple ? Colors.black : const Color(0xFF1A73E8))
                    .withOpacity(0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 28, height: 28, child: widget.icon),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.sublabel,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    widget.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// GOOGLE PLAY ЗНАЧОГУ
// ══════════════════════════════════════════════════════
class _GooglePlayIcon extends StatelessWidget {
  const _GooglePlayIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(28, 28),
      painter: _GooglePlayPainter(),
    );
  }
}

class _GooglePlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Google Play үч бурчтуктары
    final colors = [
      const Color(0xFF4FC3F7), // cyan
      const Color(0xFFAED581), // green
      const Color(0xFFFF8A65), // orange
      const Color(0xFFE57373), // red
    ];

    // Оң жакка карай үч бурчтук (play button shape)
    final path1 = Path()
      ..moveTo(0, h * 0.08)
      ..lineTo(w * 0.55, h * 0.5)
      ..lineTo(0, h * 0.92)
      ..close();

    final paint1 = Paint()
      ..shader = LinearGradient(
        colors: [colors[0], colors[1]],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path1, paint1);

    // Жогорку оң бурч
    final path2 = Path()
      ..moveTo(0, h * 0.08)
      ..lineTo(w * 0.55, h * 0.5)
      ..lineTo(w, h * 0.28)
      ..lineTo(w * 0.15, 0)
      ..close();
    canvas.drawPath(path2, Paint()..color = colors[0]);

    // Ылдыңкы оң бурч
    final path3 = Path()
      ..moveTo(0, h * 0.92)
      ..lineTo(w * 0.55, h * 0.5)
      ..lineTo(w, h * 0.72)
      ..lineTo(w * 0.15, h)
      ..close();
    canvas.drawPath(path3, Paint()..color = colors[2]);

    // Оң жак учу
    final path4 = Path()
      ..moveTo(w * 0.55, h * 0.5)
      ..lineTo(w, h * 0.28)
      ..lineTo(w, h * 0.72)
      ..close();
    canvas.drawPath(path4, Paint()..color = colors[3]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
