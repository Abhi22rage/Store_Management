import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/export_service.dart';
import 'package:smart_store/src/core/services/pdf_service.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_bloc.dart';

void main() {
  Map<String, dynamic> sampleDashboardJson({required bool privileged}) {
    return {
      'date_range': {
        'start_date': '2026-11-09',
        'end_date': '2026-12-08',
        'prev_start_date': '2026-10-10',
        'prev_end_date': '2026-11-08',
        'days': 30,
        'timezone': 'Asia/Kolkata',
      },
      'is_privileged': privileged,
      'kpis': {
        'total_revenue': 48500.0,
        'prev_total_revenue': 40000.0,
        'revenue_change_pct': 21.3,
        'units_sold': 95,
        'prev_units_sold': 80,
        'units_change_pct': 18.8,
        'orders_count': 42,
        'prev_orders_count': 35,
        'orders_change_pct': 20.0,
        'avg_order_value': 1154.76,
        'prev_avg_order_value': 1142.86,
        'aov_change_pct': 1.0,
        'items_per_bill': 2.26,
        'prev_items_per_bill': 2.29,
        'ipb_change_pct': -1.3,
        'gross_profit': privileged ? 14200.0 : null,
        'prev_gross_profit': privileged ? 11000.0 : null,
        'profit_change_pct': privileged ? 29.1 : null,
        'profit_margin': privileged ? 29.3 : null,
        'prev_profit_margin': privileged ? 27.5 : null,
        'margin_change_pct': privileged ? 1.8 : null,
      },
      'trend': [
        {
          'bucket_date': '2026-12-07',
          'label': '07 Dec',
          'revenue': 5200.0,
          'units': 10,
          'orders': 4,
          'profit': privileged ? 1500.0 : null,
        },
      ],
      'top_item_summary': {
        'item_id': 'item-1',
        'item_name': 'Cotton T-Shirt',
        'units_sold': 35,
        'revenue': 14000.0,
      },
    };
  }

  Map<String, dynamic> sampleRankingsJson({required bool privileged}) {
    return {
      'level': 'item',
      'sort_by': 'units',
      'is_privileged': privileged,
      'totals': {
        'units_sold': 95,
        'revenue': 48500.0,
        'profit': privileged ? 14200.0 : null,
      },
      'rankings': [
        {
          'rank': 1,
          'key': 'item-1',
          'id': 'item-1',
          'name': 'Cotton T-Shirt',
          'subtitle': 'Tops',
          'has_variants': true,
          'units_sold': 35,
          'revenue': 14000.0,
          'profit': privileged ? 4200.0 : null,
          'share_pct': 36.8,
        },
      ],
      'not_sold': [
        {
          'item_id': 'item-9',
          'item_name': 'Winter Jacket',
          'category_name': 'Outerwear',
          'current_stock': 12,
          'stock_value': privileged ? 9600.0 : null,
        },
      ],
    };
  }

  group('AnalyticsFilter', () {
    test('formats SQL dates cleanly and updates cacheKey on changes', () {
      final f1 = AnalyticsFilter(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 8),
        branchId: 'b-1',
        granularity: AnalyticsGranularity.day,
      );
      expect(formatSqlDate(f1.startDate), '2026-12-01');
      expect(f1.cacheKey, '2026-12-01|2026-12-08|b-1|all|all|all|day');

      final f2 = f1.copyWith(
        granularity: AnalyticsGranularity.week,
        paymentMethod: 'UPI',
      );
      expect(f2.cacheKey, '2026-12-01|2026-12-08|b-1|all|UPI|all|week');
    });
  });

  group('Analytics DTO parsing', () {
    test('parses privileged owner dashboard & rankings', () {
      final dash = AnalyticsDashboardData.fromJson(
        sampleDashboardJson(privileged: true),
      );
      expect(dash.isPrivileged, isTrue);
      expect(dash.kpis.totalRevenue, 48500.0);
      expect(dash.kpis.grossProfit, 14200.0);
      expect(dash.kpis.profitMargin, 29.3);
      expect(dash.topItemSummary?.itemName, 'Cotton T-Shirt');
      expect(dash.trend.single.profit, 1500.0);

      final rank = AnalyticsRankingsData.fromJson(
        sampleRankingsJson(privileged: true),
      );
      expect(rank.rankings.single.profit, 4200.0);
      expect(rank.notSold.single.stockValue, 9600.0);
    });

    test('preserves null cost/profit fields for non-privileged staff', () {
      final dash = AnalyticsDashboardData.fromJson(
        sampleDashboardJson(privileged: false),
      );
      expect(dash.isPrivileged, isFalse);
      expect(dash.kpis.grossProfit, isNull);
      expect(dash.kpis.profitMargin, isNull);
      expect(dash.trend.single.profit, isNull);

      final rank = AnalyticsRankingsData.fromJson(
        sampleRankingsJson(privileged: false),
      );
      expect(rank.totalProfit, isNull);
      expect(rank.rankings.single.profit, isNull);
      expect(rank.notSold.single.stockValue, isNull);
    });

    test('parses item drilldown and extra views', () {
      final drill = ItemDrilldownData.fromJson({
        'is_privileged': true,
        'item': {
          'id': 'item-1',
          'item_name': 'Cotton T-Shirt',
          'category_name': 'Tops',
          'has_variants': true,
          'show_heatmap': true,
          'current_stock': 40,
          'units_sold': 35,
          'revenue': 14000.0,
          'profit': 4200.0,
        },
        'variants': [
          {
            'variant_name': 'Black',
            'current_stock': 20,
            'units_sold': 21,
            'revenue': 8400.0,
            'profit': 2520.0,
          },
        ],
        'heatmap': [
          {
            'sku_id': 'sku-1',
            'variant_name': 'Black',
            'size': 'M',
            'current_stock': 5,
            'units_sold': 15,
            'revenue': 6000.0,
          },
        ],
        'trend': [],
      });
      expect(drill.item?.hasVariants, isTrue);
      expect(drill.variants.single.variantName, 'Black');
      expect(drill.heatmap.single.size, 'M');

      final extra = AnalyticsExtraViewsData.fromJson({
        'is_privileged': false,
        'category_share': [
          {
            'category_name': 'Tops',
            'units_sold': 35,
            'revenue': 14000.0,
            'share_pct': 60.0,
          },
        ],
        'sell_through': [],
        'slow_movers': {'days_30': [], 'days_60': [], 'days_90': []},
        'low_stock_best_sellers': [],
        'size_curve': [],
        'peak_times': [],
        'discounts_and_returns': {
          'returns_supported': false,
          'total_discount': 250.0,
          'avg_discount_pct': 1.5,
          'by_category': [],
          'by_item': [],
        },
        'branch_comparison': [],
        'staff_sales': null,
      });
      expect(extra.staffSales, isNull);
      expect(extra.categoryShare.single.sharePct, 60.0);
      expect(extra.discountsAndReturns.totalDiscount, 250.0);
    });
  });

  group('Analytics CSV & PDF Exports', () {
    test('CSV export includes profit for owner and hides it for staff', () {
      final ownerDash = AnalyticsDashboardData.fromJson(
        sampleDashboardJson(privileged: true),
      );
      final ownerRank = AnalyticsRankingsData.fromJson(
        sampleRankingsJson(privileged: true),
      );
      final ownerCsv = ExportService.analyticsReportToCsv(
        dashboard: ownerDash,
        rankings: ownerRank,
      );
      expect(ownerCsv, contains('Gross Profit'));
      expect(ownerCsv, contains('Stock Value'));
      expect(ownerCsv, contains('Cotton T-Shirt'));

      final staffDash = AnalyticsDashboardData.fromJson(
        sampleDashboardJson(privileged: false),
      );
      final staffRank = AnalyticsRankingsData.fromJson(
        sampleRankingsJson(privileged: false),
      );
      final staffCsv = ExportService.analyticsReportToCsv(
        dashboard: staffDash,
        rankings: staffRank,
      );
      expect(staffCsv, isNot(contains('Gross Profit')));
      expect(staffCsv, isNot(contains('Stock Value')));
      expect(staffCsv, contains('Total Revenue'));
    });

    test('PDF export generates valid non-empty PDF bytes', () async {
      final dash = AnalyticsDashboardData.fromJson(
        sampleDashboardJson(privileged: true),
      );
      final rank = AnalyticsRankingsData.fromJson(
        sampleRankingsJson(privileged: true),
      );
      final bytes = await PdfService.buildAnalyticsReportPdfBytes(
        dashboard: dash,
        rankings: rank,
        storeName: 'Popular Collection',
      );
      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('ApiService.toUtcIsoString normalizes local timestamps to UTC', () {
      final localEvening = DateTime(2026, 12, 8, 21, 32);
      final normalized = ApiService.toUtcIsoString(localEvening);

      expect(normalized, isNotNull);
      expect(normalized, endsWith('Z'));
      expect(normalized, localEvening.toUtc().toIso8601String());

      final parsedString = ApiService.toUtcIsoString('2026-12-08T21:32:00.000');
      expect(parsedString, endsWith('Z'));
      expect(
        parsedString,
        DateTime.parse('2026-12-08T21:32:00.000').toUtc().toIso8601String(),
      );
    });

    test('DataRepository.invalidateAnalytics increments analyticsVersion', () {
      final repo = DataRepository();
      final before = repo.analyticsVersion.value;
      repo.invalidateAnalytics();
      expect(repo.analyticsVersion.value, before + 1);
    });

    test('AnalyticsBloc.normalizeFullYearMonthlyTrend fills all 12 months Jan to Dec', () {
      final fullYear = AnalyticsBloc.normalizeFullYearMonthlyTrend(
        const [
          AnalyticsTrendPoint(bucketDate: '2026-11-01', label: "Nov '26", revenue: 300),
          AnalyticsTrendPoint(bucketDate: '2026-12-01', label: "Dec '26", revenue: 600),
        ],
        2026,
      );
      expect(fullYear.length, 12);
      expect(fullYear.first.bucketDate, '2026-01-01');
      expect(fullYear.first.label, "Jan '26");
      expect(fullYear.first.revenue, 0);
      expect(fullYear[10].revenue, 300);
      expect(fullYear.last.bucketDate, '2026-12-01');
      expect(fullYear.last.label, "Dec '26");
      expect(fullYear.last.revenue, 600);
    });

    test('AnalyticsFilter.forTrendGranularity uses independent fixed windows', () {
      final ref = DateTime(2026, 12, 11); // Friday

      final dayFilter = AnalyticsFilter.forTrendGranularity(
        AnalyticsGranularity.day,
        referenceDate: ref,
      );
      expect(dayFilter.startDate, DateTime(2026, 11, 12));
      expect(dayFilter.endDate, DateTime(2026, 12, 11));
      expect(dayFilter.granularity, AnalyticsGranularity.day);
      expect(dayFilter.branchId, isNull);
      expect(dayFilter.categoryId, isNull);
      expect(dayFilter.paymentMethod, isNull);
      expect(dayFilter.staffId, isNull);

      final weekFilter = AnalyticsFilter.forTrendGranularity(
        AnalyticsGranularity.week,
        referenceDate: ref,
      );
      expect(weekFilter.startDate, DateTime(2026, 9, 21));
      expect(weekFilter.startDate.weekday, DateTime.monday);
      expect(weekFilter.endDate, DateTime(2026, 12, 11));
      expect(weekFilter.granularity, AnalyticsGranularity.week);
      expect(weekFilter.branchId, isNull);

      final monthFilter = AnalyticsFilter.forTrendGranularity(
        AnalyticsGranularity.month,
        referenceDate: ref,
      );
      expect(monthFilter.startDate, DateTime(2026, 1, 1));
      expect(monthFilter.endDate, DateTime(2026, 12, 31));
      expect(monthFilter.granularity, AnalyticsGranularity.month);
      expect(monthFilter.branchId, isNull);

      final customFilter = AnalyticsFilter.forTrendGranularity(
        AnalyticsGranularity.week,
        customStart: DateTime(2026, 10, 1),
        customEnd: DateTime(2026, 12, 11),
      );
      expect(customFilter.startDate, DateTime(2026, 10, 1));
      expect(customFilter.endDate, DateTime(2026, 12, 11));
      expect(customFilter.granularity, AnalyticsGranularity.week);
      expect(customFilter.branchId, isNull);

      expect(
        AnalyticsFilter.recommendedTrendGranularity(
          AnalyticsGranularity.month,
          customStart: DateTime(2026, 10, 8),
          customEnd: DateTime(2026, 10, 20),
        ),
        AnalyticsGranularity.day,
      );
      expect(
        AnalyticsFilter.recommendedTrendGranularity(
          AnalyticsGranularity.month,
          customStart: DateTime(2026, 9, 1),
          customEnd: DateTime(2026, 11, 15),
        ),
        AnalyticsGranularity.week,
      );
      expect(
        AnalyticsFilter.recommendedTrendGranularity(AnalyticsGranularity.month),
        AnalyticsGranularity.month,
      );
    });
  });
}
