import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/screens/admin/admin_cms_screen.dart';
import 'package:writtle/screens/reader/story_reader_screen.dart';

void main() {
  testWidgets('AdminCmsScreen renders header, 6 tabs, and dashboard metrics', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminCmsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify AppBar Title
    expect(find.text("Curator's Chamber"), findsOneWidget);

    // Verify All 6 Tabs
    expect(find.text('Pulse'), findsOneWidget);
    expect(find.text('Moderation'), findsOneWidget);
    expect(find.text('Scrolls'), findsOneWidget);
    expect(find.text('Realms'), findsOneWidget);
    expect(find.text('Scribes'), findsOneWidget);
    expect(find.text('Audit Logs'), findsOneWidget);

    // Verify Metric Titles in Pulse Tab
    expect(find.text('Sanctuary Metrics'), findsOneWidget);
    expect(find.text('Total Scrolls'), findsOneWidget);
    expect(find.text('Veiled Scrolls'), findsOneWidget);
    expect(find.text('Flagged Reports'), findsOneWidget);
    expect(find.text('Trash / Retained'), findsOneWidget);
    expect(find.text('Curator Operations'), findsOneWidget);
  });

  testWidgets('AdminCmsScreen switches between tabs smoothly', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminCmsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Tap on 'Realms' Tab
    await tester.tap(find.text('Realms'));
    await tester.pumpAndSettle();

    // Should find 'Forge Realm' button
    expect(find.text('Forge Realm'), findsOneWidget);

    // Tap on 'Scrolls' Tab
    await tester.tap(find.text('Scrolls'));
    await tester.pumpAndSettle();

    expect(find.text('All Scrolls'), findsOneWidget);
    expect(find.text('Published'), findsOneWidget);

    // Tap on 'Moderation' Tab
    await tester.tap(find.text('Moderation'));
    await tester.pumpAndSettle();

    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Reviewed'), findsOneWidget);

    // Tap on 'Audit Logs' Tab
    await tester.tap(find.text('Audit Logs'));
    await tester.pumpAndSettle();

    expect(find.text('All Actions'), findsOneWidget);
  });

  testWidgets('AdminCmsScreen renders clean AppBar without notification bell and clean tabs without badges', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminCmsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Notification Bell icon is NOT present in AppBar
    final bellFinder = find.byWidgetPredicate(
      (widget) =>
          widget is Icon &&
          (widget.icon == Icons.notifications_active_outlined ||
              widget.icon == Icons.notifications_none_outlined),
    );
    expect(bellFinder, findsNothing);

    // Verify Refresh button is present
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  testWidgets('Pulse dashboard metric cards navigate directly to matching chambers', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminCmsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Tap 'Realms of Thought' card in Pulse tab
    await tester.tap(find.text('Realms of Thought'));
    await tester.pumpAndSettle();

    // Should be in Realms tab now
    expect(find.text('Forge Realm'), findsOneWidget);

    // 2. Return to Pulse tab
    await tester.tap(find.text('Pulse'));
    await tester.pumpAndSettle();

    // 3. Tap 'Flagged Reports' card
    await tester.tap(find.text('Flagged Reports'));
    await tester.pumpAndSettle();

    // Should be in Moderation tab
    expect(find.text('Pending'), findsOneWidget);

    // 4. Return to Pulse tab and tap 'Veiled Scrolls'
    await tester.tap(find.text('Pulse'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Veiled Scrolls'));
    await tester.pumpAndSettle();

    // Should be in Scrolls tab with Moderated selected
    expect(find.text('All Scrolls'), findsOneWidget);
  });

  testWidgets('Admin can forge a new Realm and see real-time UI confirmation', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminCmsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Navigate to Realms tab
    await tester.tap(find.text('Realms'));
    await tester.pumpAndSettle();

    // Tap 'Forge Realm' button
    await tester.tap(find.text('Forge Realm').first);
    await tester.pumpAndSettle();

    // Dialog should open
    expect(find.text('Forge New Realm'), findsOneWidget);

    // Fill in category name
    await tester.enterText(find.byType(TextField).first, 'Mystic Reveries');
    await tester.pumpAndSettle();

    // Tap 'Forge Realm' inside dialog
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(ElevatedButton, 'Forge Realm'),
    ));
    await tester.pumpAndSettle();

    // Verify SnackBar appears
    expect(find.text('Realm "Mystic Reveries" forged into existence.'), findsOneWidget);
  });

  testWidgets('Moderation Chamber shows Read Tale, Trash Chamber, and Trash actions upon deletion', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminCmsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Navigate to Moderation tab
    await tester.tap(find.text('Moderation'));
    await tester.pumpAndSettle();

    // 2. Check Trash Chamber shortcut button in Moderation header
    expect(find.textContaining('Trash Chamber'), findsOneWidget);

    // 3. Find Read Tale button in Moderation card and tap it
    expect(find.widgetWithText(OutlinedButton, 'Read Tale'), findsWidgets);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Read Tale').first);
    await tester.pumpAndSettle();

    // StoryReaderScreen should be pushed (shows full reader chamber)
    expect(find.byType(StoryReaderScreen), findsOneWidget);

    // Pop back to Admin CMS
    final NavigatorState navigator = tester.state(find.byType(Navigator).first);
    navigator.pop();
    await tester.pumpAndSettle();

    // 4. Test Deleting a story from Moderation card
    expect(find.widgetWithText(ElevatedButton, 'Delete Story'), findsWidgets);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete Story').first);
    await tester.pumpAndSettle();

    // Confirm dialog appears
    expect(find.text('Move to Trash (14d)'), findsWidgets);
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(ElevatedButton, 'Move to Trash (14d)'),
    ));
    await tester.pumpAndSettle();

    // Verify SnackBar with 'View in Trash' action
    expect(find.text('View in Trash'), findsOneWidget);

    // Switch to 'Reviewed' or 'All Reports' filter to see the trashed report card
    await tester.tap(find.text('Reviewed'));
    await tester.pumpAndSettle();

    // The card should now have 'TRASH (14D)' badge and 'Restore to Sanctuary' button
    expect(find.text('TRASH (14D)'), findsWidgets);
    expect(find.text('Restore to Sanctuary'), findsWidgets);
    expect(find.text('Purge Forever'), findsWidgets);
  });
}
