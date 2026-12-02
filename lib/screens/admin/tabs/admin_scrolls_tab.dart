import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/story_model.dart';
import 'admin_filter_chip.dart';

/// Tab 2: Scrolls Catalogue (Stories CMS, search, filters & moderation).
class AdminScrollsTab extends StatelessWidget {
  final List<StoryModel> stories;
  final bool isLoading;
  final String statusFilter;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchSubmitted;
  final VoidCallback onClearSearch;
  final ValueChanged<String> onStatusFilterChanged;
  final Future<void> Function() onRefresh;
  final void Function(StoryModel story) onReadStory;
  final void Function(String storyId, String title) onRestoreStory;
  final void Function(String storyId, String title) onPermanentDeleteStory;
  final void Function(String storyId, String title, bool unmoderate)
  onModerateStory;
  final void Function(String storyId, String title) onSoftDeleteStory;
  final Future<void> Function(StoryModel story) onSendWarning;

  const AdminScrollsTab({
    super.key,
    required this.stories,
    required this.isLoading,
    required this.statusFilter,
    required this.searchController,
    required this.onSearchSubmitted,
    required this.onClearSearch,
    required this.onStatusFilterChanged,
    required this.onRefresh,
    required this.onReadStory,
    required this.onRestoreStory,
    required this.onPermanentDeleteStory,
    required this.onModerateStory,
    required this.onSoftDeleteStory,
    required this.onSendWarning,
  });

  Widget _buildStoryCatalogueCard(BuildContext context, StoryModel story) {
    final authorLabel = story.isAnonymous
        ? 'Anonymous · account: ${story.moderationAuthorName ?? "Unknown"}'
        : story.authorName;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceWarm,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  story.categoryName,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (story.isAnonymous)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceWarm,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 10,
                        color: AppColors.textSecondary,
                      ),
                      SizedBox(width: 3),
                      Text(
                        'Anonymous',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              if (story.isDeleted) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.delete_outline,
                        size: 11,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Trash (${story.daysUntilPermanentDeletion}d left)',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz, size: 20),
                onSelected: (val) {
                  if (val == 'preview') {
                    onReadStory(story);
                  } else if (val == 'restore') {
                    onRestoreStory(story.id, story.title);
                  } else if (val == 'permanent_delete') {
                    onPermanentDeleteStory(story.id, story.title);
                  } else if (val == 'moderate') {
                    onModerateStory(story.id, story.title, false);
                  } else if (val == 'unveil') {
                    onModerateStory(story.id, story.title, true);
                  } else if (val == 'delete') {
                    onSoftDeleteStory(story.id, story.title);
                  } else if (val == 'warn') {
                    onSendWarning(story);
                  }
                },
                itemBuilder: (ctx) {
                  if (story.isDeleted) {
                    return [
                      const PopupMenuItem(
                        value: 'preview',
                        child: Row(
                          children: [
                            Icon(Icons.auto_stories_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Read Tale'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'restore',
                        child: Row(
                          children: [
                            Icon(
                              Icons.restore_outlined,
                              size: 18,
                              color: AppColors.success,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Restore to Sanctuary',
                              style: TextStyle(color: AppColors.success),
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'permanent_delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_forever_outlined,
                              size: 18,
                              color: AppColors.error,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Permanently Delete',
                              style: TextStyle(color: AppColors.error),
                            ),
                          ],
                        ),
                      ),
                    ];
                  }

                  return [
                    if (story.userId != null)
                      const PopupMenuItem(
                        value: 'warn',
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: AppColors.error,
                            ),
                            SizedBox(width: 8),
                            Text('Send warning'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'preview',
                      child: Row(
                        children: [
                          Icon(Icons.auto_stories_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Read Tale'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'moderate',
                      child: Row(
                        children: [
                          Icon(
                            Icons.visibility_off_outlined,
                            size: 18,
                            color: AppColors.error,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Shield / Moderate',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'unveil',
                      child: Row(
                        children: [
                          Icon(
                            Icons.visibility_outlined,
                            size: 18,
                            color: AppColors.success,
                          ),
                          SizedBox(width: 8),
                          Text('Unveil (Restore)'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.error,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Move to Trash (14d)',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            story.title,
            style: AppTypography.storyHeading.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            'By $authorLabel',
            style: AppTypography.captionMeta.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.remove_red_eye_outlined,
                size: 14,
                color: AppColors.textTertiary,
              ),
              const SizedBox(width: 4),
              Text('${story.viewsCount}', style: AppTypography.captionMeta),
              const SizedBox(width: 14),
              const Icon(
                Icons.favorite_border,
                size: 14,
                color: AppColors.textTertiary,
              ),
              const SizedBox(width: 4),
              Text('${story.likesCount}', style: AppTypography.captionMeta),
            ],
          ),
          if (story.isDeleted) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.success,
                    side: const BorderSide(color: AppColors.success),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.restore_outlined, size: 16),
                  label: const Text('Restore', style: TextStyle(fontSize: 12)),
                  onPressed: () => onRestoreStory(story.id, story.title),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.delete_forever_outlined, size: 16),
                  label: const Text(
                    'Delete Permanent',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () =>
                      onPermanentDeleteStory(story.id, story.title),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Search & Filter Bar
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.surfaceLight,
          child: Column(
            children: [
              TextField(
                controller: searchController,
                decoration: InputDecoration(
                  hintText: 'Search scrolls by title...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: onClearSearch,
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onSubmitted: onSearchSubmitted,
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    AdminFilterChip(
                      label: 'All Scrolls',
                      value: 'all',
                      activeValue: statusFilter,
                      onSelected: onStatusFilterChanged,
                    ),
                    const SizedBox(width: 8),
                    AdminFilterChip(
                      label: 'Published',
                      value: 'published',
                      activeValue: statusFilter,
                      onSelected: onStatusFilterChanged,
                    ),
                    const SizedBox(width: 8),
                    AdminFilterChip(
                      label: 'Moderated',
                      value: 'moderated',
                      activeValue: statusFilter,
                      onSelected: onStatusFilterChanged,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Stories List
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : stories.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.menu_book_outlined,
                        size: 48,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No scrolls found',
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: onRefresh,
                  color: AppColors.accentPrimary,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      24 + MediaQuery.paddingOf(context).bottom + 48,
                    ),
                    itemCount: stories.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index >= stories.length) {
                        return const SizedBox.shrink();
                      }
                      final story = stories[index];
                      return _buildStoryCatalogueCard(context, story);
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
