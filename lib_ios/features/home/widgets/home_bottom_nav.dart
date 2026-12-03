// ignore_for_file: unnecessary_import

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../config/theme/dd_design.dart';
import '../../../core/app_localizations.dart';
import '../widgets/fav_badge.dart';
import 'nav_lens.dart';

const int tabHome = 0;
const int tabChat = 1;
const int tabMap = 2;
const int tabFavorites = 3;
const int tabSettings = 4;
const int _tabCount = 5;

/// Мандарин түс (навбардагы тамчы жана активдүү белгилер)
const Color _mandarin = Color(0xFFFF7A30);

/// Катардын 3 көрүнүшү:
///  base    — линзанын сыртындагы жөнөкөй (бардыгы өчүк) катар
///  lens    — линзанын ичине кирүүчү (бардыгы активдүү түстө) катар → текстура
///  classic — эски стиль (шейдер жүктөлбөсө кайтуучу запас вариант)
enum _RowMode { base, lens, classic }

/// Төмөнкү 5 баскыч — суюк айнек линза (Telegram iOS стили).
///
/// ✦ Активдүү баскычтын үстүндө айнек капсула жүрөт: ичиндеги иконка/текст
///   чоңоюп, четинде сынып көрүнөт (shaders/lens.frag).
/// ✦ Басып кармаганда линза чоңоет; манжаны сүрсөң — артынан жылат.
/// ✦ Шейдер колдоого алынбаса — мурдагы мандарин тамчы көрүнөт.
class HomeBottomNav extends StatefulWidget {
  final int currentTab;
  final bool isVisible;
  final int totalUnreadChat;
  final int favCount;
  final double bottomPadding;
  final ValueChanged<int> onTabSelected;

  /// Ар бир чыныгы тийүүдө (ошол эле табга кайра басканда да) чакырылат.
  final ValueChanged<int>? onTabTapped;

  const HomeBottomNav({
    super.key,
    required this.currentTab,
    required this.isVisible,
    required this.totalUnreadChat,
    required this.favCount,
    required this.bottomPadding,
    required this.onTabSelected,
    this.onTabTapped,
  });

  /// Капсуланын бийиктиги.
  static const double navHeight = 62.0;

  /// Капсуланын четтеринен аралыгы.
  static const double sideMargin = 20.0;

  /// Капсуланын экрандын астынан аралыгы (safe-area дан 14px төмөн).
  static double bottomGap(double bottomPadding) =>
      (bottomPadding - 14).clamp(10.0, 60.0).toDouble();

  /// Капсула экрандын астынан канчалык бийиктикти ээлейт (FAB ж.б. үчүн).
  static double footprint(double bottomPadding) =>
      navHeight + bottomGap(bottomPadding);

  @override
  State<HomeBottomNav> createState() => _HomeBottomNavState();
}

