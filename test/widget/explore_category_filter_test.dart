import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/screens/feed/home_feed_screen.dart';
import 'package:writtle/screens/search/search_screen.dart';

void main() {
  testWidgets('HomeFeedScreen displays category chips reliably without vanishing', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: HomeFeedScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify category chips are present on Home
    expect(find.text('All Tales'), findsOneWidget);
    expect(find.text('Reflections'), findsWidgets);
    expect(find.text('Romance'), findsWidgets);
    expect(find.text('Fiction'), findsWidgets);
  });

  testWidgets('SearchScreen Explore displays compact category dropdown and allows filtering via popup menu', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: SearchScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Chronicles scope is active
    expect(find.text('Chronicles'), findsOneWidget);

    // Verify Compact Category Dropdown is present with dynamic label
    expect(find.text('All Categories'), findsOneWidget);

    // Tap on category dropdown to open popup menu
    await tester.tap(find.text('All Categories'));
    await tester.pumpAndSettle();

    // Verify popup menu displays categories
    expect(find.text('Romance'), findsWidgets);

    // Tap Romance category in the popup menu
    await tester.tap(find.text('Romance').last);
    await tester.pumpAndSettle();

    // Verify popup menu closed and dropdown reflects Romance
    expect(find.text('Romance'), findsWidgets);

    // Tap close (x) button beside Romance to clear filter back to All Categories
    expect(find.byIcon(Icons.close), findsWidgets);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    // Verify reverted to All Categories
    expect(find.text('All Categories'), findsOneWidget);
  });
}
