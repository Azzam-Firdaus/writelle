import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'writtle_paper_surface.dart';

/// Serene, editorial shimmer skeleton card for cold-start feed loading.
/// Adheres to `/impeccable` editorial aesthetics, replacing harsh spinners with book-like calm.
class WrittleStorySkeleton extends StatefulWidget {
  final int count;

  const WrittleStorySkeleton({super.key, this.count = 3});

  @override
  State<WrittleStorySkeleton> createState() => _WrittleStorySkeletonState();
}

class _WrittleStorySkeletonState extends State<WrittleStorySkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? AppColors.softParchment.withValues(alpha: 0.08)
        : AppColors.softParchment.withValues(alpha: 0.65);
    final highlightColor = isDark
        ? AppColors.softParchment.withValues(alpha: 0.16)
        : AppColors.softParchment;

    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, _) {
        final currentShimmer = Color.lerp(baseColor, highlightColor, _pulseAnimation.value)!;

        return Column(
          children: List.generate(
            widget.count,
            (index) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: WrittlePaperSurface(
                child: Padding(
                  padding: const EdgeInsets.all(14.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Author Row Skeleton
                      Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: currentShimmer,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 90,
                            height: 12,
                            decoration: BoxDecoration(
                              color: currentShimmer,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            width: 50,
                            height: 14,
                            decoration: BoxDecoration(
                              color: currentShimmer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Title & Excerpt Skeleton
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: double.infinity,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: currentShimmer,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  width: 140,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: currentShimmer,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: currentShimmer,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: 200,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: currentShimmer,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: currentShimmer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Bottom Pills Skeleton
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 22,
                            decoration: BoxDecoration(
                              color: currentShimmer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 32,
                            height: 22,
                            decoration: BoxDecoration(
                              color: currentShimmer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
