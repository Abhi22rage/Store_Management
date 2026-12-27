import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_state.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/analytics_filter_bar.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/kpi_comparison_grid.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/ranking_list_card.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/sales_trend_line_chart.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/size_variant_heatmap.dart';
import 'package:smart_store/src/presentation/screens/dashboard/widgets/custom_range_picker.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );
  }

  group('KpiComparisonGrid', () {
    testWidgets('shows Gross Profit for owner and hides it for staff', (
      tester,
    ) async {
      const ownerKpis = AnalyticsKpis(
        totalRevenue: 25000,
        revenueChangePct: 12.5,
        unitsSold: 50,
        ordersCount: 20,
        avgOrderValue: 1250,
        itemsPerBill: 2.5,
        grossProfit: 7500,
        profitMargin: 30.0,
        profitChangePct: 8.0,
      );

      await tester.pumpWidget(
        wrap(
          const KpiComparisonGrid(
            kpis: ownerKpis,
            isPrivileged: true,
            periodDays: 7,
          ),
        ),
      );
      expect(find.text('TOTAL REVENUE'), findsOneWidget);
      expect(find.text('GROSS PROFIT & MARGIN'), findsOneWidget);
      expect(find.text('30.0% Margin'), findsOneWidget);

      await tester.pumpWidget(
        wrap(
          const KpiComparisonGrid(
            kpis: ownerKpis,
            isPrivileged: false,
            periodDays: 7,
          ),
        ),
      );
      expect(find.text('TOTAL REVENUE'), findsOneWidget);
      expect(find.text('GROSS PROFIT & MARGIN'), findsNothing);
    });
  });

  group('SalesTrendLineChart', () {
    testWidgets('shows empty state when no sales in range', (tester) async {
      await tester.pumpWidget(
        wrap(
          SalesTrendLineChart(
            trend: const [
              AnalyticsTrendPoint(
                bucketDate: '2026-12-01',
                label: '01 Dec',
                revenue: 0,
              ),
            ],
            granularity: AnalyticsGranularity.day,
            onGranularityChanged: (_) {},
          ),
        ),
      );

      expect(find.text('No sales in this range'), findsOneWidget);
      expect(find.text('Day'), findsOneWidget);
      expect(find.text('Week'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
    });

    testWidgets('shows all 12 months Jan through Dec in month granularity', (tester) async {
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final trend = List.generate(
        12,
        (i) => AnalyticsTrendPoint(
          bucketDate: '2026-${(i + 1).toString().padLeft(2, '0')}-01',
          label: "${months[i]} '26",
          revenue: (i + 1) * 100.0,
        ),
      );

      await tester.pumpWidget(
        wrap(
          SalesTrendLineChart(
            trend: trend,
            granularity: AnalyticsGranularity.month,
            onGranularityChanged: (_) {},
          ),
        ),
      );

      for (final m in months) {
        expect(find.text(m), findsOneWidget);
      }
    });

    testWidgets('shows Y-axis labels in steps of 1k (0, 1k, 2k, 3k)', (tester) async {
      await tester.pumpWidget(
        wrap(
          SalesTrendLineChart(
            trend: const [
              AnalyticsTrendPoint(bucketDate: '2026-12-08', label: '08 Dec', revenue: 820),
              AnalyticsTrendPoint(bucketDate: '2026-12-16', label: '16 Dec', revenue: 1700),
              AnalyticsTrendPoint(bucketDate: '2026-12-23', label: '23 Dec', revenue: 2450),
            ],
            granularity: AnalyticsGranularity.day,
            onGranularityChanged: (_) {},
          ),
        ),
      );

      expect(find.text('0'), findsOneWidget);
      expect(find.text('1k'), findsOneWidget);
      expect(find.text('2k'), findsOneWidget);
      expect(find.text('3k'), findsOneWidget);
      expect(find.text('2.0k'), findsNothing);
    });

    test('computeYAxis keeps 1k steps up to 6k and scales cleanly above', () {
      expect(SalesTrendLineChart.computeYAxis(820), (yMax: 1000.0, step: 1000.0));
      expect(SalesTrendLineChart.computeYAxis(1700), (yMax: 2000.0, step: 1000.0));
      expect(SalesTrendLineChart.computeYAxis(5400), (yMax: 6000.0, step: 1000.0));
      expect(SalesTrendLineChart.computeYAxis(8500), (yMax: 10000.0, step: 2000.0));
      expect(SalesTrendLineChart.formatAxisLabel(1000), '1k');
      expect(SalesTrendLineChart.formatAxisLabel(2000), '2k');
      expect(SalesTrendLineChart.formatAxisLabel(3000), '3k');
      expect(SalesTrendLineChart.formatAxisLabel(100000), '1L');
    });
  });

  group('RankingListCard', () {
    testWidgets('hides Profit toggle for staff and expands Not Sold list', (
      tester,
    ) async {
      const rankings = AnalyticsRankingsData(
        level: 'item',
        sortBy: 'units',
        isPrivileged: false,
        totalUnits: 20,
        totalRevenue: 10000,
        rankings: [
          RankingEntry(
            rank: 1,
            key: 'i-1',
            id: 'i-1',
            name: 'Polo Shirt',
            subtitle: 'Tops',
            unitsSold: 20,
            revenue: 10000,
            sharePct: 100,
          ),
        ],
        notSold: [
          NotSoldItem(
            itemId: 'i-2',
            itemName: 'Linen Blazer',
            categoryName: 'Outerwear',
            currentStock: 8,
          ),
        ],
      );

      await tester.pumpWidget(
        wrap(
          RankingListCard(
            rankings: rankings,
            level: AnalyticsRankingLevel.item,
            sortBy: AnalyticsRankingSort.units,
            onLevelChanged: (_) {},
            onSortChanged: (_) {},
          ),
        ),
      );

      expect(find.text('Polo Shirt'), findsOneWidget);
      expect(find.text('Profit'), findsNothing);
      expect(find.text('Not sold in this period (1)'), findsOneWidget);

      await tester.tap(find.text('Not sold in this period (1)'));
      await tester.pump();
      expect(find.text('Linen Blazer'), findsOneWidget);
    });
  });

  group('SizeVariantHeatmap', () {
    testWidgets('renders color x sorted size matrix cells and tap summary', (
      tester,
    ) async {
      const cells = [
        HeatmapCell(
          skuId: '1',
          variantName: 'Blue',
          size: 'XL',
          currentStock: 3,
          unitsSold: 2,
          revenue: 1200,
        ),
        HeatmapCell(
          skuId: '2',
          variantName: 'Blue',
          size: 'S',
          currentStock: 10,
          unitsSold: 4,
          revenue: 2400,
        ),
        HeatmapCell(
          skuId: '3',
          variantName: 'Black',
          size: 'M',
          currentStock: 5,
          unitsSold: 15,
          revenue: 9000,
        ),
      ];

      await tester.pumpWidget(wrap(const SizeVariantHeatmap(cells: cells)));

      expect(find.text('Size × Variant Matrix'), findsOneWidget);
      expect(find.text('Blue'), findsOneWidget);
      expect(find.text('Black'), findsOneWidget);
      expect(find.text('S'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('XL'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);

      await tester.tap(find.text('15'));
      await tester.pump();
      expect(find.textContaining('Black • Size M: 15 sold'), findsOneWidget);
    });
  });

  group('Section-level loading and rebuild scoping', () {
    testWidgets('SalesTrendLineChart and RankingListCard show section loader when isLoading is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              SalesTrendLineChart(
                trend: const [
                  AnalyticsTrendPoint(bucketDate: '2026-12-08', label: '08 Dec', revenue: 500),
                ],
                granularity: AnalyticsGranularity.day,
                isLoading: true,
                onGranularityChanged: (_) {},
              ),
              RankingListCard(
                rankings: const AnalyticsRankingsData(
                  level: 'item',
                  sortBy: 'units',
                  isPrivileged: false,
                  totalUnits: 1,
                  totalRevenue: 500,
                  rankings: [
                    RankingEntry(
                      rank: 1,
                      key: '1',
                      id: '1',
                      name: 'Pants',
                      subtitle: 'Apparel',
                      unitsSold: 1,
                      revenue: 500,
                      sharePct: 100,
                    ),
                  ],
                  notSold: [],
                ),
                level: AnalyticsRankingLevel.item,
                sortBy: AnalyticsRankingSort.units,
                isLoading: true,
                onLevelChanged: (_) {},
                onSortChanged: (_) {},
              ),
            ],
          ),
        ),
      );

      // 2 LinearProgressIndicators: 1 inside SalesTrendLineChart, 1 inside RankingListCard header + 1 bar per row = 3 total
      expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
    });

    test('AnalyticsLoaded rebuild predicates isolate Trend and Rankings from outer page', () {
      final baseFilter = AnalyticsFilter.last30Days();
      final baseDash = AnalyticsDashboardData(
        dateRange: AnalyticsDateRange(
          startDate: formatSqlDate(baseFilter.startDate),
          endDate: formatSqlDate(baseFilter.endDate),
          prevStartDate: '',
          prevEndDate: '',
          days: 30,
        ),
        isPrivileged: true,
        kpis: const AnalyticsKpis(
          totalRevenue: 1000,
          unitsSold: 2,
          ordersCount: 1,
          avgOrderValue: 1000,
          itemsPerBill: 2,
        ),
        trend: const [
          AnalyticsTrendPoint(bucketDate: '2026-12-08', label: '08 Dec', revenue: 1000),
        ],
      );
      const baseRankings = AnalyticsRankingsData(
        level: 'item',
        sortBy: 'units',
        isPrivileged: true,
        totalUnits: 2,
        totalRevenue: 1000,
        rankings: [],
        notSold: [],
      );
      final base = AnalyticsLoaded(
        filter: baseFilter,
        dashboard: baseDash,
        rankings: baseRankings,
      );

      final trendOnlyLoading = base.copyWith(
        isTrendLoading: true,
        trendGranularity: AnalyticsGranularity.month,
      );
      expect(AnalyticsLoaded.shouldRebuildOuterPage(base, trendOnlyLoading), isFalse);
      expect(AnalyticsLoaded.shouldRebuildTrendSection(base, trendOnlyLoading), isTrue);
      expect(AnalyticsLoaded.shouldRebuildRankingsSection(base, trendOnlyLoading), isFalse);

      final rankOnlyLoading = base.copyWith(
        isRankingsLoading: true,
        rankingLevel: AnalyticsRankingLevel.category,
      );
      expect(AnalyticsLoaded.shouldRebuildOuterPage(base, rankOnlyLoading), isFalse);
      expect(AnalyticsLoaded.shouldRebuildTrendSection(base, rankOnlyLoading), isFalse);
      expect(AnalyticsLoaded.shouldRebuildRankingsSection(base, rankOnlyLoading), isTrue);

      final fullRefresh = base.copyWith(isRefreshing: true);
      expect(AnalyticsLoaded.shouldRebuildOuterPage(base, fullRefresh), isTrue);
    });
  });

  group('AnalyticsFilterBar', () {
    testWidgets('Today, 7D, and This Month chips emit expected date ranges', (
      tester,
    ) async {
      final captured = <AnalyticsFilter>[];
      final filter = AnalyticsFilter.last30Days();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      await tester.pumpWidget(
        wrap(
          AnalyticsFilterBar(
            filter: filter,
            isPrivileged: true,
            branches: const [
              {'id': 'b1', 'name': 'Main Store'},
            ],
            categories: const [
              {'id': 'c1', 'name': 'Apparel'},
            ],
            staffMembers: const [
              {'id': 's1', 'name': 'Ajit'},
            ],
            onFilterChanged: captured.add,
          ),
        ),
      );

      expect(find.text('All Branches'), findsNothing);
      expect(find.text('All Categories'), findsNothing);
      expect(find.text('All Staff'), findsNothing);
      expect(find.text('All Payments'), findsOneWidget);

      await tester.tap(find.text('Today'));
      await tester.pump();
      expect(captured.last.startDate, today);
      expect(captured.last.endDate, today);

      await tester.tap(find.text('7D'));
      await tester.pump();
      expect(
        captured.last.startDate,
        DateTime(today.year, today.month, today.day - 6),
      );
      expect(captured.last.endDate, today);

      await tester.tap(find.text('This Month'));
      await tester.pump();
      expect(captured.last.startDate, DateTime(today.year, today.month, 1));
      expect(captured.last.endDate, today);
    });
  });

  group('CustomRangePicker', () {
    testWidgets('supports both Single Date and Date Range modes', (tester) async {
      DateTimeRange? picked;
      final d1 = DateTime(2026, 12, 5);
      final d2 = DateTime(2026, 12, 11);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await showDialog<DateTimeRange>(
                    context: ctx,
                    builder: (_) => CustomRangePicker(
                      initialStart: d1,
                      initialEnd: d2,
                    ),
                  );
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Starts in Date Range mode when initialStart != initialEnd
      expect(find.text('START DATE'), findsOneWidget);
      expect(find.text('END DATE'), findsOneWidget);

      // Switch to Single Date mode
      await tester.tap(find.text('Single Date'));
      await tester.pumpAndSettle();
      expect(find.text('SELECT DATE'), findsOneWidget);
      expect(find.text('END DATE'), findsNothing);

      await tester.tap(find.text('APPLY'));
      await tester.pumpAndSettle();
      expect(picked, DateTimeRange(start: d1, end: d1));

      // Re-open starting with single day, then switch to Date Range
      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Date Range'));
      await tester.pumpAndSettle();
      expect(find.text('START DATE'), findsOneWidget);
      expect(find.text('END DATE'), findsOneWidget);

      await tester.tap(find.text('APPLY'));
      await tester.pumpAndSettle();
      expect(picked, DateTimeRange(start: d1, end: d2));
    });

    testWidgets('SalesTrendLineChart custom range selector picks range and resets', (
      tester,
    ) async {
      DateTimeRange? selectedRange;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => wrap(
            SalesTrendLineChart(
              trend: const [
                AnalyticsTrendPoint(
                  bucketDate: '2026-12-08',
                  label: '08 Dec',
                  revenue: 500,
                ),
              ],
              granularity: AnalyticsGranularity.day,
              customRange: selectedRange,
              onGranularityChanged: (_) {},
              onCustomRangeChanged: (r) => setState(() => selectedRange = r),
            ),
          ),
        ),
      );

      expect(find.text('Last 30 days'), findsOneWidget);
      expect(find.text('Reset'), findsNothing);

      await tester.tap(find.text('Last 30 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Single Date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('APPLY'));
      await tester.pumpAndSettle();

      expect(selectedRange, isNotNull);
      expect(selectedRange!.start, selectedRange!.end);
      expect(find.text('Reset'), findsOneWidget);

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(selectedRange, isNull);
      expect(find.text('Last 30 days'), findsOneWidget);
    });

    testWidgets('SalesTrendLineChart displays full date when tapping a day point', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          SalesTrendLineChart(
            trend: const [
              AnalyticsTrendPoint(
                bucketDate: '2026-10-13',
                label: '13 Oct',
                revenue: 600,
                units: 2,
              ),
            ],
            granularity: AnalyticsGranularity.day,
            onGranularityChanged: (_) {},
          ),
        ),
      );

      await tester.tap(find.byType(GestureDetector).last);
      await tester.pump();
      expect(find.text('13 Oct 2026: ₹600 • 2 units'), findsOneWidget);
    });
  });
}
