import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../models/user_notification_model.dart';
import '../../providers/feed_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/story_interaction_provider.dart';
import '../profile/profile_screen.dart';
import '../reader/story_reader_screen.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsCountProvider).value ?? 0;

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundLight,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Notifications', style: AppTypography.pageHeader),
        actions: [
          if (unread > 0)
            IconButton(
              tooltip: 'Mark all as read',
              onPressed: () async {
                await ref.read(notificationRepositoryProvider).markAllRead();
                ref.invalidate(notificationsProvider);
                ref.invalidate(unreadNotificationsCountProvider);
              },
              icon: const Icon(Icons.done_all_rounded),
            ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: AppColors.borderColor(context).withValues(alpha: .6),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Recent activity',
                              style: AppTypography.storyHeading.copyWith(
                                fontSize: 21,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Updates about your stories and profile.',
                              style: AppTypography.captionMeta.copyWith(
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (unread > 0) _UnreadCount(count: unread),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: notifications.when(
                loading: () => const _NotificationsLoading(),
                error: (_, _) => _NotificationsError(
                  onRetry: () {
                    ref.invalidate(notificationsProvider);
                    ref.invalidate(unreadNotificationsCountProvider);
                  },
                ),
                data: (items) => items.isEmpty
                    ? _NotificationsEmpty(
                        onRefresh: () async {
                          ref.invalidate(notificationsProvider);
                          await ref.read(notificationsProvider.future);
                        },
                      )
                    : RefreshIndicator(
                        color: AppColors.accentPrimary,
                        onRefresh: () async {
                          ref.invalidate(notificationsProvider);
                          await ref.read(notificationsProvider.future);
                          ref.invalidate(unreadNotificationsCountProvider);
                        },
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) => Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 720),
                              child: _NotificationTile(item: items[index]),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnreadCount extends StatelessWidget {
  final int count;
  const _UnreadCount({required this.count});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.accentPrimary.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '$count unread',
      style: AppTypography.captionMeta.copyWith(
        color: AppColors.accentPrimary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _NotificationsEmpty extends StatelessWidget {
  final Future<void> Function() onRefresh;
  const _NotificationsEmpty({required this.onRefresh});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => RefreshIndicator(
      color: AppColors.accentPrimary,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceWarmLight,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Icon(
                          Icons.notifications_none_rounded,
                          size: 34,
                          color: AppColors.burntSienna,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'You’re all caught up',
                        textAlign: TextAlign.center,
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 22,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Likes, reports, and moderation updates about your stories will appear here.',
                        textAlign: TextAlign.center,
                        style: AppTypography.uiBody.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.55,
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
  );
}

class _NotificationsLoading extends StatelessWidget {
  const _NotificationsLoading();

  @override
  Widget build(BuildContext context) => ListView.separated(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    itemCount: 4,
    separatorBuilder: (_, _) => const SizedBox(height: 10),
    itemBuilder: (context, index) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Container(
          height: 104,
          decoration: BoxDecoration(
            color: AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderLight),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.surfaceWarmLight,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: index.isEven ? .55 : .42,
                      child: Container(
                        height: 13,
                        color: AppColors.surfaceWarmLight,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FractionallySizedBox(
                      widthFactor: index.isEven ? .82 : .68,
                      child: Container(
                        height: 10,
                        color: AppColors.surfaceWarmLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NotificationsError extends StatelessWidget {
  final VoidCallback onRetry;
  const _NotificationsError({required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 34,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: 12),
          Text('Couldn’t load notifications', style: AppTypography.uiHeadline),
          const SizedBox(height: 4),
          Text(
            'Check your connection and try again.',
            textAlign: TextAlign.center,
            style: AppTypography.uiBody.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

class _NotificationTile extends ConsumerStatefulWidget {
  final UserNotificationModel item;
  const _NotificationTile({required this.item});

  @override
  ConsumerState<_NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends ConsumerState<_NotificationTile> {
  bool _isOpening = false;

  Future<void> _openNotification() async {
    if (_isOpening) return;
    setState(() => _isOpening = true);

    try {
      final storyId = widget.item.storyId;
      Widget? destination;
      var showWarningDetail = false;

      if (storyId != null) {
        final story = await ref
            .read(storyRepositoryProvider)
            .getStoryById(storyId);
        if (!mounted) return;
        if (story == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This story is no longer available.')),
          );
          return;
        }
        // The story was fetched straight from the database, so its personal
        // like/bookmark flags are authoritative. Seed the shared interaction
        // state with them so the reader cannot show a stale, un-liked heart.
        ref
            .read(storyInteractionProvider.notifier)
            .syncAuthoritativeInteraction(story);
        // A comment notification opens the story with the discussion sheet
        // already visible and the specific comment highlighted. Like and
        // report notifications open the story without the comment sheet.
        final isComment =
            widget.item.type == 'story_comment' ||
            widget.item.type == 'comment_reply';
        destination = StoryReaderScreen(
          story: story,
          focusCommentId: isComment ? widget.item.commentId : null,
          openCommentsOnEnter: isComment,
        );
      } else if (widget.item.type == 'warning') {
        // Account warnings carry no story to open. Show the moderator's note in
        // place instead of dropping the reader onto their own profile.
        showWarningDetail = true;
      } else if (widget.item.targetType == 'profile') {
        destination = const ProfileScreen();
      }

      if (destination == null && !showWarningDetail) return;

      if (!widget.item.isRead) {
        try {
          await ref
              .read(notificationRepositoryProvider)
              .markRead(widget.item.id);
          if (mounted) {
            ref.invalidate(notificationsProvider);
            ref.invalidate(unreadNotificationsCountProvider);
          }
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Could not mark this notification as read.'),
              ),
            );
          }
        }
      }

      if (showWarningDetail) {
        if (mounted) await _showWarningDetail();
        return;
      }

      if (mounted) {
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => destination!));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open this notification. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isOpening = false);
    }
  }

  Future<void> _showWarningDetail() async {
    final item = widget.item;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          item.title.trim().isEmpty ? 'Moderation notice' : item.title.trim(),
          style: AppTypography.storyHeading.copyWith(fontSize: 20),
        ),
        content: SingleChildScrollView(
          child: Text(
            item.body.trim().isEmpty
                ? 'A moderator reviewed your account activity.'
                : item.body.trim(),
            style: AppTypography.uiBody.copyWith(
              fontSize: 14.5,
              height: 1.55,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  Color get _accent {
    switch (widget.item.type) {
      case 'story_like':
        return AppColors.burntSienna;
      case 'story_reported':
        return AppColors.error;
      case 'story_comment':
      case 'comment_reply':
        return AppColors.deepOlive;
      default:
        return AppColors.mutedCocoa;
    }
  }

  String _timestamp(DateTime value) {
    final date = value.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final time =
        '${date.hour % 12 == 0 ? 12 : date.hour % 12}:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}';
    if (day == today) return 'Today · $time';
    if (day == today.subtract(const Duration(days: 1))) {
      return 'Yesterday · $time';
    }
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
    return '${months[date.month - 1]} ${date.day} · $time';
  }

  String get _actorLabel {
    final name = widget.item.actorName?.trim();
    return (name == null || name.isEmpty) ? 'A reader' : name;
  }

  String? get _storyTitle {
    final title = widget.item.storyTitle?.trim();
    if (title != null && title.isNotEmpty) return title;
    // Comment notifications store the story title in the body. Like and
    // report bodies are full sentences, so they are not usable as a title.
    if (widget.item.type == 'story_comment' ||
        widget.item.type == 'comment_reply') {
      final fallback = widget.item.body.trim();
      return fallback.isEmpty ? null : fallback;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final accent = _accent;
    final tileColor = item.isRead
        ? AppColors.surfaceWarmLight
        : AppColors.surfaceLight;
    final coverUrl = item.storyCoverUrl?.trim();
    final hasCover = coverUrl != null && coverUrl.isNotEmpty;

    return Material(
      color: tileColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.borderLight.withValues(alpha: .8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _isOpening ? null : _openNotification,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _NotificationAvatar(
                item: item,
                accent: accent,
                tileColor: tileColor,
                opening: _isOpening,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeadline(context),
                    const SizedBox(height: 4),
                    _buildPreview(context),
                    const SizedBox(height: 7),
                    _buildMeta(context),
                  ],
                ),
              ),
              if (hasCover) ...[
                const SizedBox(width: 12),
                _StoryThumbnail(url: coverUrl),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeadline(BuildContext context) {
    final item = widget.item;
    final nameStyle = AppTypography.uiBody.copyWith(
      fontSize: 14.5,
      height: 1.35,
      fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w700,
      color: AppColors.textPrimary,
    );
    final actionStyle = AppTypography.uiBody.copyWith(
      fontSize: 14.5,
      height: 1.35,
      fontWeight: FontWeight.w400,
      color: AppColors.textSecondary,
    );

    switch (item.type) {
      case 'story_like':
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(text: _actorLabel, style: nameStyle),
              TextSpan(text: ' liked your story', style: actionStyle),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      case 'story_comment':
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(text: _actorLabel, style: nameStyle),
              TextSpan(text: ' commented on your story', style: actionStyle),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      case 'comment_reply':
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(text: _actorLabel, style: nameStyle),
              TextSpan(text: ' replied to your comment', style: actionStyle),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      case 'story_reported':
        return Text(
          'Your story was reported',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: nameStyle,
        );
      default:
        return Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: nameStyle,
        );
    }
  }

  Widget _buildPreview(BuildContext context) {
    final item = widget.item;
    final title = _storyTitle;

    switch (item.type) {
      case 'story_like':
      case 'story_reported':
        if (title == null) return const SizedBox.shrink();
        return Text(
          '“$title”',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.pullQuote.copyWith(
            fontSize: 13.5,
            height: 1.4,
            color: AppColors.textSecondary,
          ),
        );
      case 'story_comment':
      case 'comment_reply':
        final comment = item.commentPreview?.trim();
        return Text(
          comment == null || comment.isEmpty
              ? 'Open the story to read the full comment.'
              : '“$comment”',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.pullQuote.copyWith(
            fontSize: 14,
            height: 1.45,
            color: AppColors.textPrimary,
          ),
        );
      default:
        if (item.body.trim().isEmpty) return const SizedBox.shrink();
        return Text(
          item.body,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.uiBody.copyWith(
            fontSize: 13,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        );
    }
  }

  Widget _buildMeta(BuildContext context) {
    final item = widget.item;
    final showStoryTitle =
        (item.type == 'story_comment' || item.type == 'comment_reply') &&
        _storyTitle != null;
    final metaStyle = AppTypography.captionMeta.copyWith(
      color: AppColors.textTertiary,
      fontSize: 11.5,
    );

    return Row(
      children: [
        Text(_timestamp(item.createdAt), style: metaStyle),
        if (showStoryTitle) ...[
          Text(' · ', style: metaStyle),
          Flexible(
            child: Text(
              _storyTitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ],
        if (!item.isRead) ...[
          const SizedBox(width: 8),
          Semantics(
            label: 'Unread',
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: AppColors.burntSienna,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _NotificationAvatar extends StatelessWidget {
  const _NotificationAvatar({
    required this.item,
    required this.accent,
    required this.tileColor,
    required this.opening,
  });

  final UserNotificationModel item;
  final Color accent;
  final Color tileColor;
  final bool opening;

  @override
  Widget build(BuildContext context) {
    final name = item.actorName?.trim();
    final hasActor = name != null && name.isNotEmpty;
    final imageUrl = item.actorAvatarUrl?.trim();

    Widget core;
    if (opening) {
      core = Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .10),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: accent),
        ),
      );
    } else if (hasActor) {
      core = ClipOval(
        child: SizedBox(
          width: 46,
          height: 46,
          child: imageUrl != null && imageUrl.isNotEmpty
              ? Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _initialsAvatar(name),
                )
              : _initialsAvatar(name),
        ),
      );
    } else {
      core = Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .10),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(item.icon, size: 21, color: accent),
      );
    }

    if (!hasActor || opening) return core;

    return SizedBox(
      width: 50,
      height: 50,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(top: 0, left: 0, child: core),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                border: Border.all(color: tileColor, width: 2),
              ),
              alignment: Alignment.center,
              child: Icon(item.icon, size: 10, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _initialsAvatar(String? name) {
    return Container(
      color: AppColors.warmSand.withValues(alpha: .75),
      alignment: Alignment.center,
      child: Text(
        _notificationInitials(name),
        style: AppTypography.uiBodyMedium.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.espresso,
        ),
      ),
    );
  }
}

class _StoryThumbnail extends StatelessWidget {
  const _StoryThumbnail({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: AppColors.surfaceWarmLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(
            Icons.menu_book_outlined,
            size: 20,
            color: AppColors.textTertiary,
          ),
        ),
      ),
    );
  }
}

String _notificationInitials(String? name) {
  final trimmed = name?.trim() ?? '';
  if (trimmed.isEmpty) return '?';
  final parts = trimmed.split(RegExp(r'\s+'));
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
}
