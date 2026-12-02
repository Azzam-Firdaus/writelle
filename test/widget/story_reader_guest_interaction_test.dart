import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/widgets/story_reader_content.dart';
import 'package:writtle/core/widgets/writtle_action_pills.dart';
import 'package:writtle/models/story_model.dart';

void main() {
  group('StoryReaderContent & ActionPills Guest Interaction Security Tests', () {
    final testStory = StoryModel(
      id: 'story-guest-test-1',
      title: 'Solitude in Twilight',
      content: '## Whispers of the evening\nA quiet contemplation beneath the canopy.',
      categoryId: 'cat-1',
      categorySlug: 'reflections',
      categoryName: 'Reflections',
      authorName: 'Azzam',
      viewsCount: 12,
      likesCount: 5,
      isLiked: false,
      isBookmarked: false,
      isAnonymous: false,
      status: 'published',
      createdAt: DateTime(2026, 11, 15),
    );

    testWidgets(
      'Guest interaction: Like & Bookmark pills do NOT toggle visually when unauthenticated',
      (tester) async {
        bool likeTriggered = false;
        bool bookmarkTriggered = false;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: StoryReaderContent(
                    story: testStory,
                    isAuthenticated: false,
                    onLikeTap: () => likeTriggered = true,
                    onBookmarkTap: () => bookmarkTriggered = true,
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Initial visual verification: 5 likes, unliked icon, unbookmarked
        expect(find.text('5'), findsOneWidget);
        expect(find.byIcon(Icons.favorite_border), findsOneWidget);
        expect(find.byIcon(Icons.favorite), findsNothing);
        expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
        expect(find.byIcon(Icons.bookmark), findsNothing);

        // 1. Guest taps Like pill
        await tester.tap(find.byType(WrittleLikePill));
        await tester.pumpAndSettle();

        // Verify callback triggered for AuthGuard dialog
        expect(likeTriggered, isTrue);

        // CRITICAL ASSERTION: The like count MUST REMAIN 5, NOT 6, and icon MUST REMAIN favorite_border
        expect(find.text('5'), findsOneWidget);
        expect(find.text('6'), findsNothing);
        expect(find.byIcon(Icons.favorite_border), findsOneWidget);
        expect(find.byIcon(Icons.favorite), findsNothing);

        // 2. Guest taps Bookmark pill
        await tester.tap(find.byType(WrittleBookmarkPill));
        await tester.pumpAndSettle();

        // Verify callback triggered for AuthGuard dialog
        expect(bookmarkTriggered, isTrue);

        // CRITICAL ASSERTION: The bookmark icon MUST REMAIN bookmark_border, NOT bookmark
        expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
        expect(find.byIcon(Icons.bookmark), findsNothing);
      },
    );

    testWidgets(
      'Authenticated interaction: Like & Bookmark pills update optimistically',
      (tester) async {
        bool likeTriggered = false;
        bool bookmarkTriggered = false;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: StoryReaderContent(
                    story: testStory,
                    isAuthenticated: true,
                    onLikeTap: () => likeTriggered = true,
                    onBookmarkTap: () => bookmarkTriggered = true,
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Authenticated user taps Like pill
        await tester.tap(find.byType(WrittleLikePill));
        await tester.pump();

        expect(likeTriggered, isTrue);
        // For authenticated user, count increases optimistically to 6 and favorite icon becomes filled
        expect(find.text('6'), findsOneWidget);
        expect(find.byIcon(Icons.favorite), findsOneWidget);

        // Authenticated user taps Bookmark pill
        await tester.tap(find.byType(WrittleBookmarkPill));
        await tester.pump();

        expect(bookmarkTriggered, isTrue);
        // For authenticated user, bookmark icon becomes filled
        expect(find.byIcon(Icons.bookmark), findsOneWidget);
      },
    );

    testWidgets(
      'Interaction bar sits under the cover with large Like, Comment, and Bookmark pills and no Share pill',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: StoryReaderContent(
                    story: testStory,
                    isAuthenticated: true,
                    onLikeTap: () {},
                    onCommentTap: () {},
                    onBookmarkTap: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byType(WrittleLikePill), findsOneWidget);
        expect(find.byType(WrittleBookmarkPill), findsOneWidget);
        expect(find.byType(WrittleCommentPill), findsOneWidget);

        // Share now lives in the reader app bar, not the content bar.
        expect(find.byIcon(Icons.share_outlined), findsNothing);

        // Touch targets are larger than the old 30px pills but still compact.
        expect(tester.getSize(find.byType(WrittleBookmarkPill)).height, 34);
        expect(tester.getSize(find.byType(WrittleCommentPill)).height, 34);

        // Bar sits above the headline, not at the bottom of the story.
        final barY = tester.getCenter(find.byType(WrittleLikePill)).dy;
        final titleY = tester.getCenter(find.text('Solitude in Twilight')).dy;
        expect(barY, lessThan(titleY));
      },
    );
  });
}
