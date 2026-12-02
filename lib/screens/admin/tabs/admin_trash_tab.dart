import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/story_model.dart';

/// Tab 3: Dedicated Trash Chamber (14-Day Retention Sanctuary).
/// Provides instantaneous 1-tap visibility, recovery, and permanent purging.
class AdminTrashTab extends StatefulWidget {
  final List<StoryModel> stories;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final void Function(StoryModel story) onReadStory;
  final void Function(String storyId, String title) onRestoreStory;
  final void Function(String storyId, String title) onPermanentDeleteStory;

  const AdminTrashTab({
    super.key,
    required this.stories,
    required this.isLoading,
    required this.onRefresh,
    required this.onReadStory,
    required this.onRestoreStory,
    required this.onPermanentDeleteStory,
  });

  @override
  State<AdminTrashTab> createState() => _AdminTrashTabState();
}

class _AdminTrashTabState extends State<AdminTrashTab> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deletedStories = widget.stories.where((s) {
      final matchesQuery =
          _searchQuery.isEmpty ||
          s.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.authorName.toLowerCase().contains(_searchQuery.toLowerCase());
      return s.isDeleted && s.deletedByCurator && matchesQuery;
    }).toList();

    return Column(
      children: [
        // 1. Search Bar for Discarded Scrolls
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          color: AppColors.surfaceLight,
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search discarded scrolls in trash...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        setState(() {
                          _searchController.clear();
                          _searchQuery = '';
                        });
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
            ),
            onChanged: (val) {
              setState(() => _searchQuery = val.trim());
            },
          ),
        ),
        const Divider(height: 1),

        // 2. Retention Policy Header Notice
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                size: 20,
                color: AppColors.error,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '14-Day Retention Chamber (${deletedStories.length} scrolls)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.error,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Scrolls quarantined by curators through report moderation are sheltered here for 14 days before permanent erasure.',
                      style: AppTypography.captionMeta.copyWith(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 3. Discarded Stories List
        Expanded(
          child: widget.isLoading
              ? const Center(child: CircularProgressIndicator())
              : deletedStories.isEmpty
              ? LayoutBuilder(
                  builder: (context, constraints) => RefreshIndicator(
                    onRefresh: widget.onRefresh,
                    color: AppColors.accentPrimary,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 620,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.delete_outline,
                                      size: 48,
                                      color: AppColors.textTertiary,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Trash Chamber is Serene',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.storyHeading
                                          .copyWith(fontSize: 16),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'No scrolls quarantined through moderation are currently awaiting retention in the trash.',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.uiBody.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: widget.onRefresh,
                  color: AppColors.accentPrimary,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      24 + MediaQuery.paddingOf(context).bottom + 48,
                    ),
                    itemCount: deletedStories.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index >= deletedStories.length) {
                        return const SizedBox.shrink();
                      }
                      final story = deletedStories[index];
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
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.error.withValues(
                                      alpha: 0.12,
                                    ),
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
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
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
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(
                                    Icons.auto_stories_outlined,
                                    size: 18,
                                    color: AppColors.textPrimary,
                                  ),
                                  tooltip: 'Read Tale',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () => widget.onReadStory(story),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              story.title,
                              style: AppTypography.storyHeading.copyWith(
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'By $authorLabel',
                              style: AppTypography.captionMeta.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Divider(height: 1),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.success,
                                      side: const BorderSide(
                                        color: AppColors.success,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.restore_outlined,
                                      size: 15,
                                    ),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Restore to Sanctuary',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    onPressed: () => widget.onRestoreStory(
                                      story.id,
                                      story.title,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.error,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.delete_forever_outlined,
                                      size: 15,
                                    ),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Purge Forever',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    onPressed: () =>
                                        widget.onPermanentDeleteStory(
                                          story.id,
                                          story.title,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
