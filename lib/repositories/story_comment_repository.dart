import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/story_comment_model.dart';

class StoryCommentRepository {
  final SupabaseClient? _customClient;

  StoryCommentRepository({SupabaseClient? supabase}) : _customClient = supabase;

  SupabaseClient? get _client {
    if (_customClient != null) return _customClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<List<StoryCommentModel>> getComments(String storyId) async {
    final client = _client;
    if (client == null) return [];
    final rows = await client
        .from('story_comments')
        .select()
        .eq('story_id', storyId)
        .eq('status', 'visible')
        .order('created_at');
    final userIds = (rows as List)
        .map((row) => (row as Map<String, dynamic>)['user_id'] as String)
        .toSet()
        .toList();
    final names = <String, String>{};
    final avatars = <String, String?>{};
    if (userIds.isNotEmpty) {
      try {
        final profiles = await client
            .from('profiles')
            .select('id, pen_name, avatar_url')
            .inFilter('id', userIds);
        for (final profile in profiles as List) {
          final map = profile as Map<String, dynamic>;
          final id = map['id'] as String?;
          final penName = map['pen_name'] as String?;
          if (id != null) {
            if (penName != null) names[id] = penName;
            avatars[id] = map['avatar_url'] as String?;
          }
        }
      } catch (_) {}
    }
    return (rows as List).map((row) {
      final map = Map<String, dynamic>.from(row as Map);
      final userId = map['user_id'] as String;
      return StoryCommentModel.fromMap(
        map,
        authorName: names[userId],
        authorAvatarUrl: avatars[userId],
      );
    }).toList();
  }

  Future<void> addComment({
    required String storyId,
    required String content,
    String? parentId,
  }) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      throw Exception('Please sign in to join the discussion.');
    }
    final trimmed = content.trim();
    if (trimmed.isEmpty || trimmed.length > 2000) {
      throw Exception('Comments must be between 1 and 2,000 characters.');
    }
    await client.from('story_comments').insert({
      'story_id': storyId,
      'user_id': userId,
      'content': trimmed,
      'parent_id': ?parentId,
    });
  }

  Future<void> deleteComment(String commentId) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      throw Exception('Please sign in to delete your comment.');
    }
    await client
        .from('story_comments')
        .delete()
        .eq('id', commentId)
        .eq('user_id', userId)
        .select('id');
  }

  Future<void> reportComment(
    String commentId,
    String reason, {
    String? details,
  }) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      throw Exception('Please sign in to report a comment.');
    }
    final trimmedDetails = details?.trim();
    try {
      await client.from('story_comment_reports').insert({
        'comment_id': commentId,
        'reporter_id': userId,
        'reason': reason,
        if (trimmedDetails != null && trimmedDetails.isNotEmpty)
          'details': trimmedDetails,
      });
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        throw Exception('You have already reported this comment.');
      }
      if (error.code == '42501') {
        throw Exception(
          'This comment can no longer be reported. It may have been removed.',
        );
      }
      throw Exception('Could not submit your report. Please try again.');
    }
  }
}
