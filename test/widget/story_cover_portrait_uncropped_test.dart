import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/widgets/story_cover_image.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/screens/editor/story_editor_screen.dart';
import 'package:writtle/screens/reader/story_reader_screen.dart';

void main() {
  testWidgets('StoryReaderScreen renders cover with 16:9 AspectRatio and edge-to-edge cover fit', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testStory = StoryModel(
      id: 'test-story-cover',
      categoryId: 'cat-essays',
      categoryName: 'Essays',
      categorySlug: 'essays',
      title: 'Echoes of the High Mountain',
      content: 'The mountain wind whispered secrets of old.',
      isAnonymous: false,
      authorName: 'Elara Vance',
      coverUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: StoryReaderScreen(story: testStory),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify StoryCoverImage is rendered
    expect(find.byType(StoryCoverImage), findsOneWidget);

    // Verify AspectRatio widget forces 16:9 on the cover in the reader screen
    final coverFinder = find.byType(StoryCoverImage);
    final parentAspectRatio = find.ancestor(of: coverFinder, matching: find.byType(AspectRatio));
    expect(parentAspectRatio, findsOneWidget);

    final aspectRatioWidget = tester.widget<AspectRatio>(parentAspectRatio);
    expect(aspectRatioWidget.aspectRatio, closeTo(16 / 9, 0.001));
  });

  testWidgets('StoryEditorScreen displays 16:9 COVER badge, Crop (16:9) button, and Options button in English', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testStory = StoryModel(
      id: 'test-editor-story',
      categoryId: 'cat-essays',
      categoryName: 'Essays',
      categorySlug: 'essays',
      title: 'Framed Tale',
      content: 'Prose awaiting framing.',
      isAnonymous: false,
      authorName: 'Scribe',
      coverUrl: 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: StoryEditorScreen(initialStory: testStory),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify the standard 16:9 cover badge is displayed
    expect(find.text('16:9 COVER'), findsOneWidget);

    // Verify the option to crop / re-crop to 16:9 is provided
    expect(find.text('Crop (16:9)'), findsOneWidget);

    // Verify the menu button is in English ('Options', not 'Pilihan')
    expect(find.text('Options'), findsOneWidget);
    expect(find.text('Pilihan'), findsNothing);
  });
}
