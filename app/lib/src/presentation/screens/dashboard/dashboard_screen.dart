import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/export_service.dart';
import 'package:smart_store/src/core/services/pdf_service.dart';
import 'package:smart_store/src/core/utils/csv_helper.dart';
import 'package:smart_store/src/presentation/common/user_avatar.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_bloc.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_event.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_state.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/analytics_filter_bar.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/kpi_comparison_grid.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/ranking_list_card.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/sales_trend_line_chart.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/ledger_header_bar.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _revealController;
  bool _wasLoading = false;
  bool _initializedReveal = false;

  @override
  void initState() {
    super.initState();
    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
  }

  @override
  void dispose() {
    _revealController.dispose();
    super.dispose();
  }

  void _syncHandoffState(bool isLoading) {
    if (!_initializedReveal) {
      _initializedReveal = true;
      _wasLoading = isLoading;
      _revealController.value = isLoading ? 0.0 : 1.0;
      return;
    }

    if (_wasLoading && !isLoading) {
      _wasLoading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _revealController.forward(from: 0.0);
      });
    } else if (!_wasLoading && isLoading) {
      _wasLoading = true;
      _revealController.value = 0.0;
    }
  }

  AnalyticsLoaded _skeletonPlaceholder() {
    final filter = AnalyticsFilter.last30Days();
    return AnalyticsLoaded(
      filter: filter,
      dashboard: AnalyticsDashboardData(
        dateRange: AnalyticsDateRange(
          startDate: formatSqlDate(filter.startDate),
          endDate: formatSqlDate(filter.endDate),
          prevStartDate: '',
          prevEndDate: '',
          days: 30,
        ),
        isPrivileged: false,
        kpis: const AnalyticsKpis(
          totalRevenue: 45000,
          unitsSold: 90,
          ordersCount: 40,
          avgOrderValue: 1125,
          itemsPerBill: 2.25,
        ),
        trend: const [
          AnalyticsTrendPoint(
            bucketDate: '2026-12-01',
            label: '01 Dec',
            revenue: 3500,
          ),
          AnalyticsTrendPoint(
            bucketDate: '2026-12-02',
            label: '02 Dec',
            revenue: 4800,
          ),
          AnalyticsTrendPoint(
            bucketDate: '2026-12-03',
            label: '03 Dec',
            revenue: 4200,
          ),
        ],
      ),
      rankings: const AnalyticsRankingsData(
        level: 'item',
        sortBy: 'units',
        isPrivileged: false,
        totalUnits: 90,
        totalRevenue: 45000,
        rankings: [
          RankingEntry(
            rank: 1,
            key: 'sample-1',
            name: 'Sample Apparel 1',
            subtitle: 'Category',
            unitsSold: 25,
            revenue: 12500,
            sharePct: 28,
          ),
        ],
        notSold: [],
      ),
      totalStockValue: 250000,
    );
  }

  Future<void> _exportCsv(BuildContext context, AnalyticsLoaded state) async {
    try {
      final csv = ExportService.analyticsReportToCsv(
        dashboard: state.dashboard,
        rankings: state.rankings,
        filter: state.filter,
      );
      final name =
          'dashboard_analytics_${state.dashboard.dateRange.startDate}_to_${state.dashboard.dateRange.endDate}.csv';
      downloadCSV(content: csv, filename: name);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Analytics CSV exported')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('CSV export failed: $e')));
      }
    }
  }

  Widget _buildRevealSection({
    required bool isSkeleton,
    required double begin,
    required double end,
    required Widget child,
  }) {
    if (isSkeleton) return child;
    return _HandoffReveal(
      animation: _revealController,
      begin: begin,
      end: end,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AnalyticsBloc, AnalyticsState>(
      buildWhen: AnalyticsLoaded.shouldRebuildOuterPage,
      builder: (context, rawState) {
        if (rawState is AnalyticsError) {
          return Scaffold(
            backgroundColor: AppTheme.background,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rawState.message,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(color: AppTheme.error),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => context.read<AnalyticsBloc>().add(
                        const LoadAnalytics(forceRefresh: true),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final isLoading =
            rawState is AnalyticsInitial || rawState is AnalyticsLoading;
        _syncHandoffState(isLoading);
        final state = rawState is AnalyticsLoaded
            ? rawState
            : _skeletonPlaceholder();

        Widget buildDashboardSections({required bool isSkeleton}) {
          final sections = Column(
            key: ValueKey(
              isSkeleton ? 'dashboard_skeleton' : 'dashboard_content',
            ),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildRevealSection(
                isSkeleton: isSkeleton,
                begin: 0.00,
                end: 0.48,
                child: AnalyticsFilterBar(
                  filter: state.filter,
                  isPrivileged: state.dashboard.isPrivileged,
                  branches: state.branches,
                  categories: state.categories,
                  staffMembers: state.staffMembers,
                  onFilterChanged: (f) => context.read<AnalyticsBloc>().add(
                    UpdateAnalyticsFilter(f),
                  ),
                ),
              ),
              if (!isSkeleton && state.isRefreshing)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              const SizedBox(height: 16),
              if (!isSkeleton && state.dashboard.topItemSummary != null) ...[
                _buildRevealSection(
                  isSkeleton: isSkeleton,
                  begin: 0.06,
                  end: 0.54,
                  child: _buildSummaryInsight(state.dashboard.topItemSummary!),
                ),
                const SizedBox(height: 16),
              ],
              _buildRevealSection(
                isSkeleton: isSkeleton,
                begin: 0.08,
                end: 0.58,
                child: KpiComparisonGrid(
                  kpis: state.dashboard.kpis,
                  isPrivileged: state.dashboard.isPrivileged,
                  periodDays: state.dashboard.dateRange.days,
                ),
              ),
              const SizedBox(height: 16),
              _buildRevealSection(
                isSkeleton: isSkeleton,
                begin: 0.16,
                end: 0.68,
                child: _buildInventoryHealthStrip(context, state),
              ),
              const SizedBox(height: 20),
              _buildRevealSection(
                isSkeleton: isSkeleton,
                begin: 0.24,
                end: 0.80,
                child: isSkeleton
                    ? SalesTrendLineChart(
                        trend: state.dashboard.trend,
                        granularity: state.activeTrendGranularity,
                        customRange: state.trendCustomRange,
                        subtitle: SalesTrendLineChart.independentWindowLabel(
                          state.activeTrendGranularity,
                          customRange: state.trendCustomRange,
                        ),
                        isLoading: false,
                        onGranularityChanged: (_) {},
                        onCustomRangeChanged: (_) {},
                      )
                    : BlocBuilder<AnalyticsBloc, AnalyticsState>(
                        buildWhen: AnalyticsLoaded.shouldRebuildTrendSection,
                        builder: (context, trendRawState) {
                          final trendState = trendRawState is AnalyticsLoaded
                              ? trendRawState
                              : state;
                          return SalesTrendLineChart(
                            trend: trendState.dashboard.trend,
                            granularity: trendState.activeTrendGranularity,
                            customRange: trendState.trendCustomRange,
                            subtitle:
                                SalesTrendLineChart.independentWindowLabel(
                                  trendState.activeTrendGranularity,
                                  customRange: trendState.trendCustomRange,
                                ),
                            isLoading: trendState.isTrendLoading,
                            onGranularityChanged: (g) => context
                                .read<AnalyticsBloc>()
                                .add(ChangeTrendGranularity(g)),
                            onCustomRangeChanged: (range) => context
                                .read<AnalyticsBloc>()
                                .add(ChangeTrendRange(range)),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 20),
              _buildRevealSection(
                isSkeleton: isSkeleton,
                begin: 0.32,
                end: 0.96,
                child: isSkeleton
                    ? RankingListCard(
                        rankings: state.rankings,
                        level: state.rankingLevel,
                        sortBy: state.rankingSort,
                        isLoading: false,
                        onLevelChanged: (_) {},
                        onSortChanged: (_) {},
                        onEntryTap: (_) {},
                        onNotSoldTap: (_) {},
                      )
                    : BlocBuilder<AnalyticsBloc, AnalyticsState>(
                        buildWhen: AnalyticsLoaded.shouldRebuildRankingsSection,
                        builder: (context, rankRawState) {
                          final rankState = rankRawState is AnalyticsLoaded
                              ? rankRawState
                              : state;
                          return RankingListCard(
                            rankings: rankState.rankings,
                            level: rankState.rankingLevel,
                            sortBy: rankState.rankingSort,
                            isLoading: rankState.isRankingsLoading,
                            onLevelChanged: (l) => context
                                .read<AnalyticsBloc>()
                                .add(ChangeRankingLevel(l)),
                            onSortChanged: (s) => context
                                .read<AnalyticsBloc>()
                                .add(ChangeRankingSort(s)),
                            onEntryTap: (entry) {
                              if (entry.id == null || entry.id!.isEmpty) return;
                              if (rankState.rankingLevel ==
                                  AnalyticsRankingLevel.category) {
                                context.push(
                                  '/analytics/category/${entry.id}?name=${Uri.encodeComponent(entry.name)}',
                                );
                              } else {
                                context.push('/analytics/item/${entry.id}');
                              }
                            },
                            onNotSoldTap: (item) =>
                                context.push('/analytics/item/${item.itemId}'),
                          );
                        },
                      ),
              ),
            ],
          );

          if (!isSkeleton) return sections;

          return Skeletonizer(
            enabled: true,
            ignoreContainers: false,
            containersColor: const Color(0xFFE5EEF8),
            effect: const ShimmerEffect(
              baseColor: Color(0xFFE5EEF8),
              highlightColor: Color(0xFFFAFDFE),
              duration: Duration(milliseconds: 1150),
            ),
            child: sections,
          );
        }

        return Scaffold(
          backgroundColor: AppTheme.background,
          body: Column(
            children: [
              _buildTopBar(context, state, isLoading),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    context.read<AnalyticsBloc>().add(
                      const LoadAnalytics(forceRefresh: true),
                    );
                  },
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 20,
                    ),
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 18),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 340),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        layoutBuilder: (currentChild, previousChildren) {
                          return Stack(
                            alignment: Alignment.topCenter,
                            children: [...previousChildren, ?currentChild],
                          );
                        },
                        child: buildDashboardSections(isSkeleton: isLoading),
                      ),
                      const SizedBox(height: 28),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AnalyticsLoaded state,
    bool isLoading,
  ) {
    return Container(
      color: AppTheme.background,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 14),
          child: Row(
            children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: AuthProvider.of(context),
                  builder: (context, _) {
                    final user = AuthProvider.of(context).currentUser;
                    final fullName =
                        (user?.name != null && user!.name!.trim().isNotEmpty)
                        ? user.name!.trim()
                        : (user?.email.split('@').first ?? 'User');

                    return Tooltip(
                      message: 'View & Edit Profile',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => context.push('/profile'),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: UserAvatar(
                                avatarUrl: user?.avatarUrl,
                                name: fullName,
                                role: user?.role ?? 'staff',
                                radius: 17,
                                borderColor: AppTheme.accent.withValues(
                                  alpha: 0.7,
                                ),
                                borderWidth: 1.5,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: kLedgerHeaderTitleColor,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    DateFormat(
                                      'EEEE, dd MMM yyyy',
                                    ).format(DateTime.now()),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: AppTheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (!isLoading)
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.ios_share_rounded,
                    color: kLedgerHeaderActionColor,
                  ),
                  tooltip: 'Export Analytics',
                  onSelected: (val) {
                    final raw = context.read<AnalyticsBloc>().state;
                    final latest = raw is AnalyticsLoaded ? raw : state;
                    if (val == 'csv') _exportCsv(context, latest);
                    if (val == 'pdf') {
                      PdfService.generateAndShareAnalyticsReportPdf(
                        dashboard: latest.dashboard,
                        rankings: latest.rankings,
                        extraViews: latest.extraViews,
                        filter: latest.filter,
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                    PopupMenuItem(value: 'pdf', child: Text('Export PDF')),
                  ],
                ),
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: kLedgerHeaderActionColor,
                ),
                tooltip: 'Refresh',
                onPressed: () => context.read<AnalyticsBloc>().add(
                  const LoadAnalytics(forceRefresh: true),
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.settings_outlined,
                  color: kLedgerHeaderActionColor,
                ),
                tooltip: 'Settings',
                onPressed: () => context.push('/settings'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Text(
          'Executive Dashboard',
          style: GoogleFonts.rubik(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryInsight(TopItemSummary top) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_rounded,
            size: 18,
            color: AppTheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Top item in period: ${top.itemName} (${top.unitsSold} sold • ₹${NumberFormat('#,##,##0', 'en_IN').format(top.revenue)})',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInventoryHealthStrip(
    BuildContext context,
    AnalyticsLoaded state,
  ) {
    final showStockValue = state.dashboard.isPrivileged;
    final showLowStock = state.isLowStockAlertEnabled;
    if (!showStockValue && !showLowStock) return const SizedBox.shrink();

    final lowStockAccent = state.lowStockCount > 0
        ? AppTheme.error
        : const Color(0xFF15803D);
    final lowStockBg = state.lowStockCount > 0
        ? const Color(0xFFFFF5F5)
        : const Color(0xFFECFDF5);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showStockValue)
            Expanded(
              child: _InteractiveHealthCard(
                label: 'STOCK VALUE',
                value:
                    '₹${NumberFormat('#,##,##0', 'en_IN').format(state.totalStockValue)}',
                icon: Icons.inventory_2_outlined,
                accentColor: const Color.fromARGB(255, 3, 79, 161),
                valueColor: AppTheme.primary,
                valueFontSize: 18,
                backgroundColor: const Color.fromARGB(255, 232, 252, 253),
                onTap: () => context.push('/stock-value'),
              ),
            ),
          if (showStockValue && showLowStock) const SizedBox(width: 10),
          if (showLowStock)
            Expanded(
              child: _InteractiveHealthCard(
                label: 'LOW STOCK',
                value: '${state.lowStockCount} items',
                icon: Icons.warning_amber_rounded,
                accentColor: lowStockAccent,
                valueColor: lowStockAccent,
                valueFontSize: 17,
                backgroundColor: lowStockBg,
                onTap: () => context.push('/inventory?low_stock=true'),
              ),
            ),
        ],
      ),
    );
  }
}

class _InteractiveHealthCard extends StatefulWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accentColor;
  final Color valueColor;
  final double valueFontSize;
  final Color backgroundColor;
  final VoidCallback onTap;

  const _InteractiveHealthCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
    required this.valueColor,
    required this.valueFontSize,
    required this.backgroundColor,
    required this.onTap,
  });

  @override
  State<_InteractiveHealthCard> createState() => _InteractiveHealthCardState();
}

class _InteractiveHealthCardState extends State<_InteractiveHealthCard> {
  bool _isPressed = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.accentColor.withValues(
      alpha: _isHovered ? 0.65 : 0.35,
    );

    return AnimatedScale(
      scale: _isPressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: _isHovered ? 1.4 : 1.0),
          boxShadow: [
            BoxShadow(
              color: widget.accentColor.withValues(
                alpha: _isHovered ? 0.14 : 0.06,
              ),
              blurRadius: _isHovered ? 10 : 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: widget.backgroundColor,
          borderRadius: BorderRadius.circular(15),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            mouseCursor: SystemMouseCursors.click,
            splashColor: widget.accentColor.withValues(alpha: 0.16),
            highlightColor: widget.accentColor.withValues(alpha: 0.08),
            hoverColor: widget.accentColor.withValues(alpha: 0.05),
            onTapDown: (_) => setState(() => _isPressed = true),
            onTapUp: (_) => setState(() => _isPressed = false),
            onTapCancel: () => setState(() => _isPressed = false),
            onHover: (hovered) => setState(() => _isHovered = hovered),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Row(
                children: [
                  Icon(widget.icon, color: widget.accentColor, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primary,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            widget.value,
                            style: GoogleFonts.outfit(
                              fontSize: widget.valueFontSize,
                              fontWeight: FontWeight.w800,
                              color: widget.valueColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 13,
                    color: widget.accentColor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HandoffReveal extends StatelessWidget {
  final Animation<double> animation;
  final double begin;
  final double end;
  final Widget child;

  const _HandoffReveal({
    required this.animation,
    required this.begin,
    required this.end,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(begin, end, curve: Curves.easeOutCubic),
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.035),
      end: Offset.zero,
    ).animate(curved);

    return FadeTransition(
      opacity: curved,
      child: SlideTransition(position: slide, child: child),
    );
  }
}
