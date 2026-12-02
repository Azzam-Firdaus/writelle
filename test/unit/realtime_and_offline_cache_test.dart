import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/widgets/writtle_action_pills.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/providers/feed_provider.dart';
import 'package:writtle/providers/story_interaction_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StoryOfflineCache.clear();
  });

  group('StoryOfflineCache Tests', () {
    final storyA = StoryModel(
      id: 'story-1',
      categoryId: 'cat-1',
      categoryName: 'Reflections',
      categorySlug: 'reflections',
      title: 'Echoes of Dawn',
      content: 'A gentle morning reflection on the fleeting passage of time.',
      isAnonymous: true,
      authorName: 'Anonymous',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      publishedAt: DateTime.now().subtract(const Duration(hours: 2)),
      likesCount: 0,
    );

    final storyB = StoryModel(
      id: 'story-2',
      categoryId: 'cat-2',
      categoryName: 'Romance',
      categorySlug: 'romance',
      title: 'Midnight Letters',
      content: 'Unsent prose sealed in vintage parchment.',
      isAnonymous: false,
      authorName: 'Clara Oswald',
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      publishedAt: DateTime.now().subtract(const Duration(hours: 1)),
      likesCount: 5,
    );

    test('Saves stories and retrieves by category slug and all', () async {
      await StoryOfflineCache.init();
      StoryOfflineCache.saveStories([storyA, storyB]);

      final all = StoryOfflineCache.getCachedStories(categorySlug: 'all');
      expect(all.length, 2);
      // Newest first
      expect(all.first.id, 'story-2');
      expect(all.last.id, 'story-1');

      final romanceOnly = StoryOfflineCache.getCachedStories(categorySlug: 'romance');
      expect(romanceOnly.length, 1);
      expect(romanceOnly.first.title, 'Midnight Letters');

      final reflectionsOnly = StoryOfflineCache.getCachedStories(categorySlug: 'reflections');
      expect(reflectionsOnly.length, 1);
      expect(reflectionsOnly.first.title, 'Echoes of Dawn');
    });

    test('Retrieves single story by ID for seamless offline reading', () async {
      await StoryOfflineCache.init();
      StoryOfflineCache.saveStories([storyA]);

      final fetched = StoryOfflineCache.getStory('story-1');
      expect(fetched, isNotNull);
      expect(fetched!.title, 'Echoes of Dawn');
      expect(fetched.content, contains('A gentle morning reflection'));
    });

    test('Updates likesCount accurately in cache without full rewrite', () async {
      await StoryOfflineCache.init();
      StoryOfflineCache.saveStories([storyA]);

      expect(StoryOfflineCache.getStory('story-1')?.likesCount, 0);

      StoryOfflineCache.updateLikesCount('story-1', 12);
      expect(StoryOfflineCache.getStory('story-1')?.likesCount, 12);

      // Clamps negative numbers to 0
      StoryOfflineCache.updateLikesCount('story-1', -4);
      expect(StoryOfflineCache.getStory('story-1')?.likesCount, 0);
    });

    test('Removes story on deletion or moderation discard', () async {
      await StoryOfflineCache.init();
      StoryOfflineCache.saveStories([storyA, storyB]);

      expect(StoryOfflineCache.getCachedStories().length, 2);

      StoryOfflineCache.removeStory('story-1');
      final remaining = StoryOfflineCache.getCachedStories();
      expect(remaining.length, 1);
      expect(remaining.first.id, 'story-2');
      expect(StoryOfflineCache.getStory('story-1'), isNull);
    });
  });

  group('WrittleLikePill UI Interaction Tests', () {
    testWidgets('Hides number when likesCount == 0 (only renders heart icon, no "0")', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: WrittleLikePill(
                isLiked: false,
                likesCount: 0,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      // Heart icon is present
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
      // Number '0' is NOT displayed
      expect(find.text('0'), findsNothing);
    });

    testWidgets('Displays number when likesCount > 0', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: WrittleLikePill(
                isLiked: true,
                likesCount: 7,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.favorite), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });

    testWidgets('Tapping unliked pill transitions from hidden 0 to displaying 1', (tester) async {
      int count = 0;
      bool liked = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              home: Scaffold(
                body: Center(
                  child: WrittleLikePill(
                    isLiked: liked,
                    likesCount: count,
                    onTap: () {
                      setState(() {
                        liked = true;
                        count = 1;
                      });
                    },
                  ),
                ),
              ),
            );
          },
        ),
      );

      // Initially 0 -> no number
      expect(find.text('0'), findsNothing);

      // Tap like button
      await tester.tap(find.byType(WrittleLikePill));
      await tester.pumpAndSettle();

      // Number 1 is now visible
      expect(find.text('1'), findsOneWidget);
      expect(find.byIcon(Icons.favorite), findsOneWidget);
    });
  });

  group('FeedStoriesNotifier Real-Time Tests', () {
    final sampleStory = StoryModel(
      id: 'story-rt-1',
      categoryId: 'cat-1',
      categoryName: 'Reflections',
      categorySlug: 'reflections',
      title: 'Original Tale',
      content: 'Original tale body.',
      isAnonymous: false,
      authorName: 'Poet',
      createdAt: DateTime.now(),
      likesCount: 3,
    );

    test('Real-time like delta updates likesCount in-place without list reconstruction', () async {
      final container = _createContainerWithStories([sampleStory]);
      await container.read(feedStoriesProvider.future);

      final notifier = container.read(feedStoriesProvider.notifier);
      final initialStories = container.read(feedStoriesProvider).value;
      expect(initialStories?.first.likesCount, 3);

      // Peer user likes the story
      notifier.handleRealtimeLikeChange('story-rt-1', 1);
      expect(container.read(feedStoriesProvider).value?.first.likesCount, 4);

      // Peer user unlikes
      notifier.handleRealtimeLikeChange('story-rt-1', -1);
      expect(container.read(feedStoriesProvider).value?.first.likesCount, 3);
    });

    test('Real-time story insert smoothly prepends new tale to top of feed', () async {
      final container = _createContainerWithStories([sampleStory]);
      await container.read(feedStoriesProvider.future);

      final notifier = container.read(feedStoriesProvider.notifier);

      final newStory = StoryModel(
        id: 'story-rt-2',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        title: 'Fresh Tale from Another User',
        content: 'Brand new words written just now.',
        isAnonymous: true,
        authorName: 'Anonymous',
        createdAt: DateTime.now(),
        likesCount: 0,
      );

      notifier.handleRealtimeStoryInsert(newStory);

      final stories = container.read(feedStoriesProvider).value!;
      expect(stories.length, 2);
      expect(stories.first.id, 'story-rt-2');
      expect(stories.first.title, 'Fresh Tale from Another User');
      expect(stories.last.id, 'story-rt-1');
    });

    test('Real-time story delete removes discarded story instantly', () async {
      final container = _createContainerWithStories([sampleStory]);
      await container.read(feedStoriesProvider.future);

      final notifier = container.read(feedStoriesProvider.notifier);
      expect(container.read(feedStoriesProvider).value?.length, 1);

      notifier.handleRealtimeStoryDelete('story-rt-1');
      expect(container.read(feedStoriesProvider).value?.isEmpty, true);
    });

    test('Real-time reads count (viewsCount) updates in-place instantly', () async {
      final container = _createContainerWithStories([sampleStory]);
      await container.read(feedStoriesProvider.future);

      final notifier = container.read(feedStoriesProvider.notifier);
      expect(container.read(feedStoriesProvider).value?.first.viewsCount, 0);
      expect(container.read(feedStoriesProvider).value?.first.readsFormatted, '0 reads');

      // Incoming views_count real-time update
      notifier.handleRealtimeViewsChange('story-rt-1', 42);
      expect(container.read(feedStoriesProvider).value?.first.viewsCount, 42);
      expect(container.read(feedStoriesProvider).value?.first.readsFormatted, '42 reads');
      expect(StoryOfflineCache.getStory('story-rt-1')?.viewsCount, 42);
    });

    test('StoryInteractionNotifier updates viewsCount automatically across all listeners without page refresh', () async {
      final container = _createContainerWithStories([sampleStory]);
      final interactionNotifier = container.read(storyInteractionProvider.notifier);

      expect(container.read(storyInteractionProvider)['story-rt-1']?.viewsCount, isNull);

      // Increment views count
      final updatedViews = interactionNotifier.incrementViewsCount('story-rt-1', fallbackCurrentViews: 0);
      expect(updatedViews, 1);
      expect(container.read(storyInteractionProvider)['story-rt-1']?.viewsCount, 1);
      expect(interactionNotifier.getEffectiveStory(sampleStory).readsFormatted, '1 read');

      // Remote update arriving via Realtime
      interactionNotifier.notifyRemoteViewsCount('story-rt-1', 15);
      expect(container.read(storyInteractionProvider)['story-rt-1']?.viewsCount, 15);
      expect(interactionNotifier.getEffectiveStory(sampleStory).readsFormatted, '15 reads');
    });
  });
}

ProviderContainer _createContainerWithStories(List<StoryModel> stories) {
  StoryOfflineCache.saveStories(stories);
  final container = ProviderContainer();
  return container;
}
