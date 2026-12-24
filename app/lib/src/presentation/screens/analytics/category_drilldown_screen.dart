import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_bloc.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_state.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/kpi_comparison_grid.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/ranking_list_card.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/sales_trend_line_chart.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class CategoryDrilldownScreen extends StatefulWidget {
  final String categoryId;
  final String categoryName;

  const CategoryDrilldownScreen({
    super.key,
    required this.categoryId,
    this.categoryName = 'Category',
  });

  @override
  State<CategoryDrilldownScreen> createState() =>
      _CategoryDrilldownScreenState();
}

class _CategoryDrilldownScreenState extends State<CategoryDrilldownScreen> {
  final DataRepository _repo = DataRepository();
  bool _loading = true;
  bool _isTrendLoading = false;
  bool _isRankingsLoading = false;
  String? _error;
  AnalyticsDashboardData? _dashboard;
  AnalyticsRankingsData? _rankings;
  AnalyticsRankingSort _sortBy = AnalyticsRankingSort.units;
  AnalyticsGranularity _trendGranularity = AnalyticsGranularity.day;
  DateTimeRange? _trendCustomRange;
  late AnalyticsFilter _filter;

  @override
  void initState() {
    super.initState();
    final blocState = context.read<AnalyticsBloc>().state;
    final baseFilter = blocState is AnalyticsLoaded
        ? blocState.filter
        : AnalyticsFilter.last30Days();
    _filter = baseFilter.copyWith(
      categoryId: widget.categoryId,
      categoryName: widget.categoryName,
    );
    _loadData();
  }

  Future<List<AnalyticsTrendPoint>> _fetchCategoryTrendPoints(
    AnalyticsGranularity granularity, {
    DateTimeRange? customRange,
  }) async {
    final trendFilter = AnalyticsFilter.forTrendGranularity(
      granularity,
      customStart: customRange?.start,
      customEnd: customRange?.end,
      categoryId: widget.categoryId,
    );
    final trendDash = await _repo.getAnalyticsDashboard(trendFilter);
    if (customRange == null && granularity == AnalyticsGranularity.month) {
      return AnalyticsBloc.normalizeFullYearMonthlyTrend(
        trendDash.trend,
        trendFilter.endDate.year,
      );
    }
    return trendDash.trend;
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.getAnalyticsDashboard(
          _filter.copyWith(granularity: AnalyticsGranularity.day),
        ),
        _fetchCategoryTrendPoints(
          _trendGranularity,
          customRange: _trendCustomRange,
        ),
        _repo.getAnalyticsRankings(
          _filter,
          level: AnalyticsRankingLevel.item,
          sortBy: _sortBy,
        ),
      ]);
      if (!mounted) return;
      final baseDash = results[0] as AnalyticsDashboardData;
      final trendPoints = results[1] as List<AnalyticsTrendPoint>;
      setState(() {
        _dashboard = baseDash.copyWith(trend: trendPoints);
        _rankings = results[2] as AnalyticsRankingsData;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load category analytics: $e';
        _loading = false;
      });
    }
  }

  Future<void> _reloadTrendOnly(AnalyticsGranularity g) async {
    if (_trendGranularity == g) return;
    final prevGranularity = _trendGranularity;
    setState(() {
      _trendGranularity = g;
      _isTrendLoading = true;
    });
    try {
      final trendPoints = await _fetchCategoryTrendPoints(
        g,
        customRange: _trendCustomRange,
      );
      if (!mounted) return;
      setState(() {
        if (_dashboard != null) {
          _dashboard = _dashboard!.copyWith(trend: trendPoints);
        }
        _isTrendLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _trendGranularity = prevGranularity;
        _isTrendLoading = false;
      });
    }
  }

  Future<void> _reloadTrendRangeOnly(DateTimeRange? range) async {
    final nextRange = range == null
        ? null
        : DateTimeRange(
            start: DateTime(range.start.year, range.start.month, range.start.day),
            end: DateTime(range.end.year, range.end.month, range.end.day),
          );
    if (_trendCustomRange == nextRange) return;
    final prevRange = _trendCustomRange;
    final prevGranularity = _trendGranularity;
    final nextGranularity = AnalyticsFilter.recommendedTrendGranularity(
      prevGranularity,
      customStart: nextRange?.start,
      customEnd: nextRange?.end,
    );
    setState(() {
      _trendCustomRange = nextRange;
      _trendGranularity = nextGranularity;
      _isTrendLoading = true;
    });
    try {
      final trendPoints = await _fetchCategoryTrendPoints(
        nextGranularity,
        customRange: nextRange,
      );
      if (!mounted) return;
      setState(() {
        if (_dashboard != null) {
          _dashboard = _dashboard!.copyWith(trend: trendPoints);
        }
        _isTrendLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _trendCustomRange = prevRange;
        _trendGranularity = prevGranularity;
        _isTrendLoading = false;
      });
    }
  }

  Future<void> _reloadRankingsOnly(AnalyticsRankingSort s) async {
    if (_sortBy == s) return;
    final prevSort = _sortBy;
    setState(() {
      _sortBy = s;
      _isRankingsLoading = true;
    });
    try {
      final rankings = await _repo.getAnalyticsRankings(
        _filter,
        level: AnalyticsRankingLevel.item,
        sortBy: _sortBy,
      );
      if (!mounted) return;
      setState(() {
        _rankings = rankings;
        _isRankingsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sortBy = prevSort;
        _isRankingsLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        title: Text(
          widget.categoryName,
          style: GoogleFonts.rubik(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, style: const TextStyle(color: AppTheme.error)),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadData,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_dashboard != null) ...[
                        Text(
                          'Range: ${_dashboard!.dateRange.startDate} to ${_dashboard!.dateRange.endDate} (IST)',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        KpiComparisonGrid(
                          kpis: _dashboard!.kpis,
                          isPrivileged: _dashboard!.isPrivileged,
                          periodDays: _dashboard!.dateRange.days,
                        ),
                        const SizedBox(height: 20),
                        SalesTrendLineChart(
                          trend: _dashboard!.trend,
                          granularity: _trendGranularity,
                          customRange: _trendCustomRange,
                          isLoading: _isTrendLoading,
                          title: '${widget.categoryName} Trend',
                          subtitle: SalesTrendLineChart.independentWindowLabel(
                            _trendGranularity,
                            customRange: _trendCustomRange,
                          ),
                          onGranularityChanged: _reloadTrendOnly,
                          onCustomRangeChanged: _reloadTrendRangeOnly,
                        ),
                        const SizedBox(height: 20),
                      ],
                      if (_rankings != null)
                        RankingListCard(
                          rankings: _rankings!,
                          level: AnalyticsRankingLevel.item,
                          sortBy: _sortBy,
                          isLoading: _isRankingsLoading,
                          onLevelChanged: (_) {},
                          onSortChanged: _reloadRankingsOnly,
                          onEntryTap: (entry) {
                            if (entry.id != null && entry.id!.isNotEmpty) {
                              context.push('/analytics/item/${entry.id}');
                            }
                          },
                          onNotSoldTap: (item) =>
                              context.push('/analytics/item/${item.itemId}'),
                        ),
                    ],
                  ),
                ),
    );
  }
}
