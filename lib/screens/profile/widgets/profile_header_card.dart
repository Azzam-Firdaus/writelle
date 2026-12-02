import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/writtle_avatar.dart';
import '../../../core/widgets/writtle_paper_surface.dart';
import '../../../models/user_profile_model.dart';
import '../../../repositories/follow_repository.dart';
import 'profile_admin_badge.dart';

/// Modular, editorial author profile header displaying portrait, pen name, bio,
/// and real-time statistics counters (Writings, Readers, Following).
class ProfileHeaderCard extends StatelessWidget {
  final UserProfileModel? profile;
  final int publishedCount;
  final FollowStats followStats;
  final VoidCallback? onEditProfile;
  final Widget? footerAction;
  final String fallbackPenName;
  final void Function(int initialIndex)? onNavigateToFollowList;

  const ProfileHeaderCard({
    super.key,
    required this.profile,
    required this.publishedCount,
    required this.followStats,
    this.onEditProfile,
    this.footerAction,
    this.fallbackPenName = 'Writelle Author',
    this.onNavigateToFollowList,
  });

  Widget _buildStatItem(
    BuildContext context,
    String count,
    String label, {
    VoidCallback? onTap,
  }) {
    final content = SizedBox(
      height: 48,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count,
            style: AppTypography.storyHeading.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              height: 1,
              color: AppColors.espresso,
            ),
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: AppTypography.captionMeta.copyWith(
              fontSize: 11,
              color: AppColors.textSecondaryColor(context),
              height: 1.1,
            ),
            textAlign: TextAlign.left,
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: content,
      );
    }
    return content;
  }

  @override
  Widget build(BuildContext context) {
    final penName = (profile != null && profile!.penName.isNotEmpty)
        ? profile!.penName
        : fallbackPenName;
    final bio = profile?.bio?.trim() ?? '';
    final avatarUrl = profile?.avatarUrl;

    return WrittlePaperSurface(
      variant: PaperSurfaceVariant.sand,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: onEditProfile,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.burntSienna.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  child: WrittleAvatar(
                    avatarUrl: avatarUrl,
                    radius: 38,
                    fallbackInitial: penName.isNotEmpty ? penName[0] : 'W',
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            penName,
                            style: AppTypography.storyHeading.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimaryColor(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (profile?.isSuperAdmin == true) ...[
                          const SizedBox(width: 5),
                          const ProfileAdminBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatItem(
                            context,
                            '$publishedCount',
                            'Writings',
                          ),
                        ),
                        Expanded(
                          child: _buildStatItem(
                            context,
                            '${followStats.followers}',
                            'Readers',
                            onTap: onNavigateToFollowList != null
                                ? () => onNavigateToFollowList!(0)
                                : null,
                          ),
                        ),
                        Expanded(
                          child: _buildStatItem(
                            context,
                            '${followStats.following}',
                            'Following',
                            onTap: onNavigateToFollowList != null
                                ? () => onNavigateToFollowList!(1)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              bio,
              style: AppTypography.uiBody.copyWith(
                fontSize: 13,
                color: AppColors.textPrimaryColor(context)
                    .withValues(alpha: 0.88),
                height: 1.4,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (footerAction != null || onEditProfile != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child:
                  footerAction ??
                  OutlinedButton.icon(
                    onPressed: onEditProfile,
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 13,
                      color: AppColors.burntSienna,
                    ),
                    label: const Text(
                      'Edit Profile',
                      style: TextStyle(
                        color: AppColors.burntSienna,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: AppColors.burntSienna.withValues(alpha: 0.35),
                      ),
                      backgroundColor: AppColors.pureWhite.withValues(
                        alpha: 0.6,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 36),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
