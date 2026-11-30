import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/di/injection.dart';
import '../../../core/models/manga_summary.dart';
import '../../../core/models/paged_response.dart';
import '../../../core/network/manga_api_service.dart';
import '../../../core/services/network_status_service.dart';
import '../models/query_paged_manga_request.dart';

class DiscoverController extends ChangeNotifier {
  final MangaApiService _apiService;
  final NetworkStatusService? _networkService;

  List<MangaSummary> _items = [];
  bool _isLoading = false;
  bool _isMoreLoading = false;
  int _currentPage = 1;
  final int _pageSize = 20;
  bool _hasMore = true;
  String? _searchQuery;
  bool _isSemanticSearch = false;
  String? _errorMessage;
  bool _isGridView = true;

  MangaAdvancedFilter _filter = const MangaAdvancedFilter();
  late MangaSortOption _sortOption;
  CancelToken? _cancelToken;
  Timer? _debounceTimer;
  StreamSubscription<bool>? _networkSub;
  int _requestCounter = 0;
  bool _disposed = false;
  bool _isActive = true;
  bool _needsOnlineRetry = false;

  List<MangaSummary> get items => _items;
  bool get isLoading => _isLoading;
  bool get isMoreLoading => _isMoreLoading;
  int get currentPage => _currentPage;
  bool get hasMore => _hasMore;
  String? get searchQuery => _searchQuery;
  bool get isSemanticSearch => _isSemanticSearch;
  String? get errorMessage => _errorMessage;
  bool get isOffline =>
      _networkService != null && !_networkService.isOnline;
  bool get isGridView => _isGridView;
  MangaAdvancedFilter get filter => _filter;
  MangaSortOption get sortOption => _sortOption;
  bool get hasActiveFilters => _filter.hasActiveFilters;

  DiscoverController({
    MangaApiService? apiService,
    NetworkStatusService? networkStatusService,
    String? initialSearch,
    String? initialSortBy,
  })  : _apiService = apiService ?? getIt<MangaApiService>(),
        _networkService = networkStatusService ??
            (getIt.isRegistered<NetworkStatusService>()
                ? getIt<NetworkStatusService>()
                : null) {
    _searchQuery = initialSearch;
    _sortOption = MangaSortOption(
      field: initialSortBy ?? 'updatedAt',
      direction: 'desc',
    );
    _networkSub = _networkService?.onStatusChange.listen(_onNetworkStatusChanged);
  }

  void setActive(bool active) {
    if (_isActive == active) return;
    _isActive = active;
    if (active && !isOffline && (_needsOnlineRetry || _errorMessage != null)) {
      _needsOnlineRetry = false;
      fetchData(refresh: _items.isEmpty);
    }
  }

