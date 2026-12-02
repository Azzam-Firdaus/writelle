import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/services/connectivity_service.dart';
import 'package:writtle/core/services/offline_sync_service.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/providers/feed_provider.dart';
import 'package:writtle/providers/story_interaction_provider.dart';
import 'package:writtle/repositories/story_repository.dart';

/// Batch G1 — H1 end-to-end behaviour of the optimistic interaction layer.
///
/// The repository now reports `false` when the server rejects the write and
/// re-throws transport failures. These tests pin what the UI layer does with
/// each outcome: revert on rejection, queue offline on transport failure.
class _FakeStoryRepository extends StoryRepository {
  _FakeStoryRepository({
    this.likeResult = true,
    this.bookmarkResult = true,
    this.likeError,
    this.bookmarkError,
  });

  final bool likeResult;
  final bool bookmarkResult;
  final Object? likeError;
  final Object? bookmarkError;

  int likeCalls = 0;
  int bookmarkCalls = 0;

  @override
  Future<bool> toggleLike(String storyId) async {
    likeCalls++;
    if (likeError != null) throw likeError!;
    return likeResult;
  }

  @override
  Future<bool> toggleBookmark(String storyId) async {
    bookmarkCalls++;
    if (bookmarkError != null) throw bookmarkError!;
    return bookmarkResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = OfflineSyncService.instance;
  final connectivity = WrittleConnectivityService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await service.clear();
    await StoryOfflineCache.clear();
    connectivity.setMockOnline(true);
  });

  tearDown(() async {
    connectivity.setMockOnline(null);
    service.dispose();
  });

  final sampleStory = StoryModel(
    id: 'story-h1-1',
    categoryId: 'cat-1',
    categoryName: 'Reflections',
    categorySlug: 'reflections',
    title: 'The Quiet Harbour',
    content: 'A small tale used to verify write failures.',
    authorName: 'Quiet Soul',
    isAnonymous: false,
    isLiked: false,
    likesCount: 5,
    isBookmarked: false,
    createdAt: DateTime(2026, 11, 20),
  );

  ProviderContainer containerWith(_FakeStoryRepository repo) {
    final container = ProviderContainer(
      overrides: [storyRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('Like write outcomes', () {
    test('a stored like is reported as success and kept', () async {
      final repo = _FakeStoryRepository(likeResult: true);
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleLike(sampleStory);

      expect(result, isTrue);
      expect(repo.likeCalls, 1);
      expect(notifier.getEffectiveStory(sampleStory).isLiked, isTrue);
      expect(notifier.getEffectiveStory(sampleStory).likesCount, 6);
      expect(service.pendingCount, 0);
    });

    test('a rejected insert is not reported as success and the optimistic like reverts', () async {
      final repo = _FakeStoryRepository(likeResult: false);
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleLike(sampleStory);

      expect(result, isFalse, reason: 'a rejected write must not look saved');
      final effective = notifier.getEffectiveStory(sampleStory);
      expect(effective.isLiked, isFalse, reason: 'optimistic like must not become permanent');
      expect(effective.likesCount, 5, reason: 'count must return to the server value');
      expect(
        service.pendingCount,
        0,
        reason: 'a permanent rejection must not be queued for offline retry',
      );
      expect(
        StoryOfflineCache.getStory(sampleStory.id)?.isLiked ?? false,
        isFalse,
        reason: 'the disk cache must not keep a phantom like',
      );
    });

    test('a transport failure keeps the optimistic like and queues it offline', () async {
      final repo = _FakeStoryRepository(
        likeError: const SocketException('offline'),
      );
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleLike(sampleStory);
      // The provider hands the intent to the queue without awaiting it.
      await pumpEventQueue();

      expect(result, isTrue, reason: 'offline likes stay optimistic by design');
      expect(notifier.getEffectiveStory(sampleStory).isLiked, isTrue);
      expect(service.pendingCount, 1);
      expect(service.pendingActions.first.type, 'like');
      expect(service.pendingActions.first.payload['desiredLiked'], isTrue);
    });

    test('removing a like still works and is never queued', () async {
      final repo = _FakeStoryRepository(likeResult: false);
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);
      final likedStory = sampleStory.copyWith(isLiked: true, likesCount: 10);

      final result = await notifier.toggleLike(likedStory);

      expect(result, isFalse);
      final effective = notifier.getEffectiveStory(likedStory);
      expect(effective.isLiked, isFalse);
      expect(effective.likesCount, 9);
      expect(service.pendingCount, 0);
    });
  });

  group('Bookmark write outcomes', () {
    test('a stored bookmark is reported as success and kept', () async {
      final repo = _FakeStoryRepository(bookmarkResult: true);
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleBookmark(sampleStory);

      expect(result, isTrue);
      expect(repo.bookmarkCalls, 1);
      expect(notifier.getEffectiveStory(sampleStory).isBookmarked, isTrue);
      expect(service.pendingCount, 0);
    });

    test('a rejected insert is not reported as success and the optimistic bookmark reverts', () async {
      final repo = _FakeStoryRepository(bookmarkResult: false);
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleBookmark(sampleStory);

      expect(result, isFalse, reason: 'a rejected write must not look saved');
      expect(
        notifier.getEffectiveStory(sampleStory).isBookmarked,
        isFalse,
        reason: 'optimistic bookmark must not become permanent',
      );
      expect(service.pendingCount, 0);
      expect(
        StoryOfflineCache.getStory(sampleStory.id)?.isBookmarked ?? false,
        isFalse,
        reason: 'the disk cache must not keep a phantom bookmark',
      );
    });

    test('a transport failure keeps the optimistic bookmark and queues it offline', () async {
      final repo = _FakeStoryRepository(
        bookmarkError: const SocketException('offline'),
      );
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleBookmark(sampleStory);
      // The provider hands the intent to the queue without awaiting it.
      await pumpEventQueue();

      expect(result, isTrue, reason: 'offline bookmarks stay optimistic by design');
      expect(notifier.getEffectiveStory(sampleStory).isBookmarked, isTrue);
      expect(service.pendingCount, 1);
      expect(service.pendingActions.first.type, 'bookmark');
      expect(service.pendingActions.first.payload['desiredBookmarked'], isTrue);
    });

    test('removing a bookmark still works and is never queued', () async {
      final repo = _FakeStoryRepository(bookmarkResult: false);
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);
      final bookmarkedStory = sampleStory.copyWith(isBookmarked: true);

      final result = await notifier.toggleBookmark(bookmarkedStory);

      expect(result, isFalse);
      expect(notifier.getEffectiveStory(bookmarkedStory).isBookmarked, isFalse);
      expect(service.pendingCount, 0);
    });
  });

  group('Offline design preserved', () {
    test('an offline tap never calls the repository and still queues the intent', () async {
      connectivity.setMockOnline(false);
      final repo = _FakeStoryRepository();
      final notifier = containerWith(repo).read(storyInteractionProvider.notifier);

      final result = await notifier.toggleLike(sampleStory);
      await pumpEventQueue();

      expect(result, isTrue);
      expect(repo.likeCalls, 0);
      expect(service.pendingCount, 1);
      expect(service.pendingActions.first.type, 'like');
    });
  });
}
