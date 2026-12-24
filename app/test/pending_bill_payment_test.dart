import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/pending_bills_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_payment_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';

class RecordingPurchaseBloc extends Bloc<PurchaseEvent, PurchaseState>
    implements PurchaseBloc {
  final List<PurchaseEvent> recordedEvents = [];

  RecordingPurchaseBloc(super.initialState) {
    on<PurchaseEvent>((event, emit) {
      recordedEvents.add(event);
      if (event is RecordPurchasePayment) {
        final updatedPurchases = state.purchases.map((raw) {
          final p = Map<String, dynamic>.from(raw as Map);
          if (p['id']?.toString() != event.purchaseId) return p;

          final grandTotal = (p['grandTotal'] as num?)?.toDouble() ?? 0.0;
          final prevPaid = (p['paidAmount'] as num?)?.toDouble() ?? 0.0;
          final newPaid = (prevPaid + event.amount).clamp(0.0, grandTotal);
          final remaining = (grandTotal - newPaid).clamp(0.0, grandTotal);
          final newStatus = remaining <= 0.009 ? 'Paid' : 'Partial';
          final existingPayments = List<Map<String, dynamic>>.from(
            (p['payments'] as List? ?? const []).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          existingPayments.insert(0, {
            'id': 'pay-1',
            'amount': event.amount,
            'paymentDate': event.paymentDate.toUtc().toIso8601String(),
            'paymentMode': event.paymentMode,
            'referenceNo': event.referenceNo ?? '',
            'remarks': event.remarks ?? '',
            'attachmentName': event.attachmentName ?? '',
            'attachmentUrl': '',
          });

          p['paidAmount'] = newPaid;
          p['remainingAmount'] = remaining;
          p['paymentStatus'] = newStatus;
          p['payments'] = existingPayments;
          return p;
        }).toList();

        final updatedSelected = updatedPurchases
            .cast<Map<String, dynamic>?>()
            .firstWhere(
              (p) => p?['id']?.toString() == event.purchaseId,
              orElse: () => null,
            );

        emit(
          state.copyWith(
            purchases: updatedPurchases,
            selectedPurchase: updatedSelected,
            isSubmitting: false,
            actionSuccessMessage:
                'Payment recorded (${event.paymentMode})',
          ),
        );
      }
    });
  }
}

void main() {
  final billDate = DateTime(2026, 12, 10).toUtc().toIso8601String();

  Map<String, dynamic> makeUnpaidBill() => {
        'id': 'bill-1',
        'purchaseNumber': 'INV-501',
        'supplierName': 'S',
        'supplierBusinessName': 'S S Ltd.',
        'suppliers': {'name': 'S', 'business_name': 'S S Ltd.'},
        'date': billDate,
        'subTotal': 1500.0,
        'grandTotal': 1500.0,
        'paidAmount': 0.0,
        'remainingAmount': 1500.0,
        'paymentStatus': 'Unpaid',
        'paymentMethod': 'Cash',
        'status': 'Confirmed',
        'payments': <Map<String, dynamic>>[],
        'items': [
          {
            'item_name': 'Shirt',
            'size': 'M',
            'colour': 'Blue',
            'quantity': 5,
            'unit_price': 300.0,
            'subtotal': 1500.0,
          },
        ],
      };

  testWidgets(
    'PendingBills hides Initiate Return, offers Pay Bill & Partial Payment, supports mode-specific fields, and reflects partial payment',
    (tester) async {
      final bloc = RecordingPurchaseBloc(
        PurchaseState(
          status: PurchaseStatus.success,
          purchases: [makeUnpaidBill()],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: bloc,
            child: PendingBillsScreen(
              proofPicker: () async => PickedPaymentProof(
                bytes: Uint8List.fromList([1, 2, 3, 4]),
                name: 'upi_receipt.pdf',
                mimeType: 'application/pdf',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open bill details from Pending Bills
      await tester.tap(find.text('INV-501'));
      await tester.pumpAndSettle();

      // Initiate Return must be hidden; Pay Bill & Partial Payment must be visible
      expect(find.text('Initiate Return'), findsNothing);
      expect(find.text('Pay Bill'), findsOneWidget);
      expect(find.text('Partial Payment'), findsOneWidget);

      // Open Partial Payment dialog
      await tester.tap(find.text('Partial Payment'));
      await tester.pumpAndSettle();

      // Default date is today
      final todayLabel = DateFormat('dd MMM yyyy').format(DateTime.now());
      expect(find.text(todayLabel), findsOneWidget);

      // Default mode Cash shows Remarks field
      expect(find.text('Remarks (Optional)'), findsOneWidget);

      // Switch to Cheque -> shows numeric-only Cheque No.
      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cheque').last);
      await tester.pumpAndSettle();
      expect(find.text('Cheque No. *'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cheque No. *'),
        'CHQ123456',
      );
      await tester.pumpAndSettle();
      expect(find.text('123456'), findsOneWidget);
      expect(find.text('CHQ123456'), findsNothing);

      // Switch to UPI -> shows Transaction No. & Upload Proof button
      await tester.tap(find.text('Cheque'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('UPI').last);
      await tester.pumpAndSettle();
      expect(find.text('Transaction No. *'), findsOneWidget);
      expect(
        find.text('Upload Payment Proof (Image or PDF)'),
        findsOneWidget,
      );

      // Attach mock PDF proof
      await tester.tap(find.text('Upload Payment Proof (Image or PDF)'));
      await tester.pumpAndSettle();
      expect(find.text('upi_receipt.pdf'), findsOneWidget);

      // Enter ₹500 partial amount & Transaction No.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Partial Payment Amount (₹) *'),
        '500',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Transaction No. *'),
        'UTR998877',
      );

      await tester.ensureVisible(find.text('Save Partial Payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Partial Payment'));
      await tester.pumpAndSettle();

      // Verify RecordPurchasePayment event dispatched
      final paymentEvents = bloc.recordedEvents
          .whereType<RecordPurchasePayment>()
          .toList();
      expect(paymentEvents.length, 1);
      expect(paymentEvents.first.amount, 500.0);
      expect(paymentEvents.first.paymentMode, 'UPI');
      expect(paymentEvents.first.referenceNo, 'UTR998877');
      expect(paymentEvents.first.attachmentName, 'upi_receipt.pdf');
      expect(paymentEvents.first.isFullSettlement, isFalse);

      // Back in PurchaseDetailsDialog: shows Paid Amount, Remaining Balance, and Payment History with Date & Time
      expect(find.text('Remaining Balance'), findsOneWidget);
      expect(find.text('₹1000.00'), findsWidgets);
      expect(find.text('PAYMENT HISTORY (1)'), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.textContaining('Paid on $todayLabel, '), findsOneWidget);
      expect(find.text('Txn No: UTR998877'), findsOneWidget);

      // Close PurchaseDetailsDialog -> PendingBills table reflects reduced ₹1000.00 balance
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('₹1000.00'), findsWidgets);
      expect(find.text('Paid ₹500 of ₹1500'), findsOneWidget);

      // Re-open bill and settle remaining ₹1000 with Pay Bill -> Cash
      await tester.tap(find.text('INV-501'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay Bill'));
      await tester.pumpAndSettle();

      expect(find.text('₹1000.00'), findsWidgets);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Remarks (Optional)'),
        'Settled in cash',
      );
      await tester.ensureVisible(find.text('Confirm Payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Payment'));
      await tester.pumpAndSettle();

      final settleEvent = bloc.recordedEvents
          .whereType<RecordPurchasePayment>()
          .last;
      expect(settleEvent.amount, 1000.0);
      expect(settleEvent.paymentMode, 'Cash');
      expect(settleEvent.remarks, 'Settled in cash');
      expect(settleEvent.isFullSettlement, isTrue);

      // Bill is now Paid, so Pay Bill / Partial Payment buttons disappear
      expect(find.text('Pay Bill'), findsNothing);
      expect(find.text('Partial Payment'), findsNothing);

      // Close dialog -> bill disappears from Pending Bills screen
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('INV-501'), findsNothing);
      expect(find.text('No pending bills'), findsOneWidget);
    },
  );

  testWidgets(
    'PurchaseDetailsDialog still shows Initiate Return when opened with default showInitiateReturn=true',
    (tester) async {
      final bloc = RecordingPurchaseBloc(
        PurchaseState(
          status: PurchaseStatus.success,
          purchases: [makeUnpaidBill()],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: bloc,
            child: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => showPurchaseDetailsDialog(ctx, makeUnpaidBill()),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Initiate Return'), findsOneWidget);
      expect(find.text('Pay Bill'), findsNothing);
    },
  );

  test(
    'PurchaseUiHelpers.resolvePayments orders payments serially (1st -> 2nd -> 3rd) and formats time',
    () {
      final t1 = DateTime(2026, 12, 13, 0, 17).toUtc().toIso8601String();
      final t2 = DateTime(2026, 12, 13, 0, 19).toUtc().toIso8601String();
      final t3 = DateTime(2026, 12, 13, 0, 22).toUtc().toIso8601String();
      final midnight = DateTime(2026, 12, 13, 0, 0).toIso8601String();

      final purchase = {
        'purchase_payments': [
          // Unordered DB response (600 -> 220 -> 500)
          {
            'id': 'p-1',
            'amount': 600.0,
            'payment_date': t1,
            'created_at': t1,
            'payment_mode': 'UPI',
          },
          {
            'id': 'p-3',
            'amount': 220.0,
            'payment_date': midnight,
            'created_at': t3,
            'payment_mode': 'Bank Transfer',
          },
          {
            'id': 'p-2',
            'amount': 500.0,
            'payment_date': midnight,
            'created_at': t2,
            'payment_mode': 'UPI',
          },
        ],
      };

      final resolved = PurchaseUiHelpers.resolvePayments(purchase);
      expect(resolved.map((e) => e['amount']).toList(), [600.0, 500.0, 220.0]);

      final formattedFirst = PurchaseUiHelpers.formatPaymentTimestamp(resolved[0]);
      final formattedSecond = PurchaseUiHelpers.formatPaymentTimestamp(resolved[1]);
      final formattedThird = PurchaseUiHelpers.formatPaymentTimestamp(resolved[2]);

      expect(formattedFirst, contains('13 Dec 2026, '));
      expect(formattedSecond, contains('12:19 AM'));
      expect(formattedThird, contains('12:22 AM'));
    },
  );
}
