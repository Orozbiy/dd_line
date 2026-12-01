import 'package:flutter/material.dart';
import '../../../config/theme/dd_design.dart';
import '../models/story_model.dart';

/// Жаңылык (story) картасы — кирүүдөн мурунку көрүнүш.
/// Тик тик бурчтук карта: сүрөт фон, көрүлбөгөнү — жаркыраган градиент чек,
/// көрүлгөнү — ичке боз чек жана бир аз күңүртүлгөн. Түнкү/күндүзгү режимге ылайык.
class StoryCircleButton extends StatelessWidget {
  final StoryModel story;
  final VoidCallback onTap;

  const StoryCircleButton({
    super.key,
    required this.story,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isViewed = story.isViewed;

    const double w = 74;
    const double h = 100;
    const double ring = 2.5;
    const double gap = 2;
    const double outerR = 20;
    final innerR = outerR - ring;

    final viewedRing =
        isDark ? Colors.white.withOpacity(0.18) : const Color(0xFFD6D8DE);
    final gapColor = isDark ? const Color(0xFF15161A) : Colors.white;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: w,
        height: h,
        child: Container(
          padding: const EdgeInsets.all(ring),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(outerR),
            gradient: isViewed ? null : DD.accentGradient,
            color: isViewed ? viewedRing : null,
            boxShadow: isViewed
                ? null
                : [
                    BoxShadow(
                      color: DD.accent.withOpacity(isDark ? 0.35 : 0.30),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                      spreadRadius: -3,
                    ),
                  ],
          ),
          child: Container(
            padding: const EdgeInsets.all(gap),
            decoration: BoxDecoration(
              color: gapColor,
              borderRadius: BorderRadius.circular(innerR),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(innerR - gap),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  story.mediaUrl.isNotEmpty
                      ? Image.network(
                          story.mediaUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const _DefaultStoryIcon(),
                        )
                      : const _DefaultStoryIcon(),

                  // ── Ылдый жагына күңүрт градиент (жазуу окулушу үчүн) ──
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withOpacity(0.0),
                            Colors.black.withOpacity(0.0),
                            Colors.black.withOpacity(0.72),
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // ── Көрүлгөн болсо бир аз күңүртөбүз ──
                  if (isViewed)
                    Positioned.fill(
                      child: ColoredBox(
                          color: Colors.black.withOpacity(isDark ? 0.35 : 0.18)),
                    ),

                  // ── Видео белгиси ──
                  if (story.isVideo)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.play_arrow_rounded,
                            color: Colors.white, size: 16),
                      ),
                    ),

                  // ── Жаңы чекити (көрүлө элек) ──
                  if (!isViewed)
                    Positioned(
                      top: 7,
                      left: 7,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: DD.accent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                    ),

                  // ── Аты ──
                  Positioned(
                    left: 6,
                    right: 6,
                    bottom: 7,
                    child: Text(
                      story.isVideo ? 'Видео' : 'Жаңылык',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        decoration: TextDecoration.none,
                        color: Colors.white.withOpacity(isViewed ? 0.75 : 1.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DefaultStoryIcon extends StatelessWidget {
  const _DefaultStoryIcon();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: DD.accentGradient),
      child: const Icon(Icons.auto_awesome_rounded,
          color: Colors.white, size: 28),
    );
  }
}
