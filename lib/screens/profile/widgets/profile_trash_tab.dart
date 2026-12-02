import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/story_cover_image.dart';
import '../../../core/widgets/writtle_editorial_content.dart';
import '../../../models/story_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/feed_provider.dart';

/// Dedicated 14-day Trash Tab for ProfileScreen.
/// Implements soft-deletion retention rules and permanent purge capabilities.
class ProfileTrashTab extends ConsumerWidget {
  const ProfileTrashTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trashAsync = ref.watch(myTrashStoriesProvider);

    return RefreshIndicator(
      color: AppColors.burntSienna,
      backgroundColor: AppColors.softParchment,
      onRefresh: () async {
        ref.invalidate(myTrashStoriesProvider);
      },
      child: trashAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.burntSienna),
        ),
        error: (err, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24.0),
          children: [
            const _TrashInfoBanner(),
            const SizedBox(height: 24),
            const Icon(Icons.error_outline, color: AppColors.error, size: 36),
            const SizedBox(height: 12),
            Text(
              'Could not load trash',
              textAlign: TextAlign.center,
              style: AppTypography.storyHeading.copyWith(
                fontSize: 16,
                color: AppColors.textPrimaryColor(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Sanctuary connection is quiet. Tap below to retry loading discarded tales.',
              textAlign: TextAlign.center,
              style: AppTypography.captionMeta.copyWith(
                color: AppColors.textSecondaryColor(context),
                fontSize: 12,
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            Center(
              child: ElevatedButton.icon(
                onPressed: () => ref.invalidate(myTrashStoriesProvider),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Try Again'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.burntSienna,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
        data: (stories) {
          if (stories.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                _TrashInfoBanner(),
                SizedBox(height: 16),
                EmptyStateWidget(
                  icon: Icons.auto_delete_outlined,
                  title: 'Your Trash is Empty',
                  message:
                      'Tales deleted by you are preserved here for 14 days before permanent erasure. During this grace window, only you can see and restore them.',
                ),
              ],
            );
          }

          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 4, bottom: 32),
            itemCount: stories.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return const _TrashInfoBanner();
              }

              final story = stories[index - 1];
              return _TrashStoryCard(story: story);
            },
          );
        },
      ),
    );
  }
}

class _TrashInfoBanner extends StatelessWidget {
  const _TrashInfoBanner();

