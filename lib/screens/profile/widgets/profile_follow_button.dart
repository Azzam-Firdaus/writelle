import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

/// Shared Follow/Following control used on profile and follower-list screens.
class ProfileFollowButton extends StatelessWidget {
  final bool isFollowing;
  final bool isLoading;
  final VoidCallback? onPressed;
  final double width;

  const ProfileFollowButton({
    super.key,
    required this.isFollowing,
    required this.isLoading,
    required this.onPressed,
    this.width = 88,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = isFollowing ? AppColors.burntSienna : Colors.white;
    final backgroundColor = isFollowing
        ? (isDark
              ? AppColors.surfaceWarmDark
              : AppColors.pureWhite.withValues(alpha: 0.6))
        : (isDark ? AppColors.burntSienna : AppColors.espresso);
    final borderColor = isFollowing
        ? (isDark
              ? AppColors.burntSienna.withValues(alpha: 0.5)
              : AppColors.burntSienna.withValues(alpha: 0.35))
        : (isDark ? AppColors.burntSienna : AppColors.espresso);

    return SizedBox(
      width: width,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          elevation: 0,
          minimumSize: Size(width, 36),
          maximumSize: Size(width, 36),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(color: borderColor),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foregroundColor,
                ),
              ),
            if (!isLoading && isFollowing) ...[
              Icon(Icons.check, size: 12, color: foregroundColor),
              const SizedBox(width: 3),
            ],
            Text(
              isFollowing ? 'Following' : 'Follow',
              style: AppTypography.buttonText.copyWith(
                fontSize: 12,
                color: foregroundColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
