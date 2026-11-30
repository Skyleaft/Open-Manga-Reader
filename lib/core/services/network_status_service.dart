import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../config/app_config.dart';
import '../di/injection.dart';
import '../network/sync_service.dart';

class NetworkStatusService with WidgetsBindingObserver {
  final Connectivity _connectivity;
  final Future<bool> Function()? _reachabilityProbe;
  final Duration _offlineDebounce;

  final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<bool> isCheckingNotifier = ValueNotifier<bool>(false);

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _periodicCheckTimer;
  Timer? _offlineDebounceTimer;
  Timer? _reconnectBackoffTimer;
  Future<bool>? _inFlightCheck;
  bool _isObserverAdded = false;
  bool _disposed = false;
  int _backoffStep = 0;

  static const List<int> _reconnectBackoffSeconds = [2, 4, 8, 15, 30];

  bool get isOnline => isOnlineNotifier.value;

  final StreamController<bool> _statusController =
      StreamController<bool>.broadcast();
  Stream<bool> get onStatusChange => _statusController.stream;

  NetworkStatusService({
    Connectivity? connectivity,
    Future<bool> Function()? reachabilityProbe,
    Duration offlineDebounce = const Duration(milliseconds: 1200),
  })  : _connectivity = connectivity ?? Connectivity(),
        _reachabilityProbe = reachabilityProbe,
        _offlineDebounce = offlineDebounce;

