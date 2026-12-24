import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:smart_store/src/core/models/analytics_models.dart';

abstract class AnalyticsEvent extends Equatable {
  const AnalyticsEvent();

  @override
  List<Object?> get props => [];
}

class LoadAnalytics extends AnalyticsEvent {
  final bool forceRefresh;
  final bool loadExtraViews;

  const LoadAnalytics({
    this.forceRefresh = false,
    this.loadExtraViews = false,
  });

  @override
  List<Object?> get props => [forceRefresh, loadExtraViews];
}

class UpdateAnalyticsFilter extends AnalyticsEvent {
  final AnalyticsFilter filter;
  final bool loadExtraViews;

  const UpdateAnalyticsFilter(
    this.filter, {
    this.loadExtraViews = false,
  });

  @override
  List<Object?> get props => [filter, loadExtraViews];
}

class ChangeTrendGranularity extends AnalyticsEvent {
  final AnalyticsGranularity granularity;

  const ChangeTrendGranularity(this.granularity);

  @override
  List<Object?> get props => [granularity];
}

class ChangeTrendRange extends AnalyticsEvent {
  final DateTimeRange? range;

  const ChangeTrendRange(this.range);

  @override
  List<Object?> get props => [range];
}

class ChangeRankingLevel extends AnalyticsEvent {
  final AnalyticsRankingLevel level;

  const ChangeRankingLevel(this.level);

  @override
  List<Object?> get props => [level];
}

class ChangeRankingSort extends AnalyticsEvent {
  final AnalyticsRankingSort sortBy;

  const ChangeRankingSort(this.sortBy);

  @override
  List<Object?> get props => [sortBy];
}

class LoadExtraAnalyticsViews extends AnalyticsEvent {
  final bool forceRefresh;

  const LoadExtraAnalyticsViews({this.forceRefresh = false});

  @override
  List<Object?> get props => [forceRefresh];
}

class SyncAnalyticsBranch extends AnalyticsEvent {
  final String? branchName;

  const SyncAnalyticsBranch(this.branchName);

  @override
  List<Object?> get props => [branchName];
}
