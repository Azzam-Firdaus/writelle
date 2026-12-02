import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/services/offline_sync_service.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/repositories/auth_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OfflineSyncService & Offline Auth Tests', () {
    final service = OfflineSyncService.instance;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await service.clear();
      await StoryOfflineCache.clear();
    });

    tearDown(() {
      service.dispose();
    });

    test('Enqueueing like collapses duplicates and maintains latest intent', () async {
      await service.enqueueLike(storyId: 'story-123', desiredLiked: true);
      expect(service.pendingCount, 1);
      expect(service.pendingActions.first.type, 'like');
      expect(service.pendingActions.first.payload['desiredLiked'], true);

      // User changes mind offline and unlikes
      await service.enqueueLike(storyId: 'story-123', desiredLiked: false);
      expect(service.pendingCount, 1);
      expect(service.pendingActions.first.payload['desiredLiked'], false);
    });

    test('Enqueueing bookmark updates queue correctly', () async {
      await service.enqueueBookmark(storyId: 'story-456', desiredBookmarked: true);
      expect(service.pendingCount, 1);
      expect(service.pendingActions.first.type, 'bookmark');
      expect(service.pendingActions.first.payload['desiredBookmarked'], true);
    });

    test('Enqueueing follow updates queue with follower and following payload', () async {
      await service.enqueueFollow(
        followerId: 'user-1',
        followingId: 'user-2',
        isFollowing: true,
      );
      expect(service.pendingCount, 1);
      final action = service.pendingActions.first;
      expect(action.type, 'follow');
      expect(action.payload['followerId'], 'user-1');
      expect(action.payload['followingId'], 'user-2');
      expect(action.payload['isFollowing'], true);
    });

    test('StoryOfflineCache preserves local likes and bookmarks during reconciliation', () {
      final story = StoryModel(
        id: 'story-preserve-1',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        title: 'Preserved Tale',
        content: 'Offline content',
        authorName: 'Test Author',
        isAnonymous: false,
        createdAt: DateTime(2026, 11, 19),
        isLiked: true,
        isBookmarked: true,
        likesCount: 10,
      );

      // Save initial story with liked and bookmarked true
      StoryOfflineCache.saveStories([story]);
      expect(StoryOfflineCache.getStory('story-preserve-1')?.isLiked, true);
      expect(StoryOfflineCache.getStory('story-preserve-1')?.isBookmarked, true);

      // Incoming background fetch from guest without user liked flags (defaults to false)
      final incomingFromGuest = story.copyWith(
        isLiked: false,
        isBookmarked: false,
        likesCount: 10,
      );

      // saveStories should preserve user's local interactions
      StoryOfflineCache.saveStories([incomingFromGuest], preserveLocalInteractions: true);
      final cached = StoryOfflineCache.getStory('story-preserve-1');
      expect(cached?.isLiked, true);
      expect(cached?.isBookmarked, true);
    });

    test('AuthRepository cachedUserId maintains offline session', () async {
      await AuthRepository.persistCachedUserId('test-persisted-user-id');
      final repo = AuthRepository();
      expect(repo.cachedUserId, 'test-persisted-user-id');

      await AuthRepository.persistCachedUserId(null);
      expect(repo.cachedUserId, isNull);
    });
  });
}
