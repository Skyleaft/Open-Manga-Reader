import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/di/injection.dart';
import '../../../core/services/network_status_service.dart';
import '../../../core/storage/hive_storage.dart';
import '../../manga_detail/models/manga_detail.dart';
import '../../manga_detail/services/manga_detail_service.dart';
import '../models/library_manga.dart';
import '../services/library_service.dart';
import '../../history/services/progression_service.dart';

enum LibrarySortOption {
  lastUpdated,
  alphabetical,
  progress,
  dateAdded,
}

class LibraryController extends ChangeNotifier {
  final LibraryService _libraryService;
  final MangaDetailService _detailService;
  final ProgressionService _progressionService;
  final NetworkStatusService? _networkService;
  StreamSubscription<bool>? _networkSub;
  bool _disposed = false;
  bool _isActive = true;
  bool _needsOnlineSync = false;

  List<LibraryManga> _libraryMangas = [];
  Map<String, MangaDetail> _cachedDetails = {};
  Set<String> _downloadedMangaIds = {};
  List<LibraryManga> _filteredMangasCache = const [];
  Map<String, int> _statusCountsCache = const {
    'All': 0,
    'Reading': 0,
    'Completed': 0,
    'OnHold': 0,
    'Dropped': 0,
    'PlanToRead': 0,
  };

  bool _isLoading = true;
  String _selectedStatus = 'All';
  String _searchQuery = '';
  bool _showFavoritesOnly = false;
  bool _showDownloadedOnly = false;
  bool _isGridView = false;
  LibrarySortOption _sortOption = LibrarySortOption.lastUpdated;

  List<LibraryManga> get libraryMangas => _libraryMangas;
  Map<String, MangaDetail> get cachedDetails => _cachedDetails;
  bool get isLoading => _isLoading;
  String get selectedStatus => _selectedStatus;
  String get searchQuery => _searchQuery;
  bool get showFavoritesOnly => _showFavoritesOnly;
  bool get showDownloadedOnly => _showDownloadedOnly;
  bool get isGridView => _isGridView;
  LibrarySortOption get sortOption => _sortOption;

  Map<String, int> get statusCounts => _statusCountsCache;
  List<LibraryManga> get filteredMangas => _filteredMangasCache;

  LibraryController({
    LibraryService? libraryService,
    MangaDetailService? detailService,
    ProgressionService? progressionService,
    NetworkStatusService? networkStatusService,
  })  : _libraryService = libraryService ?? getIt<LibraryService>(),
        _detailService = detailService ?? getIt<MangaDetailService>(),
        _progressionService = progressionService ?? getIt<ProgressionService>(),
        _networkService = networkStatusService ??
            (getIt.isRegistered<NetworkStatusService>()
                ? getIt<NetworkStatusService>()
                : null) {
    _progressionService.addListener(_onProgressionChanged);
    _networkSub = _networkService?.onStatusChange.listen(_onNetworkStatusChanged);
  }

  void setActive(bool active) {
    if (_isActive == active) return;
    _isActive = active;
    final isOnline = _networkService == null || _networkService.isOnline;
    if (active && isOnline && _needsOnlineSync) {
      _needsOnlineSync = false;
      refresh();
    }
  }

  void _onNetworkStatusChanged(bool isOnline) {
    if (_disposed || !isOnline) return;
    if (!_isActive) {
      _needsOnlineSync = true;
      return;
    }
    _needsOnlineSync = false;
    refresh();
  }

  void _onProgressionChanged() {
    if (!_disposed) {
      loadLibrary(forceSync: false);
    }
  }

  Set<String> _computeDownloadedMangaIds() {
    final ids = <String>{};
    try {
      final box = HiveStorage.downloadsBox;
      for (final key in box.keys) {
        final str = key.toString();
        final sepIdx = str.indexOf('_');
        if (sepIdx > 0) {
          ids.add(str.substring(0, sepIdx));
        }
      }
    } catch (_) {}
    return ids;
  }

