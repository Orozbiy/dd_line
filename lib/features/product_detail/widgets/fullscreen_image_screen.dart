// ══════════════════════════════════════════════════════
// FULLSCREEN IMAGE
// product_detail_screen.dart файлынан бөлүнүп чыгарылды.
//
// • Эки бармак менен чоңойтуу/кичирейтүү (pinch zoom) — жеңил, үзгүлтүксүз
// • Чоңойгондо — бардык багытка (өйдө/ылдый/оң/сол) эркин жылдырса болот
// • Эки жолу тийүү (double tap) — чоңойтуп/кайра кичирейтет
// • Чоңойбогон сүрөттү 1 бармак менен ылдый/өйдө сүрүп жабууга болот
// • Сүрүп бара жатканда фон тунукталат, жетишсиз сүрүлсө ордуна кайтат
// • Эки бармак тийгенде же zoom болуп турганда сүрүп жабуу иштебейт
// ══════════════════════════════════════════════════════
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../../core/dd_image_cache.dart';
import '../../../core/utils/image_utils.dart';

class FullscreenImageScreen extends StatefulWidget {
  final List<String> images;
  final int initialIndex;
  final String heroTag;
  const FullscreenImageScreen({
    super.key,
    required this.images,
    required this.initialIndex,
    required this.heroTag,
  });

  @override
  State<FullscreenImageScreen> createState() => _FullscreenImageScreenState();
}

