import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/widgets/category_chip.dart';
import 'package:writtle/models/category_model.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/models/user_profile_model.dart';
import 'package:writtle/providers/auth_provider.dart';
import 'package:writtle/providers/feed_provider.dart';
import 'package:writtle/screens/feed/home_feed_screen.dart';
import 'package:writtle/screens/reader/story_reader_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StoryOfflineCache.init();
    await StoryOfflineCache.clear();
  });

  final testCategories = [
    const CategoryModel(id: 'cat-1', name: 'Reflections', slug: 'reflections', description: 'Introspective thoughts'),
    const CategoryModel(id: 'cat-2', name: 'Romance', slug: 'romance', description: 'Love and romance'),
    const CategoryModel(id: 'cat-3', name: 'Fiction', slug: 'fiction', description: 'Literary prose'),
  ];

  final reflectionsStory = StoryModel(
    id: 'story-reflections-1',
    userId: 'user-author-1',
    categoryId: 'cat-1',
    categoryName: 'Reflections',
    categorySlug: 'reflections',
    title: 'Echoes of the Mountain',
    content: 'A silent breeze drifted through the quiet pines.',
    isAnonymous: false,
    authorName: 'Isamu',
    publishedAt: DateTime.now().subtract(const Duration(hours: 1)),
    createdAt: DateTime.now().subtract(const Duration(hours: 1)),
    status: 'published',
  );

  final romanceStory = StoryModel(
    id: 'story-romance-1',
    userId: 'user-author-2',
    categoryId: 'cat-2',
    categoryName: 'Romance',
    categorySlug: 'romance',
    title: 'A Letter at Dusk',
    content: 'The crimson sunset painted the harbor in longing.',
    isAnonymous: false,
    authorName: 'Eleanor',
    publishedAt: DateTime.now().subtract(const Duration(minutes: 30)),
    createdAt: DateTime.now().subtract(const Duration(minutes: 30)),
    status: 'published',
  );

  final deletedStory = StoryModel(
    id: 'story-deleted-1',
    userId: 'user-author-1',
    categoryId: 'cat-1',
    categoryName: 'Reflections',
    categorySlug: 'reflections',
    title: 'Ghost Story in Trash',
    content: 'This tale was moved to trash and must not appear in feed.',
    isAnonymous: false,
    authorName: 'Isamu',
    publishedAt: DateTime.now().subtract(const Duration(days: 1)),
    createdAt: DateTime.now().subtract(const Duration(days: 1)),
    deletedAt: DateTime.now(),
    status: 'archived',
  );

  group('HomeFeedScreen Category Filtering Tests', () {
    testWidgets('Properly filters stories by category and excludes deleted stories', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final allStories = [reflectionsStory, romanceStory, deletedStory];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            categoriesProvider.overrideWith((ref) async => testCategories),
            feedStoriesProvider.overrideWith(() => _MockFeedStoriesNotifier(allStories)),
          ],
          child: const MaterialApp(
            home: HomeFeedScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // In "All Tales": Echoes of the Mountain is the Hero, A Letter at Dusk is in vertical feed, deleted is excluded
      expect(find.text('Echoes of the Mountain'), findsWidgets);
      expect(find.text('A Letter at Dusk'), findsWidgets);
      expect(find.text('Ghost Story in Trash'), findsNothing);

      // Tap Romance category chip
      await tester.tap(find.widgetWithText(CategoryChip, 'Romance'));
      await tester.pumpAndSettle();

      // Only Romance story is visible, Reflections is excluded
      expect(find.text('A Letter at Dusk'), findsWidgets);
      expect(find.text('Echoes of the Mountain'), findsNothing);
      expect(find.text('Ghost Story in Trash'), findsNothing);

      // Tap Fiction category chip (which has 0 stories)
      await tester.tap(find.widgetWithText(CategoryChip, 'Fiction'));
      await tester.pumpAndSettle();

      // Shows empty state for fiction topic, no stale stories
      expect(find.text('No stories found in this topic yet. Share your voice or explore other collections.'), findsOneWidget);
      expect(find.text('A Letter at Dusk'), findsNothing);
      expect(find.text('Echoes of the Mountain'), findsNothing);
    });
  });

  group('StoryReaderScreen Delete Feature Restriction Tests', () {
    testWidgets('Author sees Erase Tale option in popup menu', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserIdProvider.overrideWith((ref) => 'user-author-1'),
          ],
          child: MaterialApp(
            home: StoryReaderScreen(story: reflectionsStory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open popup menu
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();

      // Author can see Erase Tale and Edit Tale
      expect(find.text('Erase Tale'), findsOneWidget);
      expect(find.text('Edit Tale'), findsOneWidget);
      expect(find.text('Delete Tale (Admin)'), findsNothing);
      expect(find.text('Report Whisper'), findsNothing);
    });

    testWidgets('Non-author Admin does NOT see Delete Tale (Admin) and only sees Report Whisper', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final adminProfile = UserProfileModel(
        id: 'admin-user-id',
        penName: 'Grand Admin',
        role: 'admin',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserIdProvider.overrideWith((ref) => 'admin-user-id'),
            currentUserProfileProvider.overrideWith((ref) async => adminProfile),
          ],
          child: MaterialApp(
            home: StoryReaderScreen(story: reflectionsStory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open popup menu
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();

      // Non-author admin must NOT have any delete option; must report via Report Whisper
      expect(find.text('Delete Tale (Admin)'), findsNothing);
      expect(find.text('Erase Tale'), findsNothing);
      expect(find.text('Report Whisper'), findsOneWidget);
    });
  });

  group('Hybrid Minimum Spotlight Hero Tests', () {
    test('story keeps Hero spotlight for 15 minutes before yielding to newer arrivals', () {
      final baseTime = DateTime(2026, 1, 1, 10, 0);
      final storyA = StoryModel(
        id: 'story-a',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        title: 'Story A',
        content: 'Content A',
        isAnonymous: false,
        authorName: 'Author A',
        publishedAt: baseTime,
        createdAt: baseTime,
      );

      final storyB = StoryModel(
        id: 'story-b',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        title: 'Story B',
        content: 'Content B',
        isAnonymous: false,
        authorName: 'Author B',
        publishedAt: baseTime.add(const Duration(minutes: 5)),
        createdAt: baseTime.add(const Duration(minutes: 5)),
      );

      final stories = [storyB, storyA]; // Database returns newest first

      // At 10:08 (Story A has had 8 mins of spotlight, Story B was published 3 mins ago):
      // Story A must RETAIN hero spotlight (15-min guarantee)
      final heroAt1008 = HomeFeedScreen.resolveSpotlightHero(
        stories,
        now: baseTime.add(const Duration(minutes: 8)),
      );
      expect(heroAt1008.id, 'story-a');

      // Remaining stories must contain Story B and NOT Story A
      final remainingAt1008 = stories.where((s) => s.id != heroAt1008.id).toList();
      expect(remainingAt1008.length, 1);
      expect(remainingAt1008.first.id, 'story-b');

      // At 10:15 (Story A's 15-minute window expires):
      // Story B takes over as Hero!
      final heroAt1015 = HomeFeedScreen.resolveSpotlightHero(
        stories,
        now: baseTime.add(const Duration(minutes: 15)),
      );
      expect(heroAt1015.id, 'story-b');

      final remainingAt1015 = stories.where((s) => s.id != heroAt1015.id).toList();
      expect(remainingAt1015.length, 1);
      expect(remainingAt1015.first.id, 'story-a');
    });

    test('15 rapid publications guarantee first author 15 mins then seamlessly handover to newest arrival', () {
      final baseTime = DateTime(2026, 1, 1, 10, 0);
      // 15 authors publishing 1 minute apart (10:00 to 10:14)
      final stories = List.generate(15, (i) {
        final t = baseTime.add(Duration(minutes: i));
        return StoryModel(
          id: 'story-$i',
          categoryId: 'cat-1',
          categoryName: 'Reflections',
          categorySlug: 'reflections',
          title: 'Story $i',
          content: 'Content $i',
          isAnonymous: false,
          authorName: 'Author $i',
          publishedAt: t,
          createdAt: t,
        );
      }).reversed.toList(); // Newest first

      // At 10:05: Story 0 is still in spotlight
      final heroAt1005 = HomeFeedScreen.resolveSpotlightHero(
        stories,
        now: baseTime.add(const Duration(minutes: 5)),
      );
      expect(heroAt1005.id, 'story-0');

      // At 10:14: Story 0 still holds spotlight
      final heroAt1014 = HomeFeedScreen.resolveSpotlightHero(
        stories,
        now: baseTime.add(const Duration(minutes: 14)),
      );
      expect(heroAt1014.id, 'story-0');

      // At 10:15: Story 0 expires. The newest arrival Story 14 becomes Hero!
      final heroAt1015 = HomeFeedScreen.resolveSpotlightHero(
        stories,
        now: baseTime.add(const Duration(minutes: 15)),
      );
      expect(heroAt1015.id, 'story-14');

      // Remaining stories has exactly 14 items, none is story-14
      final remainingAt1015 = stories.where((s) => s.id != heroAt1015.id).toList();
      expect(remainingAt1015.length, 14);
      expect(remainingAt1015.any((s) => s.id == 'story-14'), isFalse);
    });

    test('quiet feed maintains latest story as Hero even after window expires', () {
      final baseTime = DateTime(2026, 1, 1, 10, 0);
      final singleStory = StoryModel(
        id: 'story-quiet',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        title: 'Quiet Story',
        content: 'Content',
        isAnonymous: false,
        authorName: 'Author',
        publishedAt: baseTime,
        createdAt: baseTime,
      );

      // 3 hours later, no other story was published
      final hero = HomeFeedScreen.resolveSpotlightHero(
        [singleStory],
        now: baseTime.add(const Duration(hours: 3)),
      );
      expect(hero.id, 'story-quiet');
    });
  });

  group('StoryOfflineCache Reconciliation Tests', () {
    test('reconcileStoriesForCategory removes stale/deleted stories from cache', () async {
      // 1. Seed cache with 2 stories in reflections category
      StoryOfflineCache.saveStories([reflectionsStory, deletedStory]);
      expect(StoryOfflineCache.getStory('story-reflections-1'), isNotNull);
      expect(StoryOfflineCache.getStory('story-deleted-1'), isNotNull);

      // 2. Server returns only reflectionsStory (deletedStory was deleted on server)
      StoryOfflineCache.reconcileStoriesForCategory('reflections', [reflectionsStory]);

      // 3. Stale/deleted story is purged immediately
      expect(StoryOfflineCache.getStory('story-reflections-1'), isNotNull);
      expect(StoryOfflineCache.getStory('story-deleted-1'), isNull);
      final cachedReflections = StoryOfflineCache.getCachedStories(categorySlug: 'reflections');
      expect(cachedReflections.any((s) => s.id == 'story-deleted-1'), isFalse);
    });
  });
}

class _MockFeedStoriesNotifier extends FeedStoriesNotifier {
  final List<StoryModel> _sourceStories;
  _MockFeedStoriesNotifier(this._sourceStories);

  @override
  Future<List<StoryModel>> build() async {
    final catSlug = ref.watch(selectedCategoryProvider);
    if (catSlug == 'all') {
      return _sourceStories;
    }
    return _sourceStories.where((s) => s.categorySlug.toLowerCase() == catSlug.toLowerCase()).toList();
  }
}
