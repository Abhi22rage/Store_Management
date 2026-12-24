import 'package:equatable/equatable.dart';

enum AnalyticsGranularity { day, week, month }

enum AnalyticsRankingLevel { category, item, variant, size }

enum AnalyticsRankingSort { units, revenue, profit }

double _toDouble(dynamic val, [double fallback = 0.0]) {
  if (val == null) return fallback;
  if (val is num) return val.toDouble();
  return double.tryParse(val.toString()) ?? fallback;
}

double? _toNullableDouble(dynamic val) {
  if (val == null) return null;
  if (val is num) return val.toDouble();
  return double.tryParse(val.toString());
}

int _toInt(dynamic val, [int fallback = 0]) {
  if (val == null) return fallback;
  if (val is int) return val;
  if (val is num) return val.toInt();
  return int.tryParse(val.toString()) ?? fallback;
}

Map<String, dynamic> _asMap(dynamic val) {
  if (val is Map<String, dynamic>) return val;
  if (val is Map) return Map<String, dynamic>.from(val);
  return <String, dynamic>{};
}

List<Map<String, dynamic>> _asMapList(dynamic val) {
  if (val is! List) return const [];
  return val.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

String formatSqlDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

class AnalyticsFilter extends Equatable {
  final DateTime startDate;
  final DateTime endDate;
  final String? branchId;
  final String? branchName;
  final String? categoryId;
  final String? categoryName;
  final String? paymentMethod;
  final String? staffId;
  final String? staffName;
  final AnalyticsGranularity granularity;

  const AnalyticsFilter({
    required this.startDate,
    required this.endDate,
    this.branchId,
    this.branchName,
    this.categoryId,
    this.categoryName,
    this.paymentMethod,
    this.staffId,
    this.staffName,
    this.granularity = AnalyticsGranularity.day,
  });

  factory AnalyticsFilter.last30Days({
    String? branchId,
    String? branchName,
  }) {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day);
    final start = DateTime(end.year, end.month, end.day - 29);
    return AnalyticsFilter(
      startDate: start,
      endDate: end,
      branchId: branchId,
      branchName: branchName,
    );
  }

  /// Independent windows for the Sales Trend chart, decoupled from the top
  /// AnalyticsFilterBar date range and filters:
  /// - When [customStart] & [customEnd] are provided, uses that exact range.
  /// - Day: last 30 days
  /// - Week: last 12 weeks (aligned to Monday of 11 weeks ago)
  /// - Month: Jan 1 – Dec 31 of the current year
  factory AnalyticsFilter.forTrendGranularity(
    AnalyticsGranularity granularity, {
    DateTime? customStart,
    DateTime? customEnd,
    String? categoryId,
    DateTime? referenceDate,
  }) {
    if (customStart != null && customEnd != null) {
      final s = DateTime(customStart.year, customStart.month, customStart.day);
      final e = DateTime(customEnd.year, customEnd.month, customEnd.day);
      return AnalyticsFilter(
        startDate: s.isAfter(e) ? e : s,
        endDate: s.isAfter(e) ? s : e,
        categoryId: categoryId,
        granularity: granularity,
      );
    }
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    late final DateTime start;
    late final DateTime end;
    switch (granularity) {
      case AnalyticsGranularity.day:
        start = DateTime(today.year, today.month, today.day - 29);
        end = today;
        break;
      case AnalyticsGranularity.week:
        final currentWeekMonday = DateTime(
          today.year,
          today.month,
          today.day - (today.weekday - 1),
        );
        start = DateTime(
          currentWeekMonday.year,
          currentWeekMonday.month,
          currentWeekMonday.day - 77,
        );
        end = today;
        break;
      case AnalyticsGranularity.month:
        start = DateTime(today.year, 1, 1);
        end = DateTime(today.year, 12, 31);
        break;
    }
    return AnalyticsFilter(
      startDate: start,
      endDate: end,
      categoryId: categoryId,
      granularity: granularity,
    );
  }

  /// Resolves the most useful granularity when applying a custom trend range:
  /// ranges up to 45 days use `day` buckets so individual dates remain visible
  /// and clickable; longer sub-4-month ranges switch `month` to `week`.
  static AnalyticsGranularity recommendedTrendGranularity(
    AnalyticsGranularity current, {
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    if (customStart == null || customEnd == null) return current;
    final s = DateTime(customStart.year, customStart.month, customStart.day);
    final e = DateTime(customEnd.year, customEnd.month, customEnd.day);
    final days = (e.difference(s).inDays).abs() + 1;
    if (days <= 45) return AnalyticsGranularity.day;
    if (days <= 120 && current == AnalyticsGranularity.month) {
      return AnalyticsGranularity.week;
    }
    return current;
  }

  String get cacheKey => [
        formatSqlDate(startDate),
        formatSqlDate(endDate),
        branchId ?? 'all',
        categoryId ?? 'all',
        paymentMethod ?? 'all',
        staffId ?? 'all',
        granularity.name,
      ].join('|');

  AnalyticsFilter copyWith({
    DateTime? startDate,
    DateTime? endDate,
    String? branchId,
    String? branchName,
    bool clearBranch = false,
    String? categoryId,
    String? categoryName,
    bool clearCategory = false,
    String? paymentMethod,
    bool clearPaymentMethod = false,
    String? staffId,
    String? staffName,
    bool clearStaff = false,
    AnalyticsGranularity? granularity,
  }) {
    return AnalyticsFilter(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      branchId: clearBranch ? null : (branchId ?? this.branchId),
      branchName: clearBranch ? null : (branchName ?? this.branchName),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      categoryName: clearCategory ? null : (categoryName ?? this.categoryName),
      paymentMethod:
          clearPaymentMethod ? null : (paymentMethod ?? this.paymentMethod),
      staffId: clearStaff ? null : (staffId ?? this.staffId),
      staffName: clearStaff ? null : (staffName ?? this.staffName),
      granularity: granularity ?? this.granularity,
    );
  }

  @override
  List<Object?> get props => [
        startDate,
        endDate,
        branchId,
        branchName,
        categoryId,
        categoryName,
        paymentMethod,
        staffId,
        staffName,
        granularity,
      ];
}

class AnalyticsDateRange extends Equatable {
  final String startDate;
  final String endDate;
  final String prevStartDate;
  final String prevEndDate;
  final int days;
  final String timezone;

  const AnalyticsDateRange({
    required this.startDate,
    required this.endDate,
    required this.prevStartDate,
    required this.prevEndDate,
    required this.days,
    this.timezone = 'Asia/Kolkata',
  });

  factory AnalyticsDateRange.fromJson(Map<String, dynamic> json) {
    return AnalyticsDateRange(
      startDate: json['start_date']?.toString() ?? '',
      endDate: json['end_date']?.toString() ?? '',
      prevStartDate: json['prev_start_date']?.toString() ?? '',
      prevEndDate: json['prev_end_date']?.toString() ?? '',
      days: _toInt(json['days'], 30),
      timezone: json['timezone']?.toString() ?? 'Asia/Kolkata',
    );
  }

  @override
  List<Object?> get props =>
      [startDate, endDate, prevStartDate, prevEndDate, days, timezone];
}

class AnalyticsKpis extends Equatable {
  final double totalRevenue;
  final double prevTotalRevenue;
  final double revenueChangePct;
  final int unitsSold;
  final int prevUnitsSold;
  final double unitsChangePct;
  final int ordersCount;
  final int prevOrdersCount;
  final double ordersChangePct;
  final double avgOrderValue;
  final double prevAvgOrderValue;
  final double aovChangePct;
  final double itemsPerBill;
  final double prevItemsPerBill;
  final double ipbChangePct;
  final double? grossProfit;
  final double? prevGrossProfit;
  final double? profitChangePct;
  final double? profitMargin;
  final double? prevProfitMargin;
  final double? marginChangePct;

  const AnalyticsKpis({
    this.totalRevenue = 0,
    this.prevTotalRevenue = 0,
    this.revenueChangePct = 0,
    this.unitsSold = 0,
    this.prevUnitsSold = 0,
    this.unitsChangePct = 0,
    this.ordersCount = 0,
    this.prevOrdersCount = 0,
    this.ordersChangePct = 0,
    this.avgOrderValue = 0,
    this.prevAvgOrderValue = 0,
    this.aovChangePct = 0,
    this.itemsPerBill = 0,
    this.prevItemsPerBill = 0,
    this.ipbChangePct = 0,
    this.grossProfit,
    this.prevGrossProfit,
    this.profitChangePct,
    this.profitMargin,
    this.prevProfitMargin,
    this.marginChangePct,
  });

  factory AnalyticsKpis.fromJson(Map<String, dynamic> json) {
    return AnalyticsKpis(
      totalRevenue: _toDouble(json['total_revenue']),
      prevTotalRevenue: _toDouble(json['prev_total_revenue']),
      revenueChangePct: _toDouble(json['revenue_change_pct']),
      unitsSold: _toInt(json['units_sold']),
      prevUnitsSold: _toInt(json['prev_units_sold']),
      unitsChangePct: _toDouble(json['units_change_pct']),
      ordersCount: _toInt(json['orders_count']),
      prevOrdersCount: _toInt(json['prev_orders_count']),
      ordersChangePct: _toDouble(json['orders_change_pct']),
      avgOrderValue: _toDouble(json['avg_order_value']),
      prevAvgOrderValue: _toDouble(json['prev_avg_order_value']),
      aovChangePct: _toDouble(json['aov_change_pct']),
      itemsPerBill: _toDouble(json['items_per_bill']),
      prevItemsPerBill: _toDouble(json['prev_items_per_bill']),
      ipbChangePct: _toDouble(json['ipb_change_pct']),
      grossProfit: _toNullableDouble(json['gross_profit']),
      prevGrossProfit: _toNullableDouble(json['prev_gross_profit']),
      profitChangePct: _toNullableDouble(json['profit_change_pct']),
      profitMargin: _toNullableDouble(json['profit_margin']),
      prevProfitMargin: _toNullableDouble(json['prev_profit_margin']),
      marginChangePct: _toNullableDouble(json['margin_change_pct']),
    );
  }

  @override
  List<Object?> get props => [
        totalRevenue,
        prevTotalRevenue,
        revenueChangePct,
        unitsSold,
        prevUnitsSold,
        unitsChangePct,
        ordersCount,
        prevOrdersCount,
        ordersChangePct,
        avgOrderValue,
        prevAvgOrderValue,
        aovChangePct,
        itemsPerBill,
        prevItemsPerBill,
        ipbChangePct,
        grossProfit,
        prevGrossProfit,
        profitChangePct,
        profitMargin,
        prevProfitMargin,
        marginChangePct,
      ];
}

class AnalyticsTrendPoint extends Equatable {
  final String bucketDate;
  final String label;
  final double revenue;
  final int units;
  final int orders;
  final double? profit;

  const AnalyticsTrendPoint({
    required this.bucketDate,
    required this.label,
    required this.revenue,
    this.units = 0,
    this.orders = 0,
    this.profit,
  });

  factory AnalyticsTrendPoint.fromJson(Map<String, dynamic> json) {
    return AnalyticsTrendPoint(
      bucketDate: json['bucket_date']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      revenue: _toDouble(json['revenue']),
      units: _toInt(json['units']),
      orders: _toInt(json['orders']),
      profit: _toNullableDouble(json['profit']),
    );
  }

  @override
  List<Object?> get props => [bucketDate, label, revenue, units, orders, profit];
}

class TopItemSummary extends Equatable {
  final String? itemId;
  final String itemName;
  final int unitsSold;
  final double revenue;

  const TopItemSummary({
    this.itemId,
    required this.itemName,
    required this.unitsSold,
    required this.revenue,
  });

  factory TopItemSummary.fromJson(Map<String, dynamic> json) {
    return TopItemSummary(
      itemId: json['item_id']?.toString(),
      itemName: json['item_name']?.toString() ?? '',
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
    );
  }

  @override
  List<Object?> get props => [itemId, itemName, unitsSold, revenue];
}

class AnalyticsDashboardData extends Equatable {
  final AnalyticsDateRange dateRange;
  final bool isPrivileged;
  final AnalyticsKpis kpis;
  final List<AnalyticsTrendPoint> trend;
  final TopItemSummary? topItemSummary;

  const AnalyticsDashboardData({
    required this.dateRange,
    required this.isPrivileged,
    required this.kpis,
    required this.trend,
    this.topItemSummary,
  });

  factory AnalyticsDashboardData.fromJson(Map<String, dynamic> json) {
    final topRaw = json['top_item_summary'];
    return AnalyticsDashboardData(
      dateRange: AnalyticsDateRange.fromJson(_asMap(json['date_range'])),
      isPrivileged: json['is_privileged'] == true,
      kpis: AnalyticsKpis.fromJson(_asMap(json['kpis'])),
      trend: _asMapList(json['trend'])
          .map(AnalyticsTrendPoint.fromJson)
          .toList(),
      topItemSummary:
          topRaw is Map ? TopItemSummary.fromJson(_asMap(topRaw)) : null,
    );
  }

  AnalyticsDashboardData copyWith({
    AnalyticsDateRange? dateRange,
    bool? isPrivileged,
    AnalyticsKpis? kpis,
    List<AnalyticsTrendPoint>? trend,
    TopItemSummary? topItemSummary,
  }) {
    return AnalyticsDashboardData(
      dateRange: dateRange ?? this.dateRange,
      isPrivileged: isPrivileged ?? this.isPrivileged,
      kpis: kpis ?? this.kpis,
      trend: trend ?? this.trend,
      topItemSummary: topItemSummary ?? this.topItemSummary,
    );
  }

  @override
  List<Object?> get props =>
      [dateRange, isPrivileged, kpis, trend, topItemSummary];
}

class RankingEntry extends Equatable {
  final int rank;
  final String key;
  final String? id;
  final String name;
  final String subtitle;
  final bool hasVariants;
  final int unitsSold;
  final double revenue;
  final double? profit;
  final double sharePct;

  const RankingEntry({
    required this.rank,
    required this.key,
    this.id,
    required this.name,
    this.subtitle = '',
    this.hasVariants = false,
    required this.unitsSold,
    required this.revenue,
    this.profit,
    required this.sharePct,
  });

  factory RankingEntry.fromJson(Map<String, dynamic> json) {
    return RankingEntry(
      rank: _toInt(json['rank']),
      key: json['key']?.toString() ?? '',
      id: json['id']?.toString(),
      name: json['name']?.toString() ?? '',
      subtitle: json['subtitle']?.toString() ?? '',
      hasVariants: json['has_variants'] == true,
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      profit: _toNullableDouble(json['profit']),
      sharePct: _toDouble(json['share_pct']),
    );
  }

  @override
  List<Object?> get props =>
      [rank, key, id, name, subtitle, hasVariants, unitsSold, revenue, profit, sharePct];
}

class NotSoldItem extends Equatable {
  final String itemId;
  final String itemName;
  final String categoryName;
  final int currentStock;
  final double? stockValue;

  const NotSoldItem({
    required this.itemId,
    required this.itemName,
    required this.categoryName,
    required this.currentStock,
    this.stockValue,
  });

  factory NotSoldItem.fromJson(Map<String, dynamic> json) {
    return NotSoldItem(
      itemId: json['item_id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      categoryName: json['category_name']?.toString() ?? '',
      currentStock: _toInt(json['current_stock']),
      stockValue: _toNullableDouble(json['stock_value']),
    );
  }

  @override
  List<Object?> get props =>
      [itemId, itemName, categoryName, currentStock, stockValue];
}

class AnalyticsRankingsData extends Equatable {
  final String level;
  final String sortBy;
  final bool isPrivileged;
  final int totalUnits;
  final double totalRevenue;
  final double? totalProfit;
  final List<RankingEntry> rankings;
  final List<NotSoldItem> notSold;

  const AnalyticsRankingsData({
    required this.level,
    required this.sortBy,
    required this.isPrivileged,
    required this.totalUnits,
    required this.totalRevenue,
    this.totalProfit,
    required this.rankings,
    required this.notSold,
  });

  factory AnalyticsRankingsData.fromJson(Map<String, dynamic> json) {
    final totals = _asMap(json['totals']);
    return AnalyticsRankingsData(
      level: json['level']?.toString() ?? 'item',
      sortBy: json['sort_by']?.toString() ?? 'units',
      isPrivileged: json['is_privileged'] == true,
      totalUnits: _toInt(totals['units_sold']),
      totalRevenue: _toDouble(totals['revenue']),
      totalProfit: _toNullableDouble(totals['profit']),
      rankings: _asMapList(json['rankings']).map(RankingEntry.fromJson).toList(),
      notSold: _asMapList(json['not_sold']).map(NotSoldItem.fromJson).toList(),
    );
  }

  @override
  List<Object?> get props => [
        level,
        sortBy,
        isPrivileged,
        totalUnits,
        totalRevenue,
        totalProfit,
        rankings,
        notSold,
      ];
}

class ItemDrilldownHeader extends Equatable {
  final String id;
  final String itemName;
  final String? categoryId;
  final String categoryName;
  final String imageUrl;
  final bool hasVariants;
  final bool showHeatmap;
  final int currentStock;
  final int unitsSold;
  final double revenue;
  final double? profit;

  const ItemDrilldownHeader({
    required this.id,
    required this.itemName,
    this.categoryId,
    required this.categoryName,
    this.imageUrl = '',
    required this.hasVariants,
    required this.showHeatmap,
    required this.currentStock,
    required this.unitsSold,
    required this.revenue,
    this.profit,
  });

  factory ItemDrilldownHeader.fromJson(Map<String, dynamic> json) {
    return ItemDrilldownHeader(
      id: json['id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      categoryId: json['category_id']?.toString(),
      categoryName: json['category_name']?.toString() ?? '',
      imageUrl: json['image_url']?.toString() ?? '',
      hasVariants: json['has_variants'] == true,
      showHeatmap: json['show_heatmap'] == true,
      currentStock: _toInt(json['current_stock']),
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      profit: _toNullableDouble(json['profit']),
    );
  }

  @override
  List<Object?> get props => [
        id,
        itemName,
        categoryId,
        categoryName,
        imageUrl,
        hasVariants,
        showHeatmap,
        currentStock,
        unitsSold,
        revenue,
        profit,
      ];
}

class VariantBreakdownEntry extends Equatable {
  final String variantName;
  final int currentStock;
  final int unitsSold;
  final double revenue;
  final double? profit;

  const VariantBreakdownEntry({
    required this.variantName,
    required this.currentStock,
    required this.unitsSold,
    required this.revenue,
    this.profit,
  });

  factory VariantBreakdownEntry.fromJson(Map<String, dynamic> json) {
    return VariantBreakdownEntry(
      variantName: json['variant_name']?.toString() ?? 'Default',
      currentStock: _toInt(json['current_stock']),
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      profit: _toNullableDouble(json['profit']),
    );
  }

  @override
  List<Object?> get props =>
      [variantName, currentStock, unitsSold, revenue, profit];
}

class HeatmapCell extends Equatable {
  final String skuId;
  final String variantName;
  final String size;
  final String barcode;
  final int currentStock;
  final int unitsSold;
  final double revenue;

  const HeatmapCell({
    required this.skuId,
    required this.variantName,
    required this.size,
    this.barcode = '',
    required this.currentStock,
    required this.unitsSold,
    required this.revenue,
  });

  factory HeatmapCell.fromJson(Map<String, dynamic> json) {
    return HeatmapCell(
      skuId: json['sku_id']?.toString() ?? '',
      variantName: json['variant_name']?.toString() ?? 'Default',
      size: json['size']?.toString() ?? 'Free size',
      barcode: json['barcode']?.toString() ?? '',
      currentStock: _toInt(json['current_stock']),
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
    );
  }

  @override
  List<Object?> get props =>
      [skuId, variantName, size, barcode, currentStock, unitsSold, revenue];
}

class ItemDrilldownData extends Equatable {
  final bool isPrivileged;
  final ItemDrilldownHeader? item;
  final List<VariantBreakdownEntry> variants;
  final List<HeatmapCell> heatmap;
  final List<AnalyticsTrendPoint> trend;

  const ItemDrilldownData({
    required this.isPrivileged,
    this.item,
    required this.variants,
    required this.heatmap,
    required this.trend,
  });

  factory ItemDrilldownData.fromJson(Map<String, dynamic> json) {
    final rawItem = json['item'];
    return ItemDrilldownData(
      isPrivileged: json['is_privileged'] == true,
      item: rawItem is Map ? ItemDrilldownHeader.fromJson(_asMap(rawItem)) : null,
      variants: _asMapList(json['variants'])
          .map(VariantBreakdownEntry.fromJson)
          .toList(),
      heatmap: _asMapList(json['heatmap']).map(HeatmapCell.fromJson).toList(),
      trend: _asMapList(json['trend']).map(AnalyticsTrendPoint.fromJson).toList(),
    );
  }

  @override
  List<Object?> get props => [isPrivileged, item, variants, heatmap, trend];
}

class CategoryShareEntry extends Equatable {
  final String? categoryId;
  final String categoryName;
  final int unitsSold;
  final double revenue;
  final double sharePct;

  const CategoryShareEntry({
    this.categoryId,
    required this.categoryName,
    required this.unitsSold,
    required this.revenue,
    required this.sharePct,
  });

  factory CategoryShareEntry.fromJson(Map<String, dynamic> json) {
    return CategoryShareEntry(
      categoryId: json['category_id']?.toString(),
      categoryName: json['category_name']?.toString() ?? '',
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      sharePct: _toDouble(json['share_pct']),
    );
  }

  @override
  List<Object?> get props =>
      [categoryId, categoryName, unitsSold, revenue, sharePct];
}

class SellThroughEntry extends Equatable {
  final String itemId;
  final String itemName;
  final String categoryName;
  final int unitsSold;
  final int currentStock;
  final double sellThroughPct;

  const SellThroughEntry({
    required this.itemId,
    required this.itemName,
    required this.categoryName,
    required this.unitsSold,
    required this.currentStock,
    required this.sellThroughPct,
  });

  factory SellThroughEntry.fromJson(Map<String, dynamic> json) {
    return SellThroughEntry(
      itemId: json['item_id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      categoryName: json['category_name']?.toString() ?? '',
      unitsSold: _toInt(json['units_sold']),
      currentStock: _toInt(json['current_stock']),
      sellThroughPct: _toDouble(json['sell_through_pct']),
    );
  }

  @override
  List<Object?> get props =>
      [itemId, itemName, categoryName, unitsSold, currentStock, sellThroughPct];
}

class SlowMoverEntry extends Equatable {
  final String itemId;
  final String itemName;
  final String categoryName;
  final int currentStock;
  final double? stockValue;
  final String? lastSoldDate;

  const SlowMoverEntry({
    required this.itemId,
    required this.itemName,
    required this.categoryName,
    required this.currentStock,
    this.stockValue,
    this.lastSoldDate,
  });

  factory SlowMoverEntry.fromJson(Map<String, dynamic> json) {
    return SlowMoverEntry(
      itemId: json['item_id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      categoryName: json['category_name']?.toString() ?? '',
      currentStock: _toInt(json['current_stock']),
      stockValue: _toNullableDouble(json['stock_value']),
      lastSoldDate: json['last_sold_date']?.toString(),
    );
  }

  @override
  List<Object?> get props =>
      [itemId, itemName, categoryName, currentStock, stockValue, lastSoldDate];
}

class LowStockBestSellerEntry extends Equatable {
  final String skuId;
  final String itemId;
  final String itemName;
  final String variantName;
  final String size;
  final int unitsSold;
  final double revenue;
  final int currentStock;

  const LowStockBestSellerEntry({
    required this.skuId,
    required this.itemId,
    required this.itemName,
    required this.variantName,
    required this.size,
    required this.unitsSold,
    required this.revenue,
    required this.currentStock,
  });

  factory LowStockBestSellerEntry.fromJson(Map<String, dynamic> json) {
    return LowStockBestSellerEntry(
      skuId: json['sku_id']?.toString() ?? '',
      itemId: json['item_id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      variantName: json['variant_name']?.toString() ?? 'Default',
      size: json['size']?.toString() ?? 'Free size',
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      currentStock: _toInt(json['current_stock']),
    );
  }

  @override
  List<Object?> get props => [
        skuId,
        itemId,
        itemName,
        variantName,
        size,
        unitsSold,
        revenue,
        currentStock,
      ];
}

class SizeCurveEntry extends Equatable {
  final String? categoryId;
  final String categoryName;
  final String size;
  final int unitsSold;
  final double sharePct;

  const SizeCurveEntry({
    this.categoryId,
    required this.categoryName,
    required this.size,
    required this.unitsSold,
    required this.sharePct,
  });

  factory SizeCurveEntry.fromJson(Map<String, dynamic> json) {
    return SizeCurveEntry(
      categoryId: json['category_id']?.toString(),
      categoryName: json['category_name']?.toString() ?? '',
      size: json['size']?.toString() ?? '',
      unitsSold: _toInt(json['units_sold']),
      sharePct: _toDouble(json['share_pct']),
    );
  }

  @override
  List<Object?> get props =>
      [categoryId, categoryName, size, unitsSold, sharePct];
}

class PeakTimeCell extends Equatable {
  final int weekdayNum;
  final String weekdayName;
  final int hourIst;
  final int ordersCount;
  final double revenue;

  const PeakTimeCell({
    required this.weekdayNum,
    required this.weekdayName,
    required this.hourIst,
    required this.ordersCount,
    required this.revenue,
  });

  factory PeakTimeCell.fromJson(Map<String, dynamic> json) {
    return PeakTimeCell(
      weekdayNum: _toInt(json['weekday_num']),
      weekdayName: json['weekday_name']?.toString() ?? '',
      hourIst: _toInt(json['hour_ist']),
      ordersCount: _toInt(json['orders_count']),
      revenue: _toDouble(json['revenue']),
    );
  }

  @override
  List<Object?> get props =>
      [weekdayNum, weekdayName, hourIst, ordersCount, revenue];
}

class DiscountSummaryEntry extends Equatable {
  final String? itemId;
  final String label;
  final double discountAmount;
  final double discountPct;

  const DiscountSummaryEntry({
    this.itemId,
    required this.label,
    required this.discountAmount,
    required this.discountPct,
  });

  factory DiscountSummaryEntry.fromJson(Map<String, dynamic> json) {
    return DiscountSummaryEntry(
      itemId: json['item_id']?.toString(),
      label: (json['item_name'] ?? json['category_name'] ?? '').toString(),
      discountAmount: _toDouble(json['discount_amount']),
      discountPct: _toDouble(json['discount_pct']),
    );
  }

  @override
  List<Object?> get props => [itemId, label, discountAmount, discountPct];
}

class DiscountsBreakdown extends Equatable {
  final bool returnsSupported;
  final double totalDiscount;
  final double avgDiscountPct;
  final List<DiscountSummaryEntry> byCategory;
  final List<DiscountSummaryEntry> byItem;

  const DiscountsBreakdown({
    this.returnsSupported = false,
    this.totalDiscount = 0,
    this.avgDiscountPct = 0,
    this.byCategory = const [],
    this.byItem = const [],
  });

  factory DiscountsBreakdown.fromJson(Map<String, dynamic> json) {
    return DiscountsBreakdown(
      returnsSupported: json['returns_supported'] == true,
      totalDiscount: _toDouble(json['total_discount']),
      avgDiscountPct: _toDouble(json['avg_discount_pct']),
      byCategory: _asMapList(json['by_category'])
          .map(DiscountSummaryEntry.fromJson)
          .toList(),
      byItem: _asMapList(json['by_item'])
          .map(DiscountSummaryEntry.fromJson)
          .toList(),
    );
  }

  @override
  List<Object?> get props =>
      [returnsSupported, totalDiscount, avgDiscountPct, byCategory, byItem];
}

class BranchComparisonEntry extends Equatable {
  final String branchId;
  final String branchName;
  final int ordersCount;
  final int unitsSold;
  final double revenue;
  final double? profit;

  const BranchComparisonEntry({
    required this.branchId,
    required this.branchName,
    required this.ordersCount,
    required this.unitsSold,
    required this.revenue,
    this.profit,
  });

  factory BranchComparisonEntry.fromJson(Map<String, dynamic> json) {
    return BranchComparisonEntry(
      branchId: json['branch_id']?.toString() ?? '',
      branchName: json['branch_name']?.toString() ?? '',
      ordersCount: _toInt(json['orders_count']),
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      profit: _toNullableDouble(json['profit']),
    );
  }

  @override
  List<Object?> get props =>
      [branchId, branchName, ordersCount, unitsSold, revenue, profit];
}

class StaffSalesEntry extends Equatable {
  final String? staffId;
  final String staffName;
  final int ordersCount;
  final int unitsSold;
  final double revenue;
  final double avgOrderValue;

  const StaffSalesEntry({
    this.staffId,
    required this.staffName,
    required this.ordersCount,
    required this.unitsSold,
    required this.revenue,
    required this.avgOrderValue,
  });

  factory StaffSalesEntry.fromJson(Map<String, dynamic> json) {
    return StaffSalesEntry(
      staffId: json['staff_id']?.toString(),
      staffName: json['staff_name']?.toString() ?? 'Staff',
      ordersCount: _toInt(json['orders_count']),
      unitsSold: _toInt(json['units_sold']),
      revenue: _toDouble(json['revenue']),
      avgOrderValue: _toDouble(json['avg_order_value']),
    );
  }

  @override
  List<Object?> get props =>
      [staffId, staffName, ordersCount, unitsSold, revenue, avgOrderValue];
}

class AnalyticsExtraViewsData extends Equatable {
  final bool isPrivileged;
  final List<CategoryShareEntry> categoryShare;
  final List<SellThroughEntry> sellThrough;
  final List<SlowMoverEntry> slowMovers30;
  final List<SlowMoverEntry> slowMovers60;
  final List<SlowMoverEntry> slowMovers90;
  final List<LowStockBestSellerEntry> lowStockBestSellers;
  final List<SizeCurveEntry> sizeCurve;
  final List<PeakTimeCell> peakTimes;
  final DiscountsBreakdown discountsAndReturns;
  final List<BranchComparisonEntry> branchComparison;
  final List<StaffSalesEntry>? staffSales;

  const AnalyticsExtraViewsData({
    required this.isPrivileged,
    required this.categoryShare,
    required this.sellThrough,
    required this.slowMovers30,
    required this.slowMovers60,
    required this.slowMovers90,
    required this.lowStockBestSellers,
    required this.sizeCurve,
    required this.peakTimes,
    required this.discountsAndReturns,
    required this.branchComparison,
    this.staffSales,
  });

  factory AnalyticsExtraViewsData.fromJson(Map<String, dynamic> json) {
    final slow = _asMap(json['slow_movers']);
    final rawStaff = json['staff_sales'];
    return AnalyticsExtraViewsData(
      isPrivileged: json['is_privileged'] == true,
      categoryShare: _asMapList(json['category_share'])
          .map(CategoryShareEntry.fromJson)
          .toList(),
      sellThrough: _asMapList(json['sell_through'])
          .map(SellThroughEntry.fromJson)
          .toList(),
      slowMovers30: _asMapList(slow['days_30'])
          .map(SlowMoverEntry.fromJson)
          .toList(),
      slowMovers60: _asMapList(slow['days_60'])
          .map(SlowMoverEntry.fromJson)
          .toList(),
      slowMovers90: _asMapList(slow['days_90'])
          .map(SlowMoverEntry.fromJson)
          .toList(),
      lowStockBestSellers: _asMapList(json['low_stock_best_sellers'])
          .map(LowStockBestSellerEntry.fromJson)
          .toList(),
      sizeCurve: _asMapList(json['size_curve'])
          .map(SizeCurveEntry.fromJson)
          .toList(),
      peakTimes: _asMapList(json['peak_times'])
          .map(PeakTimeCell.fromJson)
          .toList(),
      discountsAndReturns:
          DiscountsBreakdown.fromJson(_asMap(json['discounts_and_returns'])),
      branchComparison: _asMapList(json['branch_comparison'])
          .map(BranchComparisonEntry.fromJson)
          .toList(),
      staffSales: rawStaff is List
          ? _asMapList(rawStaff).map(StaffSalesEntry.fromJson).toList()
          : null,
    );
  }

  @override
  List<Object?> get props => [
        isPrivileged,
        categoryShare,
        sellThrough,
        slowMovers30,
        slowMovers60,
        slowMovers90,
        lowStockBestSellers,
        sizeCurve,
        peakTimes,
        discountsAndReturns,
        branchComparison,
        staffSales,
      ];
}
