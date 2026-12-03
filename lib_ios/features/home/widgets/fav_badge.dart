// lib/features/home/widgets/fav_badge.dart
// ── Избранный санагычы бар жүрөкчө иконасы (Figma стили) ──

import 'package:flutter/material.dart';
import '../../../config/theme/dd_design.dart';

class FavBadge extends StatelessWidget {
  final int count;
  final bool active;

  /// Иконканын түсү (берилбесе: active ? мандарин : subText).
  final Color? iconColor;

  /// Толтурулган жүрөкчө (берилбесе: active менен бирдей).
  final bool? filled;

  const FavBadge({
    super.key,
    required this.count,
    required this.active,
    this.iconColor,
    this.filled,
  });

  @override
  Widget build(BuildContext context) {
    final p = DDPalette.of(context);
    final isFilled = filled ?? active;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(
          isFilled ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: 26,
          color: iconColor ?? (active ? const Color(0xFFFF7A30) : p.subText),
        ),

        // ── Badge — 0 болсо жашырылат ──
        if (count > 0)
          Positioned(
            top: -6,
            right: -8,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: DD.accent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: p.card,
                  width: 1.5,
                ),
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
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
