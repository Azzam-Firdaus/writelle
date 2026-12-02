import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/services/connectivity_service.dart';
import 'package:writtle/providers/feed_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WrittleConnectivityService & Offline Sync Tests', () {
    late WrittleConnectivityService service;

    setUp(() {
      service = WrittleConnectivityService.instance;
      service.setMockOnline(null); // Reset
    });

    tearDown(() {
      service.setMockOnline(null);
    });

    test('Service responds to setMockOnline state changes and streams them', () async {
      service.setMockOnline(true);
      final states = <bool>[];
      final sub = service.onConnectivityChanged.listen((online) {
        states.add(online);
      });

      service.setMockOnline(false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(service.isOnline, isFalse);

      service.setMockOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(service.isOnline, isTrue);

      expect(states, [false, true]);
      await sub.cancel();
    });

    test('isOfflineModeProvider reflects offline state and auto-reconnection', () async {
      service.setMockOnline(true);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Initially online
      expect(container.read(isOfflineModeProvider), isFalse);

      // Transition to offline
      service.setMockOnline(false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(container.read(isOfflineModeProvider), isTrue);

      // Transition back to online: auto-reconnect transitions to false
      service.setMockOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(container.read(isOfflineModeProvider), isFalse);
    });
  });
}
