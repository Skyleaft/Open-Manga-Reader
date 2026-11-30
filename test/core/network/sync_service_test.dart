import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:my_manga_reader/core/network/manga_api_service.dart';
import 'package:my_manga_reader/core/network/sync_service.dart';
import 'package:my_manga_reader/core/services/network_status_service.dart';

class FakeHiveBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _data = {};

  @override
  bool get isEmpty => _data.isEmpty;

  @override
  int get length => _data.length;

  @override
  Iterable<dynamic> get values => _data.values;

  @override
  Map<dynamic, dynamic> toMap() => Map<dynamic, dynamic>.from(_data);

  @override
  Future<void> put(dynamic key, dynamic value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(dynamic key) async {
    _data.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockConnectivity implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      const [ConnectivityResult.wifi];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSyncApiService implements MangaApiService {
  final List<String> callLog = [];
  DioException? errorToThrowOnAdd;
  DioException? errorToThrowOnProgress;

  @override
  Future<Map<String, dynamic>> addToUserLibrary(
    Map<String, dynamic> data,
  ) async {
    if (errorToThrowOnAdd != null) throw errorToThrowOnAdd!;
    callLog.add('add:${data['mangaId']}:${data['status']}');
    return {};
  }

  @override
  Future<void> removeFromUserLibrary(String libraryIdOrMangaId) async {
    callLog.add('remove:$libraryIdOrMangaId');
  }

  @override
  Future<Map<String, dynamic>> updateUserProgression(
    Map<String, dynamic> data, {
    CancelToken? cancelToken,
  }) async {
    if (errorToThrowOnProgress != null) throw errorToThrowOnProgress!;
    callLog.add('progress:${data['mangaId']}:${data['chapterNumber']}');
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SyncService Tests', () {
    late FakeHiveBox box;
    late FakeSyncApiService apiService;
    late NetworkStatusService networkService;

    setUp(() {
      box = FakeHiveBox();
      apiService = FakeSyncApiService();
      networkService = NetworkStatusService(
        connectivity: MockConnectivity(),
        reachabilityProbe: () async => true,
      );
    });

    tearDown(() {
      networkService.dispose();
    });

    test('concurrent enqueueAction calls do not collide and update pendingCount', () async {
      final sync = SyncService(
        syncBox: box,
        apiService: apiService,
        networkStatusService: networkService,
      );

      await Future.wait([
        sync.enqueueAction('library_add', {'mangaId': 'm1', 'status': 'Reading'}),
        sync.enqueueAction('library_add', {'mangaId': 'm2', 'status': 'Completed'}),
        sync.enqueueAction('progression_update', {'mangaId': 'm1', 'chapterNumber': 1}),
      ]);

      expect(box.length, 3);
      expect(sync.pendingCount, 3);
      sync.dispose();
    });

    test('coalesces progression and library mutations per mangaId in chronological order', () async {
      final sync = SyncService(
        syncBox: box,
        apiService: apiService,
        networkStatusService: networkService,
      );

      await sync.enqueueAction('library_add', {'mangaId': 'm1', 'status': 'Reading'});
      await Future.delayed(const Duration(milliseconds: 2));
      await sync.enqueueAction('library_remove', {'mangaId': 'lib-1', 'localMangaId': 'm1'});
      await Future.delayed(const Duration(milliseconds: 2));
      await sync.enqueueAction('progression_update', {'mangaId': 'm1', 'chapterNumber': 1});
      await Future.delayed(const Duration(milliseconds: 2));
      await sync.enqueueAction('progression_update', {'mangaId': 'm1', 'chapterNumber': 5});

      int? syncedBatch;
      sync.onSyncCompleted.listen((count) => syncedBatch = count);

      await sync.syncPendingActions();
      await Future.delayed(const Duration(milliseconds: 10));

      expect(apiService.callLog, ['remove:lib-1', 'progress:m1:5']);
      expect(box.isEmpty, isTrue);
      expect(sync.pendingCount, 0);
      expect(syncedBatch, 2);

      sync.dispose();
    });

    test('transient network error aborts batch and preserves remaining items', () async {
      final sync = SyncService(
        syncBox: box,
        apiService: apiService,
        networkStatusService: networkService,
      );

      apiService.errorToThrowOnAdd = DioException(
        requestOptions: RequestOptions(path: '/api/v1/user-library'),
        type: DioExceptionType.connectionError,
      );

      await sync.enqueueAction('library_add', {'mangaId': 'm1', 'status': 'Reading'});
      await sync.enqueueAction('progression_update', {'mangaId': 'm2', 'chapterNumber': 3});

      await sync.syncPendingActions();

      // Should abort on first network error and keep both queued
      expect(apiService.callLog, isEmpty);
      expect(sync.pendingCount, 2);

      sync.dispose();
    });

    test('permanent 404 client error drops invalid entry and continues queue', () async {
      final sync = SyncService(
        syncBox: box,
        apiService: apiService,
        networkStatusService: networkService,
      );

      apiService.errorToThrowOnAdd = DioException(
        requestOptions: RequestOptions(path: '/api/v1/user-library'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/user-library'),
          statusCode: 404,
        ),
      );

      await sync.enqueueAction('library_add', {'mangaId': 'deleted-id', 'status': 'Reading'});
      await sync.enqueueAction('progression_update', {'mangaId': 'm2', 'chapterNumber': 7});

      await sync.syncPendingActions();

      expect(apiService.callLog, ['progress:m2:7']);
      expect(sync.pendingCount, 0);

      sync.dispose();
    });
  });
}
