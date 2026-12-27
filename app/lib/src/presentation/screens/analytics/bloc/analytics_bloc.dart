import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/utils/low_stock_utils.dart';
import 'package:smart_store/src/core/utils/stock_value_utils.dart';
import 'analytics_event.dart';
import 'analytics_state.dart';

class AnalyticsBloc extends Bloc<AnalyticsEvent, AnalyticsState> {
  final DataRepository _repository;
  final ApiService _apiService;
  final BranchService _branchService;

  AnalyticsFilter _currentFilter;
  AnalyticsGranularity? _trendGranularity = AnalyticsGranularity.day;
  DateTimeRange? _trendCustomRange;
  AnalyticsRankingLevel _rankingLevel = AnalyticsRankingLevel.item;

  AnalyticsGranularity get _effectiveTrendGranularity =>
      _trendGranularity ?? AnalyticsGranularity.day;
  AnalyticsRankingSort _rankingSort = AnalyticsRankingSort.units;
  bool _allowAllBranches = false;
  Timer? _invalidationDebounce;

  AnalyticsBloc({
    DataRepository? repository,
    ApiService? apiService,
    BranchService? branchService,
  })  : _repository = repository ?? DataRepository(),
        _apiService = apiService ?? ApiService(),
        _branchService = branchService ?? BranchService(),
        _currentFilter = AnalyticsFilter.last30Days(),
        super(const AnalyticsInitial()) {
    on<LoadAnalytics>(_onLoadAnalytics);
    on<UpdateAnalyticsFilter>(_onUpdateFilter);
    on<ChangeTrendGranularity>(_onChangeGranularity);
    on<ChangeTrendRange>(_onChangeTrendRange);
    on<ChangeRankingLevel>(_onChangeRankingLevel);
    on<ChangeRankingSort>(_onChangeRankingSort);
    on<LoadExtraAnalyticsViews>(_onLoadExtraViews);
    on<SyncAnalyticsBranch>(_onSyncBranch);

    _branchService.addListener(_handleBranchChange);
    _repository.analyticsVersion.addListener(_handleAnalyticsInvalidated);
  }

  void _handleBranchChange() {
    add(SyncAnalyticsBranch(_branchService.currentBranch));
  }

  void _handleAnalyticsInvalidated() {
    if (state is AnalyticsInitial || state is AnalyticsLoading) return;
    _invalidationDebounce?.cancel();
    _invalidationDebounce = Timer(const Duration(milliseconds: 80), () {
      if (isClosed) return;
      final hasExtra =
          state is AnalyticsLoaded && (state as AnalyticsLoaded).extraViews != null;
      add(LoadAnalytics(forceRefresh: true, loadExtraViews: hasExtra));
    });
  }

  @override
  Future<void> close() {
    _invalidationDebounce?.cancel();
    _branchService.removeListener(_handleBranchChange);
    _repository.analyticsVersion.removeListener(_handleAnalyticsInvalidated);
    return super.close();
  }

  Future<List<Map<String, dynamic>>> _ensureBranches() async {
    if (_branchService.branches.isNotEmpty) {
      return _branchService.branches;
    }
    return await _apiService.getBranches();
  }

  String? _resolveBranchId(
    String? branchName,
    List<Map<String, dynamic>> branches,
  ) {
    if (branchName == null || branchName.trim().isEmpty) return null;
    for (final b in branches) {
      if (b['name']?.toString() == branchName) {
        return b['id']?.toString();
      }
    }
    return null;
  }

  Future<void> _onSyncBranch(
    SyncAnalyticsBranch event,
    Emitter<AnalyticsState> emit,
  ) async {
    _allowAllBranches = false;
    final branches = await _ensureBranches();
    final targetName = event.branchName ?? _branchService.currentBranch;
    final branchId = _resolveBranchId(targetName, branches);
    _currentFilter = _currentFilter.copyWith(
      branchId: branchId,
      branchName: targetName,
      clearBranch: branchId == null,
    );
    await _loadAndEmit(
      emit,
      forceRefresh: false,
      loadExtraViews: state is AnalyticsLoaded &&
          (state as AnalyticsLoaded).extraViews != null,
    );
  }

  Future<void> _onLoadAnalytics(
    LoadAnalytics event,
    Emitter<AnalyticsState> emit,
  ) async {
    await _loadAndEmit(
      emit,
      forceRefresh: event.forceRefresh,
      loadExtraViews: event.loadExtraViews,
    );
  }

  Future<void> _onUpdateFilter(
    UpdateAnalyticsFilter event,
    Emitter<AnalyticsState> emit,
  ) async {
    _allowAllBranches = event.filter.branchId == null;
    _currentFilter = event.filter;
    await _loadAndEmit(
      emit,
      forceRefresh: false,
      loadExtraViews: event.loadExtraViews ||
          (state is AnalyticsLoaded &&
              (state as AnalyticsLoaded).extraViews != null),
    );
  }

