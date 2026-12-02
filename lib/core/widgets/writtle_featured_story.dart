import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../models/story_model.dart';
import '../../providers/auth_provider.dart';
import 'story_cover_image.dart';
import 'story_category_label.dart';
import 'writtle_action_pills.dart';
import 'writtle_avatar.dart';
import 'writtle_editorial_content.dart';
import 'writtle_paper_surface.dart';
import 'writtle_scoped_action_pills.dart';

/// Centerpiece editorial hero card for Home and Explore screens.
class WrittleFeaturedStory extends StatelessWidget {
  final StoryModel story;
  final VoidCallback onTap;
  final VoidCallback? onLikeTap;
  final VoidCallback? onCommentTap;
  final VoidCallback? onBookmarkTap;
  final bool showBookmark;
  final bool? isAuthenticated;

  const WrittleFeaturedStory({
    super.key,
    required this.story,
    required this.onTap,
    this.onLikeTap,
    this.onCommentTap,
    this.onBookmarkTap,
    this.showBookmark = true,
    this.isAuthenticated,
  });

  @override
  Widget build(BuildContext context) {
    final hasCover =
        story.coverUrl != null && story.coverUrl!.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    bool isAuth = isAuthenticated ?? false;
    if (isAuthenticated == null) {
      try {
        final container = ProviderScope.containerOf(context, listen: false);
        isAuth = container.read(authRepositoryProvider).isAuthenticated;
      } catch (_) {
        isAuth =
            true; // Fallback for standalone widget tests without ProviderScope
      }
    }

    final metadataSection = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Headline (Judul)
          WrittleEditorialParser.buildTitle(
            story.title,
            AppTypography.displayTitle.copyWith(
              fontSize: 20,
              height: 1.25,
              letterSpacing: -0.3,
              color: AppColors.textPrimaryColor(context),
            ),
            isDark: isDark,
            maxLines: 2,
          ),
          const SizedBox(height: 6),

          // Atmospheric Excerpt / Subtitle (Subjudul)
          WrittleEditorialParser.buildSubtitle(
            story.content,
            AppTypography.uiBody.copyWith(
              color: AppColors.textSecondaryColor(context),
              fontSize: 13,
              height: 1.4,
            ),
            isDark: isDark,
            maxLines: 2,
          ),
          const SizedBox(height: 10),

          // Divider
          Divider(
            height: 1,
            thickness: 1,
            color: AppColors.borderColor(context),
          ),
          const SizedBox(height: 8),

          // Author attribution stays separate from the interaction controls.
          Row(
            children: [
              // Author Avatar / Monogram
              if (story.isAnonymous)
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.warmSand.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.shield_outlined,
                      size: 15,
                      color: AppColors.burntSienna,
                    ),
                  ),
                )
              else
                WrittleAvatar(
                  avatarUrl: story.authorAvatarUrl,
                  radius: 14,
                  fallbackInitial: story.authorName.isNotEmpty
                      ? story.authorName[0]
                      : 'W',
                ),
              const SizedBox(width: 8),

              // Author Pen Name
              Expanded(
                child: Text(
                  story.authorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.captionMeta.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WrittleScopedLikePill(
                    story: story,
                    isAuth: isAuth,
                    onLikeTap: onLikeTap,
                    keyPrefix: 'feat_like_',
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
                  if (showBookmark) ...[
                    const SizedBox(width: 5),
                    WrittleScopedBookmarkPill(
                      story: story,
                      isAuth: isAuth,
                      onBookmarkTap: onBookmarkTap,
                      keyPrefix: 'feat_bookmark_',
                      iconSize: 14,
                      compactWidth: 30,
                      compactHeight: 30,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );

    final cardContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Cover Image (Only rendered if story has a cover)
        if (hasCover)
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: StoryCoverImage(
                  coverUrl: story.coverUrl,
                  fit: BoxFit.cover,
                  cacheWidth: 640,
                ),
              ),

              // Gradient scrim on bottom for readability
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.35),
                      ],
                    ),
                  ),
                ),
              ),

              // Category label on the cover
              Positioned(
                top: 14,
                left: 14,
                right: 80,
                child: StoryCategoryLabel(
                  categoryName: story.categoryName,
                  fontSize: 12,
                  onImage: true,
                ),
              ),

              // Reads count on top-right
              Positioned(
                top: 14,
                right: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.remove_red_eye_outlined,
                        size: 12,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        story.readsFormatted,
                        style: AppTypography.captionMeta.copyWith(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

        // Fallback header for coverless featured stories
        if (!hasCover)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                StoryCategoryLabel(
                  categoryName: story.categoryName,
                  fontSize: 12,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.softParchment.withValues(alpha: 0.08)
                        : AppColors.softParchment.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.remove_red_eye_outlined,
                        size: 12,
                        color: AppColors.textSecondaryColor(context),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        story.readsFormatted,
                        style: AppTypography.captionMeta.copyWith(
                          color: AppColors.textSecondaryColor(context),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // 2. Editorial Metadata & Narrative Content
        metadataSection,
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
      child: WrittlePaperSurface(
        variant: PaperSurfaceVariant.white,
        padding: EdgeInsets.zero,
        borderRadius: 6,
        hasShadow: false,
        onTap: onTap,
        child: cardContent,
      ),
    );
  }
}
