import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import '../../../core/di/injection.dart';
import '../../../core/models/manga_summary.dart';
import '../../../core/network/manga_api_service.dart';
import '../../../core/services/network_status_service.dart';
import '../../../core/storage/hive_storage.dart';
import '../../history/models/progression.dart';
import '../../history/services/progression_service.dart';
import '../../manga_detail/models/manga_detail.dart';
import '../../manga_detail/services/manga_detail_service.dart';
import '../models/trending_tab.dart';

class HomeController extends ChangeNotifier {
  final MangaApiService _apiService;
  final ProgressionService _progressionService;
  final MangaDetailService _detailService;
  final NetworkStatusService? _networkService;
  final Box<dynamic>? _customFeedBox;

  bool _disposed = false;
  bool _cacheHydrated = false;
  bool _needsOnlineRefresh = false;
  bool _isActive = true;
  StreamSubscription<bool>? _networkSub;

  final Map<int, List<MangaSummary>> _trendingByTab = {};
  final Map<int, bool> _trendingLoadingByTab = {};

  List<MangaSummary> _latestUpdates = [];
  List<MangaSummary> _recommendedManga = [];
  List<MangaSummary> _topManga = [];

  List<MangaProgression> _recentProgressions = [];
  Map<String, MangaDetail> _historyDetailsMap = {};
  bool _isLoadingHistory = true;

  bool _isLoadingLatest = true;
  bool _isLoadingRecommended = true;
  bool _isLoadingTop = true;

  Map<int, List<MangaSummary>> get trendingByTab => _trendingByTab;
  Map<int, bool> get trendingLoadingByTab => _trendingLoadingByTab;
  List<MangaSummary> get latestUpdates => _latestUpdates;
  List<MangaSummary> get recommendedManga => _recommendedManga;
  List<MangaSummary> get topManga => _topManga;
  List<MangaProgression> get recentProgressions => _recentProgressions;
  Map<String, MangaDetail> get historyDetailsMap => _historyDetailsMap;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isLoadingLatest => _isLoadingLatest;
  bool get isLoadingRecommended => _isLoadingRecommended;
  bool get isLoadingTop => _isLoadingTop;

  List<MangaSummary> get heroManga {
    final trending = _trendingByTab[0];
    if (trending != null && trending.isNotEmpty) {
      return trending.take(5).toList();
    }
    if (_topManga.isNotEmpty) {
      return _topManga.take(5).toList();
    }
    return [];
  }

  bool get isLoadingHero =>
      (_trendingLoadingByTab[0] ?? true) && _isLoadingTop && heroManga.isEmpty;

  HomeController({
    MangaApiService? apiService,
    ProgressionService? progressionService,
    MangaDetailService? detailService,
    NetworkStatusService? networkStatusService,
    Box<dynamic>? homeFeedBox,
  }) : _apiService = apiService ?? getIt<MangaApiService>(),
       _progressionService = progressionService ?? getIt<ProgressionService>(),
       _detailService = detailService ?? getIt<MangaDetailService>(),
       _networkService = networkStatusService ??
           (getIt.isRegistered<NetworkStatusService>()
               ? getIt<NetworkStatusService>()
               : null),
       _customFeedBox = homeFeedBox {
    _progressionService.addListener(_onProgressionServiceChanged);
    _networkSub = _networkService?.onStatusChange.listen(_onNetworkStatusChanged);
  }

  Box<dynamic>? get _feedBox {
    if (_customFeedBox != null) return _customFeedBox;
    try {
      return HiveStorage.homeFeedBox;
    } catch (_) {
      return null;
    }
  }

  bool get _isOffline => _networkService != null && !_networkService.isOnline;

  void setActive(bool active) {
    if (_isActive == active) return;
    _isActive = active;
    if (active && !_isOffline && _needsOnlineRefresh) {
      _needsOnlineRefresh = false;
      fetchAllData(syncProgressionFirst: true);
    }
  }

  void _onNetworkStatusChanged(bool isOnline) {
    if (_disposed) return;
    if (isOnline &&
        (_needsOnlineRefresh ||
            (_trendingByTab[0]?.isEmpty ?? true) ||
            _latestUpdates.isEmpty ||
            _topManga.isEmpty)) {
      if (!_isActive) {
        _needsOnlineRefresh = true;
        return;
      }
      _needsOnlineRefresh = false;
      fetchAllData(syncProgressionFirst: true);
    }
  }

