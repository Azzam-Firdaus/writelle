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
      );

  IconData get icon {
    switch (type) {
      case 'story_like':
        return Icons.favorite_outline;
      case 'story_reported':
        return Icons.flag_outlined;
      case 'story_comment':
        return Icons.chat_bubble_outline;
      default:
        return Icons.warning_amber_rounded;
    }
  }
}