  static const List<String> _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static List<AnalyticsTrendPoint> normalizeFullYearMonthlyTrend(
    List<AnalyticsTrendPoint> points,
    int targetYear,
  ) {
    final byMonthKey = <String, AnalyticsTrendPoint>{};
    for (final p in points) {
      if (p.bucketDate.length >= 7) {
        byMonthKey[p.bucketDate.substring(0, 7)] = p;
      }
    }
    final shortYear = (targetYear % 100).toString().padLeft(2, '0');
    return List<AnalyticsTrendPoint>.generate(12, (idx) {
      final monthNum = idx + 1;
      final ymKey = '$targetYear-${monthNum.toString().padLeft(2, '0')}';
      final existing = byMonthKey[ymKey];
      if (existing != null) return existing;
      return AnalyticsTrendPoint(
        bucketDate: '$ymKey-01',
        label: "${_shortMonths[idx]} '$shortYear",
        revenue: 0,
        units: 0,
        orders: 0,
      );
    });
  }

  Future<List<AnalyticsTrendPoint>> _fetchIndependentTrend(
    AnalyticsGranularity granularity, {
    DateTimeRange? customRange,
    bool forceRefresh = false,
  }) async {
    final trendFilter = AnalyticsFilter.forTrendGranularity(
      granularity,
      customStart: customRange?.start,
      customEnd: customRange?.end,
    );
    final trendDash = await _repository.getAnalyticsDashboard(
      trendFilter,
      forceRefresh: forceRefresh,
    );
    if (customRange == null && granularity == AnalyticsGranularity.month) {
      return normalizeFullYearMonthlyTrend(
        trendDash.trend,
        trendFilter.endDate.year,
      );
    }
    return trendDash.trend;
  }

  Future<void> _onChangeGranularity(
    ChangeTrendGranularity event,
    Emitter<AnalyticsState> emit,
  ) async {
    final prevGranularity = _effectiveTrendGranularity;
    if (prevGranularity == event.granularity && state is AnalyticsLoaded) {
      return;
    }
    _trendGranularity = event.granularity;
    if (state is! AnalyticsLoaded) {
      await _loadAndEmit(emit);
      return;
    }
    final current = state as AnalyticsLoaded;
    emit(current.copyWith(
      isTrendLoading: true,
      trendGranularity: event.granularity,
    ));
    try {
      final trend = await _fetchIndependentTrend(
        event.granularity,
        customRange: _trendCustomRange,
      );
      emit(current.copyWith(
        trendGranularity: event.granularity,
        dashboard: current.dashboard.copyWith(trend: trend),
        isTrendLoading: false,
      ));
    } catch (e) {
      _trendGranularity = prevGranularity;
      emit(current.copyWith(
        trendGranularity: prevGranularity,
        isTrendLoading: false,
      ));
    }
  }

  Future<void> _onChangeTrendRange(
    ChangeTrendRange event,
    Emitter<AnalyticsState> emit,
  ) async {
    final nextRange = event.range == null
        ? null
        : DateTimeRange(
            start: DateTime(
              event.range!.start.year,
              event.range!.start.month,
              event.range!.start.day,
            ),
            end: DateTime(
              event.range!.end.year,
              event.range!.end.month,
              event.range!.end.day,
            ),
          );
    if (_trendCustomRange == nextRange && state is AnalyticsLoaded) return;
    final prevRange = _trendCustomRange;
    final prevGranularity = _effectiveTrendGranularity;
    final nextGranularity = AnalyticsFilter.recommendedTrendGranularity(
      prevGranularity,
      customStart: nextRange?.start,
      customEnd: nextRange?.end,
    );
    _trendCustomRange = nextRange;
    _trendGranularity = nextGranularity;
    if (state is! AnalyticsLoaded) {
      await _loadAndEmit(emit);
      return;
    }
    final current = state as AnalyticsLoaded;
    emit(current.copyWith(
      isTrendLoading: true,
      trendGranularity: nextGranularity,
      trendCustomRange: nextRange,
      clearTrendCustomRange: nextRange == null,
    ));
    try {
      final trend = await _fetchIndependentTrend(
        nextGranularity,
        customRange: nextRange,
      );
      emit(current.copyWith(
        trendGranularity: nextGranularity,
        trendCustomRange: nextRange,
        clearTrendCustomRange: nextRange == null,
        dashboard: current.dashboard.copyWith(trend: trend),
        isTrendLoading: false,
      ));
    } catch (e) {
      _trendCustomRange = prevRange;
      _trendGranularity = prevGranularity;
      emit(current.copyWith(
        trendGranularity: prevGranularity,
        trendCustomRange: prevRange,
        clearTrendCustomRange: prevRange == null,
        isTrendLoading: false,
      ));
    }
  }

