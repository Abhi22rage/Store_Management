import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_returns_screen.dart';

class _FakePurchaseBloc extends Bloc<PurchaseEvent, PurchaseState>
    implements PurchaseBloc {
  final List<PurchaseEvent> recordedEvents = [];

  _FakePurchaseBloc(super.initialState);

  @override
  void add(PurchaseEvent event) {
    recordedEvents.add(event);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'PurchaseReturnsScreen shows Approve & Deduct Stock on narrow viewport and dispatches ApprovePurchaseReturnEvent',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final bloc = _FakePurchaseBloc(
      const PurchaseState(
        purchaseReturns: [
          {
            'id': 'ret-pending-1',
            'purchase_id': 'pur-ak-1',
            'return_number': 'PR-1797520993641',
            'status': 'Pending',
            'total_quantity': 2,
            'total_amount': 460.0,
            'created_at': '2026-12-17T10:00:00Z',
            'user_name': 'Owner',
            'remarks': 'Damaged sleeve',
            'suppliers': {
              'name': 'Aditya',
              'business_name': 'ASSAM KNITWARE',
              'phone': '9865475881',
            },
            'purchases': {'invoice_no': 'AK/26-27/1161'},
            'purchase_return_items': [
              {
                'item_name': 'T.Shirt',
                'size': '30',
                'colour': 'White Red',
                'quantity': 2,
                'unit_price': 230.0,
                'subtotal': 460.0,
                'reason': 'Damaged Goods',
              },
            ],
          },
          {
            'id': 'ret-approved-2',
            'purchase_id': 'pur-868',
            'return_number': 'PR-868-001',
            'status': 'Approved',
            'total_quantity': 1,
            'total_amount': 220.0,
            'created_at': '2026-12-16T10:00:00Z',
            'suppliers': {
              'name': 'S',
              'business_name': 'S S Ltd.',
            },
            'purchases': {'invoice_no': '868'},
          },
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: const PurchaseReturnsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DataTable), findsNothing);
    // Global chronological continuing series: PR-868-001 (16 Dec) then PR-AK/26-27/1161-002 (17 Dec)
    expect(find.text('PR-868-001'), findsOneWidget);
    expect(find.text('PR-AK/26-27/1161-002'), findsOneWidget);
    // Displays Supplier Company Name rather than contact name
    expect(find.text('ASSAM KNITWARE'), findsOneWidget);
    expect(find.text('S S Ltd.'), findsOneWidget);
    expect(find.text('Aditya'), findsNothing);

    // Tapping a return card opens detail popup with returned item details
    await tester.tap(find.text('PR-AK/26-27/1161-002'));
    await tester.pumpAndSettle();
    expect(find.text('RETURNED ITEMS (1)'), findsOneWidget);
    expect(find.text('T.Shirt'), findsOneWidget);
    expect(find.text('Size: 30 • Colour: White Red'), findsOneWidget);
    expect(find.text('Reason: Damaged Goods'), findsOneWidget);
    expect(find.text('2 pcs × ₹230.00'), findsOneWidget);
    expect(find.text('Total Return (2 pcs)'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Approve & Deduct Stock'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);

    await tester.tap(find.text('Approve & Deduct Stock'));
    await tester.pumpAndSettle();

    expect(find.text('Approve Purchase Return?'), findsOneWidget);
    await tester.tap(find.text('Confirm Approval'));
    await tester.pumpAndSettle();

    final approveEvents =
        bloc.recordedEvents.whereType<ApprovePurchaseReturnEvent>().toList();
    expect(approveEvents.length, 1);
    expect(approveEvents.first.returnId, 'ret-pending-1');

    // Reject flow requires remarks and dispatches RejectPurchaseReturnEvent
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();

    expect(find.text('Reject Purchase Return?'), findsOneWidget);
    expect(find.text('Rejection Remarks *'), findsOneWidget);

    // Submitting without remarks fails validation and stays in dialog
    await tester.tap(find.text('Confirm Rejection'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter rejection remarks'), findsOneWidget);
    expect(bloc.recordedEvents.whereType<RejectPurchaseReturnEvent>(), isEmpty);

    await tester.enterText(
      find.byType(TextFormField),
      'Wrong item selected for return',
    );
    await tester.tap(find.text('Confirm Rejection'));
    await tester.pumpAndSettle();

    final rejectEvents =
        bloc.recordedEvents.whereType<RejectPurchaseReturnEvent>().toList();
    expect(rejectEvents.length, 1);
    expect(rejectEvents.first.returnId, 'ret-pending-1');
    expect(rejectEvents.first.remarks, 'Wrong item selected for return');
  });

  test('ApiService formats return numbers as global continuing PR-<Invoice>-<serial> series', () {
    expect(
      ApiService.formatPurchaseReturnNumber(
        invoiceNo: 'AK/26-27/1161',
        serial: 1,
      ),
      'PR-AK/26-27/1161-001',
    );
    expect(
      ApiService.formatPurchaseReturnNumber(
        invoiceNo: '868',
        serial: 12,
      ),
      'PR-868-012',
    );

    final normalized = ApiService.normalizePurchaseReturnNumbers([
      {
        'id': 'r2',
        'purchase_id': 'p2',
        'return_number': 'PR-1797520993641',
        'created_at': '2026-12-17T11:00:00Z',
        'purchases': {'invoice_no': 'AK/26-27/1161'},
      },
      {
        'id': 'r1',
        'purchase_id': 'p1',
        'return_number': 'PR-1797517635612',
        'created_at': '2026-12-17T10:00:00Z',
        'purchases': {'invoice_no': '868'},
      },
    ]);
    expect(normalized[0]['return_number'], 'PR-AK/26-27/1161-002');
    expect(normalized[1]['return_number'], 'PR-868-001');
  });
}

