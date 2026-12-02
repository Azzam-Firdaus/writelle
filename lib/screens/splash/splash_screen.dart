import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main_shell_screen.dart';
import '../onboarding/onboarding_screen.dart';

/// Serene Editorial Splash Screen displaying official Writelle identity & poetic tagline.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  Timer? _navigationTimer;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeInOut,
    );

    _fadeController.forward();

    // Transition smoothly after 2.3 seconds
    _navigationTimer = Timer(const Duration(milliseconds: 2300), () {
      _navigateToNext();
    });
  }

  Future<void> _navigateToNext() async {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    bool hasSeenOnboarding = false;
    bool isAlreadyAuthenticated = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      hasSeenOnboarding = prefs.getBool(OnboardingScreen.prefHasSeenOnboarding) ?? false;
      final cachedUserId = prefs.getString('writtle_last_auth_user_id');
      if (cachedUserId != null && cachedUserId.trim().isNotEmpty) {
        isAlreadyAuthenticated = true;
      }
    } catch (_) {}

    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession != null || client.auth.currentUser != null) {
        isAlreadyAuthenticated = true;
      }
    } catch (_) {}

    if (!mounted) return;

    // Onboarding only appears for first-time guests.
    // Authenticated users and returning users bypass directly to MainShellScreen.
    final targetScreen = (hasSeenOnboarding || isAlreadyAuthenticated)
        ? const MainShellScreen()
        : const OnboardingScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _navigateToNext,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F4EF), // Warm Parchment Sanctuary
        body: SafeArea(
          child: Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36.0),
                child: Image.asset(
                  'assets/images/logo_light.png',
                  fit: BoxFit.contain,
                  width: double.infinity,
                  alignment: Alignment.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
