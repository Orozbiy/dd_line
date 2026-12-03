import 'package:flutter/material.dart';
import '../../../config/theme/app_colors.dart';
import '../../../config/theme/app_text_styles.dart';
import '../../../core/app_localizations.dart';
import '../models/category_model.dart';
import 'dart:ui';

enum ProductFilterMode { all, newest, popular }

class CategoryList extends StatefulWidget {
  final Function(String) onCategorySelected;
  final Function(ProductFilterMode)? onFilterModeChanged;

  const CategoryList({
    super.key,
    required this.onCategorySelected,
    this.onFilterModeChanged,
  });

  @override
  State<CategoryList> createState() => _CategoryListState();
}

class _CategoryListState extends State<CategoryList> {
  String? _selectedCategoryId;
  String? _selectedSubId;
  String? _selectedSubSubId;
  late List<CategoryModel> _categories;
  ProductFilterMode _filterMode = ProductFilterMode.all;

  @override
  void initState() {
    super.initState();
    _categories = CategoryModel.getCategories();
  }

  CategoryModel? get _selectedCategory {
    if (_selectedCategoryId == null) return null;
    try {
      return _categories.firstWhere((c) => c.id == _selectedCategoryId);
    } catch (_) {
      return null;
    }
  }

  SubCategoryModel? get _selectedSub {
    final cat = _selectedCategory;
    if (cat == null || _selectedSubId == null) return null;
    try {
      return cat.subcategories.firstWhere((s) => s.id == _selectedSubId);
    } catch (_) {
      return null;
    }
  }

  void _onCategoryTap(CategoryModel cat) {
    setState(() {
      if (_selectedCategoryId == cat.id) {
        _selectedCategoryId = null;
        _selectedSubId = null;
        _selectedSubSubId = null;
        _filterMode = ProductFilterMode.all;
        widget.onFilterModeChanged?.call(ProductFilterMode.all);
        widget.onCategorySelected('');
      } else {
        _selectedCategoryId = cat.id;
        _selectedSubId = null;
        _selectedSubSubId = null;
        widget.onCategorySelected(cat.id);
      }
    });
  }

  void _onSubCategoryTap(SubCategoryModel sub) {
    setState(() {
      if (_selectedSubId == sub.id) {
        _selectedSubId = null;
        _selectedSubSubId = null;
        widget.onCategorySelected(_selectedCategoryId ?? '');
      } else {
        _selectedSubId = sub.id;
        _selectedSubSubId = null;
        if (sub.id.endsWith('_1')) {
          widget.onCategorySelected(_selectedCategoryId ?? '');
        } else {
          widget.onCategorySelected(sub.id);
        }
      }
    });
  }

  void _onSubSubCategoryTap(SubCategoryModel subSub) {
    setState(() {
      if (_selectedSubSubId == subSub.id) {
        _selectedSubSubId = null;
        widget.onCategorySelected(_selectedSubId ?? '');
      } else {
        _selectedSubSubId = subSub.id;
        widget.onCategorySelected(subSub.id);
      }
    });
  }

