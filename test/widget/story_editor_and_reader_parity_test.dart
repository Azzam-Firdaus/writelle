import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/widgets/story_reader_content.dart';
import 'package:writtle/core/widgets/writtle_action_pills.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/screens/editor/story_editor_screen.dart';
import 'package:writtle/screens/reader/story_reader_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StoryOfflineCache.init();
    await StoryOfflineCache.clear();
  });

  group('StoryEditor and Reader Parity Tests', () {
    testWidgets('StoryEditor no longer exposes a preview toggle; preview lives in the reader', (tester) async {
      tester.view.physicalSize = const Size(1200, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: StoryEditorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Inscribe mode only; the in-editor preview toggle was removed and the
      // reader screen now owns the WYSIWYG StoryReaderContent layout.
      expect(find.text('Inscribe'), findsOneWidget);
      expect(find.text('Preview'), findsNothing);
      expect(find.byIcon(Icons.remove_red_eye_outlined), findsNothing);
      expect(find.byType(StoryReaderContent), findsNothing);

      // Core editor fields and actions remain available.
      expect(find.widgetWithText(TextField, 'Title'), findsOneWidget);
      expect(find.text('Draft'), findsOneWidget);
      expect(find.text('Publish'), findsOneWidget);
    });

    testWidgets('StoryReaderScreen uses StoryReaderContent matching the exact layout', (tester) async {
      tester.view.physicalSize = const Size(1200, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final testStory = StoryModel(
        id: 'story-reader-parity-1',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        title: 'The Silent Harbor',
        content: 'The wooden pier stood weathered against the tide of memories.',
        isAnonymous: true,
        authorName: 'Anonymous',
        createdAt: DateTime.now(),
        publishedAt: DateTime.now(),
        viewsCount: 142,
        likesCount: 12,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StoryReaderScreen(story: testStory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifies StoryReaderScreen renders StoryReaderContent
      expect(find.byType(StoryReaderContent), findsOneWidget);
      expect(find.text('Reflections'), findsOneWidget);
      expect(find.text('The Silent Harbor'), findsOneWidget);
      expect(find.textContaining('reads'), findsOneWidget);
      expect(find.text('Anonymous'), findsOneWidget);
      expect(find.byType(WrittleLikePill), findsOneWidget);
      expect(find.byType(WrittleBookmarkPill), findsOneWidget);
    });
  });
}
