import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/screens/editor/story_editor_screen.dart';

void main() {
  testWidgets('StoryEditorScreen displays prominent Tale Category dropdown and allows category change', (tester) async {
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

    // 1. Verify "Tale Category" header is clearly visible
    expect(find.text('Tale Category'), findsOneWidget);

    // 2. Verify DropdownButton is rendered with an empty selection hint
    expect(find.byType(DropdownButton<String>), findsOneWidget);
    expect(find.text('Select a category'), findsOneWidget);

    // 3. Tap on Dropdown to open menu
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();

    // Verify dropdown items appear
    expect(find.text('Reflections').last, findsOneWidget);
    expect(find.text('Romance').last, findsOneWidget);
    expect(find.text('Fiction').last, findsOneWidget);
    expect(find.text('Confessions').last, findsOneWidget);

    // 4. Select "Reflections"
    await tester.tap(find.text('Reflections').last);
    await tester.pumpAndSettle();

    // Description of Reflections should now be shown
    expect(
      find.textContaining('Introspective thoughts and personal growth'),
      findsOneWidget,
    );

    // 5. Select "Romance"
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Romance').last);
    await tester.pumpAndSettle();

    // Description of Romance should now be shown
    expect(find.textContaining('Love, heartbreak, and emotional encounters'), findsOneWidget);

    // 6. Select "Fiction"
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fiction').last);
    await tester.pumpAndSettle();

    // Description of Fiction should now be shown
    expect(find.textContaining('Creative storytelling and imaginative prose'), findsOneWidget);
  });
}
