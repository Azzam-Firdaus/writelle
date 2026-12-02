import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/providers/story_interaction_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StoryInteractionProvider Tests', () {
    final sampleStory = StoryModel(
      id: 'story-sync-1',
      categoryId: 'cat-1',
      categoryName: 'Reflections',
      categorySlug: 'reflections',
      title: 'Echoes of Dawn',
      content: 'A silent memory whispered in the cold morning air.',
      authorName: 'Quiet Soul',
      isAnonymous: false,
      isLiked: false,
      likesCount: 5,
      isBookmarked: false,
      createdAt: DateTime(2026, 11, 16),
    );

    test('Initial getEffectiveStory returns unaltered story', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(storyInteractionProvider.notifier);
      final effective = notifier.getEffectiveStory(sampleStory);

      expect(effective.isLiked, false);
      expect(effective.likesCount, 5);
      expect(effective.isBookmarked, false);
    });

    test('toggleLike updates state optimistically in memory', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(storyInteractionProvider.notifier);
      notifier.toggleLike(sampleStory);

      final effective = notifier.getEffectiveStory(sampleStory);
      expect(effective.isLiked, true);
      expect(effective.likesCount, 6);
    });

    test('toggleBookmark updates state optimistically and caches story for Keepsakes', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(storyInteractionProvider.notifier);
      notifier.toggleBookmark(sampleStory);

      final effective = notifier.getEffectiveStory(sampleStory);
      expect(effective.isBookmarked, true);

      final state = container.read(storyInteractionProvider);
      expect(state['story-sync-1']?.cachedStory?.title, 'Echoes of Dawn');
      expect(state['story-sync-1']?.isBookmarked, true);
    });

    test('toggleLike does not corrupt or overwrite isBookmarked status', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final bookmarkedStory = sampleStory.copyWith(isBookmarked: true);
      final notifier = container.read(storyInteractionProvider.notifier);

      // User likes a bookmarked story
      notifier.toggleLike(bookmarkedStory);

      // Verify like changed, but bookmark status remains strictly preserved
      final effective = notifier.getEffectiveStory(bookmarkedStory);
      expect(effective.isLiked, true);
      expect(effective.likesCount, 6);
      expect(effective.isBookmarked, true);
    });

    test('toggleBookmark does not corrupt or overwrite isLiked status', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final likedStory = sampleStory.copyWith(isLiked: true, likesCount: 10);
      final notifier = container.read(storyInteractionProvider.notifier);

      // User bookmarks an already liked story
      notifier.toggleBookmark(likedStory);

      // Verify bookmark changed, but like count and like status remain strictly preserved
      final effective = notifier.getEffectiveStory(likedStory);
      expect(effective.isBookmarked, true);
      expect(effective.isLiked, true);
      expect(effective.likesCount, 10);
    });
  });
}
