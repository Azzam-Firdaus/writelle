import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/models/user_profile_model.dart';
import 'package:writtle/screens/admin/admin_cms_screen.dart';
import 'package:writtle/screens/editor/story_editor_screen.dart';
import 'package:writtle/screens/main_shell_screen.dart';
import 'package:writtle/screens/profile/edit_profile_screen.dart';
import 'package:writtle/screens/profile/follow_list_screen.dart';
import 'package:writtle/screens/profile/public_profile_screen.dart';
import 'package:writtle/screens/reader/story_reader_screen.dart';
import 'package:writtle/screens/search/search_screen.dart';

void main() {
  testWidgets('Test back button on AdminCmsScreen', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AdminCmsScreen()),
    );
    await tester.pumpAndSettle();

    final adminContext = tester.element(find.byType(AdminCmsScreen));
    Navigator.of(adminContext).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('Test back button on StoryEditorScreen with text then discard', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const StoryEditorScreen()),
    );
    await tester.pumpAndSettle();

    // Type a title
    await tester.enterText(find.byType(TextField).first, 'Unsaved Draft Title');
    await tester.pumpAndSettle();

    // Tap close button -> dialog appears
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Verify dialog appeared
    expect(find.text('Exit Story Mode?'), findsOneWidget);

    // Tap Discard
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    // Verify back to home
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Test back button on StoryReaderScreen', (tester) async {
    final dummyStory = StoryModel(
      id: 'story-1',
      title: 'Echoes of the Past',
      content: 'This is an authentic test content with ==highlighted words== and > pull quotes.',
      authorName: 'Azzam',
      isAnonymous: false,
      createdAt: DateTime.now(),
      likesCount: 5,
      readingTime: '2 min read',
      categoryId: 'cat-1',
      categorySlug: 'reflections',
      categoryName: 'Reflections',
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StoryReaderScreen(story: dummyStory)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
  });

  testWidgets('Test back button on EditProfileScreen', (tester) async {
    final dummyProfile = UserProfileModel(
      id: 'user-1',
      penName: 'Azzam',
      bio: 'Author bio',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EditProfileScreen(initialProfile: dummyProfile)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
  });

  testWidgets('Test back button on SearchScreen', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SearchScreen()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await tester.pumpAndSettle();
  });

  testWidgets('Test back button on PublicProfileScreen', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const PublicProfileScreen(
          authorId: 'test-author',
          initialPenName: 'Azzam',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
  });

  testWidgets('Test back button on FollowListScreen', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: Text('Home')),
        ),
      ),
    );

    final context = tester.element(find.text('Home'));
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const FollowListScreen(
          userId: 'test-author',
          penName: 'Azzam',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
  });

  testWidgets('Test MainShellScreen tab switching and back button', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MainShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap Explore tab (index 1)
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    // Trigger back navigation via pageBack or PopScope
    final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
    await widgetsAppState.didPopRoute();
    await tester.pumpAndSettle();

    // Should return to Home tab (index 0)
    expect(find.text('SANCTUARY CHRONICLES'), findsOneWidget);
  });
}
