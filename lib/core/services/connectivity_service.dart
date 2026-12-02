import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Service responsible for real-time network reachability detection.
/// Features:
/// 1. Hardware network interface change listener (connectivity_plus).
/// 2. Real DNS reachability verification (dns.google / 1.1.1.1).
/// 3. Lifecycle observer: immediately checks connection when user returns to app.
/// 4. Adaptive heartbeat polling: fast (3s) when offline, calm (25s) when online.
class WrittleConnectivityService with WidgetsBindingObserver {
  WrittleConnectivityService._internal() {
    _init();
  }

  static final WrittleConnectivityService instance =
      WrittleConnectivityService._internal();

  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _controller =
      StreamController<bool>.broadcast();

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _heartbeatTimer;

  bool? _isOnline;
  bool? _mockOnline;
  bool _isChecking = false;

  bool get _isTesting {
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return true;
      return WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return false;
    }
  }

  /// Stream emitting boolean [true] when online, [false] when offline.
  Stream<bool> get onConnectivityChanged => _controller.stream;

  /// Current cached online state (defaults to true until verified).
  bool get isOnline => _mockOnline ?? _isOnline ?? true;

  /// Allows test suites to mock connectivity states deterministically.
  @visibleForTesting
  void setMockOnline(bool? mockState) {
    final changed = _mockOnline != mockState;
    _mockOnline = mockState;
    _isOnline = mockState;
    _heartbeatTimer?.cancel();
    if (mockState != null && changed) {
      _controller.add(mockState);
    }
  }

  void _init() {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}

    if (!_isTesting) {
      try {
        _connectivitySub = _connectivity.onConnectivityChanged.listen((results) {
          _onNetworkInterfaceChanged(results);
        });
      } catch (e) {
        debugPrint('[WrittleConnectivityService] Connectivity stream error: $e');
      }

      // Initial interface check & reachability probe
      _connectivity.checkConnectivity().then((results) {
        _onNetworkInterfaceChanged(results);
      }).catchError((_) {
        checkConnection();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // User may have toggled Wi-Fi / Cellular in OS settings and returned
      checkConnection();
    }
  }

  void _onNetworkInterfaceChanged(List<ConnectivityResult> results) {
    if (_mockOnline != null) return;

    if (results.isEmpty ||
        results.every((r) => r == ConnectivityResult.none)) {
      _updateOnlineState(false);
      _scheduleNextHeartbeat(fast: true);
      return;
    }

    // Interface is up, verify actual internet reachability
    checkConnection();
  }

  /// Proactively verifies actual internet connectivity via DNS resolution.
  Future<bool> checkConnection() async {
    if (_mockOnline != null) return _mockOnline!;
    if (_isChecking) return isOnline;
    _isChecking = true;

    if (kIsWeb) {
      bool reached;
      try {
        final results = await _connectivity.checkConnectivity();
        reached = results.isNotEmpty &&
            !results.every((result) => result == ConnectivityResult.none);
      } catch (e) {
        // Connectivity is advisory on web; let the request decide reachability.
        debugPrint('[WrittleConnectivityService] Web status notice: $e');
        reached = true;
      }

      _isChecking = false;
      _updateOnlineState(reached);
      _scheduleNextHeartbeat(fast: !reached);
      return reached;
    }

    bool reached = false;
    try {
      // 1. First probe: dns.google
      final googleDns = await InternetAddress.lookup('dns.google')
          .timeout(const Duration(milliseconds: 2500));
      reached = googleDns.isNotEmpty && googleDns[0].rawAddress.isNotEmpty;
    } catch (_) {
      try {
        // 2. Fallback probe: Cloudflare DNS
        final cloudflareDns = await InternetAddress.lookup('one.one.one.one')
            .timeout(const Duration(milliseconds: 2000));
        reached = cloudflareDns.isNotEmpty && cloudflareDns[0].rawAddress.isNotEmpty;
      } catch (_) {
        reached = false;
      }
    }

    _isChecking = false;
    _updateOnlineState(reached);
    _scheduleNextHeartbeat(fast: !reached);
    return reached;
  }

  void _updateOnlineState(bool online) {
    if (_mockOnline != null) return;
    final changed = _isOnline != online;
    _isOnline = online;
    if (changed) {
      _controller.add(online);
    }
  }

  void _scheduleNextHeartbeat({required bool fast}) {
    _heartbeatTimer?.cancel();
    if (_isTesting || _mockOnline != null) return;
    // Fast polling (3s) while offline ensures instant reconnection detection.
    // Relaxed polling (25s) while online conserves battery & radio energy.
    final interval = fast ? const Duration(seconds: 3) : const Duration(seconds: 25);
    _heartbeatTimer = Timer(interval, () {
      checkConnection();
    });
  }

  void dispose() {
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _connectivitySub?.cancel();
    _heartbeatTimer?.cancel();
    _controller.close();
  }
}

/// Riverpod provider exposing the singleton connectivity service.
final connectivityServiceProvider = Provider<WrittleConnectivityService>((ref) {
  final service = WrittleConnectivityService.instance;
  ref.onDispose(() {
    // Keep singleton alive across widgets, but cancel timers if needed
  });
  return service;
});
