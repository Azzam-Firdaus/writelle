import 'package:flutter/material.dart';

class UserNotificationModel {
  final String id;
  final String type;
  final String title;
  final String body;
  final String? storyId;
  final String? commentId;
  final String? targetType;
  final bool isRead;
  final DateTime createdAt;

  /// Actor context resolved by the repository. `actorId` comes from the
  /// notification row, while the name/avatar and comment preview are joined
  /// in so the inbox can render a rich, Instagram-style preview.
  final String? actorId;
  final String? actorName;
  final String? actorAvatarUrl;
  final String? storyTitle;
  final String? storyCoverUrl;
  final String? commentPreview;

  const UserNotificationModel({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.storyId,
    this.commentId,
    this.targetType,
    required this.isRead,
    required this.createdAt,
    this.actorId,
    this.actorName,
    this.actorAvatarUrl,
    this.storyTitle,
    this.storyCoverUrl,
    this.commentPreview,
  });

  factory UserNotificationModel.fromMap(Map<String, dynamic> map) =>
      UserNotificationModel(
        id: map['id'] as String,
        type: map['notification_type'] as String? ?? 'warning',
        title: map['title'] as String? ?? 'Notifications',
        body: map['body'] as String? ?? '',
        storyId: map['story_id'] as String?,
        commentId: map['comment_id'] as String?,
        targetType: map['target_type'] as String?,
        isRead: map['is_read'] as bool? ?? false,
        createdAt:
            DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.now(),
        actorId: map['actor_id'] as String?,
      );

  UserNotificationModel copyWith({
    String? actorName,
    String? actorAvatarUrl,
    String? storyTitle,
    String? storyCoverUrl,
    String? commentPreview,
  }) {
    return UserNotificationModel(
      id: id,
      type: type,
      title: title,
      body: body,
      storyId: storyId,
      commentId: commentId,
      targetType: targetType,
      isRead: isRead,
      createdAt: createdAt,
      actorId: actorId,
      actorName: actorName ?? this.actorName,
      actorAvatarUrl: actorAvatarUrl ?? this.actorAvatarUrl,
      storyTitle: storyTitle ?? this.storyTitle,
      storyCoverUrl: storyCoverUrl ?? this.storyCoverUrl,
      commentPreview: commentPreview ?? this.commentPreview,
    );
  }

  IconData get icon {
    switch (type) {
      case 'story_like':
        return Icons.favorite_outline;
      case 'story_reported':
        return Icons.flag_outlined;
      case 'story_comment':
        return Icons.chat_bubble_outline;
      case 'comment_reply':
        return Icons.reply_rounded;
      default:
        return Icons.warning_amber_rounded;
    }
  }
}
