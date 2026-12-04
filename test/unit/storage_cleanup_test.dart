import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/services/storage_cleanup.dart';
import 'package:writtle/models/user_notification_model.dart';

void main() {
  group('WrittleStorageCleanup.pathFromPublicUrl', () {
    test('reads a public cover path', () {
      expect(
        WrittleStorageCleanup.pathFromPublicUrl(
          'https://demo.supabase.co/storage/v1/object/public/'
          'story_covers/covers/author_1700.jpg',
        ),
        'covers/author_1700.jpg',
      );
    });

    test('reads a signed avatar path and drops the query string', () {
      expect(
        WrittleStorageCleanup.pathFromPublicUrl(
          'https://demo.supabase.co/storage/v1/object/sign/'
          'story_covers/avatars/avatar_1.png?token=abc.def',
        ),
        'avatars/avatar_1.png',
      );
    });

    test('decodes encoded path segments', () {
      expect(
        WrittleStorageCleanup.pathFromPublicUrl(
          'https://demo.supabase.co/storage/v1/object/public/'
          'story_covers/covers/my%20cover.jpg',
        ),
        'covers/my cover.jpg',
      );
    });

    test('ignores local paths, data URIs, and other buckets', () {
      expect(
        WrittleStorageCleanup.pathFromPublicUrl('/data/user/0/cover.jpg'),
        isNull,
      );
      expect(
        WrittleStorageCleanup.pathFromPublicUrl('data:image/png;base64,abc'),
        isNull,
      );
      expect(
        WrittleStorageCleanup.pathFromPublicUrl(
          'https://demo.supabase.co/storage/v1/object/public/'
          'other_bucket/covers/file.jpg',
        ),
        isNull,
      );
      expect(WrittleStorageCleanup.pathFromPublicUrl(null), isNull);
    });
  });

  group('UserNotificationModel reply icon', () {
    test('comment_reply uses the reply icon', () {
      final notification = UserNotificationModel.fromMap({
        'id': 'n1',
        'notification_type': 'comment_reply',
        'title': 'New reply to your comment',
        'body': 'A tale',
        'is_read': false,
        'created_at': '2026-12-03T07:00:00Z',
      });

      expect(notification.type, 'comment_reply');
      expect(notification.icon, isNotNull);
    });
  });
}