  void _showRetentionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.info_outline_rounded, color: AppColors.burntSienna),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                '14-Day Retention Policy',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPolicyRow(
                icon: Icons.lock_outline,
                title: 'Strict Account Privacy',
                desc: 'Only you can see this trash tab. Other users and readers cannot discover or read these tales.',
              ),
              const SizedBox(height: 12),
              _buildPolicyRow(
                icon: Icons.timer_outlined,
                title: '14-Day Grace Window',
                desc: 'Stories remain recoverable for exactly 14 days from deletion. The days remaining are displayed on each card.',
              ),
              const SizedBox(height: 12),
              _buildPolicyRow(
                icon: Icons.restore_rounded,
                title: 'One-Tap Restoration',
                desc: 'Tap restore at any time to return the tale back to your Drafts for editing.',
              ),
              const SizedBox(height: 12),
              _buildPolicyRow(
                icon: Icons.gavel_outlined,
                title: 'Curator Moderation Separation',
                desc: 'Tales removed by curators for safety violations do not enter personal trash and cannot be restored here.',
              ),
              const SizedBox(height: 12),
              _buildPolicyRow(
                icon: Icons.auto_delete_outlined,
                title: 'Permanent Automated Purge',
                desc: 'Once the 14-day window expires, tales are irreversibly deleted from servers.',
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.burntSienna,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicyRow({required IconData icon, required String title, required String desc}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.burntSienna),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(fontSize: 12, height: 1.35, color: AppColors.mutedCocoa),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.burntSienna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.burntSienna.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_delete_outlined, size: 18, color: AppColors.burntSienna),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '14-Day Self-Service Trash Window',
              style: AppTypography.storyHeading.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.burntSienna,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => _showRetentionDialog(context),
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.all(2.0),
              child: Icon(Icons.info_outline, size: 16, color: AppColors.burntSienna),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrashStoryCard extends ConsumerWidget {
  final StoryModel story;

  const _TrashStoryCard({required this.story});

  Future<void> _confirmRestore(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Restore to Drafts?', style: AppTypography.storyHeading.copyWith(fontSize: 18, color: AppColors.burntSienna)),
        content: Text(
          'Restore "${story.title}" back to your Drafts? You can review, polish, and edit your tale safely before publishing.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.burntSienna,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore to Drafts'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        final repo = ref.read(storyRepositoryProvider);
        await repo.restoreStory(story.id);

        ref.invalidate(myTrashStoriesProvider);
        ref.invalidate(myPublishedStoriesProvider);
        ref.invalidate(myDraftStoriesProvider);
        ref.read(feedStoriesProvider.notifier).handleRealtimeStoryDelete(story.id);
        ref.read(exploreStoriesProvider.notifier).handleRealtimeStoryDelete(story.id);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Tale "${story.title}" restored to Drafts.')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not restore tale: $e')),
          );
        }
      }
    }
  }

  Future<void> _confirmPermanentDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Delete Permanently?',
          style: AppTypography.storyHeading.copyWith(fontSize: 18, color: AppColors.error),
        ),
        content: Text(
          'Are you sure you want to permanently erase "${story.title}"? This action cannot be undone and your tale will be completely removed from the sanctuary immediately.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        final repo = ref.read(storyRepositoryProvider);
        await repo.permanentlyDeleteStory(story.id);

        ref.invalidate(myTrashStoriesProvider);
        ref.invalidate(myPublishedStoriesProvider);
        ref.invalidate(myDraftStoriesProvider);
        ref.read(feedStoriesProvider.notifier).handleRealtimeStoryDelete(story.id);
        ref.read(exploreStoriesProvider.notifier).handleRealtimeStoryDelete(story.id);
        ref.invalidate(bookmarkedStoriesProvider);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Tale "${story.title}" permanently erased from sanctuary.')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not permanently delete tale: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daysLeft = story.daysUntilPermanentDeletion;
    final hasCover = story.coverUrl != null && story.coverUrl!.trim().isNotEmpty;
    final surfaceColor = AppColors.surface(context);
    final borderColor = AppColors.warmSand.withValues(alpha: 0.6);

    return Container(
      key: ValueKey('trash_card_${story.id}'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Top Badges Row: Category on Left, Retention Countdown on Right
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Category Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.burntSienna.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.burntSienna.withValues(alpha: 0.2),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  story.categoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.kicker.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: AppColors.burntSienna,
                  ),
                ),
              ),

              // Retention countdown badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: daysLeft <= 3
                      ? AppColors.error.withValues(alpha: 0.12)
                      : AppColors.softParchment,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: daysLeft <= 3
                        ? AppColors.error.withValues(alpha: 0.4)
                        : AppColors.borderLight,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 13,
                      color: daysLeft <= 3 ? AppColors.error : AppColors.mutedCocoa,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      daysLeft <= 0 ? 'Purging today' : '$daysLeft d left',
                      style: AppTypography.captionMeta.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: daysLeft <= 3 ? AppColors.error : AppColors.mutedCocoa,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Middle Row: Editorial Title & Excerpt on Left, Thumbnail on Right
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      story.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.storyHeading.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        height: 1.3,
                        color: AppColors.textPrimaryColor(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    WrittleEditorialParser.buildSubtitle(
                      story.content,
                      AppTypography.uiBody.copyWith(
                        fontSize: 13,
                        height: 1.4,
                        color: AppColors.textSecondaryColor(context),
                      ),
                      isDark: false,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
              if (hasCover) ...[
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: StoryCoverImage(
                      coverUrl: story.coverUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 160,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // 3. Clear Divider Separating Content from Critical Actions
          const Divider(height: 1, color: AppColors.hairline),
          const SizedBox(height: 12),

          // 4. Distinct Bottom Action Buttons: Restore on Left, Delete on Right
          Row(
            children: [
              // Restore Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _confirmRestore(context, ref),
                  icon: const Icon(Icons.restore_outlined, size: 16, color: AppColors.burntSienna),
                  label: const Text(
                    'Restore',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.burntSienna,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.burntSienna.withValues(alpha: 0.5)),
                    backgroundColor: AppColors.burntSienna.withValues(alpha: 0.05),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Permanent Delete Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _confirmPermanentDelete(context, ref),
                  icon: const Icon(Icons.delete_forever_outlined, size: 16, color: AppColors.error),
                  label: const Text(
                    'Delete',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.error,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.error.withValues(alpha: 0.5)),
                    backgroundColor: AppColors.error.withValues(alpha: 0.05),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
