import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/services/connectivity_service.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/providers/auth_provider.dart';
import 'package:writtle/screens/bookmarks/bookmarks_screen.dart';
import 'package:writtle/screens/main_shell_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Keepsakes Offline Cache & Zero-Banner Tests', () {
    late WrittleConnectivityService service;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      service = WrittleConnectivityService.instance;
      service.setMockOnline(true);
      await StoryOfflineCache.clear();
    });

    tearDown(() async {
      service.setMockOnline(null);
      await StoryOfflineCache.clear();
    });

    test('StoryOfflineCache stores and retrieves bookmarked stories offline', () {
      final now = DateTime.now();
      final story1 = StoryModel(
        id: 'story-bk-1',
        title: 'Cached Whispers',
        content: 'Preserved words in the silence.',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        authorName: 'Quiet Reader',
        isAnonymous: false,
        createdAt: now,
        isBookmarked: true,
      );
      final story2 = StoryModel(
        id: 'story-bk-2',
        title: 'Ancient Parchment',
        content: 'Historical reflections preserved.',
        categoryId: 'cat-2',
        categoryName: 'Fiction',
        categorySlug: 'fiction',
        authorName: 'Scribe',
        isAnonymous: true,
        createdAt: now,
        isBookmarked: true,
      );

      // Save to offline bookmarks cache
      StoryOfflineCache.saveBookmarkedStories([story1, story2]);

      final cached = StoryOfflineCache.getCachedBookmarkedStories();
      expect(cached.length, 2);
      expect(cached.map((s) => s.id), containsAll(['story-bk-1', 'story-bk-2']));
      expect(cached.every((s) => s.isBookmarked), isTrue);

      // Unbookmark story1
      StoryOfflineCache.updateBookmarkStatus('story-bk-1', false);
      final updated = StoryOfflineCache.getCachedBookmarkedStories();
      expect(updated.length, 1);
      expect(updated.first.id, 'story-bk-2');
    });

    testWidgets('BookmarksScreen renders cached keepsakes when offline', (tester) async {
      service.setMockOnline(false);

      final now = DateTime.now();
      final story = StoryModel(
        id: 'story-offline-keepsake',
        title: 'Preserved Offline Tale',
        content: 'This story was saved before disconnecting.',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        authorName: 'Quiet Soul',
        isAnonymous: false,
        createdAt: now,
        isBookmarked: true,
      );
      StoryOfflineCache.saveBookmarkedStories([story]);

      final container = ProviderContainer(
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          currentUserIdProvider.overrideWithValue('test-user-id'),
          authStateProvider.overrideWith((ref) => const Stream.empty()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: BookmarksScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify that offline keepsake story is rendered
      expect(find.text('Preserved Offline Tale'), findsOneWidget);
    });

    testWidgets('MainShellScreen renders cleanly without any offline banner', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isAuthenticatedProvider.overrideWithValue(false),
          authStateProvider.overrideWith((ref) => const Stream.empty()),
        ],
      );
      addTearDown(container.dispose);

      // Force offline
      service.setMockOnline(false);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: MainShellScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify NO offline banner widgets or texts exist
      expect(find.textContaining('Offline Sanctuary'), findsNothing);
      expect(find.textContaining('Mode Offline'), findsNothing);
      expect(find.textContaining('Retry'), findsNothing);
      expect(find.textContaining('Coba Lagi'), findsNothing);
    });
  });
}
