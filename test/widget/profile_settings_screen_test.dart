import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/models/user_profile_model.dart';
import 'package:writtle/providers/auth_provider.dart';
import 'package:writtle/repositories/auth_repository.dart';
import 'package:writtle/screens/auth/login_screen.dart';
import 'package:writtle/screens/legal/privacy_policy_screen.dart';
import 'package:writtle/screens/legal/terms_of_service_screen.dart';
import 'package:writtle/screens/profile/about_writelle_screen.dart';
import 'package:writtle/screens/profile/profile_settings_screen.dart';

class _FakeAuthRepository extends AuthRepository {
  @override
  Future<void> signOut() async {}
}

void main() {
  final createdAt = DateTime(2026, 1, 1);
  final adminProfile = UserProfileModel(
    id: 'admin-1',
    penName: 'Reviewer',
    role: 'admin',
    createdAt: createdAt,
    updatedAt: createdAt,
  );
  final memberProfile = adminProfile.copyWith(role: 'user');

  Future<void> pumpSettings(
    WidgetTester tester, {
    UserProfileModel? profile,
  }) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: ProfileSettingsScreen(profile: profile)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('open pushes a full page route instead of a modal sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    ProfileSettingsScreen.open(context, profile: adminProfile),
                child: const Text('open settings'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open settings'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(AppBar), findsOneWidget);
  });

  testWidgets('renders the settings categories without identity editing', (
    tester,
  ) async {
    await pumpSettings(tester, profile: memberProfile);

    expect(find.text('SIGN-IN & SECURITY'), findsOneWidget);
    expect(find.text('INFORMATION & GUIDELINES'), findsOneWidget);
    expect(find.text('SESSION & ACCOUNT'), findsOneWidget);
    expect(find.text('Edit Identity & Portrait'), findsNothing);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('admin sees curation rows, members do not', (tester) async {
    await pumpSettings(tester, profile: adminProfile);

    expect(find.text('CURATION & PLATFORM'), findsOneWidget);
    expect(find.text('Curator Chamber'), findsOneWidget);
    expect(find.text('Comment Moderation'), findsOneWidget);
    expect(find.text('Edit The Writelle Ethos'), findsOneWidget);

    await pumpSettings(tester, profile: memberProfile);

    expect(find.text('CURATION & PLATFORM'), findsNothing);
    expect(find.text('Curator Chamber'), findsNothing);
    expect(find.text('Comment Moderation'), findsNothing);
    expect(find.text('Edit The Writelle Ethos'), findsNothing);
  });

  testWidgets('curator sees curation rows but not super-admin ethos control', (
    tester,
  ) async {
    await pumpSettings(tester, profile: adminProfile.copyWith(role: 'curator'));

    expect(find.text('Curator Chamber'), findsOneWidget);
    expect(find.text('Comment Moderation'), findsOneWidget);
    expect(find.text('Edit The Writelle Ethos'), findsNothing);
  });

  testWidgets('legal rows push their full screens', (tester) async {
    await pumpSettings(tester, profile: memberProfile);

    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
    expect(find.text('Open Public Privacy Policy'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Terms of Service'));
    await tester.pumpAndSettle();
    expect(find.byType(TermsOfServiceScreen), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('About Writelle'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutWritelleScreen), findsOneWidget);
    expect(find.text('Open Public Privacy Policy'), findsNothing);
  });

  testWidgets('sign out asks for confirmation and cancel keeps the page', (
    tester,
  ) async {
    await pumpSettings(tester, profile: memberProfile);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Are you sure you wish to depart from your Writelle sanctuary?',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('confirming sign out leaves Settings for the login screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        ],
        child: MaterialApp(home: ProfileSettingsScreen(profile: memberProfile)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Depart'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('account deletion row opens a confirmation sheet', (
    tester,
  ) async {
    await pumpSettings(tester, profile: memberProfile);

    await tester.tap(find.text('Account Closure & Deletion'));
    await tester.pumpAndSettle();

    expect(find.text('Account Deletion & Closure'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);

    await tester.tap(find.text('Cancel & Keep'));
    await tester.pumpAndSettle();

    expect(find.text('Account Deletion & Closure'), findsNothing);
  });
}
