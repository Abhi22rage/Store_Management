import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/utils/purchase_edit_audit_helper.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_history_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_edit_dialog.dart';
import 'package:smart_store/src/presentation/screens/supplier/supplier_screen.dart';

class _RecordingPurchaseBloc extends Bloc<PurchaseEvent, PurchaseState>
    implements PurchaseBloc {
  final List<PurchaseEvent> recordedEvents = [];

  _RecordingPurchaseBloc(super.initialState);

  @override
  void add(PurchaseEvent event) {
    recordedEvents.add(event);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('PurchaseEditAuditHelper computes field diffs and stock deltas accurately', () {
    final before = {
      'id': 'pur-1',
      'supplierId': 'sup-1',
      'purchaseNumber': 'INV-100',
      'date': '2026-12-01T10:00:00Z',
      'paymentMethod': 'Cash',
      'paymentStatus': 'Unpaid',
      'subTotal': 2000.0,
      'discount': 0.0,
      'additionalCharges': 0.0,
      'grandTotal': 2000.0,
      'notes': 'Initial bill',
      'items': [
        {
          'id': 'pi-1',
          'item_id': 'item-1',
          'item_name': 'Shirt',
          'size': 'M',
          'colour': 'Blue',
          'quantity': 10,
          'unit_price': 200.0,
          'discount': 0.0,
          'subtotal': 2000.0,
        },
      ],
    };

    final after = {
      'id': 'pur-1',
      'supplierId': 'sup-1',
      'purchaseNumber': 'INV-100-REV',
      'date': '2026-12-01T10:00:00Z',
      'paymentMethod': 'UPI',
      'paymentStatus': 'Unpaid',
      'subTotal': 2640.0,
      'discount': 40.0,
      'additionalCharges': 100.0,
      'grandTotal': 2700.0,
      'notes': 'Rate revised by vendor',
      'items': [
        {
          'id': 'pi-1',
          'item_id': 'item-1',
          'item_name': 'Shirt',
          'size': 'M',
          'colour': 'Blue',
          'quantity': 12,
          'unit_price': 220.0,
          'discount': 0.0,
          'subtotal': 2640.0,
        },
      ],
    };

    final changes = PurchaseEditAuditHelper.computeChanges(before, after);
    expect(changes.any((c) => c.field == 'invoiceNo' && c.newValue == 'INV-100-REV'), isTrue);
    expect(changes.any((c) => c.field == 'paymentMethod' && c.newValue == 'UPI'), isTrue);
    expect(changes.any((c) => c.field == 'grandTotal' && c.oldValue == '₹2000.00' && c.newValue == '₹2700.00'), isTrue);
    expect(changes.any((c) => c.field == 'item_qty' && c.oldValue == '10 pcs' && c.newValue == '12 pcs'), isTrue);
    expect(changes.any((c) => c.field == 'item_rate' && c.oldValue == '₹200.00' && c.newValue == '₹220.00'), isTrue);

    final deltas = PurchaseEditAuditHelper.computeStockDeltas(
      List<Map<String, dynamic>>.from(before['items'] as List),
      List<Map<String, dynamic>>.from(after['items'] as List),
    );
    expect(deltas.length, 1);
    expect(deltas.first.quantityDelta, 2);
  });

  testWidgets(
      'PurchaseHistoryScreen row -> PurchaseDetailsDialog -> Edit Bill dispatches UpdatePurchaseOrder with audit reason',
      (tester) async {
    final bloc = _RecordingPurchaseBloc(
      const PurchaseState(
        status: PurchaseStatus.success,
        suppliers: [
          {'id': 'sup-1', 'name': 'Aditya', 'businessName': 'ASSAM KNITWARE'},
        ],
        purchases: [
          {
            'id': 'pur-edit-1',
            'supplierId': 'sup-1',
            'supplierName': 'Aditya',
            'supplierBusinessName': 'ASSAM KNITWARE',
            'purchaseNumber': 'AK/26-27/1161',
            'date': '2026-11-28T10:00:00Z',
            'subTotal': 2300.0,
            'discount': 0.0,
            'additionalCharges': 0.0,
            'grandTotal': 2300.0,
            'paymentMethod': 'UPI',
            'paymentStatus': 'Paid',
            'status': 'Confirmed',
            'notes': 'Original note',
            'items': [
              {
                'id': 'pi-1',
                'item_id': 'item-1',
                'item_name': 'T.Shirt',
                'size': '30',
                'colour': 'White Red',
                'quantity': 10,
                'unit_price': 230.0,
                'discount': 0.0,
                'subtotal': 2300.0,
              },
            ],
          },
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: const PurchaseHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open details popup from Purchase History
    await tester.tap(find.text('AK/26-27/1161'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Bill'), findsOneWidget);
    await tester.tap(find.text('Edit Bill'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Purchase / Bill Details'), findsOneWidget);

    // Edit Invoice No and Audit Reason
    final invoiceField = find.widgetWithText(TextFormField, 'AK/26-27/1161');
    await tester.enterText(invoiceField, 'AK/26-27/1161-A');
    final reasonField = find.widgetWithText(TextFormField, 'Reason for Edit (Audit Note)');
    await tester.enterText(reasonField, 'Corrected suffix on tax invoice');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    final updates = bloc.recordedEvents.whereType<UpdatePurchaseOrder>().toList();
    expect(updates.length, 1);
    expect(updates.first.purchaseId, 'pur-edit-1');
    expect(updates.first.updatedPurchase['purchaseNumber'], 'AK/26-27/1161-A');
    expect(updates.first.editReason, 'Corrected suffix on tax invoice');
  });

  testWidgets(
      'SupplierScreen exposes Edit on supplier bills and PurchaseDetailsDialog displays EDIT AUDIT HISTORY',
      (tester) async {
    final bloc = _RecordingPurchaseBloc(
      const PurchaseState(
        suppliers: [
          {'id': 'sup-1', 'name': 'Aditya', 'businessName': 'ASSAM KNITWARE'},
        ],
        purchases: [
          {
            'id': 'pur-audited-1',
            'supplierId': 'sup-1',
            'purchaseNumber': 'AK/26-27/1161',
            'grandTotal': 2500.0,
            'status': 'Confirmed',
            'paymentStatus': 'Paid',
            'paymentMethod': 'UPI',
            'date': '2026-11-28T10:00:00Z',
            'items': [],
            'auditLogs': [
              {
                'id': 'aud-1',
                'editedByName': 'Owner Admin',
                'editedByRole': 'owner',
                'editReason': 'Updated freight charges',
                'createdAt': '2026-12-17T15:00:00Z',
                'changes': [
                  {
                    'field': 'grandTotal',
                    'label': 'Grand Total',
                    'old_value': '₹2300.00',
                    'new_value': '₹2500.00',
                  },
                ],
              },
            ],
          },
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: const SupplierScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('ASSAM KNITWARE'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('AK/26-27/1161'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    final cardEditBtn = find.text('Edit').last;
    await tester.ensureVisible(cardEditBtn);
    await tester.pumpAndSettle();

    // Clicking Edit directly from supplier card opens PurchaseEditDialog
    await tester.tap(cardEditBtn);
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseEditDialog), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Clicking the bill card opens PurchaseDetailsDialog with EDIT AUDIT HISTORY
    await tester.tap(find.text('AK/26-27/1161'));
    await tester.pumpAndSettle();

    expect(find.byType(PurchaseDetailsDialog), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('EDIT AUDIT HISTORY (1)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('EDIT AUDIT HISTORY (1)'), findsOneWidget);
    expect(find.text('Owner Admin (owner)'), findsOneWidget);
    expect(find.text('Reason: Updated freight charges'), findsOneWidget);
    expect(find.text('Grand Total: ₹2300.00  →  ₹2500.00'), findsOneWidget);
  });
}
