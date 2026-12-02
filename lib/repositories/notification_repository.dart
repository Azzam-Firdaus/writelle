import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_notification_model.dart';

class NotificationRepository {
  final SupabaseClient client;
  NotificationRepository(this.client);

  Future<List<UserNotificationModel>> getNotifications() async {
    final rows = await client
        .from('user_notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(100);
    return (rows as List)
        .map(
          (row) => UserNotificationModel.fromMap(row as Map<String, dynamic>),
        )
        .toList();
  }

  Future<int> getUnreadCount() async {
    final rows = await client
        .from('user_notifications')
        .select('id')
        .eq('is_read', false);
    return (rows as List).length;
  }

  Future<void> markRead(String id) async {
    await client
        .from('user_notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }

  Future<void> markAllRead() async {
    await client
        .from('user_notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('is_read', false);
  }
}
