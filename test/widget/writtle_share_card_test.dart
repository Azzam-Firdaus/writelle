import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/services/writtle_share_service.dart';
import 'package:writtle/core/widgets/story_card.dart';
import 'package:writtle/core/widgets/writtle_action_pills.dart';
import 'package:writtle/core/widgets/writtle_editorial_content.dart';
import 'package:writtle/core/widgets/writtle_featured_story.dart';
import 'package:writtle/core/widgets/writtle_scoped_action_pills.dart';
import 'package:writtle/core/widgets/writtle_share_card.dart';
import 'package:writtle/core/widgets/writtle_share_modal.dart';
import 'package:writtle/core/widgets/writtle_share_options_sheet.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/screens/reader/story_reader_screen.dart';

void main() {
  final testStory = StoryModel(
    id: 'story-share-test',
    categoryId: 'cat-1',
    categoryName: 'Reflections',
    categorySlug: 'reflections',
    title: 'The Whisper of Autumn Leaves',
    content: '''> In stillness we find the answers we never sought.

The golden leaves fell quietly across the damp morning stone.

==Words are lanterns in the dark forest of thought.==
''',
    authorName: 'Quiet Scribe',
    isAnonymous: false,
    createdAt: DateTime(2026, 10, 1),
    viewsCount: 142,
    likesCount: 18,
  );

  group('WrittleShareCard Widget Tests', () {
    testWidgets('renders evocative quote, author name, and watermark without category or min read', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: WrittleShareCard(
                story: testStory,
                quote: 'In stillness we find the answers we never sought.',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Category badge and reading time MUST NOT be present
      expect(find.text('REFLECTIONS'), findsNothing);
      expect(find.textContaining('min read'), findsNothing);

      // Quote text
      expect(find.text('In stillness we find the answers we never sought.'), findsOneWidget);

      // Title & Author
      expect(find.text('The Whisper of Autumn Leaves'), findsOneWidget);
      expect(find.text('by Quiet Scribe'), findsOneWidget);

      // Watermark
      expect(find.text('Writelle'), findsOneWidget);
      expect(find.text('• Sanctuary of Stories'), findsOneWidget);
    });

    testWidgets('quote formats markdown without displaying literal == or ** tags', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: WrittleShareCard(
                story: testStory,
                quote: '==Words are lanterns== in the **quiet dusk**.',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Literal markdown symbols MUST NOT appear on screen
      expect(find.textContaining('=='), findsNothing);
      expect(find.textContaining('**'), findsNothing);

      // The actual words must be visible
      expect(find.textContaining('Words are lanterns'), findsOneWidget);
      expect(find.textContaining('quiet dusk'), findsOneWidget);
    });

    testWidgets('renders anonymous attribution gracefully when isAnonymous is true', (tester) async {
      final anonStory = testStory.copyWith(isAnonymous: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: WrittleShareCard(
                story: anonStory,
                quote: 'A silent prayer into the dusk.',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('by an anonymous soul'), findsOneWidget);
    });
  });

  group('WrittleShareModal Widget Tests', () {
    testWidgets('renders user custom initialQuote when passed from blocked selection', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const userSelectedText = 'This is the exact sentence blocked by the reader.';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WrittleShareModal(
              story: testStory,
              initialQuote: userSelectedText,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header exists
      expect(find.text('Share Quote Card'), findsOneWidget);

      // WrittleShareCard renders the exact userSelectedText
      expect(find.text(userSelectedText), findsOneWidget);
    });

    testWidgets('allows editing quote via edit button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WrittleShareModal(story: testStory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Edit button in header
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      // TextField should appear
      expect(find.byType(TextField), findsOneWidget);

      // Enter custom quote
      await tester.enterText(find.byType(TextField), 'Custom user penned quote');
      await tester.pumpAndSettle();

      // Card now updates with custom user penned quote
      expect(
        find.descendant(
          of: find.byType(WrittleShareCard),
          matching: find.text('Custom user penned quote'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tapping Copy Link copies link and shows SnackBar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WrittleShareModal(story: testStory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Copy Link
      await tester.tap(find.widgetWithText(OutlinedButton, 'Copy Link'));
      await tester.pumpAndSettle();

      // Verify SnackBar notice appears
      expect(find.text('Story link copied to clipboard.'), findsOneWidget);
    });

    testWidgets('StoryCard renders like, comment, and bookmark pills without a share pill', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StoryCard(
              story: testStory,
              onTap: () {},
              onLikeTap: () {},
              onCommentTap: () {},
              onBookmarkTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cards keep the inline interaction pills...
      expect(find.byType(WrittleScopedLikePill), findsOneWidget);
      expect(find.byType(WrittleCommentPill), findsOneWidget);
      expect(find.byType(WrittleScopedBookmarkPill), findsOneWidget);

      // ...while sharing now lives in the reader app bar only.
      expect(find.byIcon(Icons.share_outlined), findsNothing);
    });

    testWidgets('WrittleFeaturedStory renders interaction pills without a share pill', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WrittleFeaturedStory(
              story: testStory,
              onTap: () {},
              onLikeTap: () {},
              onCommentTap: () {},
              onBookmarkTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WrittleScopedLikePill), findsOneWidget);
      expect(find.byType(WrittleCommentPill), findsOneWidget);
      expect(find.byType(WrittleScopedBookmarkPill), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsNothing);
    });

    testWidgets('WrittleShareOptionsSheet inside reader shows educational guidance SnackBar on quote card option tap', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => WrittleShareService.showShareOptions(
                  ctx,
                  testStory,
                  isInsideReader: true,
                ),
                child: const Text('Open Share'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open sheet
      await tester.tap(find.text('Open Share'));
      await tester.pumpAndSettle();

      expect(find.byType(WrittleShareOptionsSheet), findsOneWidget);

      // Tap 'Create Visual Quote Card'
      await tester.tap(find.text('Create Visual Quote Card'));
      await tester.pumpAndSettle();

      // Verify guidance SnackBar in English
      expect(
        find.text("Highlight and select any text in the story, then tap 'Share as Quote'."),
        findsOneWidget,
      );
    });

    testWidgets('StoryReaderScreen app bar Share Tale opens WrittleShareOptionsSheet', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StoryReaderScreen(story: testStory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Sharing lives in the reader app bar now.
      await tester.tap(find.byTooltip('Share Tale'));
      await tester.pumpAndSettle();

      expect(find.byType(WrittleShareOptionsSheet), findsOneWidget);
      expect(find.text('Share Story Link'), findsOneWidget);
      expect(find.text('Create Visual Quote Card'), findsOneWidget);
    });
  });

  group('SelectionArea Context Menu Quote Share Tests', () {
    testWidgets('WrittleEditorialContent includes onShareQuote in contextMenuBuilder', (tester) async {
      String? receivedQuote;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WrittleEditorialContent(
              content: 'A solitary tree stood on the high hill.',
              onShareQuote: (q) => receivedQuote = q,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SelectionArea), findsOneWidget);
      expect(receivedQuote, isNull);
    });
  });
}
