import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../config/theme/app_colors.dart';
import '../../../config/theme/app_text_styles.dart';
import '../../../core/app_localizations.dart';
import '../../../core/dd_image_cache.dart';
import '../../../core/supabase_client.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../data/models/product_model.dart';

String _thumbUrl(String url, {int width = 480}) {
  if (url.isEmpty) return url;
  if (!url.contains('cloudinary')) return url;
  return url.replaceFirst('/upload/', '/upload/w_$width,q_auto,f_auto/');
}

/// «Сунушталгандар» — "Окшош товарлар" бүткөндөн кийин чыгат.
/// Категориясына карабай, БАРДЫК товарлардан аралаштырылган тизме.
/// Scroll астына жакындаганда автоматтык 20+20 pagination.
class RecommendedProductsSection extends StatefulWidget {
  final String currentProductId;

  /// Ушул сатуучунун (дүкөндүн) товарлары гана көрсөтүлөт
  final String shopId;
  final Widget Function(ProductModel product)? productBuilder;

  /// Сырткы ScrollController — scroll астына жакындаганда дагы жүктөйт
  final ScrollController? scrollController;

  const RecommendedProductsSection({
    super.key,
    required this.currentProductId,
    required this.shopId,
    this.productBuilder,
    this.scrollController,
  });

  @override
  State<RecommendedProductsSection> createState() =>
      _RecommendedProductsSectionState();
}

class _RecommendedProductsSectionState
    extends State<RecommendedProductsSection> {
  final List<ProductModel> _products = [];
  bool _loading = true;
  bool _loadingMore = false;

  static const int _pageSize = 20; // Бир жолу 20 товар
  static const int _maxFetch = 50; // Максимум 50 товар

  int _showCount = _pageSize; // Азырынча канча товар көрсөтүлөт

  @override
  void initState() {
    super.initState();
    _load();
    // Сырткы ScrollController бар болсо — scroll listener кошобуз
    widget.scrollController?.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_onScroll);
    super.dispose();
  }

  /// Scroll астына жакындаганда дагы 20 товар кошот
  void _onScroll() {
    final sc = widget.scrollController;
    if (sc == null || !sc.hasClients) return;
    // Баракчанын астынан 300px калганда — дагы жүктөйт
    final nearBottom = sc.position.pixels >= sc.position.maxScrollExtent - 300;
    if (nearBottom && !_loadingMore && _showCount < _products.length) {
      _showMore();
    }
  }

  /// Дагы 20 товар көрсөт
  void _showMore() {
    if (_loadingMore) return;
    setState(() {
      _loadingMore = true;
    });
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) {
        setState(() {
          _showCount = (_showCount + _pageSize).clamp(0, _products.length);
          _loadingMore = false;
        });
      }
    });
  }

  Future<void> _load() async {
    if (widget.shopId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final data = await supabase
          .from('products')
          .select('*, stores(store_name)')
          .eq('is_active', true)
          .eq('store_id', widget.shopId)
          .neq('id', widget.currentProductId)
          .order('created_at', ascending: false)
          .limit(_maxFetch);

      final list = (data as List)
          .cast<Map<String, dynamic>>()
          .map((row) => ProductModel.fromMap(row))
          .toList();

      if (mounted) {
        setState(() {
          _products
            ..clear()
            ..addAll(list.take(_maxFetch));
        });
      }
    } catch (e) {
      debugPrint('RecommendedProductsSection _load: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_products.isEmpty && !_loading) return const SizedBox.shrink();

    final loc = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visibleCount = _showCount.clamp(0, _products.length);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(
            children: [
              const Icon(Icons.storefront_rounded,
                  size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                loc.locale.languageCode == 'ru'
                    ? 'Товары продавца'
                    : 'Сатуучунун товарлары',
                style: AppTextStyles.headingMedium,
              ),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.primary,
                ),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (context, i) => _RecommendedCard(
                product: _products[i],
                isDark: isDark,
                cur: loc.get('currency'),
                productBuilder: widget.productBuilder,
              ),
            ),
          ),
          // ── Дагы жүктөлүп жатат индикатор (scroll кылганда) ──
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _RecommendedCard extends StatelessWidget {
  final ProductModel product;
  final bool isDark;
  final String cur;
  final Widget Function(ProductModel)? productBuilder;

  const _RecommendedCard({
    required this.product,
    required this.isDark,
    required this.cur,
    this.productBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final hasDiscount = product.hasPromotion &&
        product.discountedPrice != null &&
        product.discountedPrice! < product.price;

    final cardColor = isDark ? const Color(0xFF1A1C2E) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF2A2C3E) : const Color(0xFFE5E7EB);
    final placeholderColor =
        isDark ? const Color(0xFF23253A) : const Color(0xFFF3F4F6);

    return GestureDetector(
      onTap: () {
        final screen = productBuilder?.call(product);
        if (screen != null) {
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(builder: (_) => screen),
          );
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    cacheManager: DDImageCache.manager,
                    imageUrl: _thumbUrl(product.imageUrl),
                    fit: BoxFit.cover,
                    fadeInDuration: const Duration(milliseconds: 120),
                    memCacheWidth: 480,
                    placeholder: (_, __) => const ShimmerLoading(),
                    errorWidget: (_, __, ___) => Container(
                      color: placeholderColor,
                      child: const Icon(Icons.image_not_supported_outlined,
                          color: AppColors.grey300),
                    ),
                  ),
                  if (hasDiscount)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '-${((1 - product.discountedPrice! / product.price) * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelMedium
                        .copyWith(height: 1.3, fontSize: 15),
                  ),
                  const SizedBox(height: 5),
                  if (hasDiscount) ...[
                    Text(
                      '${product.discountedPrice!.toStringAsFixed(0)} $cur',
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      '${product.price.toStringAsFixed(0)} $cur',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.grey400,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: AppColors.grey400,
                      ),
                    ),
                  ] else
                    Text(
                      '${product.price.toStringAsFixed(0)} $cur',
                      style: AppTextStyles.labelLarge
                          .copyWith(color: AppColors.primary, fontSize: 17),
                    ),
                  if ((product.rating ?? 0) > 0) ...[
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.star_rounded,
                          color: Colors.amber, size: 13),
                      const SizedBox(width: 2),
                      Text(
                        product.rating!.toStringAsFixed(1),
                        style: AppTextStyles.labelSmall
                            .copyWith(color: AppColors.grey500, fontSize: 16),
                      ),
                      if ((product.ratingCount ?? 0) > 0)
                        Text(
                          ' (${product.ratingCount})',
                          style: AppTextStyles.labelSmall
                              .copyWith(color: AppColors.grey400, fontSize: 16),
                        ),
                    ]),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
