import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../models/user_notification_model.dart';
import '../../providers/feed_provider.dart';
import '../../providers/notification_provider.dart';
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
      body: Column(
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
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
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
        destination = StoryReaderScreen(
          story: story,
          focusCommentId: widget.item.commentId,
        );
      } else if (widget.item.targetType == 'profile') {
        destination = const ProfileScreen();
      }

      if (destination == null || !mounted) return;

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

  Color get _accent {
    switch (widget.item.type) {
      case 'story_like':
        return AppColors.burntSienna;
      case 'story_reported':
        return AppColors.error;
      case 'story_comment':
        return AppColors.accentPrimary;
      default:
        return AppColors.deepOlive;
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

  @override
  Widget build(BuildContext context) {
    final accent = _accent;
    return Material(
      color: widget.item.isRead
          ? AppColors.surfaceWarmLight
          : AppColors.surfaceLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.borderLight.withValues(alpha: .8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _isOpening ? null : _openNotification,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _isOpening
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      )
                    : Icon(widget.item.icon, size: 22, color: accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            widget.item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.uiHeadline.copyWith(
                              fontWeight: widget.item.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!widget.item.isRead) ...[
                          const SizedBox(width: 10),
                          Semantics(
                            label: 'Unread',
                            child: Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(top: 6),
                              decoration: const BoxDecoration(
                                color: AppColors.burntSienna,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      widget.item.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.uiBody.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      _timestamp(widget.item.createdAt),
                      style: AppTypography.captionMeta.copyWith(
                        color: AppColors.textTertiary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
