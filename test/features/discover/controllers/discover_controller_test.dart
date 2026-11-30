import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_manga_reader/core/models/manga_summary.dart';
import 'package:my_manga_reader/core/models/paged_response.dart';
import 'package:my_manga_reader/core/network/manga_api_service.dart';
import 'package:my_manga_reader/core/services/network_status_service.dart';
import 'package:my_manga_reader/features/discover/controllers/discover_controller.dart';
import 'package:my_manga_reader/features/discover/models/query_paged_manga_request.dart';

class MockConnectivity implements Connectivity {
  List<ConnectivityResult> results = [ConnectivityResult.wifi];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => results;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeDiscoverApiService implements MangaApiService {
  int queryCalls = 0;

  @override
  Future<PagedResponse<MangaSummary>> queryPagedManga(
    QueryPagedMangaRequest request, {
    CancelToken? cancelToken,
  }) async {
    queryCalls++;
    return PagedResponse<MangaSummary>(
      items: [
        MangaSummary(
          id: 'm-$queryCalls',
          malId: queryCalls,
          title: 'Manga $queryCalls',
          author: 'Author',
          type: 'Manga',
          popularity: 1,
          members: 10,
          createdAt: DateTime(2025),
          updatedAt: DateTime(2025),
          totalView: 100,
        ),
      ],
      page: request.page,
      pageSize: request.pageSize,
      totalCount: 10,
      totalPages: 2,
      hasPreviousPage: false,
      hasNextPage: true,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('DiscoverController Online/Offline Tests', () {
    test('preserves loaded items on offline refresh and auto-retries when back online', () async {
      final mockConn = MockConnectivity();
      final network = NetworkStatusService(
        connectivity: mockConn,
        reachabilityProbe: () async => true,
      );
      final api = FakeDiscoverApiService();
      final controller = DiscoverController(
        apiService: api,
        networkStatusService: network,
      );

      // 1. Load while online
      await controller.fetchData(refresh: true);
      expect(controller.items.length, 1);
      expect(controller.errorMessage, isNull);

      // 2. Go offline and attempt refresh: items must be preserved
      mockConn.results = [ConnectivityResult.none];
      network.reportNetworkError();
      await controller.fetchData(refresh: true);

      expect(controller.items.length, 1);
      expect(controller.errorMessage, isNotNull);
      expect(controller.isOffline, isTrue);

      // 3. Restore online: controller auto-retries and clears errorMessage
      mockConn.results = [ConnectivityResult.wifi];
      network.reportNetworkSuccess();
      await Future.delayed(const Duration(milliseconds: 30));

      expect(api.queryCalls, greaterThanOrEqualTo(2));
      expect(controller.errorMessage, isNull);

      // 4. While inactive, reconnect defers retry until setActive(true)
      controller.setActive(false);
      mockConn.results = [ConnectivityResult.none];
      network.reportNetworkError();
      await controller.fetchData(refresh: true);
      final callsBeforeReconnect = api.queryCalls;

      mockConn.results = [ConnectivityResult.wifi];
      network.reportNetworkSuccess();
      await Future.delayed(const Duration(milliseconds: 20));
      expect(api.queryCalls, callsBeforeReconnect);

      controller.setActive(true);
      await Future.delayed(const Duration(milliseconds: 20));
      expect(api.queryCalls, greaterThan(callsBeforeReconnect));

      controller.dispose();
      network.dispose();
    });
  });
}
