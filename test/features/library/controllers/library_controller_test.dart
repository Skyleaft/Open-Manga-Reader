import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_manga_reader/core/services/network_status_service.dart';
import 'package:my_manga_reader/features/history/services/progression_service.dart';
import 'package:my_manga_reader/features/library/controllers/library_controller.dart';
import 'package:my_manga_reader/features/library/models/library_manga.dart';
import 'package:my_manga_reader/features/library/services/library_service.dart';
import 'package:my_manga_reader/features/manga_detail/models/manga_detail.dart';
import 'package:my_manga_reader/features/manga_detail/services/manga_detail_service.dart';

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

class FakeLibraryService implements LibraryService {
  List<LibraryManga> items = [];
  int refreshCalls = 0;

  @override
  Future<List<LibraryManga>> getAllLibraryMangas({bool forceSync = false}) async {
    return List<LibraryManga>.from(items);
  }

  @override
  Future<void> refreshFromApi() async {
    refreshCalls++;
  }

  @override
  Future<void> updateStatus(String mangaId, String newStatus) async {}

  @override
  Future<void> toggleFavorite(String mangaId) async {}

  @override
  Future<void> removeFromLibrary(String mangaId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeMangaDetailService implements MangaDetailService {
  @override
  Future<MangaDetail?> getDetail(String mangaId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProgressionService extends ProgressionService {}

void main() {
  group('LibraryController Tests', () {
    test('memoizes statusCounts and filteredMangas across filters and mutations', () async {
      final libService = FakeLibraryService()
        ..items = [
          LibraryManga(
            id: 'm1',
            title: 'Beta Manga',
            author: 'Alice',
            imageUrl: '',
            type: 'Manga',
            status: 'Reading',
            isFavorite: true,
            currentChapter: 10,
            currentPage: 5,
            totalPages: 20,
            isCompleted: false,
            addedAt: DateTime(2025, 1, 2),
            updatedAt: DateTime(2025, 1, 2),
          ),
          LibraryManga(
            id: 'm2',
            title: 'Alpha Manga',
            author: 'Bob',
            imageUrl: '',
            type: 'Manhwa',
            status: 'Completed',
            isFavorite: false,
            currentChapter: 50,
            currentPage: 20,
            totalPages: 20,
            isCompleted: true,
            addedAt: DateTime(2025, 1, 1),
            updatedAt: DateTime(2025, 1, 3),
          ),
        ];

      final controller = LibraryController(
        libraryService: libService,
        detailService: FakeMangaDetailService(),
        progressionService: FakeProgressionService(),
      );

      await controller.loadLibrary();

      expect(controller.statusCounts['All'], 2);
      expect(controller.statusCounts['Reading'], 1);
      expect(controller.statusCounts['Completed'], 1);
      expect(controller.filteredMangas.map((e) => e.id).toList(), ['m2', 'm1']);

      controller.setSortOption(LibrarySortOption.alphabetical);
      expect(controller.filteredMangas.map((e) => e.id).toList(), ['m2', 'm1']);

      controller.setSelectedStatus('Reading');
      expect(controller.filteredMangas.map((e) => e.id).toList(), ['m1']);

      controller.setSelectedStatus('All');
      controller.setSearchQuery('alice');
      expect(controller.filteredMangas.map((e) => e.id).toList(), ['m1']);

      controller.setSearchQuery('');
      await controller.updateMangaStatus('m1', 'Completed');
      expect(controller.statusCounts['Reading'], 0);
      expect(controller.statusCounts['Completed'], 2);

      controller.dispose();
    });

    test('defers reconnect refresh while tab is inactive and refreshes when activated', () async {
      final network = NetworkStatusService(
        connectivity: MockConnectivity(),
        reachabilityProbe: () async => true,
      );
      final libService = FakeLibraryService();

      final controller = LibraryController(
        libraryService: libService,
        detailService: FakeMangaDetailService(),
        progressionService: FakeProgressionService(),
        networkStatusService: network,
      );

      controller.setActive(false);
      network.reportNetworkError();
      network.reportNetworkSuccess();
      await Future.delayed(const Duration(milliseconds: 20));

      expect(libService.refreshCalls, 0);

      controller.setActive(true);
      await Future.delayed(const Duration(milliseconds: 20));

      expect(libService.refreshCalls, 1);

      controller.dispose();
      network.dispose();
    });
  });
}
