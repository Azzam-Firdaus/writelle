import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/cache/cover_cache.dart';
import 'core/cache/story_offline_cache.dart';
import 'core/cache/writtle_image_cache.dart';
import 'core/constants/supabase_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/writtle_image_picker.dart';
import 'providers/auth_provider.dart';
import 'repositories/auth_repository.dart';
import 'screens/auth/login_screen.dart';
import 'screens/splash/splash_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
bool _isInitialWebPasswordRecovery = false;
bool _isPasswordRecoveryRouteOpen = false;

void _openPasswordRecoveryScreen() {
  if (_isPasswordRecoveryRouteOpen) return;
  final navigator = _rootNavigatorKey.currentState;
  if (navigator == null) return;

  _isPasswordRecoveryRouteOpen = true;
  navigator
      .pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(isPasswordRecovery: true),
        ),
        (route) => false,
      )
      .whenComplete(() => _isPasswordRecoveryRouteOpen = false);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    final uri = Uri.base;
    final fragment = uri.fragment.contains('=')
        ? Uri.splitQueryString(uri.fragment)
        : const <String, String>{};
    _isInitialWebPasswordRecovery =
        uri.queryParameters['type'] == 'recovery' || fragment['type'] == 'recovery';
  }

  // Configure Android System Photo Picker (zero broad gallery permissions)
  WrittleImagePicker.initialize();

  // Concurrently initialize Persistent Auth, Cover Cache, Story Offline Cache and Supabase Client
  // to minimize startup latency before mounting root UI
  await Future.wait([
    AuthRepository.init(),
    CoverCache.init(),
    StoryOfflineCache.init(),
    WrittleImageCache.init(),
    Supabase.initialize(
      url: SupabaseConstants.supabaseUrl,
      publishableKey: SupabaseConstants.supabasePublishableKey,
    ),
  ]);

  // Mount UI immediately to prevent black screen on app startup
  runApp(const ProviderScope(child: WritelleApp()));

  // Database ping test to verify Supabase connection on startup (asynchronous non-blocking)
  if (kDebugMode) {
    Supabase.instance.client
        .from('categories')
        .select('name')
        .limit(3)
        .then((res) {
      debugPrint('✅ [Supabase Connected] Initialization successful! Categories detected: $res');
    }).catchError((e) {
      debugPrint('❌ [Supabase Connection Error]: $e');
    });
  }
}

class WritelleApp extends ConsumerWidget {
  const WritelleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authStateProvider, (previous, next) {
      if (next.value?.event == AuthChangeEvent.passwordRecovery) {
        _openPasswordRecoveryScreen();
      }
    });

    if (_isInitialWebPasswordRecovery) {
      _isInitialWebPasswordRecovery = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPasswordRecoveryScreen());
    }

    return MaterialApp(
      navigatorKey: _rootNavigatorKey,
      title: 'Writelle',
      debugShowCheckedModeBanner: false,
      theme: WrittleTheme.lightTheme,
      themeMode: ThemeMode.light,
      home: const SplashScreen(),
    );
  }
}