  Future<void> init() async {
    if (!_isObserverAdded) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _isObserverAdded = true;
      } catch (_) {}
    }

    // Listen for hardware connectivity changes
    _subscription = _connectivity.onConnectivityChanged.listen((results) async {
      await _handleHardwareConnectivityChange(results);
    });

    // Periodic heartbeat check every 30 seconds while online
    _periodicCheckTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (isOnline) {
        await checkConnectivity();
      }
    });

    // Perform initial reachability check asynchronously in the background
    // to avoid stalling app cold start during DNS resolution
    unawaited(checkConnectivity());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.resumed) {
      _backoffStep = 0;
      unawaited(checkConnectivity());
    }
  }

  Future<bool> checkConnectivity() {
    if (_disposed) return Future.value(isOnline);
    final existing = _inFlightCheck;
    if (existing != null) return existing;

    final future = _performCheckConnectivity();
    _inFlightCheck = future;
    future.whenComplete(() {
      if (_inFlightCheck == future) {
        _inFlightCheck = null;
      }
    });
    return future;
  }

  Future<bool> _performCheckConnectivity() async {
    if (!_disposed) {
      isCheckingNotifier.value = true;
    }
    try {
      final results = await _connectivity.checkConnectivity();
      return await _handleConnectivityResults(results);
    } catch (_) {
      return isOnline;
    } finally {
      if (!_disposed) {
        isCheckingNotifier.value = false;
      }
    }
  }

  Future<void> _handleHardwareConnectivityChange(
    List<ConnectivityResult> results,
  ) async {
    if (_disposed) return;
    final hasTransport =
        results.isNotEmpty && !results.every((r) => r == ConnectivityResult.none);

    if (!hasTransport) {
      // Debounce transient drops (e.g., Wi-Fi -> cellular handoff)
      _offlineDebounceTimer?.cancel();
      _offlineDebounceTimer = Timer(_offlineDebounce, () async {
        if (_disposed) return;
        await checkConnectivity();
      });
      return;
    }

    // Hardware transport is back; cancel offline debounce and reset backoff
    _offlineDebounceTimer?.cancel();
    _backoffStep = 0;
    final online = await checkConnectivity();
    // Wi-Fi often connects slightly before DHCP/DNS is ready; schedule a quick follow-up
    if (!online && !_disposed) {
      _reconnectBackoffTimer?.cancel();
      _reconnectBackoffTimer = Timer(const Duration(milliseconds: 1200), () {
        if (!_disposed && !isOnline) {
          unawaited(checkConnectivity());
        }
      });
    }
  }

  Future<bool> _handleConnectivityResults(
    List<ConnectivityResult> results,
  ) async {
    if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
      _updateStatus(false);
      return false;
    }

    // Hardware reports connected, verify reachability
    final reachable = await _verifyReachability();
    _updateStatus(reachable);
    return reachable;
  }

  Future<bool> _verifyReachability() async {
    if (_reachabilityProbe != null) {
      try {
        return await _reachabilityProbe();
      } catch (_) {
        return false;
      }
    }
    if (kIsWeb) {
      return true;
    }

    // Probe public DNS and configured backend concurrently; succeed on first hit.
    final completer = Completer<bool>();
    final probes = <Future<void>>[
      _probeDns('one.one.one.one', completer),
      _probeDns('google.com', completer),
      _probeBackendSocket(completer),
    ];

    Future.wait(probes).then((_) {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    });

    return completer.future;
  }

  Future<void> _probeDns(String host, Completer<bool> completer) async {
    try {
      final result = await InternetAddress.lookup(host)
          .timeout(const Duration(milliseconds: 2500));
      if (result.isNotEmpty &&
          result[0].rawAddress.isNotEmpty &&
          !completer.isCompleted) {
        completer.complete(true);
      }
    } catch (_) {}
  }

  Future<void> _probeBackendSocket(Completer<bool> completer) async {
    try {
      final uri = Uri.tryParse(AppConfig.baseUrl);
      if (uri != null && uri.host.isNotEmpty) {
        final port = uri.hasPort
            ? uri.port
            : (uri.scheme == 'https' ? 443 : 80);
        final socket = await Socket.connect(
          uri.host,
          port,
          timeout: const Duration(seconds: 2),
        );
        socket.destroy();
        if (!completer.isCompleted) {
          completer.complete(true);
        }
      }
    } catch (_) {}
  }

  void reportNetworkError() {
    if (_disposed) return;
    _offlineDebounceTimer?.cancel();
    if (isOnline) {
      _updateStatus(false);
    }
  }

  /// Verifies reachability after an ambiguous timeout without immediately
  /// marking the whole app offline when only one endpoint was slow.
  Future<void> verifyConnectivityOnError() async {
    if (_disposed) return;
    await checkConnectivity();
  }

  void reportNetworkSuccess() {
    if (_disposed) return;
    _offlineDebounceTimer?.cancel();
    _backoffStep = 0;
    if (!isOnline) {
      _updateStatus(true);
    }
  }

  void _scheduleReconnectProbe() {
    if (_disposed || isOnline) return;
    _reconnectBackoffTimer?.cancel();
    final delaySeconds =
        _reconnectBackoffSeconds[_backoffStep.clamp(0, _reconnectBackoffSeconds.length - 1)];
    if (_backoffStep < _reconnectBackoffSeconds.length - 1) {
      _backoffStep++;
    }
    _reconnectBackoffTimer = Timer(Duration(seconds: delaySeconds), () async {
      if (_disposed || isOnline) return;
      await checkConnectivity();
      if (!_disposed && !isOnline) {
        _scheduleReconnectProbe();
      }
    });
  }

  void _updateStatus(bool newStatus) {
    if (_disposed) return;
    if (newStatus) {
      _offlineDebounceTimer?.cancel();
      _reconnectBackoffTimer?.cancel();
      _backoffStep = 0;
    }

    if (isOnlineNotifier.value != newStatus) {
      isOnlineNotifier.value = newStatus;
      _statusController.add(newStatus);
      debugPrint(
        '🌐 [NetworkStatusService] Status changed: ${newStatus ? "ONLINE" : "OFFLINE"}',
      );

      if (newStatus) {
        try {
          if (getIt.isRegistered<SyncService>()) {
            getIt<SyncService>().syncPendingActions();
          }
        } catch (_) {}
      } else {
        _scheduleReconnectProbe();
      }
    } else if (!newStatus && !(_reconnectBackoffTimer?.isActive ?? false)) {
      _scheduleReconnectProbe();
    }
  }

  void dispose() {
    _disposed = true;
    if (_isObserverAdded) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _isObserverAdded = false;
    }
    _subscription?.cancel();
    _periodicCheckTimer?.cancel();
    _offlineDebounceTimer?.cancel();
    _reconnectBackoffTimer?.cancel();
    _statusController.close();
    isOnlineNotifier.dispose();
    isCheckingNotifier.dispose();
  }
}
