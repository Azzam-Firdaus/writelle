import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_notification_model.dart';
import '../repositories/notification_repository.dart';
import 'auth_provider.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(Supabase.instance.client),
);
final notificationsProvider = FutureProvider<List<UserNotificationModel>>((
  ref,
) async {
  if (ref.watch(currentUserIdProvider) == null) return [];
  return ref.watch(notificationRepositoryProvider).getNotifications();
});
final unreadNotificationsCountProvider = FutureProvider<int>((ref) async {
  if (ref.watch(currentUserIdProvider) == null) return 0;
  return ref.watch(notificationRepositoryProvider).getUnreadCount();
});
