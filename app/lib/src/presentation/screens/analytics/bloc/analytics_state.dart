import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:smart_store/src/core/models/analytics_models.dart';

abstract class AnalyticsState extends Equatable {
  const AnalyticsState();

  @override
  List<Object?> get props => [];
}

class AnalyticsInitial extends AnalyticsState {
  const AnalyticsInitial();
}

class AnalyticsLoading extends AnalyticsState {
  const AnalyticsLoading();
}

class AnalyticsError extends AnalyticsState {
  final String message;

  const AnalyticsError(this.message);

  @override
  List<Object?> get props => [message];
}

class AnalyticsLoaded extends AnalyticsState {
  final AnalyticsFilter filter;
  final AnalyticsGranularity? trendGranularity;
  final DateTimeRange? trendCustomRange;
  final AnalyticsDashboardData dashboard;
  final AnalyticsRankingsData rankings;
  final AnalyticsRankingLevel rankingLevel;
  final AnalyticsRankingSort rankingSort;
  final AnalyticsExtraViewsData? extraViews;
  final bool isLoadingExtra;
  final bool isRefreshing;
  final bool isTrendLoading;
  final bool isRankingsLoading;
  final int lowStockCount;
  final bool isLowStockAlertEnabled;
  final double totalStockValue;
  final List<Map<String, dynamic>> branches;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> staffMembers;

  const AnalyticsLoaded({
    required this.filter,
    this.trendGranularity = AnalyticsGranularity.day,
    this.trendCustomRange,
    required this.dashboard,
    required this.rankings,
    this.rankingLevel = AnalyticsRankingLevel.item,
    this.rankingSort = AnalyticsRankingSort.units,
    this.extraViews,
    this.isLoadingExtra = false,
    this.isRefreshing = false,
    this.isTrendLoading = false,
    this.isRankingsLoading = false,
    this.lowStockCount = 0,
    this.isLowStockAlertEnabled = true,
    this.totalStockValue = 0.0,
    this.branches = const [],
    this.categories = const [],
    this.staffMembers = const [],
  });

  AnalyticsGranularity get activeTrendGranularity =>
      trendGranularity ?? filter.granularity;

  AnalyticsLoaded copyWith({
    AnalyticsFilter? filter,
    AnalyticsGranularity? trendGranularity,
    DateTimeRange? trendCustomRange,
    bool clearTrendCustomRange = false,
    AnalyticsDashboardData? dashboard,
    AnalyticsRankingsData? rankings,
    AnalyticsRankingLevel? rankingLevel,
    AnalyticsRankingSort? rankingSort,
    AnalyticsExtraViewsData? extraViews,
    bool clearExtraViews = false,
    bool? isLoadingExtra,
    bool? isRefreshing,
    bool? isTrendLoading,
    bool? isRankingsLoading,
    int? lowStockCount,
    bool? isLowStockAlertEnabled,
    double? totalStockValue,
    List<Map<String, dynamic>>? branches,
    List<Map<String, dynamic>>? categories,
    List<Map<String, dynamic>>? staffMembers,
  }) {
    return AnalyticsLoaded(
      filter: filter ?? this.filter,
      trendGranularity: trendGranularity ?? activeTrendGranularity,
      trendCustomRange: clearTrendCustomRange
          ? null
          : (trendCustomRange ?? this.trendCustomRange),
      dashboard: dashboard ?? this.dashboard,
      rankings: rankings ?? this.rankings,
      rankingLevel: rankingLevel ?? this.rankingLevel,
      rankingSort: rankingSort ?? this.rankingSort,
      extraViews: clearExtraViews ? null : (extraViews ?? this.extraViews),
      isLoadingExtra: isLoadingExtra ?? this.isLoadingExtra,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isTrendLoading: isTrendLoading ?? this.isTrendLoading,
      isRankingsLoading: isRankingsLoading ?? this.isRankingsLoading,
      lowStockCount: lowStockCount ?? this.lowStockCount,
      isLowStockAlertEnabled:
          isLowStockAlertEnabled ?? this.isLowStockAlertEnabled,
      totalStockValue: totalStockValue ?? this.totalStockValue,
      branches: branches ?? this.branches,
      categories: categories ?? this.categories,
      staffMembers: staffMembers ?? this.staffMembers,
    );
  }

  @override
  List<Object?> get props => [
        filter,
        trendGranularity,
        trendCustomRange,
        dashboard,
        rankings,
        rankingLevel,
        rankingSort,
        extraViews,
        isLoadingExtra,
        isRefreshing,
        isTrendLoading,
        isRankingsLoading,
        lowStockCount,
        isLowStockAlertEnabled,
        totalStockValue,
        branches,
        categories,
        staffMembers,
      ];

  static bool shouldRebuildOuterPage(
    AnalyticsState previous,
    AnalyticsState current,
  ) {
    if (previous.runtimeType != current.runtimeType) return true;
    if (previous is! AnalyticsLoaded || current is! AnalyticsLoaded) {
      return true;
    }
    return previous.isRefreshing != current.isRefreshing ||
        previous.isLoadingExtra != current.isLoadingExtra ||
        previous.extraViews != current.extraViews ||
        previous.lowStockCount != current.lowStockCount ||
        previous.isLowStockAlertEnabled != current.isLowStockAlertEnabled ||
        previous.totalStockValue != current.totalStockValue ||
        previous.branches != current.branches ||
        previous.categories != current.categories ||
        previous.staffMembers != current.staffMembers ||
        previous.dashboard.dateRange != current.dashboard.dateRange ||
        previous.dashboard.isPrivileged != current.dashboard.isPrivileged ||
        previous.dashboard.kpis != current.dashboard.kpis ||
        previous.dashboard.topItemSummary != current.dashboard.topItemSummary ||
        previous.filter != current.filter;
  }

  static bool shouldRebuildTrendSection(
    AnalyticsState previous,
    AnalyticsState current,
  ) {
    if (previous.runtimeType != current.runtimeType) return true;
    if (previous is! AnalyticsLoaded || current is! AnalyticsLoaded) {
      return true;
    }
    return previous.isTrendLoading != current.isTrendLoading ||
        previous.activeTrendGranularity != current.activeTrendGranularity ||
        previous.trendCustomRange != current.trendCustomRange ||
        previous.dashboard.trend != current.dashboard.trend;
  }

  static bool shouldRebuildRankingsSection(
    AnalyticsState previous,
    AnalyticsState current,
  ) {
    if (previous.runtimeType != current.runtimeType) return true;
    if (previous is! AnalyticsLoaded || current is! AnalyticsLoaded) {
      return true;
    }
    return previous.isRankingsLoading != current.isRankingsLoading ||
        previous.rankingLevel != current.rankingLevel ||
        previous.rankingSort != current.rankingSort ||
        previous.rankings != current.rankings;
  }
}
