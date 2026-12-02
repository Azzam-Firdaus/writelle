import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'story_cover_image.dart';
import 'story_category_label.dart';
import 'writtle_action_pills.dart';
import 'writtle_avatar.dart';
import 'writtle_editorial_content.dart';
import 'writtle_paper_surface.dart';
import 'writtle_scoped_action_pills.dart';
import '../../models/story_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/story_interaction_provider.dart';
import '../../screens/profile/public_profile_screen.dart';
import '../../screens/profile/widgets/profile_admin_badge.dart';

/// Redesigned Editorial Story Card matching modern literary feed standards (Image 2).
/// Features:
/// - Author header row with circular avatar, pen name, and publication meta
/// - Two-column body with prominent editorial title & excerpt on left, compact square thumbnail on right
/// - Clean bottom row displaying curated like count and bookmark status
class StoryCard extends StatelessWidget {
  final StoryModel story;
  final VoidCallback onTap;
  final VoidCallback? onBookmarkTap;
  final VoidCallback? onBookmarkToggle;
  final Widget? trailing;
  final VoidCallback? onLikeTap;
  final VoidCallback? onCommentTap;
  final bool? showBookmark;
  final bool showActions;
  final bool? isAuthenticated;

  const StoryCard({
    super.key,
    required this.story,
    required this.onTap,
    this.onBookmarkTap,
    this.onBookmarkToggle,
    this.onLikeTap,
    this.onCommentTap,
    this.showBookmark,
    this.showActions = true,
    this.isAuthenticated,
    this.trailing,
  });

  void _onAuthorTapped(BuildContext context) {
    if (story.isAnonymous) {
      showModalBottomSheet(
        context: context,
        backgroundColor: AppColors.surface(context),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surfaceWarmColor(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shield_outlined,
                  color: AppColors.textSecondaryColor(context),
                  size: 26,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Veiled in Anonymity',
                style: AppTypography.storyHeading.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimaryColor(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'This author chose to share this tale under a cloak of quiet silence. Their identity remains sheltered in Writtle.',
                textAlign: TextAlign.center,
                style: AppTypography.uiBody.copyWith(
                  color: AppColors.textSecondaryColor(context),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
    } else {
      if (story.userId == null || story.userId!.isEmpty) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PublicProfileScreen(
            authorId: story.userId!,
            initialPenName: story.authorName,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCover =
        story.coverUrl != null && story.coverUrl!.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    bool isAuth = isAuthenticated ?? false;
    if (isAuthenticated == null) {
      try {
        final container = ProviderScope.containerOf(context, listen: false);
        isAuth = container.read(isAuthenticatedProvider);
      } catch (_) {
        isAuth =
            true; // Fallback for standalone widget tests without ProviderScope
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.5),
      child: WrittlePaperSurface(
        variant: PaperSurfaceVariant.white,
        padding: const EdgeInsets.all(14.0),
        borderRadius: 6,
        hasShadow: false,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Top Header Row: Author info on left, Category badge & Trailing menu on right (Always visible)
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => _onAuthorTapped(context),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (story.isAnonymous)
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: AppColors.warmSand.withValues(
                              alpha: isDark ? 0.3 : 0.6,
                            ),
                            child: const Icon(
                              Icons.shield_outlined,
                              size: 13,
                              color: AppColors.burntSienna,
                            ),
                          )
                        else
                          WrittleAvatar(
                            avatarUrl: story.authorAvatarUrl,
                            radius: 11,
                            fallbackInitial: story.authorName.isNotEmpty
                                ? story.authorName[0]
                                : 'W',
                          ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            story.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.captionMeta.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimaryColor(context),
                            ),
                          ),
                        ),
                        if (!story.isAnonymous && story.authorIsAdmin) ...[
                          const SizedBox(width: 4),
                          const ProfileAdminBadge(),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Category as quiet editorial metadata
                if (story.categoryName.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: StoryCategoryLabel(categoryName: story.categoryName),
                  ),

                if (trailing != null) ...[
                  const SizedBox(width: 4),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    child: trailing!,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),

            // 2. Middle Content Row: Editorial Title + Excerpt (Left) & Square Thumbnail (Right)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Title & Excerpt
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Judul (Story Title)
                      WrittleEditorialParser.buildTitle(
                        story.title,
                        AppTypography.storyHeading.copyWith(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          height: 1.28,
                          letterSpacing: -0.2,
                          color: AppColors.textPrimaryColor(context),
                        ),
                        isDark: isDark,
                        maxLines: 2,
                      ),
                      const SizedBox(height: 6),
                      // Subjudul (Story Subtitle / Excerpt with writing styles)
                      WrittleEditorialParser.buildSubtitle(
                        story.content,
                        AppTypography.uiBody.copyWith(
                          fontSize: 13,
                          height: 1.45,
                          color: AppColors.textSecondaryColor(context),
                        ),
                        isDark: isDark,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),

                // Right Column: Square Thumbnail Image (Image 2 style: 74x74)
                if (hasCover) ...[
                  const SizedBox(width: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      width: 74,
                      height: 74,
                      child: StoryCoverImage(
                        coverUrl: story.coverUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 220,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),

            // 3. Bottom Row: Reads Count & Like/Bookmark Stats
            Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.remove_red_eye_outlined,
                      size: 13,
                      color: AppColors.textSecondaryColor(context),
                    ),
                    const SizedBox(width: 4),
                    _ScopedReadsCount(story: story),
                  ],
                ),
                const SizedBox(width: 8),
                const Spacer(),
                if (showActions)
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              WrittleScopedLikePill(
                                story: story,
                                isAuth: isAuth,
                                onLikeTap: onLikeTap,
                                keyPrefix: 'like_',
                                iconSize: 13,
                                countFontSize: 11,
                                compactWidth: 30,
                                compactHeight: 30,
                              ),
                              if (onCommentTap != null) ...[
                                const SizedBox(width: 5),
                                WrittleCommentPill(
                                  onTap: onCommentTap,
                                  iconSize: 14,
                                  width: 30,
                                  height: 30,
                                ),
                              ],
                              if (showBookmark ?? true) ...[
                                const SizedBox(width: 5),
                                WrittleScopedBookmarkPill(
                                  story: story,
                                  isAuth: isAuth,
                                  onBookmarkTap: onBookmarkTap,
                                  onBookmarkToggle: onBookmarkToggle,
                                  keyPrefix: 'bookmark_',
                                  iconSize: 14,
                                  compactWidth: 30,
                                  compactHeight: 30,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ScopedReadsCount extends StatelessWidget {
  final StoryModel story;
  const _ScopedReadsCount({required this.story});

  @override
  Widget build(BuildContext context) {
    bool hasProviderScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasProviderScope = true;
    } catch (_) {
      hasProviderScope = false;
    }

    if (!hasProviderScope) {
      return Text(
        story.readsFormatted,
        style: AppTypography.captionMeta.copyWith(
          fontSize: 11,
          color: AppColors.textSecondaryColor(context),
          fontWeight: FontWeight.w500,
        ),
      );
    }

    return Consumer(
      builder: (context, ref, _) {
        final views = ref.watch(
          storyInteractionProvider.select(
            (m) => m[story.id]?.viewsCount ?? story.viewsCount,
          ),
        );
        final effectiveStory = story.copyWith(viewsCount: views);

        return Text(
          effectiveStory.readsFormatted,
          style: AppTypography.captionMeta.copyWith(
            fontSize: 11,
            color: AppColors.textSecondaryColor(context),
            fontWeight: FontWeight.w500,
          ),
        );
      },
    );
  }
}