class _HomeBottomNavState extends State<HomeBottomNav>
    with TickerProviderStateMixin {
  int? _touchedIndex;

  // ── Линзанын позициясы (таб бирдигинде, 0..4) — пружина башкарат ──
  late final AnimationController _pos;
  // ── Басуу анимациясы: 0 = бош, 1 = манжа басып турат ──
  late final AnimationController _press;
  double _downDx = 0;
  bool _dragging = false;
  int _downIndex = -1;
  bool _slid = false;

  // ── Шейдер жана текстура ──
  ui.FragmentShader? _shader;
  final ValueNotifier<ui.Image?> _image = ValueNotifier<ui.Image?>(null);
  final GlobalKey _srcKey = GlobalKey();
  bool _capturing = false;
  bool _captureAgain = false;
  double _lastWidth = 0;
  bool? _lastDark;
  Locale? _lastLocale;

  static const SpringDescription _spring = SpringDescription(
    mass: 1,
    stiffness: 1000,
    damping: 64, // ≥ 2·√k — тербөөсүз, жылмакай токтойт
  );

  bool get _lensReady => _shader != null && _image.value != null;

  // Ар бир баскычтын жазуусунун туурасы (px) — линза жазууга батышы үчүн
  List<double> _labelW = const [];

  void _measureLabels(AppLocalizations loc) {
    const keys = ['home', 'chat', 'map_title', 'favorites', 'settings'];
    _labelW = [
      for (final k in keys)
        (TextPainter(
          text: TextSpan(
            text: loc.get(k),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
          ),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout())
            .width,
    ];
  }

  /// Линзанын кыймылы: 0 = токтоп турат, 1 = басылып/тез жылып жатат.
  double _motionValue() {
    final v = (_pos.velocity.abs() / 6.0).clamp(0.0, 1.0).toDouble();
    return math.max(_pressValue(), v);
  }

  @override
  void initState() {
    super.initState();
    _pos = AnimationController.unbounded(
      vsync: this,
      value: widget.currentTab.toDouble(),
    );
    _press = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _image.addListener(_onImageChanged);
    _loadShader();
  }

  Future<void> _loadShader() async {
    final program = await NavLensShader.load();
    if (!mounted || program == null) return;
    setState(() => _shader = program.fragmentShader());
    _scheduleCapture();
  }

  void _onImageChanged() {
    // Биринчи текстура келгенде классикадан линзага өтөбүз
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = DDPalette.of(context).isDark;
    final locale = Localizations.maybeLocaleOf(context);
    if (_lastDark != dark || _lastLocale != locale) {
      _lastDark = dark;
      _lastLocale = locale;
      _scheduleCapture();
    }
  }

  @override
  void didUpdateWidget(covariant HomeBottomNav old) {
    super.didUpdateWidget(old);
    if (old.currentTab != widget.currentTab && _touchedIndex == null) {
      _springTo(widget.currentTab.toDouble());
    }
    if (old.totalUnreadChat != widget.totalUnreadChat ||
        old.favCount != widget.favCount) {
      _scheduleCapture();
    }
  }

  @override
  void dispose() {
    _image.removeListener(_onImageChanged);
    _image.value?.dispose();
    _image.dispose();
    _shader?.dispose();
    _pos.dispose();
    _press.dispose();
    super.dispose();
  }

  // ── Текстураны (иконка+тексттердин сүрөтү) кайра тартуу ──
  // Тек тиркеме/тема/тил/сан өзгөргөндө гана чакырылат — жылганда эмес.
  void _scheduleCapture() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _capture() async {
    if (!mounted || _shader == null) return;
    if (_capturing) {
      _captureAgain = true;
      return;
    }
    final ro = _srcKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return;
    _capturing = true;
    try {
      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
      final img = await ro.toImage(pixelRatio: dpr.toDouble());
      if (!mounted) {
        img.dispose();
        return;
      }
      final old = _image.value;
      _image.value = img;
      old?.dispose();
    } catch (e) {
      debugPrint('⚠️ nav lens capture: $e');
    } finally {
      _capturing = false;
      if (_captureAgain) {
        _captureAgain = false;
        _scheduleCapture();
      }
    }
  }

  void _springTo(double target) {
    _pos.animateWith(
      SpringSimulation(_spring, _pos.value, target, _pos.velocity),
    );
  }

  int _indexAtDx(double dx, double totalWidth) {
    if (totalWidth <= 0) return widget.currentTab;
    final segment = totalWidth / _tabCount;
    final idx = (dx / segment).floor();
    return idx.clamp(0, _tabCount - 1);
  }

  void _setTouched(int idx) {
    if (_touchedIndex == idx) return;
    if (_touchedIndex != null) _slid = true; // башка баскычка жылды
    HapticFeedback.selectionClick();
    setState(() => _touchedIndex = idx);
  }

  void _touchDown(double dx, double totalWidth) {
    _slid = false;
    _downDx = dx;
    _dragging = false;
    final idx = _indexAtDx(dx, totalWidth);
    _downIndex = idx;
    _setTouched(idx);
    _springTo(idx.toDouble());
    _press.forward();
  }

  void _touchMove(double dx, double totalWidth) {
    if (!_dragging) {
      if ((dx - _downDx).abs() < 8) return;
      _dragging = true;
    }
    final tabW = totalWidth / _tabCount;
    _pos.stop();
    _pos.value = (dx / tabW - 0.5).clamp(0.0, _tabCount - 1.0).toDouble();
    _setTouched(_indexAtDx(dx, totalWidth));
  }

  void _release(double dx, double totalWidth) {
    final idx = _dragging
        ? _indexAtDx(dx, totalWidth)
        : (_touchedIndex ?? _indexAtDx(dx, totalWidth));
    final wasTap = !_slid && idx == _downIndex;
    _dragging = false;
    setState(() => _touchedIndex = null);
    _pos.stop();
    _springTo(idx.toDouble());
    _press.reverse();
    if (widget.currentTab != idx) widget.onTabSelected(idx);
    if (wasTap) widget.onTabTapped?.call(idx);
  }

  void _endTouch() {
    _dragging = false;
    if (_touchedIndex != null) {
      setState(() => _touchedIndex = null);
    }
    _pos.stop();
    _springTo(widget.currentTab.toDouble());
    _press.reverse();
  }

  // ── Линзанын тик бурчтугу: позиция + жылуу ылдамдыгына жараша создуу + басуу ──
  Rect _capsule(Size size) {
    final tabW = size.width / _tabCount;
    final v = _pos.velocity; // таб/сек
    final stretch = (v.abs() * 0.012).clamp(0.0, 0.25).toDouble();
    final press = _pressValue();

    // Туурасы: бардык баскычта бирдей — эң узун жазууга ылайыкталат
    // (эң узун жазуунун туурасы + боштук), жылганда өлчөмү өзгөрбөйт.
    final fit = _labelW.length == _tabCount
        ? _labelW.reduce(math.max) + 26
        : 0.0;
    var base = math.max(tabW - 2, fit);

    // Четки баскычтарда (Башкы, Жөндөөлөр) линза бир аз кыскараак — сулуураак.
    // Жазуу дагы батып турат (өз жазуусунун туурасы + боштук).
    if (_labelW.length == _tabCount) {
      final pos = _pos.value.clamp(0.0, _tabCount - 1.0).toDouble();
      final i0 = pos.floor();
      final i1 = math.min(i0 + 1, _tabCount - 1);
      double widthAt(int i) {
        final edge = i == 0 || i == _tabCount - 1;
        return edge ? math.max(base - 12, _labelW[i] + 22) : base;
      }

      base = ui.lerpDouble(widthAt(i0), widthAt(i1), pos - i0)!;
    }

    final w = math.min(base + tabW * stretch + 8 * press, size.width);
    final h = 54.0 + 4 * press;
    // Капсула катардын чегинен чыкпайт
    final cx = ((_pos.value + 0.5) * tabW).clamp(w / 2, size.width - w / 2);
    return Rect.fromCenter(
        center: Offset(cx.toDouble(), size.height / 2), width: w, height: h);
  }

  double _pressValue() => Curves.easeOutCubic.transform(_press.value);

  // ── Катарды куруу ──
  Widget _buildRow(_RowMode mode, DDPalette p, AppLocalizations loc,
      int shownTab, bool dark) {
    final lensColor = NavLensStyle.contentColor(dark);
    // Активдүү эмес баскычтар: күндүз кара, түнкүсүн ак
    final inactive = dark ? Colors.white : const Color(0xFF111111);

    Color colorFor(bool active) {
      switch (mode) {
        case _RowMode.base:
          return inactive;
        case _RowMode.lens:
          return lensColor;
        case _RowMode.classic:
          return active ? _mandarin : inactive;
      }
    }

    Widget item(int i, IconData on, IconData off, String key) {
      final active =
          mode == _RowMode.lens || (mode == _RowMode.classic && shownTab == i);
      return _NavButton(
        icon: Icon(active ? on : off, size: 26, color: colorFor(active)),
        label: loc.get(key),
        isActive: active,
        color: colorFor(active),
      );
    }

    final chatActive = mode == _RowMode.lens ||
        (mode == _RowMode.classic && shownTab == tabChat);
    final favActive = mode == _RowMode.lens ||
        (mode == _RowMode.classic && shownTab == tabFavorites);

    return Row(
      children: [
        item(tabHome, Icons.home_rounded, Icons.home_outlined, 'home'),
        _NavButton(
          icon: _ChatBadgeIcon(
            unreadCount: widget.totalUnreadChat,
            filled: chatActive,
            iconColor: colorFor(chatActive),
            palette: p,
          ),
          label: loc.get('chat'),
          isActive: chatActive,
          color: colorFor(chatActive),
        ),
        item(tabMap, Icons.storefront_rounded, Icons.storefront_outlined,
            'map_title'),
        _NavButton(
          icon: FavBadge(
            count: widget.favCount,
            active: false,
            filled: favActive,
            iconColor: colorFor(favActive),
          ),
          label: loc.get('favorites'),
          isActive: favActive,
          color: colorFor(favActive),
        ),
        item(tabSettings, Icons.settings_rounded, Icons.settings_outlined,
            'settings'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final p = DDPalette.of(context);
    final shownTab = _touchedIndex ?? widget.currentTab;
    final lensOn = _lensReady;
    _measureLabels(loc);

    final gap = HomeBottomNav.bottomGap(widget.bottomPadding);

    return AnimatedPositioned(
      duration: widget.isVisible
          ? const Duration(milliseconds: 300)
          : const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      left: HomeBottomNav.sideMargin,
      right: HomeBottomNav.sideMargin,
      bottom: widget.isVisible ? gap : -(HomeBottomNav.navHeight + gap + 40),
      child: Container(
        height: HomeBottomNav.navHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(HomeBottomNav.navHeight / 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(p.isDark ? 0.30 : 0.10),
              blurRadius: 24,
              offset: const Offset(0, 8),
              spreadRadius: -4,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(HomeBottomNav.navHeight / 2),
          // Арткы фон матовый (frosted): күчтүү blur + тыгыз толтуруу
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 32, sigmaY: 32),
            child: Container(
              decoration: BoxDecoration(
                // Матовый: түнкүсүн карамтыл, күндүзү ак
                color: p.isDark
                    ? Colors.black.withOpacity(0.42)
                    : Colors.white.withOpacity(0.55),
                borderRadius:
                    BorderRadius.circular(HomeBottomNav.navHeight / 2),
                border: Border.all(
                  color: p.isDark
                      ? Colors.white.withOpacity(0.16)
                      : Colors.black.withOpacity(0.10),
                  width: 0.8,
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final tabW = totalWidth / _tabCount;
                  final panelSize = Size(totalWidth, HomeBottomNav.navHeight);

                  // Туурасы өзгөрсө (экран буруу) — текстураны жаңылайбыз
                  if ((totalWidth - _lastWidth).abs() > 0.5) {
                    _lastWidth = totalWidth;
                    _scheduleCapture();
                  }

                  return Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) =>
                        _touchDown(e.localPosition.dx, totalWidth),
                    onPointerMove: (e) =>
                        _touchMove(e.localPosition.dx, totalWidth),
                    onPointerUp: (e) =>
                        _release(e.localPosition.dx, totalWidth),
                    onPointerCancel: (_) => _endTouch(),
                    child: Stack(
                      children: [
                        if (!lensOn) ...[
                          // ── ЗАПАС: мандарин тамчы + эски катар ──
                          AnimatedBuilder(
                            animation: _pos,
                            builder: (context, _) {
                              final v = _pos.velocity;
                              final stretch =
                                  (v.abs() * 0.012).clamp(0.0, 0.25).toDouble();
                              final w = tabW * (0.80 + stretch);
                              final h =
                                  HomeBottomNav.navHeight - 14 - (stretch * 6);
                              final cx = (_pos.value + 0.5) * tabW;
                              return Positioned(
                                left: cx - w / 2,
                                top: (HomeBottomNav.navHeight - h) / 2,
                                width: w,
                                height: h,
                                child: _DropletPill(
                                    isDark: p.isDark,
                                    pressed: _touchedIndex != null),
                              );
                            },
                          ),
                          Positioned.fill(
                            child: _buildRow(
                                _RowMode.classic, p, loc, shownTab, p.isDark),
                          ),
                        ] else ...[
                          // ── 1) Тирүү катар: линзанын ордун кесип салабыз ──
                          Positioned.fill(
                            child: ClipPath(
                              clipper: ExcludeCapsuleClipper(
                                capsuleOf: _capsule,
                                reclip: Listenable.merge([_pos, _press]),
                              ),
                              child: _buildRow(
                                  _RowMode.base, p, loc, shownTab, p.isDark),
                            ),
                          ),
                          // ── 2) Линза: шейдер капсуланын ичин тартат ──
                          Positioned.fill(
                            child: IgnorePointer(
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  size: panelSize,
                                  painter: NavLensPainter(
                                    shader: _shader!,
                                    image: _image,
                                    capsuleOf: _capsule,
                                    pressOf: _pressValue,
                                    motionOf: _motionValue,
                                    style: NavLensStyle.of(p.isDark),
                                    repaint: Listenable.merge(
                                        [_pos, _press, _image]),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                        // ── 3) Текстуранын булагы: экрандан сырткары жайгашат,
                        //       RepaintBoundary.toImage() ушуну сүрөткө алат ──
                        if (_shader != null)
                          Positioned(
                            left: 0,
                            top: -(HomeBottomNav.navHeight + 40),
                            width: totalWidth,
                            height: HomeBottomNav.navHeight,
                            child: IgnorePointer(
                              child: ExcludeSemantics(
                                child: RepaintBoundary(
                                  key: _srcKey,
                                  child: _buildRow(_RowMode.lens, p, loc,
                                      shownTab, p.isDark),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// Мандарин тамчы — запас вариант (шейдер жүктөлбөсө гана көрүнөт)
// ══════════════════════════════════════════════════════
class _DropletPill extends StatelessWidget {
  final bool isDark;
  final bool pressed;
  const _DropletPill({required this.isDark, required this.pressed});

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: pressed ? 1.06 : 1.0,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(40),
          color: _mandarin.withOpacity(0.20),
          border: Border.all(
            color: _mandarin.withOpacity(isDark ? 0.45 : 0.40),
            width: 0.9,
          ),
          boxShadow: [
            BoxShadow(
              color: _mandarin.withOpacity(0.28),
              blurRadius: 14,
              spreadRadius: -2,
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// БИРДИКТЕЙ БАСКЫЧ — таза көрсөтмө гана (gesture жогорудагы Listener'де)
// ══════════════════════════════════════════════════════
class _NavButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final bool isActive;
  final bool isTouched;
  final Color color;

  const _NavButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.color,
  }) : isTouched = false;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Center(
            child: AnimatedScale(
              scale: isTouched ? 0.88 : 1.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    icon,
                    const SizedBox(height: 3),
                    // Жазуу эч качан кесилбейт ("Тандамалар" толук көрүнөт):
                    // батпаса бир аз кичирейет
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              isActive ? FontWeight.w800 : FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// Чат иконкасы + окулбаган санагыч
// ══════════════════════════════════════════════════════
class _ChatBadgeIcon extends StatelessWidget {
  final int unreadCount;
  final bool filled;
  final Color iconColor;
  final DDPalette palette;

  const _ChatBadgeIcon({
    required this.unreadCount,
    required this.filled,
    required this.iconColor,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(
          filled
              ? Icons.chat_bubble_rounded
              : Icons.chat_bubble_outline_rounded,
          size: 26,
          color: iconColor,
        ),
        if (unreadCount > 0)
          Positioned(
            top: -6,
            right: -8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              decoration: BoxDecoration(
                color: DD.accent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color:
                      palette.isDark ? const Color(0xFF15120F) : Colors.white,
                  width: 1.5,
                ),
              ),
              child: Text(
                unreadCount > 99 ? '99+' : '$unreadCount',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
