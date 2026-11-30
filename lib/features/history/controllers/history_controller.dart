import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/di/injection.dart';
import '../../../core/network/manga_api_service.dart';
import '../../../core/services/network_status_service.dart';
import '../../manga_detail/models/manga_detail.dart';
import '../../manga_detail/services/manga_detail_service.dart';
import '../models/progression.dart';
import '../services/progression_service.dart';

class HistoryController extends ChangeNotifier {
  final ProgressionService _progressionService;
  final MangaApiService _apiService;
  final MangaDetailService _detailService;
  final NetworkStatusService? _networkService;
  StreamSubscription<bool>? _networkSub;

  bool _disposed = false;

  List<MangaProgression> _progressions = [];
  Map<String, MangaDetail> _mangaDetailsMap = {};
  bool _isLoading = true;
  String _selectedFilter = 'All';
  String _searchQuery = '';

  List<MangaProgression> get progressions => _progressions;
  Map<String, MangaDetail> get mangaDetailsMap => _mangaDetailsMap;
  bool get isLoading => _isLoading;
  String get selectedFilter => _selectedFilter;
  String get searchQuery => _searchQuery;

  HistoryController({
    ProgressionService? progressionService,
    MangaApiService? apiService,
    MangaDetailService? detailService,
    NetworkStatusService? networkStatusService,
  })  : _progressionService = progressionService ?? getIt<ProgressionService>(),
        _apiService = apiService ?? getIt<MangaApiService>(),
        _detailService = detailService ?? getIt<MangaDetailService>(),
        _networkService = networkStatusService ??
            (getIt.isRegistered<NetworkStatusService>()
                ? getIt<NetworkStatusService>()
                : null) {
    _progressionService.addListener(_onProgressionServiceChanged);
    _networkSub = _networkService?.onStatusChange.listen(_onNetworkStatusChanged);
  }

  bool get _isOffline => _networkService != null && !_networkService.isOnline;

  void _onNetworkStatusChanged(bool isOnline) {
    if (!_disposed && isOnline) {
      loadHistory(forceSync: true);
    }
  }

  void _onProgressionServiceChanged() {
    if (!_disposed) {
      _reloadHistoryFromLocalCache();
    }
  }

  Future<void> _reloadHistoryFromLocalCache() async {
    try {
      final list = await _progressionService.getAllProgressions(forceSync: false);
      list.sort((a, b) => b.lastRead.compareTo(a.lastRead));
      _progressions = list;
      await _hydrateMangaDetails(list);
    } catch (e) {
      debugPrint('Error reloading history on progression change: $e');
    }
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _networkSub?.cancel();
    _progressionService.removeListener(_onProgressionServiceChanged);
    super.dispose();
  }

  void setSelectedFilter(String filter) {
    _selectedFilter = filter;
    _safeNotifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    _safeNotifyListeners();
  }

  bool _matchesFilter(MangaProgression progression, String filter) {
    if (filter == 'Completed') {
      return progression.isCompleted;
    } else if (filter == 'In Progress') {
      return !progression.isCompleted;
    }

    final localDateTime = progression.lastRead.toLocal();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    if (filter == 'Today') {
      return localDateTime.isAfter(todayStart) ||
          localDateTime.isAtSameMomentAs(todayStart);
    } else if (filter == 'This Week') {
      final weekday = now.weekday;
      final weekStart = todayStart.subtract(Duration(days: weekday - 1));
      return localDateTime.isAfter(weekStart) ||
          localDateTime.isAtSameMomentAs(weekStart);
    } else if (filter == 'This Month') {
      final monthStart = DateTime(now.year, now.month, 1);
      return localDateTime.isAfter(monthStart) ||
          localDateTime.isAtSameMomentAs(monthStart);
    }
    return true;
  }

  List<MangaProgression> get filteredProgressions {
    return _progressions.where((progression) {
      final matchesStatusOrTime = _matchesFilter(progression, _selectedFilter);
      if (!matchesStatusOrTime) return false;

      if (_searchQuery.isNotEmpty) {
        final detail = _mangaDetailsMap[progression.mangaId];
        final title = (progression.manga?.title ?? detail?.title ?? '')
            .toLowerCase();
        final query = _searchQuery.toLowerCase();
        return title.contains(query);
      }

      return true;
    }).toList();
  }

  Future<void> loadHistory({bool forceSync = false}) async {
    _isLoading = true;
    _safeNotifyListeners();

    try {
      if (forceSync) {
        await _progressionService.refreshFromApi();
      }
      final list = await _progressionService.getAllProgressions(forceSync: forceSync);
      list.sort((a, b) => b.lastRead.compareTo(a.lastRead));
      _progressions = list;

      await _hydrateMangaDetails(list);
    } catch (e) {
      debugPrint('Error loading history: $e');
    } finally {
      _isLoading = false;
      _safeNotifyListeners();
    }
  }

  Future<void> refresh() async {
    await loadHistory(forceSync: true);
  }

  Future<void> _hydrateMangaDetails(List<MangaProgression> list) async {
    final detailsMap = <String, MangaDetail>{};
    final staleCachedIds = <String>[];
    final missingIds = <String>[];

    for (final progression in list) {
      if (progression.manga != null) {
        detailsMap[progression.mangaId] =
            MangaDetail.fromMangaSummary(progression.manga!);
        continue;
      }

      try {
        final cached = await _detailService.getDetail(progression.mangaId);
        if (cached != null) {
          detailsMap[progression.mangaId] = cached;
          if (!_isOffline &&
              await _detailService.isCacheStale(progression.mangaId)) {
            staleCachedIds.add(progression.mangaId);
          }
        } else if (!_isOffline) {
          missingIds.add(progression.mangaId);
        }
      } catch (_) {}
    }

    _mangaDetailsMap = detailsMap;
    _safeNotifyListeners();

    final idsToFetch = [...missingIds, ...staleCachedIds];
    if (idsToFetch.isEmpty || _isOffline || _disposed) return;

    const batchSize = 3;
    for (int i = 0; i < idsToFetch.length; i += batchSize) {
      if (_disposed || _isOffline) break;
      final batch = idsToFetch.skip(i).take(batchSize);
      await Future.wait(
        batch.map((mangaId) async {
          try {
            final data = await _apiService.getMangaDetail(mangaId);
            final fresh = MangaDetail.fromMap(data);
            await _detailService.saveDetail(fresh);
            _mangaDetailsMap[mangaId] = fresh;
          } catch (_) {}
        }),
      );
      _safeNotifyListeners();
    }
  }

  Future<void> deleteProgression(String mangaId) async {
    await _progressionService.deleteProgression(mangaId);
    _progressions.removeWhere((p) => p.mangaId == mangaId);
    _mangaDetailsMap.remove(mangaId);
    _safeNotifyListeners();
  }

  Future<void> clearAllHistory() async {
    await _progressionService.clearAllProgressions();
    _progressions.clear();
    _mangaDetailsMap.clear();
    _safeNotifyListeners();
  }
}

