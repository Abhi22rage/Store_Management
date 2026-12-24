import 'package:smart_store/src/core/models/item_variant_model.dart';

/// Shared low-stock evaluation helpers used by both DashboardBloc and InventoryScreen
/// so dashboard alert counts always match the items/variants displayed in Inventory.
class LowStockUtils {
  /// Resolves the low-stock threshold for [item], falling back to [defaultThreshold].
  static double effectiveThreshold(dynamic item, double defaultThreshold) {
    if (item is Map) {
      final raw = item['lowStockThreshold'] ??
          item['low_stock_threshold'] ??
          item['minStockThreshold'] ??
          item['min_stock_threshold'];
      final parsed = double.tryParse(raw?.toString() ?? '');
      if (parsed != null) return parsed;
    }
    return defaultThreshold;
  }

  /// Returns true if [variant] has any size with stock <= [threshold],
  /// or variant-level stock <= [threshold] when no sizes exist.
  static bool isVariantLowStock(dynamic variant, double threshold) {
    if (variant is ItemVariant) {
      if (variant.sizes.isNotEmpty) {
        return variant.sizes.any((sz) => sz.stock <= threshold);
      }
      return variant.totalStock <= threshold;
    }

    if (variant is Map) {
      final sizes = variant['sizes'];
      if (sizes is List && sizes.isNotEmpty) {
        for (final sz in sizes) {
          if (sz is Map) {
            final stock = int.tryParse(sz['stock']?.toString() ?? '0') ?? 0;
            if (stock <= threshold) return true;
          }
        }
        return false;
      }
      final vStock = int.tryParse(variant['stock']?.toString() ?? '0') ?? 0;
      return vStock <= threshold;
    }

    return false;
  }

  /// Returns true if a standalone [item] has stock <= threshold, or if any of
  /// its variants/sizes has stock <= threshold.
  static bool isItemLowStock(dynamic item, double defaultThreshold) {
    if (item is! Map) return false;
    final threshold = effectiveThreshold(item, defaultThreshold);
    final rawVars = item['variants'];
    if (rawVars is List && rawVars.isNotEmpty) {
      return rawVars.any((v) => isVariantLowStock(v, threshold));
    }
    final stock = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;
    return stock <= threshold;
  }

  /// Counts the number of low-stock cards in [inventory] (one per low-stock variant
  /// for variant items, or one per item when no variants exist), matching
  /// InventoryScreen's `_displayRows` when `showLowStockOnly` is enabled.
  static int countLowStockEntries(
    List<dynamic> inventory,
    double defaultThreshold,
  ) {
    int count = 0;
    for (final item in inventory) {
      if (item is! Map) continue;
      final threshold = effectiveThreshold(item, defaultThreshold);
      final rawVars = item['variants'];
      if (rawVars is List && rawVars.isNotEmpty) {
        for (final v in rawVars) {
          if (isVariantLowStock(v, threshold)) {
            count++;
          }
        }
      } else {
        final stock = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;
        if (stock <= threshold) {
          count++;
        }
      }
    }
    return count;
  }
}
