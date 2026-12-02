import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/writtle_share_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/follow_toggle_action.dart';
import '../../core/widgets/story_reader_content.dart';
import '../../core/widgets/writtle_ambient_background.dart';
import '../../core/widgets/writtle_auth_guard.dart';
import '../../models/story_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/feed_provider.dart';
import '../../providers/story_interaction_provider.dart';
import '../../repositories/follow_repository.dart';
import '../editor/story_editor_screen.dart';
import '../profile/public_profile_screen.dart';
import '../profile/widgets/profile_follow_button.dart';
import 'story_comments_section.dart';

class StoryReaderScreen extends ConsumerStatefulWidget {
  final StoryModel story;
  final bool showQuoteGuideOnEnter;
  final String? focusCommentId;
  final bool openCommentsOnEnter;

  const StoryReaderScreen({
    super.key,
    required this.story,
    this.showQuoteGuideOnEnter = false,
    this.focusCommentId,
    this.openCommentsOnEnter = false,
  });

  @override
  ConsumerState<StoryReaderScreen> createState() => _StoryReaderScreenState();
}

class _StoryReaderScreenState extends ConsumerState<StoryReaderScreen> {
  late StoryModel _story;
  bool _isLiking = false;
  bool _isBookmarking = false;
  bool _isAuthor = false;

