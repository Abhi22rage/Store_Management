import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/presentation/screens/inventory/widgets/inventory_item_form.dart';

void main() {
  test(
    'normalizeItemRow preserves existing sizes without converting blank or real sizes to Standard',
    () {
      final raw = <String, dynamic>{
        'id': 'item-sweater',
        'item_name': 'Sweater',
        'has_variants': true,
        'categories': {'name': 'LTES'},
        'variants': [
          {
            'id': 'stale-var',
            'color': 'Default',
            'sizes': [
              {'id': 'stale-sz', 'size': 'Standard', 'stock': 0},
            ],
          },
        ],
        'items_size': [
          {
            'id': 'sz-maroon-28',
            'variant_name': 'Maroon',
            'size': '28',
            'stock': 0,
            'cost_price': 350.0,
            'retail_price': 420.0,
          },
        ],
      };

      final normalized = ApiService.normalizeItemRowForTest(raw);
      final variants = normalized['variants'] as List;
      expect(variants.length, 1);
      final maroon = variants.first as Map;
      expect(maroon['color'], 'Maroon');
      final sizes = maroon['sizes'] as List;
      expect(sizes.length, 1);
      expect((sizes.first as Map)['size'], '28');
      expect((sizes.first as Map)['stock'], 0);
    },
  );

  test(
    'normalizeItemRow preserves single Standard item as non-variant when has_variants is false',
    () {
      final raw = <String, dynamic>{
        'id': 'item-shirts',
        'item_name': 'Shirts',
        'has_variants': false,
        'categories': {'name': 'Others'},
        'items_size': [
          {
            'id': 'sz-std',
            'size': 'Standard',
            'stock': 0,
            'cost_price': 0.0,
            'retail_price': 0.0,
            'barcode': 'SHIRTS',
          },
        ],
      };

      final normalized = ApiService.normalizeItemRowForTest(raw);
      expect(normalized['hasVariants'], isFalse);
      expect(normalized['size'], 'Standard');
      expect(normalized['stock'], 0);
      final variants = normalized['variants'] as List;
      expect(variants.length, 1);
      final sizes = (variants.first as Map)['sizes'] as List;
      expect(sizes.length, 1);
      expect((sizes.first as Map)['size'], 'Standard');
    },
  );

  testWidgets(
    'InventoryItemForm keeps Multi-Size & Variant Matrix switch enabled when editing a single Standard item',
    (tester) async {
      final singleStandardItem = ApiService.normalizeItemRowForTest({
        'id': 'item-shirts',
        'item_name': 'Shirts',
        'has_variants': false,
        'categories': {'name': 'Others'},
        'items_size': [
          {
            'id': 'sz-std',
            'size': 'Standard',
            'stock': 0,
            'cost_price': 0.0,
            'retail_price': 0.0,
            'barcode': 'SHIRTS',
          },
        ],
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InventoryItemForm(
              item: singleStandardItem,
              categories: const [
                {'name': 'Others', 'subcategories': []},
              ],
              onSave: () {},
            ),
          ),
        ),
      );

      await tester.pump();

      final switchFinder = find.byType(SwitchListTile);
      expect(switchFinder, findsOneWidget);
      final switchWidget = tester.widget<SwitchListTile>(switchFinder);
      expect(switchWidget.value, isFalse);
      expect(switchWidget.onChanged, isNotNull);

      await tester.tap(switchFinder);
      await tester.pump();

      final updatedSwitch = tester.widget<SwitchListTile>(switchFinder);
      expect(updatedSwitch.value, isTrue);
    },
  );
}