  void _openCategorySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.1),
      builder: (_) => _CategoryBottomSheet(
        categories: _categories,
        selectedId: _selectedCategoryId,
        onSelected: (cat) {
          Navigator.pop(context);
          _onCategoryTap(cat);
        },
      ),
    );
  }

  void _setFilterMode(ProductFilterMode mode) {
    if (_filterMode == mode) {
      setState(() => _filterMode = ProductFilterMode.all);
      widget.onFilterModeChanged?.call(ProductFilterMode.all);
    } else {
      setState(() => _filterMode = mode);
      widget.onFilterModeChanged?.call(mode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc    = AppLocalizations.of(context);
    final cat    = _selectedCategory;
    final sub    = _selectedSub;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveBg    = isDark ? const Color(0xFF2C2C2C) : AppColors.grey100;
    final inactiveColor = isDark ? AppColors.grey400 : AppColors.grey600;

    // ── Баскычтардын кеңдиги: активдүүсү кеңейет, калгандары кичирейет ──
    final isCatActive = _selectedCategoryId != null;
    final isNewActive = _filterMode == ProductFilterMode.newest;
    final isPopActive = _filterMode == ProductFilterMode.popular;
    final rowW = MediaQuery.of(context).size.width - 12 - 10; // четтери+аралык
    const activeWeight = 1.3;
    final weights = [
      isCatActive ? activeWeight : 1.0,
      isNewActive ? activeWeight : 1.0,
      isPopActive ? activeWeight : 1.0,
    ];
    final wSum = weights.reduce((a, b) => a + b);
    final widths = weights.map((w) => rowW * w / wSum).toList();
    final minW = widths.reduce((a, b) => a < b ? a : b);

    // ── Текст бирдей өлчөмдө: эң кууш баскычка эң узун жазуу батканча ──
    final availW = minW - 28 - 4;
    double pillFont = 14;
    for (final s in [
      loc.get('cat_label'),
      loc.get('cat_newest'),
      loc.get('cat_popular'),
    ]) {
      final tp = TextPainter(
        text: TextSpan(
            text: s,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
      if (tp.width > availW) {
        final f = 14 * availW / tp.width;
        if (f < pillFont) pillFont = f;
      }
    }
    pillFont = pillFont.clamp(10.0, 14.0).toDouble();

    final activeCatColor = cat != null
        ? Color(int.parse('0xFF${cat.color}'))
        : AppColors.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ══════════════════════════════════════════
        // 1-ДЕҢГЭЭЛ: Негизги категория + Filter pills
        // ══════════════════════════════════════════
        SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: pillFont),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (context, f, _) => Row(
            children: [
              _AnimW(width: widths[0], child: _PillButton(
                fontSize: f,
                icon: Icons.grid_view_rounded,
                emoji: cat?.icon,
                imageAsset: 'assets/icons/icon_category_3d.png',
                label: _selectedCategoryId != null
                    ? (cat?.localizedName(loc.locale.languageCode) ??
                        loc.get('cat_label'))
                    : loc.get('cat_label'),
                isActive: _selectedCategoryId != null,
                activeColor: activeCatColor,
                inactiveBg: inactiveBg,
                inactiveColor: inactiveColor,
                showClose: _selectedCategoryId != null,
                onTap: _openCategorySheet,
              )),
              const SizedBox(width: 5),
              _AnimW(width: widths[1], child: _PillButton(
                fontSize: f,
                icon: Icons.fiber_new_rounded,
                imageAsset: 'assets/icons/icon_new_products_3d.png',
                label: loc.get('cat_newest'),
                isActive: _filterMode == ProductFilterMode.newest,
                activeColor: AppColors.primary,
                inactiveBg: inactiveBg,
                inactiveColor: inactiveColor,
                onTap: () => _setFilterMode(ProductFilterMode.newest),
              )),
              const SizedBox(width: 5),
              _AnimW(width: widths[2], child: _PillButton(
                fontSize: f,
                icon: Icons.trending_up_rounded,
                imageAsset: 'assets/icons/icon_popular_3d.png',
                label: loc.get('cat_popular'),
                isActive: _filterMode == ProductFilterMode.popular,
                activeColor: const Color(0xFFD97706),
                inactiveBg: inactiveBg,
                inactiveColor: inactiveColor,
                onTap: () => _setFilterMode(ProductFilterMode.popular),
              )),
            ],
          ))),
        ),

        // ══════════════════════════════════════════
        // 2-ДЕҢГЭЭЛ: SubCategory тилкеси
        // ══════════════════════════════════════════
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          child: cat != null && cat.subcategories.isNotEmpty
              ? _PillRow(
                  key: ValueKey('sub_${cat.id}'),
                  items: cat.subcategories,
                  selectedId: _selectedSubId ?? '${cat.id}_1',
                  activeColor: activeCatColor,
                  isDark: isDark,
                  topMargin: 8,
                  onTap: _onSubCategoryTap,
                )
              : const SizedBox.shrink(),
        ),

        // ══════════════════════════════════════════
        // 3-ДЕҢГЭЭЛ: SubSubCategory тилкеси
        // ══════════════════════════════════════════
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          child: sub != null && sub.hasSubItems
              ? _PillRow(
                  key: ValueKey('subsub_${sub.id}'),
                  items: sub.subItems,
                  selectedId: _selectedSubSubId ?? '',
                  activeColor: activeCatColor,
                  isDark: isDark,
                  topMargin: 4,
                  isSubSub: true,
                  onTap: _onSubSubCategoryTap,
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _AnimW extends StatelessWidget {
  final double width;
  final Widget child;
  const _AnimW({required this.width, required this.child});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: width,
        child: child,
      );
}

