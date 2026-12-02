import 'package:flutter/material.dart';

import '../../models/story_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'story_cover_image.dart';
import 'story_category_label.dart';
import 'writtle_action_pills.dart';
import 'writtle_avatar.dart';
import 'writtle_editorial_content.dart';
import '../../screens/profile/widgets/profile_admin_badge.dart';

/// Shared, authentic reading layout for published tales rendered by
/// [StoryReaderScreen].
///
/// Renders:
/// 1. Category topic tag
/// 2. Editorial headline title
/// 3. Reading metadata
/// 4. Author attribution card
/// 5. 16:9 Cover artwork
/// 6. Interaction bar directly beneath the cover
/// 7. Narrative body with highlighter and pull-quotes
class StoryReaderContent extends StatelessWidget {
  final StoryModel story;
  final bool isAuthor;
  final bool isAuthenticated;
  final double fontSize;
  final VoidCallback? onLikeTap;
  final VoidCallback? onCommentTap;
  final VoidCallback? onBookmarkTap;
  final VoidCallback? onAuthorTap;
  final void Function(String selectedText)? onShareQuote;
  final Widget? followButton;

  const StoryReaderContent({
    super.key,
    required this.story,
    this.isAuthor = false,
    this.isAuthenticated = false,
    this.fontSize = 17.5,
    this.onLikeTap,
    this.onCommentTap,
    this.onBookmarkTap,
    this.onAuthorTap,
    this.onShareQuote,
    this.followButton,
  });

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Recent';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  String _bodyAfterSubtitle() {
    final lines = story.content.split('\n');
    int? subtitleLine;

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index].trimLeft();
      if (line.startsWith('## ') || line.startsWith('### ')) {
        subtitleLine = index;
        break;
      }
    }

    if (subtitleLine == null) {
      final firstContentLine = lines.indexWhere(
        (line) => line.trim().isNotEmpty,
      );
      if (firstContentLine < 0) return story.content;
      final firstContent = lines[firstContentLine].trimLeft();
      if (firstContent.startsWith('> ') ||
          firstContent.startsWith('| ') ||
          firstContent.startsWith('|\t')) {
        return story.content;
      }
      subtitleLine = firstContentLine;
    }
    if (subtitleLine < 0) return story.content;

    lines.removeAt(subtitleLine);
    while (lines.isNotEmpty && lines.first.trim().isEmpty) {
      lines.removeAt(0);
    }
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final hasCover =
        story.coverUrl != null && story.coverUrl!.trim().isNotEmpty;
    final formattedDate = _formatDate(story.publishedAt ?? story.createdAt);
    final firstContentLine = story.content
        .split('\n')
        .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '')
        .trimLeft();
    final hasExplicitSubtitle = story.content.split('\n').any((line) {
      final trimmed = line.trimLeft();
      return trimmed.startsWith('## ') || trimmed.startsWith('### ');
    });
    final beginsWithQuote =
        firstContentLine.startsWith('> ') ||
        firstContentLine.startsWith('| ') ||
        firstContentLine.startsWith('|\t');
    final subtitle = hasExplicitSubtitle || !beginsWithQuote
        ? story.subtitle.trim()
        : '';
    final body = _bodyAfterSubtitle();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Author attribution and follow action
        InkWell(
          onTap: onAuthorTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: Row(
              children: [
                if (story.isAnonymous)
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.surfaceWarmColor(context),
                    child: const Icon(
                      Icons.shield_outlined,
                      size: 20,
                      color: AppColors.burntSienna,
                    ),
                  )
                else
                  WrittleAvatar(
                    avatarUrl: story.authorAvatarUrl,
                    radius: 20,
                    fallbackInitial: story.authorName.isNotEmpty
                        ? story.authorName[0]
                        : 'W',
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              story.authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.uiBodyMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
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
                      if (story.isAnonymous) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Identity veiled in silence',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.captionMeta.copyWith(
                            fontSize: 11.5,
                            color: AppColors.textSecondaryColor(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (followButton != null) ...[
                  const SizedBox(width: 8),
                  followButton!,
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // 2. Reading count and date
        Row(
          children: [
            const Icon(
              Icons.remove_red_eye_outlined,
              size: 14,
              color: AppColors.burntSienna,
            ),
            const SizedBox(width: 6),
            Text(
              '${story.readsFormatted} • $formattedDate',
              style: AppTypography.captionMeta.copyWith(
                fontSize: 12.5,
                color: AppColors.textSecondaryColor(context),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        if (story.categoryName.trim().isNotEmpty) ...[
          const SizedBox(height: 14),
          StoryCategoryLabel(
            categoryName: story.categoryName.trim(),
            fontSize: 13,
          ),
        ],

        // 3. Story cover image
        if (hasCover) ...[
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: StoryCoverImage(
                coverUrl: story.coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),

        // 4. Interaction bar directly beneath the cover artwork
        Row(
          children: [
            WrittleLikePill(
              key: ValueKey('reader_like_${story.id}'),
              isLiked: story.isLiked,
              likesCount: story.likesCount,
              showCount: true,
              onBeforeTap: () => isAuthenticated,
              onTap: onLikeTap,
              isCompact: true,
              iconSize: 16,
              countFontSize: 11,
              compactWidth: 44,
              compactHeight: 34,
            ),
            const SizedBox(width: 8),
            if (story.status == 'published') ...[
              WrittleCommentPill(
                onTap: onCommentTap,
                iconSize: 16,
                width: 44,
                height: 34,
              ),
              const SizedBox(width: 8),
            ],
            WrittleBookmarkPill(
              key: ValueKey('reader_bookmark_${story.id}'),
              isBookmarked: story.isBookmarked,
              onBeforeTap: () => isAuthenticated,
              onTap: onBookmarkTap,
              isCompact: true,
              iconSize: 16,
              compactWidth: 44,
              compactHeight: 34,
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 5. Headline, subtitle, then narrative body
        Text(
          story.title,
          style: AppTypography.displayTitle.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            height: 1.24,
            letterSpacing: -0.3,
            color: AppColors.textPrimaryColor(context),
          ),
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            subtitle,
            style: AppTypography.pullQuote.copyWith(
              fontSize: 20,
              height: 1.5,
              color: AppColors.textSecondaryColor(context),
            ),
          ),
        ],
        if (body.trim().isNotEmpty) const SizedBox(height: 18),
        WrittleEditorialContent(
          content: body,
          onShareQuote: onShareQuote,
          defaultStyle: AppTypography.storyBody.copyWith(
            fontSize: fontSize,
            height: 1.85,
            color: AppColors.textPrimaryColor(context),
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}
