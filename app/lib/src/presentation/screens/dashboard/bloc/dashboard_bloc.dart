import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/utils/low_stock_utils.dart';
import 'dashboard_event.dart';
import 'dashboard_state.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  final DataRepository _repository = DataRepository();

  DashboardBloc() : super(DashboardInitial()) {
    on<FetchDashboardData>((event, emit) => _onLoadData(emit));
    on<RefreshSalesData>((event, emit) => _onLoadData(emit, forceRefresh: true));
    on<ChangeSalesView>(_onChangeView);
    on<SetCustomRange>(_onSetCustomRange);

    BranchService().addListener(_onBranchChanged);
    _repository.addListener(_onRepositoryChanged);
  }

  void _onBranchChanged() {
    add(const FetchDashboardData());
  }

  void _onRepositoryChanged() {
    if (state is! DashboardLoading && state is! DashboardInitial) {
      add(const FetchDashboardData());
    }
  }

  @override
  Future<void> close() {
    BranchService().removeListener(_onBranchChanged);
    _repository.removeListener(_onRepositoryChanged);
    return super.close();
  }

  Future<void> _onLoadData(
    Emitter<DashboardState> emit, {
    bool forceRefresh = false,
  }) async {
    try {
      final currentBranch = BranchService().currentBranch;
      final cachedInv = _repository.getCachedInventory(currentBranch);
      final cachedSales = _repository.getCachedSales(currentBranch);
      final hasCache = cachedInv != null || cachedSales != null;

      if (!hasCache) {
        emit(DashboardLoading());
      }

      final invFuture = _repository.getInventory(
        branch: currentBranch,
        forceRefresh: forceRefresh,
      );
      final salesFuture = _repository.getSales(
        branch: currentBranch,
        forceRefresh: forceRefresh,
      );
      final configFuture = _repository.getEffectiveLowStockConfig();

      final inventory = await invFuture;
      final sales = await salesFuture;
      final lowStockConfig = await configFuture;

      final double threshold = lowStockConfig.threshold;
      final bool alertEnabled = lowStockConfig.alertEnabled;

      final int count = alertEnabled
          ? LowStockUtils.countLowStockEntries(inventory, threshold)
          : 0;

      double totalValue = 0;
      for (var item in inventory) {
        final stock = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;
        final price = double.tryParse(item['price']?.toString() ?? '0.0') ?? 0.0;
        totalValue += price * stock;
      }
      final now = DateTime.now();

      final currentViewState = (state is DashboardInitial || state is DashboardLoading)
        ? SalesPerformanceView.weekly
        : (state is DashboardLoaded) ? (state as DashboardLoaded).currentView : SalesPerformanceView.weekly;
      
      final currentRange = (state is DashboardLoaded)
        ? (state as DashboardLoaded).customDateRange
        : null;

      final performanceData = _calculatePerformance(sales, currentViewState, currentRange);

      double todayTotal = 0;
      double yesterdayTotal = 0;
      double monthlyTotal = 0;
      double lastMonthTotal = 0;
      double monthlyProfit = 0;
      
      // Comprehensive Cost price & Retail lookup maps from inventory (including variants & sizes)
      final Map<String, double> costById = {};
      final Map<String, double> costByBarcode = {};
      final Map<String, double> costByKey = {};
      final Map<String, double> costByName = {};
      final Map<String, double> retailById = {};
      final Map<String, double> retailByName = {};

      for (var item in inventory) {
        if (item is! Map) continue;
        final idStr = item['id']?.toString() ?? '';
        final rawName = item['name']?.toString() ?? '';
        final nameKey = rawName.toLowerCase().trim();
        final baseCost = double.tryParse((item['price'] ?? item['costPrice'] ?? '0').toString()) ?? 0.0;
        final baseRetail = double.tryParse((item['retailPrice'] ?? item['retail_price'] ?? '0').toString()) ?? 0.0;

        if (idStr.isNotEmpty && baseCost > 0) costById[idStr] = baseCost;
        if (idStr.isNotEmpty && baseRetail > 0) retailById[idStr] = baseRetail;
        if (nameKey.isNotEmpty && baseCost > 0) costByName[nameKey] = baseCost;
        if (nameKey.isNotEmpty && baseRetail > 0) retailByName[nameKey] = baseRetail;

        final rawVars = item['variants'];
        if (rawVars is List && rawVars.isNotEmpty) {
          double totalVariantCost = 0.0;
          double totalVariantRetail = 0.0;
          int variantCount = 0;

          for (var v in rawVars) {
            if (v is! Map) continue;
            final colorName = (v['color'] ?? v['variant_name'] ?? '').toString().toLowerCase().trim();
            final sizes = v['sizes'];
            if (sizes is List && sizes.isNotEmpty) {
              for (var sz in sizes) {
                if (sz is! Map) continue;
                final szId = sz['id']?.toString() ?? '';
                final szName = (sz['size'] ?? '').toString().toLowerCase().trim();
                final barcode = (sz['barcode'] ?? '').toString().trim().toUpperCase();
                final cPrice = double.tryParse((sz['cost_price'] ?? sz['costPrice'] ?? '0').toString()) ?? 0.0;
                final rPrice = double.tryParse((sz['retail_price'] ?? sz['retailPrice'] ?? '0').toString()) ?? 0.0;

                if (cPrice > 0) {
                  totalVariantCost += cPrice;
                  variantCount++;
                  if (szId.isNotEmpty) costById[szId] = cPrice;
                  if (barcode.isNotEmpty) costByBarcode[barcode] = cPrice;
                  if (idStr.isNotEmpty && szName.isNotEmpty && colorName.isNotEmpty) {
                    costByKey['${idStr}_${szName}_$colorName'] = cPrice;
                  }
                  if (idStr.isNotEmpty && szName.isNotEmpty) {
                    costByKey['${idStr}_$szName'] = cPrice;
                  }
                  if (nameKey.isNotEmpty && szName.isNotEmpty && colorName.isNotEmpty) {
                    costByKey['${nameKey}_${szName}_$colorName'] = cPrice;
                  }
                  if (nameKey.isNotEmpty && szName.isNotEmpty) {
                    costByKey['${nameKey}_$szName'] = cPrice;
                  }
                }
                if (rPrice > 0) {
                  totalVariantRetail += rPrice;
                  if (szId.isNotEmpty) retailById[szId] = rPrice;
                  if (idStr.isNotEmpty && szName.isNotEmpty) {
                    retailById['${idStr}_$szName'] = rPrice;
                  }
                }
              }
            }
          }

          if (variantCount > 0) {
            final avgCost = totalVariantCost / variantCount;
            final avgRetail = totalVariantRetail / variantCount;
            if (!costById.containsKey(idStr) || costById[idStr] == 0) {
              costById[idStr] = avgCost;
            }
            if (!costByName.containsKey(nameKey) || costByName[nameKey] == 0) {
              costByName[nameKey] = avgCost;
            }
            if (!retailByName.containsKey(nameKey) || retailByName[nameKey] == 0) {
              retailByName[nameKey] = avgRetail;
            }
          }
        }
      }
      
      final prevDay = now.subtract(const Duration(days: 1));
      final lastMonthDate = DateTime(now.year, now.month - 1); // wraps to December if month is 1

      for (var sale in sales) {
        final dateStr = sale['createdAt'] ?? sale['date'];
        if (dateStr == null) continue;
        final saleDate = DateTime.parse(dateStr.toString()).toLocal();
        final amountStr = sale['grandTotal'] ?? sale['totalAmount'] ?? sale['final_amount'] ?? '0';
        final amount = double.tryParse(amountStr.toString()) ?? 0.0;
        
        // This Month
        if (saleDate.year == now.year && saleDate.month == now.month) {
          monthlyTotal += amount;
          if (saleDate.day == now.day) {
            todayTotal += amount;
          }
        }
        
        // Yesterday
        if (saleDate.year == prevDay.year && saleDate.month == prevDay.month && saleDate.day == prevDay.day) {
          yesterdayTotal += amount;
        }

        // Last Month
        if (saleDate.year == lastMonthDate.year && saleDate.month == lastMonthDate.month) {
          lastMonthTotal += amount;
        }

        // Monthly Profit Calculation
        if (saleDate.year == now.year && saleDate.month == now.month) {
          final List<dynamic> saleItems = (sale['items'] is List && (sale['items'] as List).isNotEmpty)
              ? (sale['items'] as List)
              : ((sale['sale_items'] is List) ? (sale['sale_items'] as List) : []);

          double invoiceGrossProfit = 0.0;

          for (var si in saleItems) {
            final itemDetails = si is Map && si.containsKey('items') && si['items'] is Map ? si['items'] : si;
            final id = (itemDetails['itemId'] ?? itemDetails['item_id'] ?? itemDetails['id'])?.toString();
            final cleanId = id != null && id.contains('_') ? id.split('_').first : id;
            final nameKey = (itemDetails['name'] ?? itemDetails['item_name'] ?? '').toString().toLowerCase().trim();
            final sizeKey = (itemDetails['size'] ?? si['size'] ?? '').toString().toLowerCase().trim();
            final colorKey = (itemDetails['color'] ?? si['color'] ?? '').toString().toLowerCase().trim();
            final barcodeKey = (itemDetails['barcode'] ?? si['barcode'] ?? '').toString().toUpperCase().trim();

            final qty = int.tryParse((si['quantity'] ?? itemDetails['quantity'] ?? '1').toString()) ?? 1;
            if (qty <= 0) continue;

            // Selling price per piece
            double sell = double.tryParse(
              (si['unit_price'] ?? si['pricePerPiece'] ?? si['price'] ?? itemDetails['retailPrice'] ?? itemDetails['retail_price'] ?? 0).toString(),
            ) ?? 0.0;

            if (sell <= 0) {
              final subtotal = double.tryParse((si['subtotal'] ?? si['totalPrice'] ?? 0).toString()) ?? 0.0;
              if (subtotal > 0) {
                sell = subtotal / qty;
              }
            }

            if (sell <= 0 && cleanId != null && retailById.containsKey(cleanId)) {
              sell = retailById[cleanId]!;
            }
            if (sell <= 0 && nameKey.isNotEmpty && retailByName.containsKey(nameKey)) {
              sell = retailByName[nameKey]!;
            }

            // Multi-layer cost price resolution:
            // 1. Direct recorded cost price
            double cost = double.tryParse(
              (si['costPrice'] ?? si['cost_price'] ?? itemDetails['costPrice'] ?? itemDetails['cost_price'] ?? 0).toString(),
            ) ?? 0.0;

            // 2. Look up by Barcode
            if (cost <= 0 && barcodeKey.isNotEmpty && costByBarcode.containsKey(barcodeKey)) {
              cost = costByBarcode[barcodeKey]!;
            }

            // 3. Look up by composite keys (id_size_color, id_size, name_size_color, name_size)
            if (cost <= 0 && cleanId != null && sizeKey.isNotEmpty && colorKey.isNotEmpty) {
              cost = costByKey['${cleanId}_${sizeKey}_$colorKey'] ?? 0.0;
            }
            if (cost <= 0 && cleanId != null && sizeKey.isNotEmpty) {
              cost = costByKey['${cleanId}_$sizeKey'] ?? 0.0;
            }
            if (cost <= 0 && nameKey.isNotEmpty && sizeKey.isNotEmpty && colorKey.isNotEmpty) {
              cost = costByKey['${nameKey}_${sizeKey}_$colorKey'] ?? 0.0;
            }
            if (cost <= 0 && nameKey.isNotEmpty && sizeKey.isNotEmpty) {
              cost = costByKey['${nameKey}_$sizeKey'] ?? 0.0;
            }

            // 4. Look up by Item ID or Item Name
            if (cost <= 0 && cleanId != null && costById.containsKey(cleanId)) {
              cost = costById[cleanId]!;
            }
            if (cost <= 0 && nameKey.isNotEmpty && costByName.containsKey(nameKey)) {
              cost = costByName[nameKey]!;
            }

            // Profit = (selling price - cost price) * quantity
            double profitPerUnit = 0.0;
            if (sell > 0 && cost > 0) {
              profitPerUnit = sell - cost;
            } else if (sell > 0 && cost <= 0) {
              profitPerUnit = sell * 0.25;
            }

            invoiceGrossProfit += profitPerUnit * qty;
          }

          if (saleItems.isEmpty && amount > 0) {
            invoiceGrossProfit = amount * 0.25;
          }

          // Deduct invoice-level discount from profit
          final double discount = double.tryParse((sale['discount'] ?? '0').toString()) ?? 0.0;
          final double netSaleProfit = (invoiceGrossProfit - discount).clamp(0.0, double.infinity);
          monthlyProfit += netSaleProfit;
        }
      }

      // Projections & Margins
      final margin = monthlyTotal > 0 ? (monthlyProfit / monthlyTotal) * 100 : 0.0;
      
      // Revenue Projection (simple linear)
      final daysPassed = now.day;
      final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      final projectedRevenue = (monthlyTotal / daysPassed) * daysInMonth;

      final topPerformers = _calculateTopPerformers(sales, inventory);

      emit(DashboardLoaded(
        currentView: currentViewState,
        customDateRange: currentRange,
        todaySales: todayTotal,
        yesterdaySales: yesterdayTotal,
        monthlySales: monthlyTotal,
        lastMonthSales: lastMonthTotal,
        lowStockCount: alertEnabled ? count : 0,
        isLowStockAlertEnabled: alertEnabled,
        totalStockValue: totalValue,
        sales: sales,
        performanceData: performanceData,
        topPerformers: topPerformers,
        monthlyGrossProfit: monthlyProfit,
        profitMargin: margin,
        projectedRevenue: projectedRevenue,
      ));
      } catch (e) {
      String errorMessage = 'Error loading dashboard: $e';
      if (e.toString().contains('Failed to fetch') ||
          e.toString().contains('Connection refused') ||
          e.toString().contains('SocketException')) {
        errorMessage =
            'Unable to connect to Smart Counter cloud. Please check your internet connection and refresh.';
      }
      emit(DashboardError(errorMessage));
    }
  }

  void _onChangeView(ChangeSalesView event, Emitter<DashboardState> emit) {
    if (state is DashboardLoaded) {
      final s = state as DashboardLoaded;
      final performanceData = _calculatePerformance(s.sales, event.view, s.customDateRange);
      emit(s.copyWith(currentView: event.view, performanceData: performanceData));
    }
  }

  void _onSetCustomRange(SetCustomRange event, Emitter<DashboardState> emit) {
    if (state is DashboardLoaded) {
      final s = state as DashboardLoaded;
      final performanceData = _calculatePerformance(s.sales, SalesPerformanceView.custom, event.range);
      emit(s.copyWith(
        currentView: SalesPerformanceView.custom, 
        customDateRange: event.range, 
        performanceData: performanceData
      ));
    }
  }

  /// Aggregates all sale line-items, groups by item name, sums quantity + revenue.
  /// Cross-references inventory retail prices for exact calculation.
  /// Returns the top 5 items sorted by quantity descending.
  List<Map<String, dynamic>> _calculateTopPerformers(List<dynamic> sales, List<dynamic> inventory) {
    final Map<String, Map<String, dynamic>> aggregated = {};

    // Build retail selling price lookup maps from inventory
    final Map<String, double> inventoryRetailPrices = {};
    final Map<String, double> inventoryRetailByName = {};

    for (var item in inventory) {
      if (item is! Map) continue;
      final idStr = item['id']?.toString() ?? '';
      final nameKey = (item['name']?.toString() ?? '').toLowerCase().trim();
      final retPrice = double.tryParse((item['retailPrice'] ?? item['retail_price'] ?? '0').toString()) ?? 0.0;
      final costPrice = double.tryParse((item['price'] ?? item['costPrice'] ?? '0').toString()) ?? 0.0;
      final effectiveRetail = retPrice > 0 ? retPrice : (costPrice > 0 ? costPrice * 2.0 : 0.0);

      if (idStr.isNotEmpty && effectiveRetail > 0) {
        inventoryRetailPrices[idStr] = effectiveRetail;
      }
      if (nameKey.isNotEmpty && effectiveRetail > 0) {
        inventoryRetailByName[nameKey] = effectiveRetail;
      }

      final rawVars = item['variants'];
      if (rawVars is List && rawVars.isNotEmpty) {
        for (var v in rawVars) {
          if (v is! Map) continue;
          final sizes = v['sizes'];
          if (sizes is List && sizes.isNotEmpty) {
            for (var sz in sizes) {
              if (sz is! Map) continue;
              final szId = sz['id']?.toString() ?? '';
              final szRet = double.tryParse((sz['retail_price'] ?? sz['retailPrice'] ?? '0').toString()) ?? 0.0;
              final szCost = double.tryParse((sz['cost_price'] ?? sz['costPrice'] ?? '0').toString()) ?? 0.0;
              final eff = szRet > 0 ? szRet : (szCost > 0 ? szCost * 2.0 : 0.0);
              if (szId.isNotEmpty && eff > 0) {
                inventoryRetailPrices[szId] = eff;
              }
              if (nameKey.isNotEmpty && eff > 0 && (!inventoryRetailByName.containsKey(nameKey) || inventoryRetailByName[nameKey] == 0)) {
                inventoryRetailByName[nameKey] = eff;
              }
            }
          }
        }
      }
    }

    for (final sale in sales) {
      final items = sale['items'];
      if (items == null || items is! List) continue;

      for (final item in items) {
        final name = item['name']?.toString().trim();
        if (name == null || name.isEmpty) continue;

        final qty = int.tryParse(item['quantity']?.toString() ?? '0') ?? 0;
        if (qty <= 0) continue;

        final idStr = item['itemId']?.toString() ?? item['id']?.toString() ?? '';
        final nameKey = name.toLowerCase();

        // 1st priority: sale item pricePerPiece / retailPrice
        double unitSellingPrice = double.tryParse(
          (item['pricePerPiece'] ?? item['retailPrice'] ?? item['unitPrice'] ?? 0).toString(),
        ) ?? 0.0;

        // 2nd priority: inventory retail price lookup by ID
        if (unitSellingPrice <= 0 && idStr.isNotEmpty && inventoryRetailPrices.containsKey(idStr)) {
          unitSellingPrice = inventoryRetailPrices[idStr]!;
        }

        // 3rd priority: inventory retail price lookup by Name
        if (unitSellingPrice <= 0 && nameKey.isNotEmpty && inventoryRetailByName.containsKey(nameKey)) {
          unitSellingPrice = inventoryRetailByName[nameKey]!;
        }

        // 4th priority: fallback item price
        if (unitSellingPrice <= 0) {
          unitSellingPrice = double.tryParse(item['price']?.toString() ?? '0') ?? 0.0;
        }

        final double lineRevenue = qty * unitSellingPrice;

        if (aggregated.containsKey(name)) {
          aggregated[name]!['quantity'] = (aggregated[name]!['quantity'] as int) + qty;
          aggregated[name]!['revenue'] = (aggregated[name]!['revenue'] as double) + lineRevenue;
          if (unitSellingPrice > 0) {
            aggregated[name]!['unitPrice'] = unitSellingPrice;
          }
        } else {
          aggregated[name] = {
            'name': name,
            'quantity': qty,
            'revenue': lineRevenue,
            'unitPrice': unitSellingPrice,
          };
        }
      }
    }

    final sorted = aggregated.values.toList()
      ..sort((a, b) => (b['quantity'] as int).compareTo(a['quantity'] as int));

    return sorted.take(5).toList().cast<Map<String, dynamic>>();
  }

  Map<String, double> _calculatePerformance(List<dynamic> sales, SalesPerformanceView view, DateTimeRange? range) {
    final Map<String, double> data = {};
    final now = DateTime.now();

    switch (view) {
      case SalesPerformanceView.weekly:
        // Last 7 days
        final days = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
        for (var d in days) {
          data[d] = 0.0;
        }
        for (var sale in sales) {
          final dateStr = sale['createdAt'] ?? sale['date'];
          if (dateStr == null) continue;
          final date = DateTime.parse(dateStr.toString()).toLocal();
          final amountStr = sale['grandTotal'] ?? sale['totalAmount'] ?? '0';
          final amount = double.tryParse(amountStr.toString()) ?? 0.0;

          final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
          if (date.isAfter(startOfWeek.subtract(const Duration(minutes: 1)))) {
            final label = days[date.weekday - 1];
            data[label] = (data[label] ?? 0) + amount;
          }
        }
        break;

      case SalesPerformanceView.monthly:
        // Show 12 months starting from January (JAN to DEC)
        final months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
        for (var label in months) {
          data[label] = 0.0;
        }
        for (var sale in sales) {
          final dateStr = sale['createdAt'] ?? sale['date'];
          if (dateStr == null) continue;
          final date = DateTime.parse(dateStr.toString()).toLocal();
          final amountStr = sale['grandTotal'] ?? sale['totalAmount'] ?? '0';
          final amount = double.tryParse(amountStr.toString()) ?? 0.0;

          final yearDiff = now.year - date.year;
          final monthDiff = (yearDiff * 12) + (now.month - date.month);
          if (monthDiff < 12 && monthDiff >= 0) {
            final label = months[date.month - 1];
            data[label] = (data[label] ?? 0) + amount;
          }
        }
        break;

      case SalesPerformanceView.custom:
        if (range != null) {
          final startDay = DateTime(range.start.year, range.start.month, range.start.day);
          final endDay = DateTime(range.end.year, range.end.month, range.end.day);
          final diffInDays = endDay.difference(startDay).inDays + 1;
          const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

          if (diffInDays <= 7) {
            // ── Tier 1: Daily breakdown for very short ranges (≤ 7 days) ──
            for (int i = 0; i < diffInDays; i++) {
              final d = startDay.add(Duration(days: i));
              final dayStr = d.day.toString().padLeft(2, '0');
              final monStr = monthNames[d.month - 1];
              final label = '$dayStr\n$monStr';
              data[label] = 0.0;
            }

            for (var sale in sales) {
              final dateStr = sale['createdAt'] ?? sale['date'];
              if (dateStr == null) continue;
              final date = DateTime.parse(dateStr.toString()).toLocal();
              final amountStr = sale['grandTotal'] ?? sale['totalAmount'] ?? '0';
              final amount = double.tryParse(amountStr.toString()) ?? 0.0;

              final saleDay = DateTime(date.year, date.month, date.day);
              final dayStr = saleDay.day.toString().padLeft(2, '0');
              final monStr = monthNames[saleDay.month - 1];
              final label = '$dayStr\n$monStr';

              if (data.containsKey(label)) {
                data[label] = (data[label] ?? 0) + amount;
              }
            }
          } else if (diffInDays <= 60) {
            // ── Tier 2: Proper Calendar Week Buckets (8 – 60 days) ──
            // Aligned to Sunday–Saturday calendar boundaries per month:
            // e.g. "W1: 01-03\nOct", "W2: 04-10\nOct", "W3: 11-17\nOct", etc.
            final List<Map<String, dynamic>> buckets = [];
            DateTime curStart = startDay;
            int currentMonth = -1;
            int weekInMonth = 0;

            while (!curStart.isAfter(endDay)) {
              if (curStart.month != currentMonth) {
                currentMonth = curStart.month;
                weekInMonth = 1;
              } else {
                weekInMonth++;
              }

              // Days until Saturday (Sunday=7, Monday=1 ... Saturday=6)
              int daysUntilSaturday = DateTime.saturday - curStart.weekday;
              if (daysUntilSaturday < 0) {
                daysUntilSaturday += 7;
              }

              DateTime curEnd = curStart.add(Duration(days: daysUntilSaturday));

              // Bound to the end of the month so calendar weeks stay within their month
              final lastDayOfMonth = DateTime(curStart.year, curStart.month + 1, 0);
              if (curEnd.isAfter(lastDayOfMonth)) {
                curEnd = lastDayOfMonth;
              }

              // Bound to user-selected end date
              if (curEnd.isAfter(endDay)) {
                curEnd = endDay;
              }

              final sDay = curStart.day.toString().padLeft(2, '0');
              final eDay = curEnd.day.toString().padLeft(2, '0');
              final mon = monthNames[curStart.month - 1];

              final String line1 = 'W$weekInMonth: $sDay-$eDay';
              final String line2 = mon;
              final label = '$line1\n$line2';

              buckets.add({
                'label': label,
                'start': DateTime(curStart.year, curStart.month, curStart.day, 0, 0, 0),
                'end': DateTime(curEnd.year, curEnd.month, curEnd.day, 23, 59, 59, 999),
              });
              data[label] = 0.0;

              curStart = DateTime(curEnd.year, curEnd.month, curEnd.day).add(const Duration(days: 1));
            }

            for (var sale in sales) {
              final dateStr = sale['createdAt'] ?? sale['date'];
              if (dateStr == null) continue;
              final date = DateTime.parse(dateStr.toString()).toLocal();
              final amountStr = sale['grandTotal'] ?? sale['totalAmount'] ?? '0';
              final amount = double.tryParse(amountStr.toString()) ?? 0.0;

              for (var bucket in buckets) {
                final bStart = bucket['start'] as DateTime;
                final bEnd = bucket['end'] as DateTime;
                if (!date.isBefore(bStart) && !date.isAfter(bEnd)) {
                  final label = bucket['label'] as String;
                  data[label] = (data[label] ?? 0) + amount;
                  break;
                }
              }
            }
          } else {
            // ── Tier 3: Monthly Breakdown (> 60 days) ──
            DateTime temp = DateTime(startDay.year, startDay.month);
            final List<Map<String, dynamic>> monthBuckets = [];

            while (temp.isBefore(endDay) || (temp.year == endDay.year && temp.month == endDay.month)) {
              final mon = monthNames[temp.month - 1].toUpperCase();
              final yr = temp.year.toString().substring(2);
              final label = '$mon\n\'$yr';
              data[label] = 0.0;

              final mStart = DateTime(temp.year, temp.month, 1);
              final mEnd = DateTime(temp.year, temp.month + 1, 0, 23, 59, 59, 999);
              monthBuckets.add({
                'label': label,
                'start': mStart,
                'end': mEnd,
              });

              temp = DateTime(temp.year, temp.month + 1);
            }

            for (var sale in sales) {
              final dateStr = sale['createdAt'] ?? sale['date'];
              if (dateStr == null) continue;
              final date = DateTime.parse(dateStr.toString()).toLocal();
              final amountStr = sale['grandTotal'] ?? sale['totalAmount'] ?? '0';
              final amount = double.tryParse(amountStr.toString()) ?? 0.0;

              for (var b in monthBuckets) {
                final bStart = b['start'] as DateTime;
                final bEnd = b['end'] as DateTime;
                if (!date.isBefore(bStart) && !date.isAfter(bEnd)) {
                  final label = b['label'] as String;
                  data[label] = (data[label] ?? 0) + amount;
                  break;
                }
              }
            }
          }
        }
        break;
    }
    return data;
  }
}