  @override
  void initState() {
    super.initState();
    _story = widget.story;
    _checkAuthorStatus();
    _recordView();
    if (!_story.isAnonymous) _loadAuthorProfileIfNeeded();
    if (widget.focusCommentId != null || widget.openCommentsOnEnter) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _story.status == 'published') {
          _openComments(focusCommentId: widget.focusCommentId);
        }
      });
    }
    if (widget.showQuoteGuideOnEnter) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "Highlight and select any text in the story, then tap 'Share as Quote'.",
              ),
              duration: Duration(seconds: 4),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      });
    }
  }

  Future<void> _recordView() async {
    final isNewUniqueRead = await ref
        .read(storyRepositoryProvider)
        .recordUniqueStoryView(_story.id);
    if (isNewUniqueRead && mounted) {
      final newCount = _story.viewsCount + 1;
      setState(() {
        _story = _story.copyWith(viewsCount: newCount);
      });
      ref
          .read(storyInteractionProvider.notifier)
          .notifyRemoteViewsCount(_story.id, newCount);
      ref
          .read(feedStoriesProvider.notifier)
          .handleRealtimeViewsChange(_story.id, newCount);
      ref
          .read(exploreStoriesProvider.notifier)
          .handleRealtimeViewsChange(_story.id, newCount);
    }
  }

  Future<void> _loadAuthorProfileIfNeeded() async {
    if (_story.isAnonymous) return;
    try {
      final authRepo = ref.read(authRepositoryProvider);
      if (_story.userId != null && _story.userId!.isNotEmpty) {
        final profile = await authRepo.getProfileById(_story.userId!);
        if (profile != null && mounted) {
          setState(() {
            _story = _story.copyWith(
              authorAvatarUrl: profile.avatarUrl ?? _story.authorAvatarUrl,
              authorIsAdmin: profile.isSuperAdmin,
            );
          });
        }
      } else if (_story.authorName.isNotEmpty &&
          _story.authorName != 'Anonymous') {
        final matches = await authRepo.searchProfiles(_story.authorName);
        final match = matches
            .where(
              (p) => p.penName.toLowerCase() == _story.authorName.toLowerCase(),
            )
            .firstOrNull;
        if (match != null && mounted) {
          setState(() {
            _story = _story.copyWith(
              authorAvatarUrl: match.avatarUrl ?? _story.authorAvatarUrl,
              authorIsAdmin: match.isSuperAdmin,
            );
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _checkAuthorStatus() async {
    final currentUserId =
        ref.read(currentUserIdProvider) ??
        ref.read(authRepositoryProvider).currentUser?.id;
    if (currentUserId != null && _story.userId == currentUserId) {
      if (mounted) setState(() => _isAuthor = true);
    } else {
      final isAuthor = await ref
          .read(storyRepositoryProvider)
          .isStoryAuthor(_story.id);
      if (mounted) setState(() => _isAuthor = isAuthor);
    }
  }

  Future<void> _handleEditStory() async {
    final updated = await Navigator.of(context).push<StoryModel>(
      MaterialPageRoute(
        builder: (_) => StoryEditorScreen(initialStory: _story),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _story = updated);
    }
    ref.invalidate(feedStoriesProvider);
    ref.invalidate(exploreStoriesProvider);
    ref.invalidate(myPublishedStoriesProvider);
    ref.invalidate(myDraftStoriesProvider);
  }

  Future<void> _openComments({String? focusCommentId}) async {
    if (_story.status != 'published') return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.88,
        child: StoryCommentsSection(
          storyId: _story.id,
          focusCommentId: focusCommentId,
        ),
      ),
    );
  }

  Future<void> _handleDeleteStory() async {
    if (!_isAuthor) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Erase Tale?'),
        content: const Text(
          'Are you sure you wish to release this story into silence? It will be safely kept in Trash for 14 days before permanent erasure.',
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
            child: const Text('Move to Trash'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        final repo = ref.read(storyRepositoryProvider);
        await repo.deleteStory(
          _story.id,
          asAdmin: false,
          storyTitle: _story.title,
        );
        ref.read(storyInteractionProvider.notifier).removeStory(_story.id);

        ref.invalidate(feedStoriesProvider);
        ref.invalidate(exploreStoriesProvider);
        ref.invalidate(myPublishedStoriesProvider);
        ref.invalidate(myDraftStoriesProvider);
        ref.invalidate(myTrashStoriesProvider);
        ref.invalidate(bookmarkedStoriesProvider);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tale returned to silence (moved to Trash).'),
            ),
          );
          Navigator.of(context).pop(true);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Could not erase tale: $e')));
        }
      }
    }
  }

  Future<void> _handleToggleLike() async {
    if (!WrittleAuthGuard.check(
      context,
      ref,
      title: 'Like Story',
      message: 'Please sign in or create an account to like this story.',
    )) {
      return;
    }

    if (_isLiking) return;
    _isLiking = true;

    try {
      final currentStory = ref
          .read(storyInteractionProvider.notifier)
          .getEffectiveStory(_story);
      await ref
          .read(storyInteractionProvider.notifier)
          .toggleLike(currentStory, context: context);
    } finally {
      if (mounted) setState(() => _isLiking = false);
    }
  }

  Future<void> _handleToggleBookmark() async {
    if (!WrittleAuthGuard.check(
      context,
      ref,
      title: 'Save to Keepsakes',
      message: 'Please sign in or create an account to preserve this story in your keepsakes.',
    )) {
      return;
    }

    if (_isBookmarking) return;
    _isBookmarking = true;

    try {
      final currentStory = ref
          .read(storyInteractionProvider.notifier)
          .getEffectiveStory(_story);
      await ref
          .read(storyInteractionProvider.notifier)
          .toggleBookmark(currentStory, context: context);
    } finally {
      if (mounted) setState(() => _isBookmarking = false);
    }
  }

  Future<void> _handleShareStory() async {
    try {
      await WrittleShareService.showShareOptions(
        context,
        _story,
        isInsideReader: true,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to share: $e')));
      }
    }
  }

  void _showReportDialog() {
    if (!WrittleAuthGuard.check(
      context,
      ref,
      title: 'Report Story',
      message: 'Please sign in or create an account to report this story.',
    )) {
      return;
    }

    String selectedReason = 'spam';
    final detailsController = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.surface(ctx),
            title: Text(
              'Report Story',
              style: AppTypography.storyHeading.copyWith(fontSize: 18),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Please select the reason for reporting this story:',
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String>(
                    value: selectedReason,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'spam',
                        child: Text('Spam or Advertisement'),
                      ),
                      DropdownMenuItem(
                        value: 'harassment',
                        child: Text('Harassment or Bullying'),
                      ),
                      DropdownMenuItem(
                        value: 'hate_speech',
                        child: Text('Hate Speech'),
                      ),
                      DropdownMenuItem(
                        value: 'explicit_content',
                        child: Text('Explicit / Inappropriate Content'),
                      ),
                      DropdownMenuItem(
                        value: 'other',
                        child: Text('Other Violation'),
                      ),
                    ],
                    onChanged: isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setDialogState(() => selectedReason = val);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detailsController,
                    enabled: !isSubmitting,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Additional details (optional)...',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDialogState(() => isSubmitting = true);
                        final navigator = Navigator.of(ctx);
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final repo = ref.read(storyRepositoryProvider);
                          await repo.reportStory(
                            _story.id,
                            selectedReason,
                            detailsController.text,
                          );
                          if (ctx.mounted) navigator.pop();
                          if (mounted) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Thank you. The report has been submitted.',
                                ),
                              ),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() => isSubmitting = false);
                          }
                          if (mounted) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  e.toString().replaceAll('Exception: ', ''),
                                ),
                              ),
                            );
                          }
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Submit Report'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() => detailsController.dispose());
  }

  void _onAuthorTapped(BuildContext context) {
    if (_story.isAnonymous) {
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
                decoration: const BoxDecoration(
                  color: AppColors.surfaceWarm,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: AppColors.textSecondary,
                  size: 26,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Veiled in Anonymity',
                style: AppTypography.storyHeading.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'This author chose to share this tale under a cloak of quiet silence. Their identity remains sheltered in Writtle.',
                textAlign: TextAlign.center,
                style: AppTypography.uiBody.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
    } else {
      if (_story.userId == null || _story.userId!.isEmpty) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PublicProfileScreen(
            authorId: _story.userId!,
            initialPenName: _story.authorName,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(storyInteractionProvider);
    final currentStory = ref
        .read(storyInteractionProvider.notifier)
        .getEffectiveStory(_story);

    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: AppColors.textPrimaryColor(context),
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: Icon(
              currentStory.isBookmarked
                  ? Icons.bookmark
                  : Icons.bookmark_border,
              color: currentStory.isBookmarked
                  ? AppColors.burntSienna
                  : AppColors.textPrimaryColor(context),
            ),
            onPressed: _handleToggleBookmark,
          ),
          IconButton(
            icon: Icon(
              Icons.share_outlined,
              color: AppColors.textPrimaryColor(context),
            ),
            tooltip: 'Share Tale',
            onPressed: _handleShareStory,
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert,
              color: AppColors.textPrimaryColor(context),
            ),
            onSelected: (val) {
              if (val == 'edit') {
                _handleEditStory();
              } else if (val == 'delete') {
                _handleDeleteStory();
              } else if (val == 'report') {
                _showReportDialog();
              }
            },
            itemBuilder: (context) => [
              if (_isAuthor)
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Edit Tale'),
                    ],
                  ),
                ),
              if (_isAuthor)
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
                        'Erase Tale',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ],
                  ),
                ),
              if (!_isAuthor)
                const PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        size: 18,
                        color: AppColors.error,
                      ),
                      SizedBox(width: 8),
                      Text('Report Whisper'),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: WrittleAmbientBackground(
        variant: AmbientVariant.reader,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 16),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 22.0,
              vertical: 8.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (currentStory.isAnonymous &&
                    currentStory.moderationAuthorName != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.deepOlive.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.deepOlive.withValues(alpha: .2),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.admin_panel_settings_outlined,
                          size: 20,
                          color: AppColors.deepOlive,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Moderator view',
                                style: AppTypography.uiBodyMedium.copyWith(
                                  color: AppColors.deepOlive,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Anonymous account: ${currentStory.moderationAuthorName}',
                                style: AppTypography.captionMeta,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                StoryReaderContent(
                  story: currentStory,
                  isAuthor: _isAuthor,
                  isAuthenticated: ref
                      .watch(authRepositoryProvider)
                      .isAuthenticated,
                  onLikeTap: _handleToggleLike,
                  onCommentTap: () => _openComments(),
                  onBookmarkTap: _handleToggleBookmark,
                  onShareQuote: (selectedText) {
                    WrittleShareService.showShareModal(
                      context,
                      currentStory,
                      initialQuote: selectedText,
                    );
                  },
                  onAuthorTap: () => _onAuthorTapped(context),
                  followButton:
                      (!_story.isAnonymous &&
                          _story.userId != null &&
                          !_isAuthor)
                      ? _FollowAuthorPill(authorId: _story.userId!)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Follow/Following author pill button for Story Reader (Image 1).
class _FollowAuthorPill extends ConsumerStatefulWidget {
  final String authorId;
  const _FollowAuthorPill({required this.authorId});

  @override
  ConsumerState<_FollowAuthorPill> createState() => _FollowAuthorPillState();
}

class _FollowAuthorPillState extends ConsumerState<_FollowAuthorPill> {
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(authRepositoryProvider).currentUser?.id;
    if (currentUserId == null || currentUserId == widget.authorId) {
      return const SizedBox.shrink();
    }

    final isFollowingAsync = ref.watch(
      isFollowingTargetProvider(widget.authorId),
    );
    final isFollowing = isFollowingAsync.value ?? false;
    return ProfileFollowButton(
      isFollowing: isFollowing,
      isLoading: _isLoading,
      onPressed: () {
        FollowToggleAction.run(
          ref: ref,
          context: context,
          currentUserId: currentUserId,
          targetUserId: widget.authorId,
          isFollowing: isFollowing,
          promptGuest: false,
          onStart: () => setState(() => _isLoading = true),
          onFinish: () {
            if (mounted) setState(() => _isLoading = false);
          },
          onError: (_) {},
          // Reader only surfaces follow state + author stats, so it keeps
          // its original two-provider invalidation set. The global
          // realtime listener in MainShellScreen refreshes the wider
          // follow set when the database changes.
          invalidateProviders: () {
            ref.invalidate(isFollowingTargetProvider(widget.authorId));
            ref.invalidate(userFollowStatsProvider(widget.authorId));
          },
        );
      },
      width: 88,
    );
  }
}
