// ══════════════════════════════════════════════════════════════════
//  НАВБАР ЛИНЗАСЫ — Telegram iOS стилиндеги суюк айнек эффекти
//
//  Бул файлда:
//   • NavLensShader  — shaders/lens.frag'ты бир жолу жүктөйт (кэш)
//   • NavLensStyle   — бардык тууралоочу параметрлер (ушул жерден өзгөртөсүң)
//   • NavLensPainter — капсуланы шейдер менен тартат
//   • ExcludeCapsuleClipper — тирүү катардан капсуланын ордун кесип салат
//
//  Иштөө принциби:
//   1) Иконка+тексттердин "линзанын түсүндөгү" көчүрмөсү бир жолу
//      RepaintBoundary.toImage() менен текстурага айландырылат (кэш).
//   2) Шейдер ошол текстураны капсуланын ичинде чоңойтуп/сындырып тартат.
//   3) Капсула жылганда ТЕК шейдер кайра чийилет — виджеттер кайра
//      курулбайт, текстура кайра тартылбайт. Ошондуктан 60/120 fps.
// ══════════════════════════════════════════════════════════════════
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../config/theme/dd_design.dart';

/// shaders/lens.frag'ты бир гана жолу жүктөйт. Шейдер колдоого алынбаса
/// (же компиляция ката берсе) null кайтарат — анда навбар эски тамчыга
/// кайтат, тиркеме кулабайт.
class NavLensShader {
  NavLensShader._();

  static Future<ui.FragmentProgram?>? _future;

  static Future<ui.FragmentProgram?> load() => _future ??= _load();

  static Future<ui.FragmentProgram?> _load() async {
    try {
      return await ui.FragmentProgram.fromAsset('shaders/lens.frag');
    } catch (e) {
      debugPrint('⚠️ lens.frag жүктөлгөн жок, эски тамчы колдонулат: $e');
      return null;
    }
  }
}

/// ТУУРАЛООЧУ ПАРАМЕТРЛЕР — линзанын көрүнүшүн ушул жерден өзгөртөсүң.
@immutable
class NavLensStyle {
  /// Борбордогу чоңойтуу. 1.0 = чоңойтуусуз, 1.15 = 15% чоң.
  final double magnification;

  /// Манжа менен басып турганда чоңойтуу (Telegram'да басканда линза чоңоет).
  final double magnificationPressed;

  /// Четинин "сынуучу" зонасынын калыңдыгы (px). Чоң = жумшак, кең сынуу.
  final double bevel;

  /// Четинде мазмунду канчалык кысуу/бурмалоо (px). 0 = сынуу жок.
  final double refraction;

  /// Кызыл/көк каналдардын бөлүнүшү (px). 0 = радуга чети жок.
  final double chroma;

  /// Жеңил блюр радиусу (px). 0 = блюр жок.
  final double blur;

  /// Четиндеги жарык сызыгынын жукалыгы (px).
  final double rimWidth;

  /// Жарык сызыгынын күчү (0..1).
  final double rimStrength;

  /// Айнектин ак пардасынын күчү (0..1).
  final double veil;

  /// Каршы четиндеги көлөкө (жарык теманы үчүн, 0..1).
  final double shade;

  /// Боёк түсү. Alpha каналы = боёктун күчү.
  final Color tint;

  /// Капсуланын айланасындагы жаркыроо (glow).
  final Color glow;

  /// Rim (жарык сызыгы) түсү.
  final Color rim;

  const NavLensStyle({
    required this.magnification,
    required this.magnificationPressed,
    required this.bevel,
    required this.refraction,
    required this.chroma,
    required this.blur,
    required this.rimWidth,
    required this.rimStrength,
    required this.veil,
    required this.shade,
    required this.tint,
    required this.glow,
    required this.rim,
  });

  /// Түнкү режим: караңгы айнек, мандарин боёк.
  static const NavLensStyle dark = NavLensStyle(
    magnification: 1.0,
    magnificationPressed: 1.05,
    bevel: 9,
    refraction: 3.5,
    chroma: 0.5,
    blur: 0.8,
    rimWidth: 1.6,
    rimStrength: 0.75,
    veil: 0.06,
    shade: 0.0,
    tint: Color(0x3DFF7A30), // DD.accent2, ~24%
    glow: Color(0x33FF7A30),
    rim: Colors.white,
  );

