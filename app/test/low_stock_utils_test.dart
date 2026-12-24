import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/core/utils/low_stock_utils.dart';
import 'package:smart_store/src/presentation/screens/inventory/inventory_screen.dart';

void main() {
  test(
    'LowStockUtils resolves thresholds and variant low-stock accurately',
    () {
      final whiteVariant = ItemVariant(
        id: 'v-white',
        color: 'White',
        sizes: [
          VariantSize(id: 's1', size: '20', stock: 7),
          VariantSize(id: 's2', size: '22', stock: 7),
        ],
      );

      expect(LowStockUtils.isVariantLowStock(whiteVariant, 5.0), isFalse);
      expect(LowStockUtils.isVariantLowStock(whiteVariant, 10.0), isTrue);

      final itemWithSnakeThreshold = {
        'id': 'p1',
        'low_stock_threshold': 5,
        'variants': [whiteVariant.toJson()],
      };
      expect(
        LowStockUtils.effectiveThreshold(itemWithSnakeThreshold, 10.0),
        5.0,
      );
      expect(
        LowStockUtils.isItemLowStock(itemWithSnakeThreshold, 10.0),
        isFalse,
      );
    },
  );

  testWidgets(
    'VariantItemRowCard updates selected low-stock size when lowStockThreshold changes',
    (tester) async {
      final variant = ItemVariant(
        id: 'v-white',
        color: 'White',
        sizes: [
          VariantSize(
            id: 's20',
            size: '20',
            stock: 7,
            costPrice: 220,
            retailPrice: 300,
          ),
          VariantSize(
            id: 's22',
            size: '22',
            stock: 2,
            costPrice: 220,
            retailPrice: 300,
          ),
        ],
      );
      final item = {'id': 'item-pants', 'name': 'Pants', 'category': 'SPS'};

      Widget buildCard(double threshold) {
        return MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VariantItemRowCard(
                item: item,
                variant: variant,
                lowStockThreshold: threshold,
                lowStockAlertEnabled: true,
                preferLowStockSize: true,
                onEdit: () {},
                onDelete: () {},
              ),
            ),
          ),
        );
      }

      // Initial render with default threshold 10.0 picks Size 20 (7 <= 10)
      await tester.pumpWidget(buildCard(10.0));
      expect(find.text('7 units'), findsOneWidget);

      // Once settings load with threshold 5.0, card must switch to Size 22 (2 <= 5 -> LOW STOCK)
      await tester.pumpWidget(buildCard(5.0));
      await tester.pumpAndSettle();

      expect(find.text('2 units'), findsOneWidget);
      expect(find.text('LOW STOCK'), findsOneWidget);
      expect(find.text('IN STOCK'), findsNothing);
    },
  );

  testWidgets(
    'Size dropdown expands directly below the clicked pill and shows Size only on first row',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final variant = ItemVariant(
        id: 'v-yellow',
        color: 'G. Yellow',
        sizes: [
          VariantSize(id: 's20', size: '20', stock: 7, costPrice: 180, retailPrice: 240),
          VariantSize(id: 's22', size: '22', stock: 5, costPrice: 180, retailPrice: 240),
          VariantSize(id: 's24', size: '24', stock: 3, costPrice: 180, retailPrice: 240),
        ],
      );
      final item = {'id': 'item-tshirt', 'name': 'T.Shirt', 'category': 'SPS'};

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: VariantItemRowCard(
                item: item,
                variant: variant,
                lowStockThreshold: 2,
                lowStockAlertEnabled: true,
                preferLowStockSize: false,
                onEdit: () {},
                onDelete: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final triggerFinder = find.text('Size: ').first;
      final triggerBox = tester.getRect(
        find.ancestor(of: triggerFinder, matching: find.byType(InkWell)).first,
      );

      await tester.tap(triggerFinder);
      await tester.pumpAndSettle();

      // Overlay menu uses ListView.builder; check its left edge and top edge.
      final listFinder = find.byType(ListView);
      expect(listFinder, findsOneWidget);
      final menuBox = tester.getRect(listFinder);

      expect((menuBox.left - triggerBox.left).abs(), lessThanOrEqualTo(1.5));
      expect(menuBox.top, greaterThanOrEqualTo(triggerBox.bottom));
      expect(menuBox.top - triggerBox.bottom, lessThanOrEqualTo(8.0));

      // First row shows "Size: 20", subsequent rows show just "22" / "24".
      final labels = tester
          .widgetList<RichText>(
            find.descendant(of: listFinder, matching: find.byType(RichText)),
          )
          .map((w) => w.text.toPlainText())
          .where((t) => t != String.fromCharCode(Icons.check_rounded.codePoint))
          .toList();
      expect(labels, ['Size: 20', '22', '24']);
    },
  );
}
