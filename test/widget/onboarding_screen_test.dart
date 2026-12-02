import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/screens/onboarding/onboarding_screen.dart';
import 'package:writtle/screens/splash/splash_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OnboardingScreen Widget Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('renders Slide 1 editorial content on initial mount', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top brand mark
      expect(find.text('WRITELLE'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      // Slide 1 text
      expect(find.text('A QUIET SANCTUARY'), findsOneWidget);
      expect(find.textContaining('Read without noise'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
    });

    testWidgets('Tapping Continue advances through Slide 1 -> 2 -> 3', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Slide 1 -> Slide 2
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('AUTHENTIC EXPRESSION'), findsOneWidget);
      expect(find.textContaining('Write freely'), findsOneWidget);

      // Slide 2 -> Slide 3
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('CHERISH & CONNECT'), findsOneWidget);
      expect(find.textContaining('Keepsakes offline'), findsOneWidget);
      expect(find.text('Enter Sanctuary'), findsOneWidget);
      expect(find.textContaining('Already have an account?'), findsOneWidget);
    });

    testWidgets('Tapping Skip writes writtle_has_seen_onboarding to SharedPreferences', (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(OnboardingScreen.prefHasSeenOnboarding), isTrue);
    });

    testWidgets('Tapping Enter Sanctuary on Slide 3 writes writtle_has_seen_onboarding', (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Advance to slide 3
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Tap Enter Sanctuary
      await tester.tap(find.text('Enter Sanctuary'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(OnboardingScreen.prefHasSeenOnboarding), isTrue);
    });

    testWidgets('Tapping Sign in on Slide 3 pushes LoginScreen and allows back navigation', (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Advance to Slide 3
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Tap 'Already have an account? Sign in'
      await tester.tap(find.textContaining('Already have an account?'));
      await tester.pumpAndSettle();

      // Verify LoginScreen is opened with Back arrow available
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);

      // Tap back button
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Verify user is returned back to OnboardingScreen on Slide 3
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('Enter Sanctuary'), findsOneWidget);
    });
  });

  group('SplashScreen First Launch Routing Tests', () {
    testWidgets('SplashScreen routes to OnboardingScreen when first launch', (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SplashScreen(),
          ),
        ),
      );

      // Fast forward past the 2300ms splash timer and transition
      await tester.pump(const Duration(milliseconds: 2400));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);
    });

    testWidgets('SplashScreen routes to MainShellScreen when already seen onboarding', (tester) async {
      SharedPreferences.setMockInitialValues({
        OnboardingScreen.prefHasSeenOnboarding: true,
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SplashScreen(),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 2400));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsNothing);
    });
  });
}
