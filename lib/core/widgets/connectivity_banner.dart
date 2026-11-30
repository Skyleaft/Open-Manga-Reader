import 'dart:async';
import 'package:flutter/material.dart' as flutter_material;
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import '../di/injection.dart';
import '../network/sync_service.dart';
import '../services/network_status_service.dart';

/// A sleek, Facebook-style connectivity status pill that slides in while
/// offline, shows pending offline sync counts, and briefly celebrates
/// reconnection ("Back online") before auto-hiding.
class ConnectivityBanner extends StatefulWidget {
  final NetworkStatusService? networkService;
  final SyncService? syncService;
  final EdgeInsetsGeometry margin;

  const ConnectivityBanner({
    super.key,
    this.networkService,
    this.syncService,
    this.margin = const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
  });

  @override
  State<ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends State<ConnectivityBanner> {
  NetworkStatusService? _networkService;
  SyncService? _syncService;

  bool _isOnline = true;
  bool _isChecking = false;
  int _pendingCount = 0;
  bool _isSyncing = false;
  bool _hasBeenOffline = false;
  bool _showBackOnline = false;
  bool _justSynced = false;

  Timer? _hideTimer;
  StreamSubscription<int>? _syncCompletedSub;

  @override
  void initState() {
    super.initState();
    _resolveServices();
    _attachListeners();
  }

  void _resolveServices() {
    _networkService = widget.networkService ??
        (getIt.isRegistered<NetworkStatusService>()
            ? getIt<NetworkStatusService>()
            : null);
    _syncService = widget.syncService ??
        (getIt.isRegistered<SyncService>() ? getIt<SyncService>() : null);

    if (_networkService != null) {
      _isOnline = _networkService!.isOnline;
      _isChecking = _networkService!.isCheckingNotifier.value;
      if (!_isOnline) {
        _hasBeenOffline = true;
      }
    }
    if (_syncService != null) {
      _pendingCount = _syncService!.pendingCount;
      _isSyncing = _syncService!.isSyncing;
    }
  }

  void _attachListeners() {
    _networkService?.isOnlineNotifier.addListener(_onNetworkChanged);
    _networkService?.isCheckingNotifier.addListener(_onCheckingChanged);
    _syncService?.pendingCountNotifier.addListener(_onSyncStateChanged);
    _syncService?.isSyncingNotifier.addListener(_onSyncStateChanged);
    _syncCompletedSub = _syncService?.onSyncCompleted.listen((count) {
      if (!mounted || count <= 0) return;
      setState(() {
        _justSynced = true;
        if (_hasBeenOffline || _showBackOnline) {
          _showBackOnline = true;
        }
      });
      _scheduleHideBackOnline();
    });
  }

  void _detachListeners() {
    _networkService?.isOnlineNotifier.removeListener(_onNetworkChanged);
    _networkService?.isCheckingNotifier.removeListener(_onCheckingChanged);
    _syncService?.pendingCountNotifier.removeListener(_onSyncStateChanged);
    _syncService?.isSyncingNotifier.removeListener(_onSyncStateChanged);
    _syncCompletedSub?.cancel();
  }

  void _onNetworkChanged() {
    if (!mounted || _networkService == null) return;
    final online = _networkService!.isOnline;
    if (online == _isOnline) return;

    _hideTimer?.cancel();

    setState(() {
      _isOnline = online;
      if (!online) {
        _hasBeenOffline = true;
        _showBackOnline = false;
        _justSynced = false;
      } else if (_hasBeenOffline) {
        _showBackOnline = true;
      }
    });

    if (online && _hasBeenOffline && !_isSyncing) {
      _scheduleHideBackOnline();
    }
  }

  void _onCheckingChanged() {
    if (!mounted || _networkService == null) return;
    final checking = _networkService!.isCheckingNotifier.value;
    if (checking != _isChecking) {
      setState(() => _isChecking = checking);
    }
  }

  void _onSyncStateChanged() {
    if (!mounted || _syncService == null) return;
    final count = _syncService!.pendingCount;
    final syncing = _syncService!.isSyncing;
    if (count != _pendingCount || syncing != _isSyncing) {
      setState(() {
        _pendingCount = count;
        _isSyncing = syncing;
      });
      if (_isOnline && !syncing && _showBackOnline) {
        _scheduleHideBackOnline();
      }
    }
  }

  void _scheduleHideBackOnline() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 2600), () {
      if (!mounted) return;
      if (_isOnline && !_isSyncing) {
        setState(() {
          _showBackOnline = false;
          _justSynced = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _detachListeners();
    super.dispose();
  }

  bool get _isVisible => !_isOnline || _showBackOnline || (_isOnline && _isSyncing);

  @override
  Widget build(BuildContext context) {
    if (_networkService == null) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isOfflineState = !_isOnline;

    final Color bgColor = isOfflineState
        ? (isDark ? const Color(0xFF1E293B) : const Color(0xFF111827))
        : const Color(0xFF059669);

    final Color borderColor = isOfflineState
        ? Colors.amber.withValues(alpha: 0.45)
        : const Color(0xFF34D399).withValues(alpha: 0.55);

    final String label;
    if (isOfflineState) {
      label = _pendingCount > 0
          ? 'No internet • $_pendingCount pending'
          : 'No internet connection';
    } else if (_isSyncing) {
      label = _pendingCount > 0
          ? 'Back online • Syncing $_pendingCount...'
          : 'Back online • Syncing...';
    } else if (_justSynced) {
      label = 'Back online • Changes synced';
    } else {
      label = 'Back online';
    }

    return IgnorePointer(
      ignoring: !_isVisible,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: _isVisible
            ? AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: _isVisible ? 1.0 : 0.0,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      margin: widget.margin,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: borderColor, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: flutter_material.Material(
                        type: flutter_material.MaterialType.transparency,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isOfflineState
                                  ? Icons.wifi_off_rounded
                                  : (_isSyncing
                                      ? Icons.sync_rounded
                                      : Icons.wifi_rounded),
                              size: 16,
                              color: isOfflineState
                                  ? Colors.amber[300]
                                  : Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (isOfflineState) ...[
                              const SizedBox(width: 10),
                              InkWell(
                                onTap: _isChecking
                                    ? null
                                    : () => _networkService?.checkConnectivity(),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: _isChecking
                                      ? const SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.8,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          'Retry',
                                          style: GoogleFonts.inter(
                                            color: Colors.amber[200],
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}
