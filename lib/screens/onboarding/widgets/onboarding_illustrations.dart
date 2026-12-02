import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Base frame for all editorial onboarding illustrations.
/// Provides ambient parchment warmth, hairline borders, and subtle depth.
class _EditorialIllustrationFrame extends StatelessWidget {
  final Widget child;
  final Color? glowColor;

  const _EditorialIllustrationFrame({
    required this.child,
    this.glowColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveGlow = glowColor ?? AppColors.burntSienna;

    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 1. Soft atmospheric ambient glow
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  effectiveGlow.withValues(alpha: isDark ? 0.22 : 0.12),
                  effectiveGlow.withValues(alpha: 0.0),
                ],
                stops: const [0.35, 1.0],
              ),
            ),
          ),

          // 2. Main Parchment Canvas
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              color: isDark ? AppColors.surface(context) : AppColors.softParchment,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark
                    ? AppColors.softParchment.withValues(alpha: 0.12)
                    : AppColors.hairline,
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.35)
                      : AppColors.espresso.withValues(alpha: 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Slide 1: An open literary journal with ambient warmth and bookmark marker.
class SanctuaryBookIllustration extends StatelessWidget {
  const SanctuaryBookIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inkColor = isDark ? AppColors.softParchment : AppColors.espresso;

    return _EditorialIllustrationFrame(
      glowColor: AppColors.warmSand,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Open Book Spread
          Container(
            width: 154,
            height: 104,
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.softParchment.withValues(alpha: 0.08)
                  : AppColors.warmIvory,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.hairline,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                // Left page
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildLine(width: 44, color: AppColors.burntSienna),
                        const SizedBox(height: 6),
                        _buildLine(width: 52, color: inkColor.withValues(alpha: 0.35)),
                        const SizedBox(height: 5),
                        _buildLine(width: 40, color: inkColor.withValues(alpha: 0.35)),
                        const SizedBox(height: 5),
                        _buildLine(width: 48, color: inkColor.withValues(alpha: 0.25)),
                      ],
                    ),
                  ),
                ),
                // Spine crease
                Container(
                  width: 1.2,
                  height: double.infinity,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.15)
                      : AppColors.hairline,
                ),
                // Right page
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildLine(width: 50, color: inkColor.withValues(alpha: 0.35)),
                        const SizedBox(height: 5),
                        _buildLine(width: 42, color: inkColor.withValues(alpha: 0.35)),
                        const SizedBox(height: 5),
                        _buildLine(width: 52, color: inkColor.withValues(alpha: 0.25)),
                        const SizedBox(height: 5),
                        _buildLine(width: 36, color: inkColor.withValues(alpha: 0.25)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Bookmark Ribbon hanging from center
          Positioned(
            top: 48,
            child: Container(
              width: 10,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.burntSienna,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(2)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.burntSienna.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),

          // Central literary icon badge
          Positioned(
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.burntSienna.withValues(alpha: isDark ? 0.25 : 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.burntSienna.withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_stories_rounded,
                    size: 13,
                    color: isDark ? AppColors.burntSienna : AppColors.burntSienna,
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'SANCTUARY',
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: AppColors.burntSienna,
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

  Widget _buildLine({required double width, required Color color}) {
    return Container(
      width: width,
      height: 3,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Slide 2: Scribe parchment card with calligraphic quill and ink seal.
class ScribeQuillIllustration extends StatelessWidget {
  const ScribeQuillIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inkColor = isDark ? AppColors.softParchment : AppColors.espresso;

    return _EditorialIllustrationFrame(
      glowColor: AppColors.burntSienna,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Manuscript Card
          Transform.rotate(
            angle: -0.05,
            child: Container(
              width: 140,
              height: 140,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.softParchment.withValues(alpha: 0.08)
                    : AppColors.warmIvory,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.hairline,
                  width: 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.burntSienna.withValues(alpha: 0.6),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : AppColors.softParchment,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'SCRIBE',
                          style: const TextStyle(
                            fontSize: 7.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AppColors.mutedCocoa,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildLine(width: 80, color: inkColor.withValues(alpha: 0.4)),
                  const SizedBox(height: 6),
                  _buildLine(width: 100, color: inkColor.withValues(alpha: 0.25)),
                  const SizedBox(height: 6),
                  _buildLine(width: 65, color: inkColor.withValues(alpha: 0.25)),
                  const SizedBox(height: 6),
                  _buildLine(width: 90, color: inkColor.withValues(alpha: 0.25)),
                  const Spacer(),
                  const Align(
                    alignment: Alignment.bottomRight,
                    child: const Text(
                      '— Anonymous',
                      style: const TextStyle(
                        fontStyle: FontStyle.italic,
                        fontSize: 9.5,
                        color: AppColors.mutedCocoa,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Diagonal Quill Pen Floating Accent
          Positioned(
            top: 26,
            right: 28,
            child: Transform.rotate(
              angle: 0.65,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.burntSienna,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.burntSienna.withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(2, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  size: 22,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLine({required double width, required Color color}) {
    return Container(
      width: width,
      height: 3,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Slide 3: Keepsakes bookmark ribbon with appreciation heart and offline availability aura.
class KeepsakeRibbonIllustration extends StatelessWidget {
  const KeepsakeRibbonIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _EditorialIllustrationFrame(
      glowColor: AppColors.burntSienna,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Central Keepsake Card
          Container(
            width: 154,
            height: 140,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.softParchment.withValues(alpha: 0.08)
                  : AppColors.warmIvory,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.hairline,
                width: 1.0,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Bookmark Ribbon Emblem
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.burntSienna.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.bookmark_rounded,
                      size: 24,
                      color: AppColors.burntSienna,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'KEEPSAKES',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: AppColors.burntSienna,
                  ),
                ),
                const SizedBox(height: 4),
                // Offline Available badge
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : AppColors.softParchment,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_done_rounded,
                          size: 11,
                          color: AppColors.mutedCocoa,
                        ),
                        SizedBox(width: 4),
                        const Text(
                          'Offline Haven',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                            color: AppColors.mutedCocoa,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Floating appreciation heart badge
          Positioned(
            top: 22,
            left: 24,
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surface(context) : AppColors.warmIvory,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.burntSienna.withValues(alpha: 0.35),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.favorite_rounded,
                size: 14,
                color: AppColors.burntSienna,
              ),
            ),
          ),

          // Floating resonance sparkle
          Positioned(
            bottom: 22,
            right: 24,
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surface(context) : AppColors.warmIvory,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.burntSienna.withValues(alpha: 0.35),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.people_alt_rounded,
                size: 14,
                color: AppColors.burntSienna,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
