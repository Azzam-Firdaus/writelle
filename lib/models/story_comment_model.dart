class StoryCommentModel {
  final String id;
  final String storyId;
  final String userId;
  final String? parentId;
  final String content;
  final String authorName;
  final String? authorAvatarUrl;
  final DateTime createdAt;

  const StoryCommentModel({
    required this.id,
    required this.storyId,
    required this.userId,
    required this.content,
    required this.authorName,
    required this.createdAt,
    this.authorAvatarUrl,
    this.parentId,
  });

  factory StoryCommentModel.fromMap(
    Map<String, dynamic> map, {
    String? authorName,
    String? authorAvatarUrl,
  }) {
    return StoryCommentModel(
      id: map['id'] as String,
      storyId: map['story_id'] as String,
      userId: map['user_id'] as String,
      parentId: map['parent_id'] as String?,
      content: map['content'] as String,
      authorName: authorName ?? 'Reader',
      authorAvatarUrl: authorAvatarUrl,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
