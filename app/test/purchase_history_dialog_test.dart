import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_history_screen.dart';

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
    'Clicking a purchase row opens popup dialog and Supplier/Date filters filter list',
    (tester) async {
      final todayIso = DateTime.now().toUtc().toIso8601String();
      final olderIso =
          DateTime.now().subtract(const Duration(days: 5)).toUtc().toIso8601String();
      final fakeBloc = FakePurchaseBloc(
        PurchaseState(
          status: PurchaseStatus.success,
          purchases: [
            {
              'id': 'pur-001',
              'purchaseNumber': '001',
              'supplierName': 'S',
              'supplierBusinessName': 'S S Ltd.',
              'suppliers': const {
                'name': 'S',
                'business_name': 'S S Ltd.',
                'phone': '9876543210',
              },
              'date': todayIso,
              'totalQuantity': 10,
              'subTotal': 2200.0,
              'discount': 0.0,
              'additionalCharges': 50.0,
              'grandTotal': 2250.0,
              'paymentMethod': 'Cash',
              'paymentStatus': 'Paid',
              'status': 'Confirmed',
              'notes': 'Urgent restock',
              'items': const [
                {
                  'item_name': 'Pants',
                  'size': '30',
                  'colour': 'Black',
                  'quantity': 10,
                  'unit_price': 220.0,
                  'discount': 0.0,
                  'subtotal': 2200.0,
                },
              ],
            },
            {
              'id': 'pur-002',
              'purchaseNumber': '002',
              'supplierName': 'Ak',
              'supplierBusinessName': 'A K Company',
              'suppliers': const {
                'name': 'Ak',
                'business_name': 'A K Company',
              },
              'date': olderIso,
              'totalQuantity': 5,
              'subTotal': 1000.0,
              'discount': 0.0,
              'additionalCharges': 0.0,
              'grandTotal': 1000.0,
              'paymentMethod': 'UPI',
              'paymentStatus': 'Unpaid',
              'status': 'Confirmed',
              'items': const [],
            },
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: const PurchaseHistoryScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // List shows Supplier Company Names & omits Total Qty / Actions
      expect(find.text('S S Ltd.'), findsOneWidget);
      expect(find.text('A K Company'), findsOneWidget);
      expect(find.text('TOTAL QTY'), findsNothing);
      expect(find.text('ACTIONS'), findsNothing);
      expect(find.text('Search by Supplier'), findsOneWidget);
      expect(find.text('Date Range'), findsOneWidget);

      // Filter by Supplier: A K Company
      await tester.tap(find.text('All Suppliers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A K Company').last);
      await tester.pumpAndSettle();

      expect(find.text('002'), findsOneWidget);
      expect(find.text('001'), findsNothing);

      // Reset Supplier filter back to All Suppliers
      await tester.tap(find.text('A K Company').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Suppliers').last);
      await tester.pumpAndSettle();
      expect(find.text('001'), findsOneWidget);
      expect(find.text('002'), findsOneWidget);

      // Filter by Date Range preset: Today
      await tester.tap(find.byKey(const ValueKey('date_filter_All Dates_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today').last);
      await tester.pumpAndSettle();

      expect(find.text('001'), findsOneWidget);
      expect(find.text('002'), findsNothing);

      // Select Custom Range -> opens popup dialog with From/To boxes
      await tester.tap(find.byKey(const ValueKey('date_filter_Today_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom Range').last);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('From'), findsOneWidget);
      expect(find.text('To'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);

      // Apply the custom range -> dialog closes and chip appears
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('001'), findsOneWidget);
      expect(find.text('002'), findsOneWidget);

      // Reset Date Range back to All Dates via dropdown
      await tester.tap(
        find.byKey(const ValueKey('date_filter_Custom Range_2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Dates').last);
      await tester.pumpAndSettle();
      expect(find.text('001'), findsOneWidget);
      expect(find.text('002'), findsOneWidget);

      // Tap directly on the purchase row 001 to open details popup
      await tester.tap(find.text('001'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Invoice / PO: 001'), findsOneWidget);
      expect(find.text('S S Ltd. (S)'), findsOneWidget);
      expect(find.text('Pants'), findsOneWidget);
      expect(find.text('₹2250.00'), findsWidgets);
      expect(find.text('Initiate Return'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'Status filter filters purchase history list locally',
    (tester) async {
      final todayIso = DateTime.now().toUtc().toIso8601String();
      final fakeBloc = FakePurchaseBloc(
        PurchaseState(
          status: PurchaseStatus.success,
          purchases: [
            {
              'id': 'pur-confirmed',
              'purchaseNumber': 'PO-CONF',
              'supplierName': 'Alpha',
              'date': todayIso,
              'grandTotal': 1200.0,
              'paymentStatus': 'Paid',
              'status': 'Confirmed',
            },
            {
              'id': 'pur-draft',
              'purchaseNumber': 'PO-DRAFT',
              'supplierName': 'Beta',
              'date': todayIso,
              'grandTotal': 800.0,
              'paymentStatus': 'Unpaid',
              'status': 'Draft',
            },
            {
              'id': 'pur-received',
              'purchaseNumber': 'PO-RECV',
              'supplierName': 'Gamma',
              'date': todayIso,
              'grandTotal': 500.0,
              'paymentStatus': 'Partial',
              'status': 'Received',
            },
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: const PurchaseHistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PO-CONF'), findsOneWidget);
      expect(find.text('PO-DRAFT'), findsOneWidget);
      expect(find.text('PO-RECV'), findsOneWidget);

      // Filter by Draft
      await tester.tap(
        find.byKey(const ValueKey('status_filter_All')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draft').last);
      await tester.pumpAndSettle();

      expect(find.text('PO-DRAFT'), findsOneWidget);
      expect(find.text('PO-CONF'), findsNothing);
      expect(find.text('PO-RECV'), findsNothing);

      // Filter by Received
      await tester.tap(
        find.byKey(const ValueKey('status_filter_Draft')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Received').last);
      await tester.pumpAndSettle();

      expect(find.text('PO-RECV'), findsOneWidget);
      expect(find.text('PO-CONF'), findsNothing);
      expect(find.text('PO-DRAFT'), findsNothing);

      // Reset all filters restores all rows
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();

      expect(find.text('PO-CONF'), findsOneWidget);
      expect(find.text('PO-DRAFT'), findsOneWidget);
      expect(find.text('PO-RECV'), findsOneWidget);
    },
  );
}
