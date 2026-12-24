import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/presentation/screens/purchase/add_purchase_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';

class FakePurchaseBloc extends Bloc<PurchaseEvent, PurchaseState>
    implements PurchaseBloc {
  final List<PurchaseEvent> recordedEvents = [];

  FakePurchaseBloc(super.initialState) {
    on<PurchaseEvent>((event, emit) {
      recordedEvents.add(event);
    });
  }
}

void main() {
  testWidgets(
    'AddPurchaseScreen formats supplier/product labels, accepts multi-digit inputs, and submits purchase',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeBloc = FakePurchaseBloc(
        const PurchaseState(
          suppliers: [
            {'id': 'sup-1', 'name': 'Ak', 'businessName': 'A K Company'},
            {'id': 'sup-2', 'name': 'S', 'business_name': 'S S Ltd.'},
          ],
        ),
      );

      final inventory = [
        {
          'id': 'item-1',
          'name': 'Shirts',
          'category': 'Others',
          'price': 0.0,
          'variants': [],
        },
        {
          'id': 'item-2',
          'name': 'Sweater ',
          'category': 'LTES',
          'price': 350.0,
          'variants': ['bad-variant-entry'], // Ensure malformed variants don't break selection
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: AddPurchaseScreen(
              inventoryLoader: () async => inventory,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Open Supplier dropdown & verify "Company (Name)" format
      await tester.tap(find.text('Supplier *'));
      await tester.pumpAndSettle();
      expect(find.text('A K Company (Ak)'), findsWidgets);
      expect(find.text('S S Ltd. (S)'), findsWidgets);

      await tester.tap(find.text('A K Company (Ak)').last);
      await tester.pumpAndSettle();

      // Open Product dropdown & verify "Product (Category)" format
      final productDropdown = find.ancestor(
        of: find.text('Select Product *'),
        matching: find.byType(DropdownButtonFormField<String>),
      );
      await tester.ensureVisible(productDropdown);
      await tester.tap(productDropdown);
      await tester.pumpAndSettle();
      expect(find.text('Shirts (Others)'), findsWidgets);
      expect(find.text('Sweater (LTES)'), findsWidgets);

      await tester.tap(find.text('Shirts (Others)').last);
      await tester.pumpAndSettle();

      // Enter multi-digit Qty (10) & Rate (220)
      final qtyField = find.widgetWithText(TextFormField, 'Qty');
      final rateField = find.widgetWithText(TextFormField, 'Rate ₹');
      await tester.enterText(qtyField, '10');
      await tester.enterText(rateField, '220');
      await tester.pumpAndSettle();

      expect(find.text('₹2200.00'), findsWidgets);

      // Scroll to Confirm Purchase button & tap
      final confirmBtn = find.text('Confirm Purchase (Credit Stock)');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      // Must NOT show invalid product error
      expect(
        find.text('Please add at least one valid product line item.'),
        findsNothing,
      );

      final addedEvents = fakeBloc.recordedEvents.whereType<AddPurchaseOrder>().toList();
      expect(addedEvents.length, 1);
      final payload = addedEvents.first.purchase;
      expect(payload['supplierId'], 'sup-1');
      expect(payload['grandTotal'], 2200.0);
      expect(payload['totalQuantity'], 10);
      final items = payload['items'] as List;
      expect(items.length, 1);
      expect(items.first['itemId'], 'item-1');
      expect(items.first['quantity'], 10);
      expect(items.first['unitPrice'], 220.0);
    },
  );

  testWidgets(
    'AddPurchaseScreen uses rupee icon for Payment Status and handles optional Partial Amount',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeBloc = FakePurchaseBloc(
        const PurchaseState(
          suppliers: [
            {'id': 'sup-1', 'name': 'Ak', 'businessName': 'A K Company'},
          ],
        ),
      );

      final inventory = [
        {
          'id': 'item-1',
          'name': 'Shirts',
          'category': 'Others',
          'price': 0.0,
          'variants': [],
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: AddPurchaseScreen(
              inventoryLoader: () async => inventory,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.price_check_outlined), findsNothing);
      expect(find.byIcon(Icons.currency_rupee_rounded), findsOneWidget);
      expect(find.text('Partial Amount (₹) (Optional)'), findsNothing);

      await tester.tap(find.text('Supplier *'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A K Company (Ak)').last);
      await tester.pumpAndSettle();

      // Switch Payment Status to Partial
      await tester.tap(find.text('Unpaid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partial').last);
      await tester.pumpAndSettle();

      expect(find.text('Partial Amount (₹) (Optional)'), findsOneWidget);

      // Select product and enter Qty=10, Rate=220 (Grand Total = 2200)
      final productDropdown = find.ancestor(
        of: find.text('Select Product *'),
        matching: find.byType(DropdownButtonFormField<String>),
      );
      await tester.ensureVisible(productDropdown);
      await tester.tap(productDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shirts (Others)').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Qty'), '10');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rate ₹'),
        '220',
      );
      await tester.pumpAndSettle();

      // Enter Partial Amount = 500
      final partialField = find.widgetWithText(
        TextFormField,
        'Partial Amount (₹) (Optional)',
      );
      await tester.ensureVisible(partialField);
      await tester.enterText(partialField, '500');
      await tester.pumpAndSettle();

      // Verify summary shows reduced Grand Total (Balance Due) = ₹1700.00
      expect(find.text('Grand Total (Balance Due)'), findsOneWidget);
      expect(find.text('₹1700.00'), findsOneWidget);

      final confirmBtn = find.text('Confirm Purchase (Credit Stock)');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      final addedEvents =
          fakeBloc.recordedEvents.whereType<AddPurchaseOrder>().toList();
      expect(addedEvents.length, 1);
      final payload = addedEvents.first.purchase;
      expect(payload['paymentStatus'], 'Partial');
      expect(payload['paidAmount'], 500.0);
      expect(payload['grandTotal'], 2200.0);
    },
  );

  testWidgets(
    'AddPurchaseScreen allows selecting No Suppliers associated and submits null supplierId',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeBloc = FakePurchaseBloc(
        const PurchaseState(suppliers: []),
      );

      final inventory = [
        {
          'id': 'item-1',
          'name': 'Shirts',
          'category': 'Others',
          'price': 0.0,
          'variants': [],
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: AddPurchaseScreen(
              inventoryLoader: () async => inventory,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Supplier *'));
      await tester.pumpAndSettle();
      expect(find.text('No Suppliers associated'), findsWidgets);
      await tester.tap(find.text('No Suppliers associated').last);
      await tester.pumpAndSettle();

      final productDropdown = find.ancestor(
        of: find.text('Select Product *'),
        matching: find.byType(DropdownButtonFormField<String>),
      );
      await tester.ensureVisible(productDropdown);
      await tester.tap(productDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shirts (Others)').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Qty'), '2');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rate ₹'),
        '150',
      );
      await tester.pumpAndSettle();

      final confirmBtn = find.text('Confirm Purchase (Credit Stock)');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      final addedEvents =
          fakeBloc.recordedEvents.whereType<AddPurchaseOrder>().toList();
      expect(addedEvents.length, 1);
      final payload = addedEvents.first.purchase;
      expect(payload['supplierId'], isNull);
      expect(payload['grandTotal'], 300.0);
    },
  );

  group('AddPurchaseScreen invoice number formatting', () {
    test('generates NP-DDMM-001 default and increments serial for same date', () {
      final date = DateTime(2026, 12, 24);
      expect(
        AddPurchaseScreen.generateDefaultInvoiceNo(date, const []),
        'NP-2412-001',
      );
      expect(
        AddPurchaseScreen.generateDefaultInvoiceNo(date, const [
          {'purchaseNumber': 'NP-2412-001'},
          {'invoiceNo': 'NP-2412-002'},
          {'invoice_no': 'NP-2312-009'}, // different date ignored
          {'invoiceNo': 'NP-2412-INV99'}, // non-numeric suffix ignored
        ]),
        'NP-2412-003',
      );
      expect(
        AddPurchaseScreen.generateDefaultInvoiceNo(DateTime(2026, 1, 5), const []),
        'NP-0501-001',
      );
    });

    test('always enforces NP- prefix without duplicating NP-', () {
      final date = DateTime(2026, 12, 24);
      expect(
        AddPurchaseScreen.formatInvoiceNo(
          '',
          date: date,
          existingPurchases: const [],
        ),
        'NP-2412-001',
      );
      expect(
        AddPurchaseScreen.formatInvoiceNo(
          'INV-1049',
          date: date,
          existingPurchases: const [],
        ),
        'NP-INV-1049',
      );
      expect(
        AddPurchaseScreen.formatInvoiceNo(
          'np-INV-1049',
          date: date,
          existingPurchases: const [],
        ),
        'NP-INV-1049',
      );
      expect(
        AddPurchaseScreen.formatInvoiceNo(
          'NP-',
          date: date,
          existingPurchases: const [],
        ),
        'NP-2412-001',
      );
    });
  });

  testWidgets(
    'AddPurchaseScreen submits prefixed NP- invoice number when user types input',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeBloc = FakePurchaseBloc(
        const PurchaseState(
          suppliers: [
            {'id': 'sup-1', 'name': 'Ak', 'businessName': 'A K Company'},
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: AddPurchaseScreen(
              inventoryLoader: () async => [
                {
                  'id': 'item-1',
                  'name': 'Shirts',
                  'category': 'Others',
                  'price': 0.0,
                  'variants': [],
                },
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Supplier *'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A K Company (Ak)').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Invoice / Bill No.'),
        'BILL-77',
      );

      final productDropdown = find.ancestor(
        of: find.text('Select Product *'),
        matching: find.byType(DropdownButtonFormField<String>),
      );
      await tester.ensureVisible(productDropdown);
      await tester.tap(productDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shirts (Others)').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Qty'), '1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Rate ₹'), '100');
      await tester.pumpAndSettle();

      final confirmBtn = find.text('Confirm Purchase (Credit Stock)');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      final addedEvents =
          fakeBloc.recordedEvents.whereType<AddPurchaseOrder>().toList();
      expect(addedEvents.length, 1);
      expect(addedEvents.first.purchase['invoiceNo'], 'NP-BILL-77');
      expect(addedEvents.first.purchase['purchaseNumber'], 'NP-BILL-77');
    },
  );
}