// ══════════════════════════════════════════════════════════
// Pill баскычы (1-деңгээл)
// ══════════════════════════════════════════════════════════
class _PillButton extends StatelessWidget {
  final IconData icon;
  final String? emoji;
  // 3D-стилдеги өзүнчө PNG иконка (берилсе, icon/emoji ордуна ушул көрсөтүлөт)
  final String? imageAsset;
  final String label;
  final bool isActive;
  final Color activeColor;
  final Color inactiveBg;
  final Color inactiveColor;
  final bool showClose;
  final double fontSize;
  final VoidCallback onTap;

  const _PillButton({
    required this.fontSize,
    required this.icon,
    this.emoji,
    this.imageAsset,
    required this.label,
    required this.isActive,
    required this.activeColor,
    required this.inactiveBg,
    required this.inactiveColor,
    this.showClose = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Нейтрал көгүш — бардык pill бирдей стилде
    const neutralBlue = Color(0xFF3B82F6);
    final activeBg     = neutralBlue.withOpacity(isDark ? 0.30 : 0.18);
    final activeBorder = neutralBlue.withOpacity(isDark ? 0.60 : 0.45);
    final inactiveBgC  = neutralBlue.withOpacity(isDark ? 0.08 : 0.06);
    final inactiveBorderC = neutralBlue.withOpacity(isDark ? 0.20 : 0.15);
    final activeTextC  = isDark ? Colors.white : const Color(0xFF1E3A5F);
    final inactiveTextC = isDark
        ? Colors.white.withOpacity(0.75)
        : const Color(0xFF1E3A5F).withOpacity(0.70);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 48,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: isActive ? activeBg : inactiveBgC,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? activeBorder : inactiveBorderC,
            width: isActive ? 1.5 : 1.0,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: neutralBlue.withOpacity(0.20),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  )
                ]
              : [],
        ),
        child: Stack(
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.none,
          children: [
            // ── Сүрөт — баскычтын арткы фонунда чоң, жарым-өткөрүмдүү ──
            if (!(isActive && emoji != null) && imageAsset != null)
              Positioned(
                left: -6,
                top: -10,
                bottom: -10,
                child: Opacity(
                  opacity: isActive ? 0.55 : 0.40,
                  child: Image.asset(imageAsset!, fit: BoxFit.contain),
                ),
              ),
            // ── Текст сүрөттүн үстүнөн, бир сапта жазылат ──
            Padding(
              padding: EdgeInsets.only(
                left: imageAsset != null && !(isActive && emoji != null)
                    ? 28
                    : 8,
                right: 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isActive && emoji != null) ...[
                    Text(emoji!, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 6),
                  ] else if (imageAsset == null) ...[
                    Icon(icon,
                        size: 18,
                        color: isActive ? activeTextC : inactiveTextC),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.labelLarge.copyWith(
                        color: isActive ? activeTextC : inactiveTextC,
                        fontSize: fontSize,
                        fontWeight:
                            isActive ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (showClose) ...[
                    const SizedBox(width: 3),
                    Icon(Icons.close_rounded,
                        size: 14, color: activeTextC.withOpacity(0.8)),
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

// ══════════════════════════════════════════════════════════
// Pill тизмеси (2 жана 3-деңгээл) — "айнек тамчы" тандоо индикатору
//
// Бардык чиптер жалпы жука тректин ичинде турат. Тандалган чиптин
// астында бир гана айнек тамчы жүрөт: чипти тандаганда ал жылмакай
// жылып, кеңдигин да өзгөртөт (навбардагы тамчы сыяктуу).
// ══════════════════════════════════════════════════════════
class _PillRow extends StatefulWidget {
  final List<SubCategoryModel> items;
  final String selectedId;
  final Color activeColor;
  final bool isDark;
  final double topMargin;
  final bool isSubSub;
  final Function(SubCategoryModel) onTap;

  const _PillRow({
    super.key,
    required this.items,
    required this.selectedId,
    required this.activeColor,
    required this.isDark,
    required this.topMargin,
    required this.onTap,
    this.isSubSub = false,
  });

  @override
  State<_PillRow> createState() => _PillRowState();
}

class _PillRowState extends State<_PillRow> {
  final ScrollController _sc = ScrollController();

  // ── ТУУРАЛОО ПАРАМЕТРЛЕРИ ──
  static const Color _blue = Color(0xFF3B82F6); // тамчынын түсү
  static const double _gap = 4;                 // чиптердин ортосундагы аралык
  static const double _pad = 4;                 // трек ичиндеги чет аралык
  static const int _moveMs = 340;               // тамчынын жылуу ылдамдыгы

  List<double> _lefts = const [];
  List<double> _widths = const [];
  int _lastIdx = 0;

  @override
  void didUpdateWidget(covariant _PillRow old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
    }
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!mounted || !_sc.hasClients) return;
    final idx = widget.items.indexWhere((e) => e.id == widget.selectedId);
    if (idx < 0 || idx >= _lefts.length) return;
    final center = 12 + _pad + _lefts[idx] + _widths[idx] / 2;
    final target = (center - _sc.position.viewportDimension / 2)
        .clamp(0.0, _sc.position.maxScrollExtent)
        .toDouble();
    _sc.animateTo(target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final lang = loc.locale.languageCode;
    final scaler = MediaQuery.textScalerOf(context);
    final isDark = widget.isDark;
    final isSubSub = widget.isSubSub;

    final double rowHeight = isSubSub ? 40 : 44;
    final double chipH = rowHeight - _pad * 2;
    final double fontSize = isSubSub ? 11.5 : 12.5;
    final double iconSize = isSubSub ? 13.0 : 14.0;
    final double padH = isSubSub ? 11 : 13;

    // ── Ар чиптин кеңдигин алдын ала өлчөйбүз (тамчы так отурушу үчүн) ──
    double measure(String text, TextStyle st) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: st),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      return tp.width;
    }

    final widths = <double>[];
    final lefts = <double>[];
    double x = 0;
    for (final item in widget.items) {
      final textW = measure(item.localizedName(lang),
          TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700));
      final iconW = measure(item.icon, TextStyle(fontSize: iconSize));
      final arrow = (!isSubSub && item.hasSubItems) ? 3.0 + 14.0 : 0.0;
      final w = padH * 2 + iconW + 5 + textW + arrow + 4;
      lefts.add(x);
      widths.add(w);
      x += w + _gap;
    }
    _lefts = lefts;
    _widths = widths;
    final contentW = widths.isEmpty ? 0.0 : x - _gap;

    final idx = widget.items.indexWhere((e) => e.id == widget.selectedId);
    if (idx >= 0) _lastIdx = idx;
    final di = _lastIdx.clamp(0, widths.isEmpty ? 0 : widths.length - 1);
    final dropLeft = widths.isEmpty ? 0.0 : _pad + lefts[di];
    final dropW = widths.isEmpty ? 0.0 : widths[di];

    final trackBg = _blue.withValues(alpha: isDark ? 0.08 : 0.06);
    final trackBorder = _blue.withValues(alpha: isDark ? 0.20 : 0.16);
    final selText = isDark ? Colors.white : const Color(0xFF1E3A5F);
    final unselText = isDark
        ? Colors.white.withValues(alpha: 0.75)
        : const Color(0xFF1E3A5F).withValues(alpha: 0.70);

    return SizedBox(
      height: rowHeight + widget.topMargin,
      child: Padding(
        padding: EdgeInsets.only(top: widget.topMargin),
        child: SingleChildScrollView(
          controller: _sc,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            width: contentW + _pad * 2,
            height: rowHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // ── Трек (жалпы жука айнек фон) ──
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: trackBg,
                      borderRadius: BorderRadius.circular(rowHeight / 2),
                      border: Border.all(color: trackBorder, width: 1),
                    ),
                  ),
                ),

                // ── Айнек тамчы: тандалган чиптин астына жылат ──
                AnimatedPositioned(
                  duration: const Duration(milliseconds: _moveMs),
                  curve: Curves.easeOutCubic,
                  left: dropLeft,
                  top: _pad,
                  width: dropW,
                  height: chipH,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: idx >= 0 ? 1 : 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(chipH / 2),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _blue.withValues(alpha: isDark ? 0.46 : 0.34),
                            _blue.withValues(alpha: isDark ? 0.26 : 0.18),
                          ],
                        ),
                        border: Border.all(
                          color: (isDark ? Colors.white : _blue)
                              .withValues(alpha: isDark ? 0.30 : 0.50),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _blue.withValues(alpha: 0.30),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                      // Үстүнкү жеңил жалтыроо (айнек эффекти)
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(chipH / 2),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: FractionallySizedBox(
                            heightFactor: 0.5,
                            widthFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white
                                        .withValues(alpha: isDark ? 0.14 : 0.40),
                                    Colors.white.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // ── Чиптер (тамчынын үстүндө) ──
                Positioned(
                  left: _pad,
                  top: _pad,
                  child: Row(
                    children: [
                      for (int i = 0; i < widget.items.length; i++) ...[
                        if (i > 0) const SizedBox(width: _gap),
                        _chip(widget.items[i], widths[i], chipH, i == idx,
                            lang, fontSize, iconSize, selText, unselText),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(SubCategoryModel item, double w, double h, bool selected,
      String lang, double fontSize, double iconSize, Color selText,
      Color unselText) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onTap(item),
      child: SizedBox(
        width: w,
        height: h,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(item.icon, style: TextStyle(fontSize: iconSize)),
              const SizedBox(width: 5),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? selText : unselText,
                ),
                child: Text(item.localizedName(lang), maxLines: 1),
              ),
              if (!widget.isSubSub && item.hasSubItems) ...[
                const SizedBox(width: 3),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: selected
                      ? selText.withValues(alpha: 0.8)
                      : _blue.withValues(alpha: 0.50),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// Bottom Sheet — Категория тандоо
// ══════════════════════════════════════════════════════════
class _CategoryBottomSheet extends StatelessWidget {
  final List<CategoryModel> categories;
  final String? selectedId;
  final Function(CategoryModel) onSelected;

  const _CategoryBottomSheet({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final loc      = AppLocalizations.of(context);
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final maxH     = MediaQuery.of(context).size.height * 0.85;
    final bgColor  = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final handleColor = isDark ? const Color(0xFF3A3A3A) : AppColors.grey300;
    final textColor   = isDark ? Colors.white : AppColors.black;

    // ── Бардык item үчүн бирдей: өтө аз көгүш прозрачный фон ──
    // Тандалган: категориянын түсү, тандалбаган: жарым-өткөрүмдүү нейтрал
    const neutralBg      = Color(0xFF3B82F6); // нейтрал көгүш

    const borderAlpha    = 0.18;             // border жакшы көрүнсүн

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          constraints: BoxConstraints(maxHeight: maxH),
          decoration: BoxDecoration(
            color: bgColor.withValues(alpha: 0.70),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: handleColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  loc.get('cat_select'),
                  style: AppTextStyles.headingSmall.copyWith(color: textColor),
                ),
              ),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.75,
                  ),
                  itemCount: categories.length,
                  itemBuilder: (_, idx) {
                    final cat        = categories[idx];
                    final catColor   = Color(int.parse('0xFF${cat.color}'));
                    final isSelected = selectedId == cat.id;

                    return GestureDetector(
                      onTap: () => onSelected(cat),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? catColor.withValues(alpha: 0.85)
                                : neutralBg.withValues(alpha: borderAlpha),
                            width: isSelected ? 2.5 : 1.0,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: catColor.withValues(alpha: 0.35),
                                    blurRadius: 12,
                                    offset: const Offset(0, 3),
                                  )
                                ]
                              : [],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Column(
                            children: [
                              // ── Жогору: сүрөт толук ──
                              Expanded(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    cat.imagePath != null
                                        ? Image.asset(
                                            cat.imagePath!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                _catFallback(catColor, cat.icon),
                                          )
                                        : _catFallback(catColor, cat.icon),
                                    if (isSelected)
                                      Container(
                                        color: catColor.withValues(alpha: 0.20),
                                      ),
                                  ],
                                ),
                              ),
                              // ── Ылдый: категория аты ──
                              Container(
                                width: double.infinity,
                                color: isDark
                                    ? const Color(0xFF1A1A2E)
                                    : const Color(0xFFF0F0F0),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 3, vertical: 5),
                                child: Text(
                                  cat.localizedName(loc.locale.languageCode),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? catColor
                                        : (isDark ? Colors.white70 : Colors.black87),
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _catFallback(Color color, String icon) {
    return Container(
      width: double.infinity,
      height: 60,
      color: color.withValues(alpha: 0.12),
      child: Center(
        child: Text(icon, style: const TextStyle(fontSize: 26)),
      ),
    );
  }
}