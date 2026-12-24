import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/bill_attachment_viewer_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_payment_dialog.dart';
import 'package:smart_store/src/presentation/screens/supplier/supplier_screen.dart';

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
      'SupplierScreen uses ADD Supplier button without FAB and opens supplier detail in full screen',
      (tester) async {
    final bloc = _FakePurchaseBloc(
      PurchaseState(
        suppliers: const <Map<String, dynamic>>[
          {
            'id': 'sup-1',
            'name': 'Aditya',
            'businessName': 'ASSAM KNITWARE',
            'gstin': '18AZHPJ1221E1ZU',
            'state': 'Assam',
            'stateCode': '18',
            'address': 'PB ROAD, GUWAHATI',
            'phone': '',
            'email': 'adityajain01@outlook.com',
            'notes': 'https://maps.app.goo.gl/KM369xbnnkyv4WiE6?g_st=aw',
          },
        ],
        purchases: const <Map<String, dynamic>>[
          {
            'id': 'pur-1',
            'supplierId': 'sup-1',
            'purchaseNumber': 'AK/26-27/1161',
            'grandTotal': 10185.0,
            'status': 'Confirmed',
            'paymentStatus': 'Paid',
            'paymentMethod': 'Bank Transfer',
            'billUrl': 'https://example.com/invoices/bill_1161.pdf',
            'date': '2026-11-28T10:00:00Z',
            'items': [],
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

    // Top button renamed & bottom FAB removed
    expect(find.text('ADD Supplier'), findsOneWidget);
    expect(find.text('New Supplier'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    // Open Add Supplier dialog and verify State Code input exists
    await tester.tap(find.text('ADD Supplier'));
    await tester.pumpAndSettle();
    expect(find.text('State Code'), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();

    // Tap supplier card -> opens full-screen Scaffold (not a BottomSheet)
    await tester.tap(find.text('ASSAM KNITWARE'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    expect(find.text('Business & Contact Info'), findsOneWidget);
    expect(find.text('Assam • Code: 18'), findsOneWidget);
    expect(find.text('Notes / Remarks'), findsOneWidget);
    expect(
      find.text('https://maps.app.goo.gl/KM369xbnnkyv4WiE6?g_st=aw'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Purchase Orders & Bills (1)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('New Purchase Order'), findsOneWidget);
    expect(find.text('Purchase Orders & Bills (1)'), findsOneWidget);

    // Tap purchase order card -> opens PurchaseDetailsDialog with ATTACHED BILL
    await tester.scrollUntilVisible(
      find.text('AK/26-27/1161'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('AK/26-27/1161'));
    await tester.pumpAndSettle();

    expect(find.text('Invoice / PO: AK/26-27/1161'), findsOneWidget);
    expect(find.text('View Attached PDF'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('ATTACHED BILL'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('ATTACHED BILL'), findsOneWidget);
    expect(find.text('bill_1161.pdf'), findsOneWidget);
    expect(find.text('PDF Invoice • Tap to view in app'), findsOneWidget);

    // Tap attached PDF card -> opens in-app BillAttachmentViewerDialog
    await tester.tap(find.text('PDF Invoice • Tap to view in app'));
    await tester.pumpAndSettle();

    expect(find.byType(BillAttachmentViewerDialog), findsOneWidget);
    expect(find.text('Invoice / Bill (AK/26-27/1161)'), findsOneWidget);
  });

  test('attachment helpers handle query strings, casing, and explicit names', () {
    expect(
      isPdfAttachment(
        'https://cdn.example.com/purchase-bills/inv_42.PDF?token=abc123',
      ),
      isTrue,
    );
    expect(
      isPdfAttachment(
        'https://cdn.example.com/purchase-bills/photo.jpg?token=abc123',
      ),
      isFalse,
    );
    expect(
      isPdfAttachment(
        'https://cdn.example.com/purchase-bills/blob',
        fileName: 'vendor_bill.pdf',
      ),
      isTrue,
    );
    expect(
      attachmentDisplayName(
        'https://cdn.example.com/purchase-bills/Sales%20Bill_01.png?v=2',
      ),
      'Sales Bill_01.png',
    );
    expect(
      attachmentDisplayName(
        'https://cdn.example.com/purchase-bills/blob',
        fileName: 'custom_invoice.jpg',
      ),
      'custom_invoice.jpg',
    );
    expect(
      ApiService.extractOcrFileNameFromNotes(
        'Extracted via AI OCR from Sales_AK_26-27_1161.pdf',
      ),
      'Sales_AK_26-27_1161.pdf',
    );
  });

  testWidgets(
      'PurchaseDetailsDialog displays image attachment and opens interactive in-app viewer',
      (tester) async {
    final bloc = _FakePurchaseBloc(const PurchaseState());

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showPurchaseDetailsDialog(
                  context,
                  const {
                    'id': 'pur-img-1',
                    'purchaseNumber': 'AK/26-27/2002',
                    'supplierName': 'Aditya',
                    'supplierBusinessName': 'ASSAM KNITWARE',
                    'grandTotal': 2500.0,
                    'status': 'Confirmed',
                    'paymentStatus': 'Paid',
                    'paymentMethod': 'UPI',
                    'billUrl': 'https://example.com/bills/receipt_2002.png',
                    'date': '2026-12-01T10:00:00Z',
                    'items': <Map<String, dynamic>>[],
                  },
                ),
                child: const Text('Open Details'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Details'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('ATTACHED BILL'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('ATTACHED BILL'), findsOneWidget);
    expect(find.text('receipt_2002.png'), findsOneWidget);
    expect(find.text('Tap to view'), findsOneWidget);

    await tester.tap(find.text('Tap to view'));
    await tester.pumpAndSettle();

    expect(find.byType(BillAttachmentViewerDialog), findsOneWidget);
    expect(find.text('Invoice / Bill (AK/26-27/2002)'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets(
      'PurchaseDetailsDialog shows Attach PDF / Image fallback for legacy OCR purchase without billUrl',
      (tester) async {
    final bloc = _FakePurchaseBloc(const PurchaseState());

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PurchaseBloc>.value(
          value: bloc,
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showPurchaseDetailsDialog(
                  context,
                  const {
                    'id': 'pur-legacy-1',
                    'purchaseNumber': 'AK/26-27/1161',
                    'supplierName': 'Aditya',
                    'supplierBusinessName': 'ASSAM KNITWARE',
                    'grandTotal': 10185.0,
                    'status': 'Confirmed',
                    'paymentStatus': 'Paid',
                    'paymentMethod': 'UPI',
                    'notes': 'Extracted via AI OCR from Sales_AK_26-27_1161.pdf',
                    'date': '2026-11-28T10:00:00Z',
                    'items': <Map<String, dynamic>>[],
                  },
                  proofPicker: () async => PickedPaymentProof(
                    bytes: Uint8List.fromList([1, 2, 3, 4]),
                    name: 'Sales_AK_26-27_1161.pdf',
                    mimeType: 'application/pdf',
                  ),
                ),
                child: const Text('Open Legacy Details'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Legacy Details'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Attach PDF / Image'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.text('Original file (Sales_AK_26-27_1161.pdf) not stored in cloud yet.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Attach PDF / Image'));
    await tester.pumpAndSettle();

    final attachEvents = bloc.recordedEvents.whereType<AttachPurchaseBill>().toList();
    expect(attachEvents.length, 1);
    expect(attachEvents.first.purchaseId, 'pur-legacy-1');
    expect(attachEvents.first.fileName, 'Sales_AK_26-27_1161.pdf');
    expect(attachEvents.first.mimeType, 'application/pdf');
  });

  testWidgets(
      'SupplierScreen Initiate Return closes supplier overlay and navigates via GoRouter to new return route',
      (tester) async {
    final bloc = _FakePurchaseBloc(
      PurchaseState(
        suppliers: const <Map<String, dynamic>>[
          {
            'id': 'sup-1',
            'name': 'Aditya',
            'businessName': 'ASSAM KNITWARE',
            'gstin': '18AZHPJ1221E1ZU',
            'state': 'Assam',
            'stateCode': '18',
          },
        ],
        purchases: const <Map<String, dynamic>>[
          {
            'id': 'pur-1',
            'supplierId': 'sup-1',
            'purchaseNumber': 'AK/26-27/1161',
            'grandTotal': 10185.0,
            'status': 'Confirmed',
            'paymentStatus': 'Paid',
            'paymentMethod': 'UPI',
            'date': '2026-11-28T10:00:00Z',
            'items': [],
          },
        ],
      ),
    );

    final router = GoRouter(
      initialLocation: '/suppliers',
      routes: [
        GoRoute(
          path: '/suppliers',
          builder: (_, _) => const SupplierScreen(),
        ),
        GoRoute(
          path: '/purchase/returns/new/:id',
          builder: (_, state) => Scaffold(
            body: Center(
              child: Text('Return Target: ${state.pathParameters['id']}'),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      BlocProvider<PurchaseBloc>.value(
        value: bloc,
        child: MaterialApp.router(routerConfig: router),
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
    await tester.tap(find.text('AK/26-27/1161'));
    await tester.pumpAndSettle();

    expect(find.text('Initiate Return'), findsOneWidget);
    await tester.tap(find.text('Initiate Return'));
    await tester.pumpAndSettle();

    expect(find.text('Return Target: pur-1'), findsOneWidget);
  });
}