  /// Күндүзгү режим: ак айнек, жеңил көлөкө.
  static const NavLensStyle light = NavLensStyle(
    magnification: 1.0,
    magnificationPressed: 1.05,
    bevel: 9,
    refraction: 3.5,
    chroma: 0.5,
    blur: 0.8,
    rimWidth: 1.6,
    rimStrength: 0.9,
    veil: 0.30,
    shade: 0.14,
    tint: Color(0x29FF7A30), // DD.accent, ~16%
    glow: Color(0x24FF7A30),
    rim: Colors.white,
  );

  static NavLensStyle of(bool isDark) => isDark ? dark : light;

  /// Линзанын ичиндеги иконка/тексттин түсү (текстурага ушул түс менен тартылат).
  static Color contentColor(bool isDark) =>
      isDark ? const Color(0xFFFF9A5C) : DD.accent;
}

/// Капсуланы шейдер менен тартат. Аны кайра чийүүнү [repaint] башкарат
/// (пружина, басуу анимациясы, текстура) — build() чакырылбайт.
class NavLensPainter extends CustomPainter {
  NavLensPainter({
    required this.shader,
    required this.image,
    required this.capsuleOf,
    required this.pressOf,
    required this.motionOf,
    required this.style,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ui.FragmentShader shader;
  final ValueListenable<ui.Image?> image;
  final Rect Function(Size size) capsuleOf;
  final double Function() pressOf;

  /// 0 = линза токтоп турат (жазуу түз), 1 = жылып/басылып жатат.
  final double Function() motionOf;
  final NavLensStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final img = image.value;
    if (img == null || size.isEmpty) return;

    final r = capsuleOf(size);
    final press = pressOf();
    final motion = motionOf();
    // Токтоп турганда сынуу дээрлик жок — жазуулар түз; жылганда гана сынат
    final refraction = style.refraction * (0.12 + 0.88 * motion);
    final mag =
        ui.lerpDouble(style.magnification, style.magnificationPressed, press)!;

    // ── Капсуланын айланасындагы жумшак жаркыроо ──
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.inflate(1), Radius.circular(r.shortestSide / 2)),
      Paint()
        ..color = style.glow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );

    // ── Шейдер uniform'дору (lens.frag'тагы тартип менен бирдей!) ──
    shader
      ..setFloat(0, size.width) // uSize
      ..setFloat(1, size.height)
      ..setFloat(2, r.center.dx) // uLens: cx, cy, hw, hh
      ..setFloat(3, r.center.dy)
      ..setFloat(4, r.width / 2)
      ..setFloat(5, r.height / 2)
      ..setFloat(6, mag) // uA: чоңойтуу, чет, сынуу, chroma
      ..setFloat(7, style.bevel)
      ..setFloat(8, refraction)
      ..setFloat(9, style.chroma)
      ..setFloat(10, style.blur) // uB: блюр, rim жукалыгы, rim күчү, парда
      ..setFloat(11, style.rimWidth)
      ..setFloat(12, style.rimStrength)
      ..setFloat(13, style.veil)
      ..setFloat(14, style.tint.red / 255.0) // uTint
      ..setFloat(15, style.tint.green / 255.0)
      ..setFloat(16, style.tint.blue / 255.0)
      ..setFloat(17, style.tint.opacity)
      ..setFloat(18, style.rim.red / 255.0) // uRim
      ..setFloat(19, style.rim.green / 255.0)
      ..setFloat(20, style.rim.blue / 255.0)
      ..setFloat(21, style.shade)
      ..setImageSampler(0, img);

    // Бүт катар чийилет (FlutterFragCoord ушул координатада иштейт);
    // капсуланын сыртында шейдер дароо тунук кайтарат — арзан.
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant NavLensPainter old) =>
      old.style != style || old.shader != shader || old.image != image;
}

/// Тирүү катардан капсуланын ордун кесип салат — ошол жерде линза
/// (чоңойгон версия) көрүнөт, экөө кабатталып "эки жолу" көрүнбөйт.
class ExcludeCapsuleClipper extends CustomClipper<Path> {
  ExcludeCapsuleClipper({
    required this.capsuleOf,
    required Listenable reclip,
  }) : super(reclip: reclip);

  final Rect Function(Size size) capsuleOf;

  @override
  Path getClip(Size size) {
    final r = capsuleOf(size);
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()
        ..addRRect(
            RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide / 2))),
    );
  }

  @override
  bool shouldReclip(covariant ExcludeCapsuleClipper old) => true;
}
