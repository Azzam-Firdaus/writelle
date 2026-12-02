import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/screens/main_shell_screen.dart';
import 'package:writtle/screens/onboarding/onboarding_screen.dart';
import 'package:writtle/screens/splash/splash_screen.dart';

void main() {
  testWidgets('SplashScreen navigates to OnboardingScreen on first launch', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: SplashScreen(),
        ),
      ),
    );

    // Initial frame renders Image
    final imageFinder = find.byType(Image);
    expect(imageFinder, findsOneWidget);

    final imageWidget = tester.widget<Image>(imageFinder);
    expect(imageWidget.image, isA<AssetImage>());
    final assetImage = imageWidget.image as AssetImage;
    expect(assetImage.assetName, 'assets/images/logo_light.png');

    // Advance timer past splash duration
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    // First-launch routes to OnboardingScreen
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('SplashScreen navigates to MainShellScreen when onboarding already seen', (tester) async {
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

    // Advance timer past splash duration
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    // Verify MainShellScreen is presented
    expect(find.byType(MainShellScreen), findsOneWidget);
  });

  testWidgets('SplashScreen navigates directly to MainShellScreen for authenticated users even without onboarding flag', (tester) async {
    SharedPreferences.setMockInitialValues({
      'writtle_last_auth_user_id': 'user-123-signed-in',
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: SplashScreen(),
        ),
      ),
    );

    // Advance timer past splash duration
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    // Authenticated users bypass onboarding directly to sanctuary
    expect(find.byType(MainShellScreen), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });
}