  void _onProgressionServiceChanged() {
    if (!_disposed) {
      fetchHistory();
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

  void _hydrateFromCache() {
    if (_cacheHydrated) return;
    _cacheHydrated = true;

    final box = _feedBox;
    if (box == null) return;

    bool changed = false;

    final cachedLatest = _readCachedList(box, 'latestUpdates');
    if (cachedLatest.isNotEmpty && _latestUpdates.isEmpty) {
      _latestUpdates = cachedLatest;
      _isLoadingLatest = false;
      changed = true;
    }

    final cachedTop = _readCachedList(box, 'topManga');
    if (cachedTop.isNotEmpty && _topManga.isEmpty) {
      _topManga = cachedTop;
      _isLoadingTop = false;
      changed = true;
    }

    final cachedRec = _readCachedList(box, 'recommendedManga');
    if (cachedRec.isNotEmpty && _recommendedManga.isEmpty) {
      _recommendedManga = cachedRec;
      _isLoadingRecommended = false;
      changed = true;
    }

    for (int i = 0; i < kTrendingTabs.length; i++) {
      final cachedTrending = _readCachedList(box, 'trending_$i');
      if (cachedTrending.isNotEmpty && !_trendingByTab.containsKey(i)) {
        _trendingByTab[i] = cachedTrending;
        _trendingLoadingByTab[i] = false;
        changed = true;
      }
    }

    if (changed) {
      _safeNotifyListeners();
    }
  }

  List<MangaSummary> _readCachedList(Box<dynamic> box, String key) {
    try {
      final raw = box.get(key);
      if (raw is! String || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => MangaSummary.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeCachedList(String key, List<MangaSummary> items) async {
    final box = _feedBox;
    if (box == null || items.isEmpty) return;
    try {
      await box.put(key, jsonEncode(items.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> fetchAllData({bool syncProgressionFirst = true}) async {
    // Hydrate cached feed immediately for instant Facebook-style display
    _hydrateFromCache();

    if (_isOffline) {
      _needsOnlineRefresh = true;
      try {
        await fetchHistory(forceSync: false);
      } catch (_) {}
      _isLoadingLatest = false;
      _isLoadingRecommended = false;
      _isLoadingTop = false;
      for (int i = 0; i < kTrendingTabs.length; i++) {
        _trendingLoadingByTab[i] = false;
      }
      _safeNotifyListeners();
      return;
    }

    if (syncProgressionFirst) {
      // 1. Fetch & sync progression first so continue reading and recommendations reflect latest state from other devices
      try {
        await fetchHistory(forceSync: true);
      } catch (e) {
        debugPrint('Error syncing/fetching history first: $e');
      }
    }

    // 2. Fetch other sections in parallel
    await Future.wait([
      if (!syncProgressionFirst)
        fetchHistory().catchError(
          (e) => debugPrint('Error fetching history: $e'),
        ),
      fetchTrendingForTab(
        0,
      ).catchError((e) => debugPrint('Error fetching trending: $e')),
      fetchLatest().catchError((e) => debugPrint('Error fetching latest: $e')),
      fetchTop()
          .then((_) => fetchRecommended())
          .catchError((e) => debugPrint('Error fetching top/recommended: $e')),
    ]);
  }

  Future<void> refresh() async {
    await _networkService?.checkConnectivity();

    if (_isOffline) {
      _needsOnlineRefresh = true;
      await fetchHistory(forceSync: false);
      _safeNotifyListeners();
      return;
    }

    // Stale-while-revalidate: keep existing items visible while refreshing!
    if (_recentProgressions.isEmpty) _isLoadingHistory = true;
    if (_latestUpdates.isEmpty) _isLoadingLatest = true;
    if (_recommendedManga.isEmpty) _isLoadingRecommended = true;
    if (_topManga.isEmpty) _isLoadingTop = true;
    _safeNotifyListeners();

    await fetchAllData(syncProgressionFirst: true);
  }

  Future<void> fetchTrendingForTab(int tabIdx) async {
    if (_trendingLoadingByTab[tabIdx] == true) return;

    if (_isOffline) {
      _needsOnlineRefresh = true;
      _trendingLoadingByTab[tabIdx] = false;
      _safeNotifyListeners();
      return;
    }

    // Only show shimmer if we don't already have cached items for this tab
    if ((_trendingByTab[tabIdx]?.isEmpty ?? true)) {
      _trendingLoadingByTab[tabIdx] = true;
      _safeNotifyListeners();
    }

    try {
      final tab = kTrendingTabs[tabIdx];
      final response = await _apiService.getTrending(
        genres: tab.genre != null ? [tab.genre!] : null,
        pageSize: 10,
      );
      _trendingByTab[tabIdx] = response.items;
      unawaited(_writeCachedList('trending_$tabIdx', response.items));
    } catch (e) {
      debugPrint('fetchTrendingForTab error: $e');
      _needsOnlineRefresh = true;
    } finally {
      _trendingLoadingByTab[tabIdx] = false;
      _safeNotifyListeners();
    }
  }

  Future<void> fetchHistory({bool forceSync = false}) async {
    if (_recentProgressions.isEmpty) {
      _isLoadingHistory = true;
      _safeNotifyListeners();
    }

    try {
      // Preload local cache first so UI immediately shows cached items while syncing
      if (forceSync && _recentProgressions.isEmpty) {
        final initialLocal = await _progressionService.getAllProgressions(forceSync: false);
        if (initialLocal.isNotEmpty && _recentProgressions.isEmpty) {
          initialLocal.sort((a, b) => b.lastRead.compareTo(a.lastRead));
          _recentProgressions = initialLocal.take(10).toList();
          _safeNotifyListeners();
        }
      }

      final progressions = await _progressionService.getAllProgressions(
        forceSync: forceSync && !_isOffline,
      );
      progressions.sort((a, b) => b.lastRead.compareTo(a.lastRead));
      final recent = progressions.take(10).toList();

      final detailsMap = <String, MangaDetail>{};
      final missingIds = <String>[];

      for (final p in recent) {
        if (p.manga != null) {
          detailsMap[p.mangaId] = MangaDetail.fromMangaSummary(p.manga!);
        } else if (_historyDetailsMap.containsKey(p.mangaId)) {
          detailsMap[p.mangaId] = _historyDetailsMap[p.mangaId]!;
        } else {
          final cached = await _detailService.getDetail(p.mangaId);
          if (cached != null) {
            detailsMap[p.mangaId] = cached;
          } else if (!_isOffline) {
            missingIds.add(p.mangaId);
          }
        }
      }

      if (missingIds.isNotEmpty) {
        const batchSize = 3;
        for (int i = 0; i < missingIds.length; i += batchSize) {
          final batch = missingIds.skip(i).take(batchSize);
          final batchResults = await Future.wait(
            batch.map((mangaId) async {
              try {
                final data = await _apiService.getMangaDetail(mangaId);
                final detail = MangaDetail.fromMap(data);
                await _detailService.saveDetail(detail);
                return MapEntry(mangaId, detail);
              } catch (_) {
                return null;
              }
            }),
          );
          for (final entry in batchResults) {
            if (entry != null) {
              detailsMap[entry.key] = entry.value;
            }
          }
        }
      }

      _recentProgressions = recent;
      _historyDetailsMap = detailsMap;
    } catch (e) {
      debugPrint('fetchHistory error: $e');
    } finally {
      _isLoadingHistory = false;
      _safeNotifyListeners();
    }
  }

  Future<void> fetchLatest() async {
    try {
      final response = await _apiService.getPagedManga(
        sortBy: 'updatedAt',
        orderBy: 'desc',
        pageSize: 5,
      );
      _latestUpdates = response.items;
      unawaited(_writeCachedList('latestUpdates', response.items));
    } catch (_) {
      _needsOnlineRefresh = true;
    } finally {
      _isLoadingLatest = false;
      _safeNotifyListeners();
    }
  }

  Future<void> fetchTop() async {
    try {
      final response = await _apiService.getPagedManga(
        sortBy: 'rating',
        orderBy: 'desc',
        pageSize: 15,
      );
      _topManga = response.items;
      unawaited(_writeCachedList('topManga', response.items));
    } catch (_) {
      _needsOnlineRefresh = true;
    } finally {
      _isLoadingTop = false;
      _safeNotifyListeners();
    }
  }

  Future<void> fetchRecommended() async {
    try {
      List<String> ids;
      if (_recentProgressions.isNotEmpty) {
        ids = _recentProgressions.take(5).map((e) => e.mangaId).toList();
      } else {
        final history = await _progressionService.getAllProgressions();
        history.sort((a, b) => b.lastRead.compareTo(a.lastRead));
        ids = history.take(5).map((e) => e.mangaId).toList();
      }

      if (ids.isEmpty && _topManga.isNotEmpty) {
        ids = [_topManga.first.id];
      }

      final items = await _apiService.getRecommendations(
        readingHistoryIds: ids,
        limit: 6,
      );
      _recommendedManga = items;
      unawaited(_writeCachedList('recommendedManga', items));
    } catch (_) {
      _needsOnlineRefresh = true;
    } finally {
      _isLoadingRecommended = false;
      _safeNotifyListeners();
    }
  }
}
