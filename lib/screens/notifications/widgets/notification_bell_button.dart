import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/notification_provider.dart';
import '../notifications_screen.dart';

class NotificationBellButton extends ConsumerStatefulWidget {
  const NotificationBellButton({super.key});

  @override
  ConsumerState<NotificationBellButton> createState() =>
      _NotificationBellButtonState();
}

class _NotificationBellButtonState
    extends ConsumerState<NotificationBellButton> {
  RealtimeChannel? _channel;
  String? _subscribedUserId;

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) Supabase.instance.client.removeChannel(channel);
    super.dispose();
  }

  void _subscribe(String? userId) {
    if (_subscribedUserId == userId) return;
    final old = _channel;
    if (old != null) Supabase.instance.client.removeChannel(old);
    _channel = null;
    _subscribedUserId = userId;
    if (userId == null) return;
    _channel = Supabase.instance.client
        .channel('notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: userId,
          ),
          callback: (_) {
            ref.invalidate(notificationsProvider);
            ref.invalidate(unreadNotificationsCountProvider);
          },
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    _subscribe(userId);
    if (userId == null) return const SizedBox.shrink();
    final unread = ref.watch(unreadNotificationsCountProvider).value ?? 0;
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
      icon: Semantics(
        label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
        child: Badge.count(
          count: unread,
          isLabelVisible: unread > 0,
          backgroundColor: AppColors.burntSienna,
          textColor: Colors.white,
          child: const Icon(Icons.notifications_none_rounded),
        ),
      ),
    );
  }
}