  Future<void> _onChangeRankingLevel(
    ChangeRankingLevel event,
    Emitter<AnalyticsState> emit,
  ) async {
    if (_rankingLevel == event.level && state is AnalyticsLoaded) return;
    final prevLevel = _rankingLevel;
    _rankingLevel = event.level;
    await _reloadRankings(emit, prevLevel: prevLevel);
  }

  Future<void> _onChangeRankingSort(
    ChangeRankingSort event,
    Emitter<AnalyticsState> emit,
  ) async {
    if (state is AnalyticsLoaded &&
        !(state as AnalyticsLoaded).dashboard.isPrivileged &&
        event.sortBy == AnalyticsRankingSort.profit) {
      return;
    }
    if (_rankingSort == event.sortBy && state is AnalyticsLoaded) return;
    final prevSort = _rankingSort;
    _rankingSort = event.sortBy;
    await _reloadRankings(emit, prevSort: prevSort);
  }

  Future<void> _reloadRankings(
    Emitter<AnalyticsState> emit, {
    AnalyticsRankingLevel? prevLevel,
    AnalyticsRankingSort? prevSort,
  }) async {
    if (state is! AnalyticsLoaded) {
      await _loadAndEmit(emit);
      return;
    }
    final current = state as AnalyticsLoaded;
    emit(current.copyWith(
      isRankingsLoading: true,
      rankingLevel: _rankingLevel,
      rankingSort: _rankingSort,
    ));
    try {
      final rankings = await _repository.getAnalyticsRankings(
        _currentFilter,
        level: _rankingLevel,
        sortBy: _rankingSort,
      );
      emit(current.copyWith(
        rankings: rankings,
        rankingLevel: _rankingLevel,
        rankingSort: _rankingSort,
        isRankingsLoading: false,
      ));
    } catch (_) {
      if (prevLevel != null) _rankingLevel = prevLevel;
      if (prevSort != null) _rankingSort = prevSort;
      emit(current.copyWith(
        rankingLevel: _rankingLevel,
        rankingSort: _rankingSort,
        isRankingsLoading: false,
      ));
    }
  }

  Future<void> _onLoadExtraViews(
    LoadExtraAnalyticsViews event,
    Emitter<AnalyticsState> emit,
  ) async {
    if (state is! AnalyticsLoaded) {
      await _loadAndEmit(
        emit,
        forceRefresh: event.forceRefresh,
        loadExtraViews: true,
      );
      return;
    }
    final current = state as AnalyticsLoaded;
    emit(current.copyWith(isLoadingExtra: true));
    try {
      final extra = await _repository.getAnalyticsExtraViews(
        _currentFilter,
        forceRefresh: event.forceRefresh,
      );
      emit(current.copyWith(extraViews: extra, isLoadingExtra: false));
    } catch (e) {
      debugPrint('[AnalyticsBloc] Extra views load error: $e');
      emit(current.copyWith(isLoadingExtra: false));
    }
  }

