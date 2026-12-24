import 'package:smart_store/src/core/models/item_variant_model.dart';

class SizeStockValue {
  final String size;
  final int units;
  final double unitCost;
  final double unitRetail;
  final double costValue;
  final double retailValue;

  const SizeStockValue({
    required this.size,
    required this.units,
    required this.unitCost,
    required this.unitRetail,
    required this.costValue,
    required this.retailValue,
  });
}

class VariantStockValue {
  final String variantName;
  final int totalUnits;
  final double costValue;
  final double retailValue;
  final List<SizeStockValue> sizes;

  const VariantStockValue({
    required this.variantName,
    required this.totalUnits,
    required this.costValue,
    required this.retailValue,
    required this.sizes,
  });
}

class ItemStockValue {
  final String itemId;
  final String itemName;
  final String categoryName;
  final int totalUnits;
  final double costValue;
  final double retailValue;
  final List<VariantStockValue> variants;

  const ItemStockValue({
    required this.itemId,
    required this.itemName,
    required this.categoryName,
    required this.totalUnits,
    required this.costValue,
    required this.retailValue,
    required this.variants,
  });
}

class CategoryStockValue {
  final String categoryName;
  final int itemCount;
  final int totalUnits;
  final double costValue;
  final double retailValue;
  final double sharePct;

  const CategoryStockValue({
    required this.categoryName,
    required this.itemCount,
    required this.totalUnits,
    required this.costValue,
    required this.retailValue,
    required this.sharePct,
  });
}

class StockValueBreakdown {
  final int totalUnits;
  final double totalCostValue;
  final double totalRetailValue;
  final List<CategoryStockValue> categories;
  final List<ItemStockValue> items;

  const StockValueBreakdown({
    required this.totalUnits,
    required this.totalCostValue,
    required this.totalRetailValue,
    required this.categories,
    required this.items,
  });
}

class StockValueUtils {
  static double _parseNum(dynamic val) =>
      double.tryParse(val?.toString() ?? '0') ?? 0.0;

  static int _parseInt(dynamic val) =>
      int.tryParse(val?.toString() ?? '0') ?? 0;