  void _onNetworkStatusChanged(bool isOnline) {
    if (_disposed || !isOnline) return;
    if (_errorMessage != null || _items.isEmpty) {
      if (!_isActive) {
        _needsOnlineRetry = true;
        return;
      }
      _needsOnlineRetry = false;
      fetchData(refresh: _items.isEmpty);
    }
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void toggleViewMode() {
    _isGridView = !_isGridView;
    _safeNotifyListeners();
  }

  Future<void> fetchData({bool refresh = false}) async {
    if (refresh && _networkService != null && !_networkService.isOnline) {
      await _networkService.checkConnectivity();
    }

    if (_networkService != null && !_networkService.isOnline) {
      _isLoading = false;
      _isMoreLoading = false;
      _errorMessage = 'You are offline. Connect to the internet to browse.';
      _safeNotifyListeners();
      return;
    }

    if (refresh) {
      _debounceTimer?.cancel();
      _cancelToken?.cancel('Refresh requested');
      _cancelToken = CancelToken();
      _currentPage = 1;
      // Preserve existing items if re-fetching when already populated? Only clear on explicit filter/search change
      if (_items.isEmpty) {
        _isLoading = true;
      } else {
        _isLoading = true;
      }
      _hasMore = true;
      _errorMessage = null;
      _safeNotifyListeners();
    } else if (!_hasMore || _isMoreLoading || _isLoading) {
      return;
    } else {
      _isMoreLoading = true;
      _errorMessage = null;
      _safeNotifyListeners();
    }

    final currentRequest = ++_requestCounter;

    try {
      final PagedResponse<MangaSummary> response;
      if (_isSemanticSearch &&
          _searchQuery != null &&
          _searchQuery!.trim().isNotEmpty) {
        final semanticItems = await _apiService.searchSemantic(
          _searchQuery!,
          limit: 30,
          cancelToken: _cancelToken,
        );
        response = PagedResponse<MangaSummary>(
          items: semanticItems,
          page: 1,
          pageSize: 30,
          totalCount: semanticItems.length,
          totalPages: 1,
          hasPreviousPage: false,
          hasNextPage: false,
        );
      } else {
        final request = QueryPagedMangaRequest(
          filter: _filter.copyWith(
            search: _searchQuery,
            clearSearch: _searchQuery == null || _searchQuery!.trim().isEmpty,
          ),
          sorts: [_sortOption],
          page: _currentPage,
          pageSize: _pageSize,
        );
        response = await _apiService.queryPagedManga(
          request,
          cancelToken: _cancelToken,
        );
      }

      if (currentRequest != _requestCounter || _disposed) return;

      if (refresh) {
        _items = List.from(response.items);
      } else {
        _items.addAll(response.items);
      }

      _isLoading = false;
      _isMoreLoading = false;
      _errorMessage = null;
      _hasMore = _items.length < response.totalCount &&
          !_isSemanticSearch &&
          response.items.isNotEmpty;
      if (_hasMore) _currentPage++;
      _safeNotifyListeners();
    } catch (e) {
      if (currentRequest != _requestCounter || _disposed) return;
      if (e is DioException && CancelToken.isCancel(e)) return;

      _isLoading = false;
      _isMoreLoading = false;
      _errorMessage = isOffline
          ? 'You are offline. Connect to the internet to browse.'
          : 'Unable to load manga. Please try again.';
      _safeNotifyListeners();
    }
  }

  void onSearchChanged(String value) {
    final newQuery = value.trim().isEmpty ? null : value.trim();
    if (_searchQuery == newQuery) return;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      if (_disposed) return;
      _searchQuery = newQuery;
      _items = [];
      fetchData(refresh: true);
    });
  }

  void setSemanticSearch(bool value) {
    if (_isSemanticSearch == value) return;
    _isSemanticSearch = value;
    _items = [];
    fetchData(refresh: true);
  }

  void applyFilterAndSort(MangaAdvancedFilter newFilter, MangaSortOption newSort) {
    _filter = newFilter;
    _sortOption = newSort;
    _items = [];
    fetchData(refresh: true);
  }

  void updateParamsIfChanged({String? initialSearch, String? sortBy}) {
    final sortField = sortBy ?? 'updatedAt';
    if (_searchQuery != initialSearch || _sortOption.field != sortField) {
      _searchQuery = initialSearch;
      _sortOption = MangaSortOption(
        field: sortField,
        direction: 'desc',
      );
      _items = [];
      fetchData(refresh: true);
    }
  }

  void clearAllFilters() {
    _filter = const MangaAdvancedFilter(nsfw: false);
    _searchQuery = null;
    _items = [];
    fetchData(refresh: true);
  }

  void removeIncludedGenre(String genre) {
    final list = List<String>.from(_filter.includedGenres)..remove(genre);
    _filter = _filter.copyWith(includedGenres: list);
    _items = [];
    fetchData(refresh: true);
  }

  void removeExcludedGenre(String genre) {
    final list = List<String>.from(_filter.excludedGenres)..remove(genre);
    _filter = _filter.copyWith(excludedGenres: list);
    _items = [];
    fetchData(refresh: true);
  }

  void removeType(String type) {
    final list = List<String>.from(_filter.types)..remove(type);
    _filter = _filter.copyWith(types: list);
    _items = [];
    fetchData(refresh: true);
  }

  void removeStatus(String status) {
    final list = List<String>.from(_filter.statuses)..remove(status);
    _filter = _filter.copyWith(statuses: list);
    _items = [];
    fetchData(refresh: true);
  }

  void clearAuthor() {
    _filter = _filter.copyWith(clearAuthor: true);
    _items = [];
    fetchData(refresh: true);
  }

  void clearMinRating() {
    _filter = _filter.copyWith(clearMinRating: true);
    _items = [];
    fetchData(refresh: true);
  }

  void clearMinChapters() {
    _filter = _filter.copyWith(clearMinChapters: true);
    _items = [];
    fetchData(refresh: true);
  }

  void resetNsfw() {
    _filter = _filter.copyWith(nsfw: false);
    _items = [];
    fetchData(refresh: true);
  }

  @override
  void dispose() {
    _disposed = true;
    _networkSub?.cancel();
    _debounceTimer?.cancel();
    _cancelToken?.cancel('Controller disposed');
    super.dispose();
  }
}
