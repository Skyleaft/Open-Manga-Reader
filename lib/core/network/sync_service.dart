import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../di/injection.dart';
import '../services/network_status_service.dart';
import '../storage/hive_storage.dart';
import 'manga_api_service.dart';

class SyncAction {
  final String id;
  final String type;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  SyncAction({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'type': type,
      'payload': payload,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory SyncAction.fromMap(Map<String, dynamic> map) {
    return SyncAction(
      id: map['id'] as String,
      type: map['type'] as String,
      payload: Map<String, dynamic>.from(map['payload'] as Map),
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  String toJson() => jsonEncode(toMap());
}

class SyncService {
  static const Uuid _uuid = Uuid();

  final Box<dynamic>? _customBox;
  final MangaApiService? _customApiService;
  final NetworkStatusService? _customNetworkService;

  bool _isSyncing = false;
  bool _disposed = false;

  final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> isSyncingNotifier = ValueNotifier<bool>(false);
  final StreamController<int> _syncCompletedController =
      StreamController<int>.broadcast();

  Stream<int> get onSyncCompleted => _syncCompletedController.stream;
  int get pendingCount => pendingCountNotifier.value;
  bool get isSyncing => isSyncingNotifier.value;

  SyncService({
    Box<dynamic>? syncBox,
    MangaApiService? apiService,
    NetworkStatusService? networkStatusService,
  })  : _customBox = syncBox,
        _customApiService = apiService,
        _customNetworkService = networkStatusService {
    _refreshPendingCount();
  }

  Box<dynamic>? get _box {
    if (_customBox != null) return _customBox;
    try {
      return HiveStorage.syncQueueBox;
    } catch (_) {
      return null;
    }
  }

  NetworkStatusService? get _networkService {
    if (_customNetworkService != null) return _customNetworkService;
    try {
      if (getIt.isRegistered<NetworkStatusService>()) {
        return getIt<NetworkStatusService>();
      }
    } catch (_) {}
    return null;
  }

  MangaApiService? get _apiService {
    if (_customApiService != null) return _customApiService;
    try {
      if (getIt.isRegistered<MangaApiService>()) {
        return getIt<MangaApiService>();
      }
    } catch (_) {}
    return null;
  }

  void _refreshPendingCount() {
    if (_disposed) return;
    final box = _box;
    pendingCountNotifier.value = box?.length ?? 0;
  }

  Future<void> enqueueAction(String type, Map<String, dynamic> payload) async {
    final box = _box;
    if (box == null) return;

    final action = SyncAction(
      id: '${DateTime.now().microsecondsSinceEpoch}_${_uuid.v4()}',
      type: type,
      payload: payload,
      createdAt: DateTime.now(),
    );

    await box.put(action.id, action.toJson());
    _refreshPendingCount();
  }

  String? _extractMangaKey(SyncAction action) {
    final localId = action.payload['localMangaId']?.toString();
    if (localId != null && localId.isNotEmpty) return localId;
    final mangaId = action.payload['mangaId']?.toString();
    if (mangaId != null && mangaId.isNotEmpty) return mangaId;
    final id = action.payload['id']?.toString();
    if (id != null && id.isNotEmpty) return id;
    return null;
  }

  /// Returns a set of manga IDs that currently have pending offline actions of [type].
  Set<String> getPendingMangaIdsForType(String type) {
    final ids = <String>{};
    try {
      final box = _box;
      if (box == null) return ids;
      for (final value in box.values) {
        if (value is String) {
          try {
            final map = jsonDecode(value) as Map<String, dynamic>;
            if (map['type'] == type) {
              final payload = map['payload'] as Map<String, dynamic>?;
              final localMangaId = payload?['localMangaId']?.toString();
              final mangaId = payload?['mangaId']?.toString();
              final id = payload?['id']?.toString();
              if (localMangaId != null && localMangaId.isNotEmpty) {
                ids.add(localMangaId);
              }
              if (mangaId != null && mangaId.isNotEmpty) {
                ids.add(mangaId);
              }
              if (id != null && id.isNotEmpty) {
                ids.add(id);
              }
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
    return ids;
  }

  bool _isTransientNetworkError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return true;
      }
      final status = error.response?.statusCode;
      if (status != null && (status >= 500 || status == 408 || status == 429)) {
        return true;
      }
      return false;
    }
    return true;
  }

  bool _isPermanentClientError(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status != null &&
          status >= 400 &&
          status < 500 &&
          status != 401 &&
          status != 408 &&
          status != 429) {
        return true;
      }
    }
    return false;
  }

  Future<void> syncPendingActions() async {
    if (_isSyncing || _disposed) return;

    final networkService = _networkService;
    if (networkService != null && !networkService.isOnline) {
      return;
    }

    final box = _box;
    if (box == null || box.isEmpty) {
      _refreshPendingCount();
      return;
    }

    final apiService = _apiService;
    if (apiService == null) return;

    _isSyncing = true;
    if (!_disposed) {
      isSyncingNotifier.value = true;
    }

    int syncedCount = 0;

    try {
      final rawEntries = box.toMap().entries.toList();
      final parsedEntries = <({dynamic key, SyncAction action})>[];

      for (final entry in rawEntries) {
        try {
          final action = SyncAction.fromMap(jsonDecode(entry.value as String));
          parsedEntries.add((key: entry.key, action: action));
        } catch (_) {
          // Corrupted entry, remove it
          await box.delete(entry.key);
        }
      }

      // Replay in chronological order
      parsedEntries.sort((a, b) => a.action.createdAt.compareTo(b.action.createdAt));

      // Coalesce progression_update and library_add/library_remove per mangaId
      final Map<String, dynamic> newestProgressionKey = {};
      final Map<String, dynamic> newestLibraryKey = {};
      final Set<dynamic> obsoleteKeys = {};

      for (final item in parsedEntries) {
        final mangaKey = _extractMangaKey(item.action);
        if (mangaKey == null) continue;

        if (item.action.type == 'progression_update') {
          if (newestProgressionKey.containsKey(mangaKey)) {
            obsoleteKeys.add(newestProgressionKey[mangaKey]);
          }
          newestProgressionKey[mangaKey] = item.key;
        } else if (item.action.type == 'library_add' ||
            item.action.type == 'library_remove') {
          if (newestLibraryKey.containsKey(mangaKey)) {
            obsoleteKeys.add(newestLibraryKey[mangaKey]);
          }
          newestLibraryKey[mangaKey] = item.key;
        }
      }

      for (final oldKey in obsoleteKeys) {
        await box.delete(oldKey);
      }
      _refreshPendingCount();

      for (final item in parsedEntries) {
        if (obsoleteKeys.contains(item.key)) continue;

        if (networkService != null && !networkService.isOnline) {
          break;
        }

        final action = item.action;
        bool shouldDelete = false;

        try {
          switch (action.type) {
            case 'library_add':
              await apiService.addToUserLibrary(
                Map<String, dynamic>.from(action.payload),
              );
              shouldDelete = true;
              syncedCount++;
              break;
            case 'library_remove':
              await apiService.removeFromUserLibrary(action.payload['mangaId']);
              shouldDelete = true;
              syncedCount++;
              break;
            case 'progression_update':
              await apiService.updateUserProgression(
                Map<String, dynamic>.from(action.payload),
              );
              shouldDelete = true;
              syncedCount++;
              break;
            default:
              shouldDelete = true;
          }
        } catch (e) {
          if (_isPermanentClientError(e)) {
            // Unrecoverable 4xx error (e.g. deleted resource); drop to unblock queue
            shouldDelete = true;
          } else if (_isTransientNetworkError(e)) {
            // Connection dropped or server unavailable; abort remaining batch cleanly
            break;
          }
        }

        if (shouldDelete) {
          await box.delete(item.key);
          _refreshPendingCount();
        }
      }

      if (syncedCount > 0 && !_disposed) {
        _syncCompletedController.add(syncedCount);
      }
    } finally {
      _isSyncing = false;
      if (!_disposed) {
        isSyncingNotifier.value = false;
      }
      _refreshPendingCount();
    }
  }

  void dispose() {
    _disposed = true;
    _syncCompletedController.close();
    pendingCountNotifier.dispose();
    isSyncingNotifier.dispose();
  }
}