  /// Computes category-level and item -> variant -> size stock valuation
  /// from normalized inventory maps using cost value as primary and retail
  /// value as secondary.
  static StockValueBreakdown compute(
    List<dynamic> inventory, {
    String? categoryFilter,
  }) {
    final normalizedFilter = categoryFilter?.trim().toLowerCase();
    final itemsOut = <ItemStockValue>[];
    final catAccum = <String, ({int count, int units, double cost, double retail})>{};

    int grandUnits = 0;
    double grandCost = 0;
    double grandRetail = 0;

    for (final raw in inventory) {
      if (raw is! Map) continue;
      final itemId = raw['id']?.toString() ?? '';
      final rawName =
          (raw['name'] ?? raw['item_name'] ?? 'Unnamed Item').toString().trim();
      final itemName = rawName.isEmpty ? 'Unnamed Item' : rawName;
      final rawCat =
          (raw['category'] ?? raw['primeCategory'] ?? raw['category_name'] ?? '')
              .toString()
              .trim();
      final categoryName = rawCat.isEmpty ? 'Uncategorized' : rawCat;

      final fallbackCost = _parseNum(raw['price'] ?? raw['cost_price']);
      final fallbackRetail = _parseNum(raw['retailPrice'] ?? raw['retail_price']);
      final rawVariants = raw['variants'];

      final variantsOut = <VariantStockValue>[];
      int itemUnits = 0;
      double itemCost = 0;
      double itemRetail = 0;

      if (rawVariants is List && rawVariants.isNotEmpty) {
        for (final rawVar in rawVariants) {
          if (rawVar is! Map) continue;
          final rawVarName = (rawVar['color'] ??
                  rawVar['variant_name'] ??
                  rawVar['name'] ??
                  raw['color'] ??
                  'Default')
              .toString()
              .trim();
          final variantName = rawVarName.isEmpty ? 'Default' : rawVarName;
          final rawSizes = rawVar['sizes'];

          final sizesOut = <SizeStockValue>[];
          int varUnits = 0;
          double varCost = 0;
          double varRetail = 0;

          if (rawSizes is List && rawSizes.isNotEmpty) {
            for (final rawSz in rawSizes) {
              if (rawSz is! Map) continue;
              final units = _parseInt(rawSz['stock']).clamp(0, 1 << 30);
              final szCost =
                  _parseNum(rawSz['cost_price'] ?? rawSz['costPrice']);
              final szRetail =
                  _parseNum(rawSz['retail_price'] ?? rawSz['retailPrice']);
              final unitCost = szCost > 0 ? szCost : fallbackCost;
              final unitRetail = szRetail > 0 ? szRetail : fallbackRetail;
              final cVal = units * unitCost;
              final rVal = units * unitRetail;
              final rawSzName = (rawSz['size'] ?? '').toString().trim();
              final sizeLabel = rawSzName.isEmpty ? 'Free size' : rawSzName;

              sizesOut.add(
                SizeStockValue(
                  size: sizeLabel,
                  units: units,
                  unitCost: unitCost,
                  unitRetail: unitRetail,
                  costValue: cVal,
                  retailValue: rVal,
                ),
              );
              varUnits += units;
              varCost += cVal;
              varRetail += rVal;
            }
            sizesOut.sort((a, b) => ItemVariant.compareSizes(a.size, b.size));
          }

          variantsOut.add(
            VariantStockValue(
              variantName: variantName,
              totalUnits: varUnits,
              costValue: varCost,
              retailValue: varRetail,
              sizes: sizesOut,
            ),
          );
          itemUnits += varUnits;
          itemCost += varCost;
          itemRetail += varRetail;
        }
      } else {
        final units = _parseInt(raw['stock']).clamp(0, 1 << 30);
        final cVal = units * fallbackCost;
        final rVal = units * fallbackRetail;
        final rawVarName = (raw['color'] ?? '').toString().trim();
        final variantName = rawVarName.isEmpty ? 'Standard' : rawVarName;
        final rawSzName = (raw['size'] ?? '').toString().trim();
        final sizeLabel = rawSzName.isEmpty ? 'Free size' : rawSzName;

        variantsOut.add(
          VariantStockValue(
            variantName: variantName,
            totalUnits: units,
            costValue: cVal,
            retailValue: rVal,
            sizes: [
              SizeStockValue(
                size: sizeLabel,
                units: units,
                unitCost: fallbackCost,
                unitRetail: fallbackRetail,
                costValue: cVal,
                retailValue: rVal,
              ),
            ],
          ),
        );
        itemUnits = units;
        itemCost = cVal;
        itemRetail = rVal;
      }

      variantsOut.sort((a, b) {
        final cmp = b.costValue.compareTo(a.costValue);
        return cmp != 0 ? cmp : a.variantName.compareTo(b.variantName);
      });

      final existingCat = catAccum[categoryName];
      catAccum[categoryName] = (
        count: (existingCat?.count ?? 0) + 1,
        units: (existingCat?.units ?? 0) + itemUnits,
        cost: (existingCat?.cost ?? 0.0) + itemCost,
        retail: (existingCat?.retail ?? 0.0) + itemRetail,
      );

      grandUnits += itemUnits;
      grandCost += itemCost;
      grandRetail += itemRetail;

      if (normalizedFilter == null ||
          normalizedFilter.isEmpty ||
          categoryName.toLowerCase() == normalizedFilter) {
        itemsOut.add(
          ItemStockValue(
            itemId: itemId,
            itemName: itemName,
            categoryName: categoryName,
            totalUnits: itemUnits,
            costValue: itemCost,
            retailValue: itemRetail,
            variants: variantsOut,
          ),
        );
      }
    }

    itemsOut.sort((a, b) {
      final cmp = b.costValue.compareTo(a.costValue);
      return cmp != 0 ? cmp : a.itemName.compareTo(b.itemName);
    });

    final categoriesOut = catAccum.entries.map((entry) {
      final d = entry.value;
      final share = grandCost > 0 ? (d.cost * 100.0) / grandCost : 0.0;
      return CategoryStockValue(
        categoryName: entry.key,
        itemCount: d.count,
        totalUnits: d.units,
        costValue: d.cost,
        retailValue: d.retail,
        sharePct: share,
      );
    }).toList()
      ..sort((a, b) {
        final cmp = b.costValue.compareTo(a.costValue);
        return cmp != 0 ? cmp : a.categoryName.compareTo(b.categoryName);
      });

    return StockValueBreakdown(
      totalUnits: grandUnits,
      totalCostValue: grandCost,
      totalRetailValue: grandRetail,
      categories: categoriesOut,
      items: itemsOut,
    );
  }
}

