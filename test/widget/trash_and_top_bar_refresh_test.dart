import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/cover_cache.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/providers/auth_provider.dart';
import 'package:writtle/screens/feed/home_feed_screen.dart';
import 'package:writtle/screens/profile/profile_screen.dart';
import 'package:writtle/screens/search/search_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StoryOfflineCache.init();
    await StoryOfflineCache.clear();
  });

  group('Top Bar Refresh Buttons Removal Tests', () {
    testWidgets('HomeFeedScreen does not render top bar refresh button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: HomeFeedScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top bar refresh icon is removed in favor of pull-to-refresh
      expect(find.byTooltip('Refresh Sanctuary'), findsNothing);
      expect(find.byType(RefreshIndicator), findsOneWidget);
    });

    testWidgets('SearchScreen Explore does not render top bar refresh button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top bar refresh icon is removed in favor of pull-to-refresh
      expect(find.byTooltip('Refresh Chronicles'), findsNothing);
      expect(find.byType(RefreshIndicator), findsOneWidget);
    });
  });

  group('Dedicated Trash Story Card UI Tests', () {
    final deletedStory = StoryModel(
      id: 'trash-story-1',
      categoryId: 'cat-reflections',
      categoryName: 'Reflections',
      categorySlug: 'reflections',
      title: 'Midnight Solitude',
      content: 'A thoughtful prose about echoes in an abandoned quiet chamber.',
      isAnonymous: true,
      authorName: 'Anonymous',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      publishedAt: DateTime.now().subtract(const Duration(days: 1)),
      deletedAt: DateTime.now().subtract(const Duration(hours: 12)),
    );

    testWidgets('ProfileScreen Trash tab renders dedicated card with clear hierarchy & separated action buttons', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isAuthenticatedProvider.overrideWithValue(true),
            currentUserIdProvider.overrideWithValue('test-user-id'),
            myTrashStoriesProvider.overrideWith((ref) async => [deletedStory]),
          ],
          child: const MaterialApp(
            home: ProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Navigate to Trash tab (Tab 3: index 2)
      final trashTab = find.text('Trash (14d)');
      expect(trashTab, findsOneWidget);
      await tester.tap(trashTab);
      await tester.pumpAndSettle();

      // Verify the dedicated Trash Card is rendered
      expect(find.byKey(const ValueKey('trash_card_trash-story-1')), findsOneWidget);

      // Verify top badges: Category and countdown chip
      expect(find.text('Reflections'), findsWidgets);
      expect(find.textContaining('left'), findsOneWidget);

      // Verify editorial title and excerpt
      expect(find.text('Midnight Solitude'), findsOneWidget);

      // Verify distinct bottom action buttons
      expect(find.text('Restore'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.byIcon(Icons.restore_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_forever_outlined), findsOneWidget);

      // Tap 'Restore' to verify dialog specifies Drafts
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Restore to Drafts?'), findsOneWidget);
      expect(find.textContaining('back to your Drafts'), findsOneWidget);

      // Dismiss dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Tap 'Delete' to verify permanent deletion confirmation dialog
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Permanently?'), findsOneWidget);
      expect(find.textContaining('permanently erase'), findsOneWidget);
    });
  });

  group('Offline Cache and Eviction Tests for Trash & Delete', () {
    final story = StoryModel(
      id: 'test-story-cached',
      categoryId: 'cat-1',
      categoryName: 'General',
      categorySlug: 'general',
      title: 'A Tale to Erase',
      content: 'Sample content',
      isAnonymous: false,
      authorName: 'Scribe',
      createdAt: DateTime.now(),
      likesCount: 2,
    );

    test('StoryOfflineCache and CoverCache eviction works cleanly upon permanent delete', () async {
      StoryOfflineCache.saveStories([story]);
      CoverCache.set(story.id, 'https://example.com/cover.jpg');

      expect(StoryOfflineCache.getStory(story.id), isNotNull);
      expect(CoverCache.get(story.id), 'https://example.com/cover.jpg');

      // Eviction on permanent delete or restore
      StoryOfflineCache.removeStory(story.id);
      CoverCache.remove(story.id);

      expect(StoryOfflineCache.getStory(story.id), isNull);
      expect(CoverCache.get(story.id), isNull);
    });
  });
}
