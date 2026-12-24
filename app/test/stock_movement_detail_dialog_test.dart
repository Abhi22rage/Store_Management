import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/stock_movement_ledger_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/movement_type_badge.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/stock_movement_detail_dialog.dart';

class _FakePurchaseBloc extends Bloc<PurchaseEvent, PurchaseState>
    implements PurchaseBloc {
  final List<PurchaseEvent> addedEvents = [];

  _FakePurchaseBloc(super.initialState);

  @override
  void add(PurchaseEvent event) {
    addedEvents.add(event);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'StockMovementDetailDialog displays SKU stock transition, downward arrow for reductions, and formatted Return/Invoice/Sale No',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StockMovementDetailDialog(
            movement: {
              'id': 'mvt-1',
              'movement_type': 'Purchase Return',
              'reference_type': 'purchase_return',
              'reference_id': '03f753bd-1111-2222-3333-444455552b3a',
              'reference_number': 'PR-AK/26-27/1161-002',
              'item_name': 'T.Shirt',
              'category_name': 'T-Shirts',
              'size': '30',
              'colour': 'WHITE RED',
              'previous_stock': 10,
              'quantity_in': 0,
              'quantity_out': 2,
              'updated_stock': 8,
              'purchase_rate': 230.0,
              'user_name': 'Ajit Nath',
              'remarks': 'Purchase Return approved (PR-AK/26-27/1161-002): Damaged',
              'created_at': '2026-12-17T16:06:00Z',
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Transaction Details'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('T-Shirts'), findsOneWidget);
    expect(find.text('Quantity'), findsNothing);
    expect(find.byIcon(Icons.info_rounded), findsNothing);
    expect(find.text('Stock Decreased by 2 Units'), findsNothing);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('-2'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(find.text('Return No'), findsOneWidget);
    expect(find.text('PR-AK/26-27/1161-002'), findsOneWidget);
    expect(find.text('03f753bd...2b3a'), findsNothing);
  });

  testWidgets(
      'StockMovementDetailDialog displays Sale Invoice No and upward arrow on stock additions',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StockMovementDetailDialog(
            movement: {
              'id': 'mvt-2',
              'movement_type': 'Purchase',
              'reference_type': 'purchase',
              'reference_id': 'pur-uuid-1234',
              'reference_number': 'AK/26-27/1161',
              'item_name': 'T.Shirt',
              'category_name': 'T-Shirts',
              'size': '30',
              'colour': 'WHITE RED',
              'previous_stock': 0,
              'quantity_in': 10,
              'quantity_out': 0,
              'updated_stock': 10,
              'purchase_rate': 230.0,
              'user_name': 'Ajit Nath',
              'created_at': '2026-12-17T15:00:00Z',
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('+10'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.text('Invoice No'), findsOneWidget);
    expect(find.text('AK/26-27/1161'), findsOneWidget);
  });

  testWidgets(
      'StockMovementLedgerScreen renders redesigned header, KPI cards, filter icon sheet, and reference rows cleanly',
      (tester) async {
    final bloc = _FakePurchaseBloc(
      const PurchaseState(
        stockMovements: [
          {
            'id': 'mvt-sale-1',
            'movement_type': 'Sales',
            'reference_type': 'sale',
            'reference_id': 'sale-uuid-1',
            'reference_number': 'PC/INV/26-27/0001',
            'item_name': 'T.Shirt',
            'size': '30',
            'previous_stock': 8,
            'quantity_in': 0,
            'quantity_out': 1,
            'updated_stock': 7,
            'user_name': 'Cashier',
            'remarks': 'Sale Invoice PC/INV/26-27/0001',
            'created_at': '2026-12-17T16:10:00Z',
          },
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: const StockMovementLedgerScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Stock Movement Ledger'), findsOneWidget);
    expect(find.text('Total In'), findsOneWidget);
    expect(find.text('Total Out'), findsOneWidget);
    expect(find.text('Current Stock'), findsOneWidget);
    expect(find.text('Movement Records'), findsOneWidget);
    expect(find.text('Date & Ref'), findsOneWidget);
    expect(find.text('PC/INV/26-27/0001'), findsOneWidget);
    expect(find.text('Sales'), findsAtLeastNWidgets(1));
    expect(find.byIcon(Icons.local_offer_rounded), findsOneWidget);
    expect(find.byType(MovementTypeBadge), findsNothing);
    expect(find.text('Size: 30'), findsOneWidget);
    expect(find.text('-1'), findsNWidgets(2)); // Current Stock KPI + Row Qty
    expect(find.text('7'), findsOneWidget);
    expect(find.text('1 of 1'), findsOneWidget);

    // Extra filter icon removed from top bar; labeled inline dropdowns present instead
    expect(find.byIcon(Icons.filter_alt_outlined), findsNothing);
    expect(find.text('Item'), findsOneWidget);
    expect(find.text('Movement Type'), findsOneWidget);
    expect(find.text('Date Range'), findsOneWidget);

    // Selecting a Movement Type opens horizontal Wrap pill popup with icons & dispatches FetchStockMovementsEvent
    await tester.tap(find.text('All Types').last);
    await tester.pumpAndSettle();
    expect(find.byType(Wrap), findsOneWidget);
    expect(find.byIcon(Icons.shopping_cart_rounded), findsOneWidget);
    await tester.tap(find.text('Purchase').last);
    await tester.pumpAndSettle();
    expect(
      bloc.addedEvents.whereType<FetchStockMovementsEvent>().last.movementType,
      'Purchase',
    );

    // Selecting Custom Range shows inline From / To pickers
    await tester.tap(find.text('All Dates').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom Range').last);
    await tester.pumpAndSettle();
    expect(find.text('From'), findsOneWidget);
    expect(find.text('To'), findsOneWidget);
  });

  test(
      'groupMovementsByReference groups shared invoice/return/sale refs while keeping transfers and manual entries distinct',
      () {
    final grouped = StockMovementLedgerScreen.groupMovementsByReference([
      for (final sz in ['30', '32', '36', '38'])
        {
          'id': 'p-$sz',
          'movement_type': 'Purchase',
          'reference_type': 'purchase',
          'reference_id': 'pur-ak-1161',
          'reference_number': 'AK/26-27/1161',
          'item_name': 'T.Shirt',
          'size': sz,
          'quantity_in': 10,
          'quantity_out': 0,
        },
      {
        'id': 'tr-out',
        'movement_type': 'Transfer Out',
        'reference_type': 'stock_transfer',
        'reference_id': 'tr-1',
        'reference_number': 'TRF-001',
      },
      {
        'id': 'tr-in',
        'movement_type': 'Transfer In',
        'reference_type': 'stock_transfer',
        'reference_id': 'tr-1',
        'reference_number': 'TRF-001',
      },
      {
        'id': 'man-1',
        'movement_type': 'Manual Stock In',
        'reference_type': 'manual_adjustment',
        'item_name': 'Shirt',
      },
      {
        'id': 'man-2',
        'movement_type': 'Manual Stock In',
        'reference_type': 'manual_adjustment',
        'item_name': 'Pants',
      },
    ]);

    expect(grouped.length, 5);
    expect(grouped[0].length, 4);
    expect(grouped[1].single['movement_type'], 'Transfer Out');
    expect(grouped[2].single['movement_type'], 'Transfer In');
    expect(grouped[3].single['id'], 'man-1');
    expect(grouped[4].single['id'], 'man-2');
  });

  testWidgets(
      'StockMovementLedgerScreen groups multi-SKU invoice rows into one row and shows all SKUs in detail dialog',
      (tester) async {
    final bloc = _FakePurchaseBloc(
      PurchaseState(
        stockMovements: [
          for (final entry in [
            ('30', 230.0),
            ('32', 230.0),
            ('36', 250.0),
            ('38', 260.0),
          ])
            {
              'id': 'mvt-${entry.$1}',
              'movement_type': 'Purchase',
              'reference_type': 'purchase',
              'reference_id': 'pur-ak-1161',
              'reference_number': 'AK/26-27/1161',
              'item_name': 'T.Shirt',
              'size': entry.$1,
              'colour': 'WHITE RED',
              'sku': 'TSH-${entry.$1}',
              'previous_stock': 0,
              'quantity_in': 10,
              'quantity_out': 0,
              'updated_stock': 10,
              'purchase_rate': entry.$2,
              'user_name': 'Ajit Nath',
              'remarks': 'Stock In from Purchase Invoice AK/26-27/1161',
              'created_at': '2026-12-16T17:43:00Z',
            },
        ],
      ),
    );

    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: const StockMovementLedgerScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Grouped into 1 row showing summed qty & variant count + solid filled Purchase icon
    expect(find.text('AK/26-27/1161'), findsOneWidget);
    expect(find.text('Purchase'), findsAtLeastNWidgets(1));
    expect(find.byIcon(Icons.shopping_cart_rounded), findsOneWidget);
    expect(find.byType(MovementTypeBadge), findsNothing);
    expect(find.text('4 variants'), findsOneWidget);
    expect(find.text('+40'), findsOneWidget);
    expect(find.text('Multi'), findsOneWidget);

    // Open grouped detail dialog by tapping the grouped row and verify all 4 individual SKU entries are preserved inside
    await tester.tap(find.text('AK/26-27/1161'));
    await tester.pumpAndSettle();

    expect(find.text('4 SKUs'), findsNWidgets(2)); // Ledger row sublabel + Dialog badge
    expect(find.text('ITEM / SKU MOVEMENTS (4)'), findsOneWidget);
    expect(find.text('Size: 30 • Color: WHITE RED • TSH-30'), findsOneWidget);
    expect(find.text('Size: 32 • Color: WHITE RED • TSH-32'), findsOneWidget);
    expect(find.text('Size: 36 • Color: WHITE RED • TSH-36'), findsOneWidget);
    expect(find.text('Size: 38 • Color: WHITE RED • TSH-38'), findsOneWidget);
    expect(find.text('Stock: 0 → 10 pcs'), findsNWidgets(4));
    expect(find.text('₹9700.00'), findsOneWidget);
  });
}

