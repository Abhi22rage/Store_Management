import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/utils/stock_value_utils.dart';
import 'package:smart_store/src/presentation/screens/analytics/stock_value_screen.dart';

void main() {
  final sampleInventory = [
    {
      'id': 'item-1',
      'name': 'Pants',
      'category': 'SPS',
      'price': 220.0,
      'retailPrice': 300.0,
      'stock': 14,
      'variants': [
        {
          'color': 'White',
          'sizes': [
            {
              'size': '20',
              'stock': 7,
              'cost_price': 220.0,
              'retail_price': 300.0,
            },
            {
              'size': '22',
              'stock': 7,
              'cost_price': 220.0,
              'retail_price': 310.0,
            },
          ],
        },
        {
          'color': 'Black',
          'sizes': [
            {
              'size': '30',
              'stock': 0,
              'cost_price': 220.0,
              'retail_price': 300.0,
            },
          ],
        },
      ],
    },
    {
      'id': 'item-2',
      'name': 'Sweater',
      'category': 'LTES',
      'color': 'Navy',
      'size': 'L',
      'price': 500.0,
      'retailPrice': 900.0,
      'stock': 4,
      'variants': <dynamic>[],
    },
  ];

  group('StockValueUtils', () {
    test('computes category, item, variant, and size stock values accurately', () {
      final breakdown = StockValueUtils.compute(sampleInventory);

      // Pants: 14 * 220 = 3080 cost, (7*300 + 7*310) = 4270 retail
      // Sweater: 4 * 500 = 2000 cost, 4*900 = 3600 retail
      expect(breakdown.totalUnits, 18);
      expect(breakdown.totalCostValue, 5080.0);
      expect(breakdown.totalRetailValue, 7870.0);

      expect(breakdown.categories.length, 2);
      expect(breakdown.categories.first.categoryName, 'SPS');
      expect(breakdown.categories.first.costValue, 3080.0);
      expect(breakdown.categories.first.retailValue, 4270.0);
      expect(breakdown.categories.last.categoryName, 'LTES');
      expect(breakdown.categories.last.costValue, 2000.0);

      final pants = breakdown.items.firstWhere((i) => i.itemName == 'Pants');
      expect(pants.variants.length, 2);
      expect(pants.variants.first.variantName, 'White');
      expect(pants.variants.first.totalUnits, 14);
      expect(pants.variants.first.costValue, 3080.0);
      expect(pants.variants.first.sizes.map((s) => s.size).toList(), ['20', '22']);
    });

    test('filters items by categoryFilter while preserving category summary', () {
      final filtered = StockValueUtils.compute(
        sampleInventory,
        categoryFilter: 'LTES',
      );
      expect(filtered.items.length, 1);
      expect(filtered.items.first.itemName, 'Sweater');
      expect(filtered.categories.length, 2);
    });
  });

  group('StockValueScreen', () {
    testWidgets('shows Categories and Items x Variants with Cost and Retail values', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StockValueScreen(
            initialInventory: sampleInventory,
            isPrivilegedOverride: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TOTAL STOCK VALUE (COST)'), findsOneWidget);
      expect(find.text('₹5,080'), findsOneWidget);
      expect(find.text('Retail value: ₹7,870'), findsOneWidget);

      expect(find.text('SPS'), findsOneWidget);
      expect(find.text('LTES'), findsOneWidget);

      // Tap category SPS to jump to Items x Variants tab filtered to SPS
      await tester.tap(find.text('SPS'));
      await tester.pumpAndSettle();

      expect(find.text('Category: SPS'), findsOneWidget);
      expect(find.text('Pants'), findsOneWidget);
      expect(find.text('White'), findsOneWidget);
      expect(find.text('Size 20: 7 pcs • ₹1,540'), findsOneWidget);
      expect(find.text('Size 22: 7 pcs • ₹1,540'), findsOneWidget);
      expect(find.text('Sweater'), findsNothing);
    });

    testWidgets('hides valuation from non-privileged staff', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StockValueScreen(
            initialInventory: sampleInventory,
            isPrivilegedOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Stock cost valuation is only visible to Owners and Managers.'),
        findsOneWidget,
      );
      expect(find.text('₹5,080'), findsNothing);
    });
  });
}