  void _recomputeDerivedState({bool recomputeCounts = false}) {
    if (recomputeCounts) {
      final counts = <String, int>{
        'All': _libraryMangas.length,
        'Reading': 0,
        'Completed': 0,
        'OnHold': 0,
        'Dropped': 0,
        'PlanToRead': 0,
      };
      for (final m in _libraryMangas) {
        final key = m.status;
        if (counts.containsKey(key)) {
          counts[key] = (counts[key] ?? 0) + 1;
        }
      }
      _statusCountsCache = counts;
    }

    final selectedLower = _selectedStatus.toLowerCase();
    final queryLower = _searchQuery.toLowerCase();
    final hasQuery = queryLower.isNotEmpty;

    final list = _libraryMangas.where((m) {
      final matchesStatus =
          _selectedStatus == 'All' || m.status.toLowerCase() == selectedLower;
      if (!matchesStatus) return false;
      if (_showFavoritesOnly && !m.isFavorite) return false;
      if (_showDownloadedOnly && !_downloadedMangaIds.contains(m.id)) {
        return false;
      }
      if (hasQuery &&
          !m.title.toLowerCase().contains(queryLower) &&
          !m.author.toLowerCase().contains(queryLower)) {
        return false;
      }
      return true;
    }).toList();

    switch (_sortOption) {
      case LibrarySortOption.lastUpdated:
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        break;
      case LibrarySortOption.alphabetical:
        list.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
      case LibrarySortOption.progress:
        list.sort((a, b) => b.currentChapter.compareTo(a.currentChapter));
        break;
      case LibrarySortOption.dateAdded:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
        break;
    }

    _filteredMangasCache = list;
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void setSelectedStatus(String status) {
    if (_selectedStatus == status) return;
    _selectedStatus = status;
    _recomputeDerivedState();
    _safeNotifyListeners();
  }

  void setSearchQuery(String query) {
    final trimmed = query.trim();
    if (_searchQuery == trimmed) return;
    _searchQuery = trimmed;
    _recomputeDerivedState();
    _safeNotifyListeners();
  }

  void toggleFavoritesOnly() {
    _showFavoritesOnly = !_showFavoritesOnly;
    _recomputeDerivedState();
    _safeNotifyListeners();
  }

  void toggleDownloadedOnly() {
    _showDownloadedOnly = !_showDownloadedOnly;
    if (_showDownloadedOnly) {
      _downloadedMangaIds = _computeDownloadedMangaIds();
    }
    _recomputeDerivedState();
    _safeNotifyListeners();
  }

  void toggleViewMode() {
    _isGridView = !_isGridView;
    _safeNotifyListeners();
  }

  void setSortOption(LibrarySortOption sort) {
    if (_sortOption == sort) return;
    _sortOption = sort;
    _recomputeDerivedState();
    _safeNotifyListeners();
  }

  Future<void> updateMangaStatus(String mangaId, String newStatus) async {
    await _libraryService.updateStatus(mangaId, newStatus);
    final index = _libraryMangas.indexWhere((m) => m.id == mangaId);
    if (index >= 0) {
      _libraryMangas[index] = _libraryMangas[index].copyWith(status: newStatus);
      _recomputeDerivedState(recomputeCounts: true);
      _safeNotifyListeners();
    }
  }

  Future<void> toggleMangaFavorite(String mangaId) async {
    await _libraryService.toggleFavorite(mangaId);
    final index = _libraryMangas.indexWhere((m) => m.id == mangaId);
    if (index >= 0) {
      _libraryMangas[index] = _libraryMangas[index].copyWith(
        isFavorite: !_libraryMangas[index].isFavorite,
      );
      _recomputeDerivedState();
      _safeNotifyListeners();
    }
  }

  Future<void> removeManga(String mangaId) async {
    await _libraryService.removeFromLibrary(mangaId);
    _libraryMangas.removeWhere((m) => m.id == mangaId);
    _cachedDetails.remove(mangaId);
    _recomputeDerivedState(recomputeCounts: true);
    _safeNotifyListeners();
  }

  Future<void> loadLibrary({bool forceSync = false}) async {
    try {
      final list =
          await _libraryService.getAllLibraryMangas(forceSync: forceSync);
      final downloadedIds = _computeDownloadedMangaIds();
      final detailEntries = await Future.wait(
        list.map((manga) async {
          final detail = await _detailService.getDetail(manga.id);
          return detail != null ? MapEntry(manga.id, detail) : null;
        }),
      );
      final details = <String, MangaDetail>{};
      for (final entry in detailEntries) {
        if (entry != null) {
          details[entry.key] = entry.value;
        }
      }
      _libraryMangas = list;
      _cachedDetails = details;
      _downloadedMangaIds = downloadedIds;
      _recomputeDerivedState(recomputeCounts: true);
    } catch (_) {
    } finally {
      _isLoading = false;
      _safeNotifyListeners();
    }
  }

  Future<void> refresh() async {
    await _libraryService.refreshFromApi();
    await loadLibrary();
  }

  @override
  void dispose() {
    _disposed = true;
    _networkSub?.cancel();
    _progressionService.removeListener(_onProgressionChanged);
    super.dispose();
  }
}