class _FullscreenImageScreenState extends State<FullscreenImageScreen>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late int _currentIndex;

  // Zoom болуп жатканда PageView скроллун жана сүрүп жабууну өчүрөбүз.
  bool _isZoomed = false;

  // ── Сүрүп жабуу (Listener — gesture arena менен чатакташпайт) ──
  static const double _dismissDistance = 110;
  static const double _dismissVelocity = 800;
  double _dragY = 0;
  double _resetFrom = 0;
  int _pointerCount = 0;
  bool _multiTouched = false; // эки бармак тийген → бул жестте жабуу жок
  bool _pinching = false; // 2+ бармак тийип турат → PageView скролл өчөт
  bool _dismissing = false; // жест тик сүрүү деп аныкталды
  Offset _startPos = Offset.zero;
  final VelocityTracker _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);
  late final AnimationController _resetCtrl;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _precacheAround(_currentIndex));
    _resetCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200))
      ..addListener(() {
        setState(() {
          _dragY =
              _resetFrom * (1 - Curves.easeOut.transform(_resetCtrl.value));
        });
      });
  }

  @override
  void dispose() {
    _resetCtrl.dispose();
    _pageController.dispose();
    super.dispose();
  }

  // Кошуна сүрөттөрдү алдын ала жүктөйбүз — алмашканда дароо даяр болсун
  void _precacheAround(int index) {
    if (!mounted) return;
    for (final i in [index - 1, index + 1]) {
      if (i < 0 || i >= widget.images.length) continue;
      precacheImage(
        CachedNetworkImageProvider(widget.images[i],
            cacheManager: DDImageCache.manager),
        context,
      ).catchError((_) {});
    }
  }

  void _springBack() {
    if (_dragY == 0) return;
    _resetFrom = _dragY;
    _resetCtrl.forward(from: 0);
  }

  void _onPointerDown(PointerDownEvent e) {
    _pointerCount++;
    if (_pointerCount == 1) {
      _multiTouched = false;
      _dismissing = false;
      _startPos = e.position;
      _resetCtrl.stop();
      _velocity
        ..addPosition(e.timeStamp, e.position);
    } else {
      // 2-бармак тийди — pinch. Жабуу жестин токтотобуз.
      // Ошондой эле PageView'дин скроллун өчүрөбүз — pinch'ти "барак алмашуу"
      // деп туура эмес кабыл албашы үчүн.
      _multiTouched = true;
      if (!_pinching) setState(() => _pinching = true);
      if (_dismissing) {
        _dismissing = false;
        _springBack();
      }
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_pointerCount != 1 || _multiTouched || _isZoomed) return;
    _velocity.addPosition(e.timeStamp, e.position);
    if (!_dismissing) {
      final d = e.position - _startPos;
      // Тик багыт басымдуу болгондо гана баштайбыз
      if (d.dy.abs() > 14 && d.dy.abs() > d.dx.abs() * 1.6) {
        _dismissing = true;
        _dragY = d.dy;
        setState(() {});
      }
      return;
    }
    setState(() => _dragY += e.delta.dy);
  }

  void _onPointerEnd(PointerEvent e) {
    _pointerCount = (_pointerCount - 1).clamp(0, 10);
    if (_pointerCount == 0 && _pinching) setState(() => _pinching = false);
    if (_pointerCount != 0) return;
    if (_dismissing && !_multiTouched && !_isZoomed) {
      final v = _velocity.getVelocity().pixelsPerSecond.dy;
      final goingOut = (_dragY > 0 && v > _dismissVelocity) ||
          (_dragY < 0 && v < -_dismissVelocity);
      if (_dragY.abs() > _dismissDistance || goingOut) {
        _dismissing = false;
        Navigator.pop(context);
        return;
      }
    }
    _dismissing = false;
    _springBack();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    // 0 → 1: сүрүлгөн сайын фон тунукталат, сүрөт кичирейет
    final progress =
        (_dragY.abs() / (screenSize.height * 0.45)).clamp(0.0, 1.0);
    final bgOpacity = 1.0 - progress;
    final imageScale = 1.0 - progress * 0.25;
    final uiOpacity = (1.0 - progress * 2.5).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerEnd,
        onPointerCancel: _onPointerEnd,
        child: Stack(children: [
          // ── Фон (сүрүлгөндө тунукталат) ──
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withOpacity(bgOpacity)),
          ),

          // ── Сүрөттөр ──
          Transform.translate(
            offset: Offset(0, _dragY),
            child: Transform.scale(
              scale: imageScale,
              child: PageView.builder(
                controller: _pageController,
                physics: (_isZoomed || _dismissing || _pinching)
                    ? const NeverScrollableScrollPhysics()
                    : const ClampingScrollPhysics(),
                itemCount: widget.images.length,
                onPageChanged: (i) {
                  setState(() => _currentIndex = i);
                  _precacheAround(i);
                },
                itemBuilder: (context, index) {
                  return _ZoomableImage(
                    key: ValueKey('${widget.images[index]}_$index'),
                    url: widget.images[index],
                    screenSize: screenSize,
                    isHero: index == widget.initialIndex,
                    heroTag: widget.heroTag,
                    onZoomChanged: (zoomed) {
                      if (index != _currentIndex) return;
                      if (_isZoomed != zoomed) {
                        setState(() => _isZoomed = zoomed);
                      }
                    },
                  );
                },
              ),
            ),
          ),

          // ── Жабуу баскычы ──
          Opacity(
            opacity: uiOpacity,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20)),
                    child:
                        const Icon(Icons.close, color: Colors.white, size: 24),
                  ),
                ),
              ),
            ),
          ),

          // ── Индикатор (бир нече сүрөт болгондо) ──
          if (widget.images.length > 1)
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Opacity(
                opacity: uiOpacity,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(widget.images.length, (i) {
                    final active = i == _currentIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: active ? Colors.white : Colors.white38,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

// ── Жекелештирилген zoom виджети ──────────────────────
// Pinch zoom + эркин жылдыруу (InteractiveViewer) + double tap zoom.
class _ZoomableImage extends StatefulWidget {
  final String url;
  final Size screenSize;
  final bool isHero;
  final String heroTag;
  final ValueChanged<bool> onZoomChanged;

  const _ZoomableImage({
    super.key,
    required this.url,
    required this.screenSize,
    required this.isHero,
    required this.heroTag,
    required this.onZoomChanged,
  });

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  static const double _doubleTapScale = 2.5;

  final TransformationController _transformCtrl = TransformationController();
  late final AnimationController _anim;
  Animation<Matrix4>? _matrixAnim;
  Offset _tapPos = Offset.zero;
  bool _lastZoomed = false;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
    _anim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250))
      ..addListener(() {
        final m = _matrixAnim;
        if (m != null) _transformCtrl.value = m.value;
      });
  }

  void _onTransformChanged() {
    final zoomed = _transformCtrl.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _lastZoomed) {
      _lastZoomed = zoomed;
      widget.onZoomChanged(zoomed);
    }
  }

  void _onDoubleTap() {
    final current = _transformCtrl.value;
    final zoomed = current.getMaxScaleOnAxis() > 1.01;
    final Matrix4 end;
    if (zoomed) {
      end = Matrix4.identity();
    } else {
      // Тийген жерди борбор кылып чоңойтобуз
      final p = _tapPos;
      const s = _doubleTapScale;
      final tx = -p.dx * (s - 1);
      final ty = -p.dy * (s - 1);
      // translate(tx, ty) * scale(s)
      end = Matrix4(s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1);
    }
    _matrixAnim = Matrix4Tween(begin: current, end: end)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut));
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = CachedNetworkImage(
      cacheManager: DDImageCache.manager,
      imageUrl: widget.url,
      width: widget.screenSize.width,
      height: widget.screenSize.height,
      fit: BoxFit.contain,
      fadeInDuration: const Duration(milliseconds: 120),
      // Толук сүрөт жүктөлгүчө — кичине (кэштеги) нускасын дароо көрсөтөбүз,
      // ошондо zoom/сүрүү дароо иштейт.
      placeholder: (_, __) => CachedNetworkImage(
        cacheManager: DDImageCache.manager,
        imageUrl: toCloudinaryThumb(widget.url, width: 800),
        width: widget.screenSize.width,
        height: widget.screenSize.height,
        fit: BoxFit.contain,
        fadeInDuration: Duration.zero,
        placeholder: (_, __) => const Center(
            child: CircularProgressIndicator(color: Colors.white)),
        errorWidget: (_, __, ___) => const Center(
            child: Icon(Icons.image_not_supported_outlined,
                color: Colors.white54, size: 64)),
      ),
      errorWidget: (_, __, ___) => const Center(
          child: Icon(Icons.image_not_supported_outlined,
              color: Colors.white54, size: 64)),
    );

    return GestureDetector(
      onDoubleTapDown: (d) => _tapPos = d.localPosition,
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformCtrl,
        minScale: 1.0,
        maxScale: 5.0,
        // Чоңойгондо сүрөттүн четине чейин эркин жылдырууга болот
        boundaryMargin: EdgeInsets.zero,
        clipBehavior: Clip.none,
        child: widget.isHero ? Hero(tag: widget.heroTag, child: image) : image,
      ),
    );
  }
}
