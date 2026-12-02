import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/screens/editor/story_editor_screen.dart';

void main() {
  testWidgets('StoryEditorScreen renders seamless parchment canvas and removes redundant heading format', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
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

    // 1. Verify AppBar title is compact 'Inscribe' (no truncation)
    expect(find.text('Inscribe'), findsOneWidget);
    expect(find.text('Inscribe T...'), findsNothing);

    // 2. Verify seamless textfields with transparent backgrounds (filled: false)
    final textFields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(textFields.length, greaterThanOrEqualTo(3));

    // Title TextField
    final titleField = textFields[0];
    expect(titleField.decoration?.filled, isFalse);
    expect(titleField.decoration?.fillColor, Colors.transparent);
    expect(titleField.decoration?.hintText, 'Title');

    // Subtitle TextField
    final subtitleField = textFields[1];
    expect(subtitleField.decoration?.filled, isFalse);
    expect(subtitleField.decoration?.fillColor, Colors.transparent);
    expect(subtitleField.decoration?.hintText, 'Add a subtitle or epigraph...');

    // Body TextField
    final bodyField = textFields[2];
    expect(bodyField.decoration?.filled, isFalse);
    expect(bodyField.decoration?.fillColor, Colors.transparent);
    expect(bodyField.decoration?.hintText, 'Begin penning your tale...');

    // 3. Verify compact cover action bar
    expect(find.text('Add 16:9 Cover Image (Required)'), findsOneWidget);

    // 4. Verify the compact bottom formatting toolbar
    expect(find.byTooltip('Insert Link'), findsOneWidget);
    expect(find.byTooltip('Quote Block'), findsOneWidget);
    expect(find.byTooltip('Undo'), findsOneWidget);
    expect(find.byTooltip('Highlight text'), findsOneWidget);
    expect(find.byTooltip('Bold text'), findsOneWidget);
    expect(find.byTooltip('Italic text'), findsOneWidget);

    // Verify Section Heading (H2) is removed as requested
    expect(find.text('Section Heading (H2)'), findsNothing);
  });

  testWidgets('Publish is blocked with warning when cover, title, subtitle, or body is empty', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: StoryEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pump();

    expect(
      find.text(
        'Cannot publish yet. Please complete: Cover image, Title, Subtitle, Story text.',
      ),
      findsOneWidget,
    );
  });
}