  Future<void> _loadAndEmit(
    Emitter<AnalyticsState> emit, {
    bool forceRefresh = false,
    bool loadExtraViews = false,
  }) async {
    final prevState = state;
    if (prevState is AnalyticsLoaded) {
      emit(prevState.copyWith(
        isRefreshing: true,
        isTrendLoading: false,
        isRankingsLoading: false,
        filter: _currentFilter,
      ));
    } else {
      emit(const AnalyticsLoading());
    }

    try {
      final branches = await _ensureBranches();
      if (!_allowAllBranches &&
          _currentFilter.branchId == null &&
          _currentFilter.branchName == null &&
          _branchService.currentBranch.isNotEmpty) {
        final bId = _resolveBranchId(_branchService.currentBranch, branches);
        if (bId != null) {
          _currentFilter = _currentFilter.copyWith(
            branchId: bId,
            branchName: _branchService.currentBranch,
          );
        }
      }

      final activeBranchName =
          _currentFilter.branchName ?? _branchService.currentBranch;

      final dashFuture = _repository.getAnalyticsDashboard(
        _currentFilter.copyWith(granularity: AnalyticsGranularity.day),
        forceRefresh: forceRefresh,
      );
      final trendFuture = (forceRefresh || prevState is! AnalyticsLoaded)
          ? _fetchIndependentTrend(
              _effectiveTrendGranularity,
              customRange: _trendCustomRange,
              forceRefresh: forceRefresh,
            )
          : Future<List<AnalyticsTrendPoint>>.value(prevState.dashboard.trend);
      final rankFuture = _repository.getAnalyticsRankings(
        _currentFilter,
        level: _rankingLevel,
        sortBy: _rankingSort,
        forceRefresh: forceRefresh,
      );
      final catFuture = _repository.getCategories(forceRefresh: forceRefresh);
      final invFuture = _repository.getInventory(
        branch: activeBranchName.isNotEmpty ? activeBranchName : null,
        forceRefresh: forceRefresh,
      );
      final lowStockFuture = _repository.getEffectiveLowStockConfig();
      final extraFuture = loadExtraViews
          ? _repository.getAnalyticsExtraViews(
              _currentFilter,
              forceRefresh: forceRefresh,
            )
          : Future<AnalyticsExtraViewsData?>.value(null);

      final dash = await dashFuture;
      final trendPoints = await trendFuture;
      if (!dash.isPrivileged && _rankingSort == AnalyticsRankingSort.profit) {
        _rankingSort = AnalyticsRankingSort.units;
      }
      final rankings = await rankFuture;

      List<dynamic> rawCats = const [];
      try {
        rawCats = await catFuture;
      } catch (e) {
        debugPrint('[AnalyticsBloc] Categories fetch warning: $e');
      }

      List<dynamic> inventory = const [];
      bool loadedInventory = false;
      try {
        inventory = await invFuture;
        loadedInventory = true;
      } catch (e) {
        debugPrint('[AnalyticsBloc] Inventory fetch warning: $e');
      }

      ({double threshold, bool alertEnabled})? lowStockConfig;
      try {
        lowStockConfig = await lowStockFuture;
      } catch (e) {
        debugPrint('[AnalyticsBloc] Low stock config warning: $e');
      }

      AnalyticsExtraViewsData? extra;
      try {
        extra = await extraFuture;
      } catch (e) {
        debugPrint('[AnalyticsBloc] Extra views fetch warning: $e');
        if (prevState is AnalyticsLoaded) {
          extra = prevState.extraViews;
        }
      }

      List<Map<String, dynamic>> staffList =
          prevState is AnalyticsLoaded ? prevState.staffMembers : const [];
      if (dash.isPrivileged) {
        try {
          staffList = await _repository.getStaffDirectoryForFilter(
            forceRefresh: forceRefresh,
          );
        } catch (e) {
          debugPrint('[AnalyticsBloc] Staff directory warning: $e');
        }
      }

      final categories = rawCats.isNotEmpty
          ? rawCats
              .whereType<Map>()
              .map((c) => {
                    'id': c['id']?.toString() ?? '',
                    'name': c['name']?.toString() ?? '',
                  })
              .where((c) => c['id']!.isNotEmpty && c['name']!.isNotEmpty)
              .toList()
          : (prevState is AnalyticsLoaded
              ? prevState.categories
              : <Map<String, String>>[]);

      double stockVal = prevState is AnalyticsLoaded ? prevState.totalStockValue : 0;
      int lowCount = prevState is AnalyticsLoaded ? prevState.lowStockCount : 0;
      bool lowAlertEnabled = prevState is AnalyticsLoaded
          ? prevState.isLowStockAlertEnabled
          : (lowStockConfig?.alertEnabled ?? true);
      if (loadedInventory) {
        stockVal = StockValueUtils.compute(inventory).totalCostValue;
        final cfg = lowStockConfig;
        if (cfg != null) {
          lowAlertEnabled = cfg.alertEnabled;
          lowCount = cfg.alertEnabled
              ? LowStockUtils.countLowStockEntries(inventory, cfg.threshold)
              : 0;
        }
      }

      emit(AnalyticsLoaded(
        filter: _currentFilter,
        trendGranularity: _effectiveTrendGranularity,
        trendCustomRange: _trendCustomRange,
        dashboard: dash.copyWith(trend: trendPoints),
        rankings: rankings,
        rankingLevel: _rankingLevel,
        rankingSort: _rankingSort,
        extraViews: extra,
        isLoadingExtra: false,
        isRefreshing: false,
        lowStockCount: lowCount,
        isLowStockAlertEnabled: lowAlertEnabled,
        totalStockValue: stockVal,
        branches: branches,
        categories: categories,
        staffMembers: staffList,
      ));
    } catch (e) {
      debugPrint('[AnalyticsBloc] Error loading analytics: $e');
      if (prevState is AnalyticsLoaded) {
        _currentFilter = prevState.filter;
        emit(prevState.copyWith(isRefreshing: false, isLoadingExtra: false));
        return;
      }
      var msg = 'Error loading analytics: $e';
      if (e.toString().contains('Failed to fetch') ||
          e.toString().contains('Connection refused') ||
          e.toString().contains('SocketException')) {
        msg = 'Unable to connect to Smart Counter cloud. Check your internet connection and retry.';
      }
      emit(AnalyticsError(msg));
    }
  }
}
