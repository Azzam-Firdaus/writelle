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

    final notifications = (rows as List)
        .map(
          (row) => UserNotificationModel.fromMap(row as Map<String, dynamic>),
        )
        .toList();
    if (notifications.isEmpty) return notifications;

    final actorIds = <String>{
      for (final item in notifications)
        if (item.actorId != null) item.actorId!,
    };
    final commentIds = <String>{
      for (final item in notifications)
        if (item.commentId != null) item.commentId!,
    };
    final storyIds = <String>{
      for (final item in notifications)
        if (item.storyId != null) item.storyId!,
    };

    final profiles = <String, Map<String, dynamic>>{};
    final comments = <String, Map<String, dynamic>>{};
    final stories = <String, Map<String, dynamic>>{};

    await Future.wait<void>([
      _fetchByIds('profiles', actorIds, 'id, pen_name, avatar_url').then(
        (value) => profiles.addAll(value),
      ),
      _fetchByIds('story_comments', commentIds, 'id, content').then(
        (value) => comments.addAll(value),
      ),
      _fetchByIds('stories', storyIds, 'id, title, cover_url').then(
        (value) => stories.addAll(value),
      ),
    ]);

    return notifications.map((item) {
      final profile = item.actorId == null ? null : profiles[item.actorId];
      final comment = item.commentId == null ? null : comments[item.commentId];
      final story = item.storyId == null ? null : stories[item.storyId];
      final penName = (profile?['pen_name'] as String?)?.trim();
      final avatar = (profile?['avatar_url'] as String?)?.trim();
      final storyTitle = (story?['title'] as String?)?.trim();
      final cover = (story?['cover_url'] as String?)?.trim();
      final commentContent = (comment?['content'] as String?)?.trim();

      return item.copyWith(
        actorName: penName == null || penName.isEmpty ? null : penName,
        actorAvatarUrl: avatar == null || avatar.isEmpty ? null : avatar,
        storyTitle: storyTitle == null || storyTitle.isEmpty
            ? null
            : storyTitle,
        storyCoverUrl: cover == null || cover.isEmpty ? null : cover,
        commentPreview: commentContent == null || commentContent.isEmpty
            ? null
            : commentContent,
      );
    }).toList();
  }

  /// Batch lookup used for notification preview context.
  ///
  /// Each table is optional context: if the reader cannot see a row (RLS) or
  /// the request fails, the inbox still renders with the notification body.
  Future<Map<String, Map<String, dynamic>>> _fetchByIds(
    String table,
    Set<String> ids,
    String columns,
  ) async {
    if (ids.isEmpty) return const {};
    try {
      final rows = await client
          .from(table)
          .select(columns)
          .inFilter('id', ids.toList());
      return {
        for (final row in rows as List)
          if ((row as Map)['id'] is String)
            row['id'] as String: Map<String, dynamic>.from(row),
      };
    } catch (_) {
      return const {};
    }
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
