import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/ocr_extraction_service.dart';
import 'package:smart_store/src/core/services/product_matching_service.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_bill_verification_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_payment_dialog.dart';

void main() {
  test('ProductMatchingService matches supplier by businessName and GSTIN', () {
    final matching = ProductMatchingService.instance;
    final suppliers = [
      {
        'id': 'sup-1',
        'name': 'Aditya Jain',
        'businessName': 'Assam Knitware',
        'gstin': '18AZHPJ1221E1ZU',
      },
    ];

    final gstMatch = matching.matchSupplier(
      gstin: '18AZHPJ1221E1ZU',
      name: 'Something Else',
      existingSuppliers: suppliers,
    );
    expect(gstMatch['status'], 'matched');
    expect(gstMatch['supplier']['id'], 'sup-1');

    final bizMatch = matching.matchSupplier(
      gstin: '',
      name: 'ASSAM KNITWARE',
      existingSuppliers: suppliers,
    );
    expect(bizMatch['status'], 'matched');
    expect(bizMatch['supplier']['id'], 'sup-1');
  });

  testWidgets(
      'PurchaseBillVerificationScreen shows Add Supplier Details when unmatched and saves full extracted details',
      (tester) async {
    Map<String, dynamic>? savedPayload;

    await tester.pumpWidget(
      MaterialApp(
        home: PurchaseBillVerificationScreen(
          arguments: {
            'fileName': 'AK_bill.pdf',
            'mimeType': 'application/pdf',
            'existingSuppliers': <dynamic>[],
            'inventory': <dynamic>[],
            'categories': <dynamic>[],
            'supplierMatch': const {'status': 'no_match', 'supplier': null},
            'matchedItems': const <Map<String, dynamic>>[],
            'extractedData': const {
              'supplier': {
                'business_name': 'ASSAM KNITWARE',
                'name': 'ASSAM KNITWARE',
                'gstin': '18AZHPJ1221E1ZU',
                'phone': '9876543210',
                'email': 'adityajain01@outlook.com',
                'state': 'Assam',
                'code': '18',
                'address': 'PB ROAD, ULUBARI, GUWAHATI, ASSAM-781007',
              },
              'invoice': {
                'invoice_number': 'AK/26-27/1161',
                'invoice_date': '2026-11-28',
                'payment_terms': '30 Days',
              },
              'financials': {
                'subtotal': 9700.0,
                'discount': 0.0,
                'tax_amount': 485.0,
                'additional_charges': 485.0,
                'grand_total': 10185.0,
              },
            },
          },
          onCreateSupplier: (payload) async {
            savedPayload = payload;
            return {
              'id': 'new-sup-99',
              ...payload,
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unmatched Supplier'), findsOneWidget);
    expect(find.text('Supplier not found in directory.'), findsOneWidget);
    expect(find.text('Add Supplier Details'), findsOneWidget);

    await tester.tap(find.text('Add Supplier Details'));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('Add Supplier to Directory')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('ASSAM KNITWARE')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: dialog, matching: find.text('18AZHPJ1221E1ZU')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('adityajain01@outlook.com')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Assam')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('18')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('30 Days')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('PB ROAD, ULUBARI, GUWAHATI, ASSAM-781007'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Save Supplier'));
    await tester.pumpAndSettle();

    expect(savedPayload, isNotNull);
    expect(savedPayload!['businessName'], 'ASSAM KNITWARE');
    expect(savedPayload!['gstin'], '18AZHPJ1221E1ZU');
    expect(savedPayload!['email'], 'adityajain01@outlook.com');
    expect(savedPayload!['state'], 'Assam');
    expect(savedPayload!['stateCode'], '18');
    expect(savedPayload!['paymentTerms'], '30 Days');
    expect(savedPayload!['address'], 'PB ROAD, ULUBARI, GUWAHATI, ASSAM-781007');

    // Automatically selected & matched in dropdown after save
    expect(find.text('Unmatched Supplier'), findsNothing);
    expect(find.text('Supplier not found in directory.'), findsNothing);
    expect(find.text('ASSAM KNITWARE'), findsWidgets);
  });

  testWidgets(
      'PurchaseBillVerificationScreen handles Partial/Paid status, mode-specific fields, proof upload, and remaining due',
      (tester) async {
    Map<String, dynamic>? submittedPayload;

    await tester.pumpWidget(
      MaterialApp(
        home: PurchaseBillVerificationScreen(
          arguments: {
            'fileName': 'bill.pdf',
            'mimeType': 'application/pdf',
            'existingSuppliers': const [
              {'id': 'sup-1', 'name': 'Aditya', 'businessName': 'ASSAM KNITWARE'},
            ],
            'inventory': const [
              {'id': 'item-1', 'name': 'TShirt'},
            ],
            'categories': const [],
            'supplierMatch': const {
              'status': 'matched',
              'supplier': {'id': 'sup-1', 'name': 'Aditya', 'businessName': 'ASSAM KNITWARE'},
            },
            'matchedItems': [
              {
                'raw_name': 'TShirt',
                'matchStatus': ProductMatchStatus.matched,
                'matchedProduct': {'id': 'item-1', 'name': 'TShirt'},
                'itemId': 'item-1',
                'verifiedName': 'TShirt',
                'verifiedSize': '30',
                'verifiedQuantity': 10,
                'verifiedRate': 230.0,
                'verifiedDiscount': 0.0,
              },
            ],
            'extractedData': const {
              'supplier': {'business_name': 'ASSAM KNITWARE'},
              'invoice': {'invoice_number': 'AK/26-27/1161', 'invoice_date': '2026-11-28'},
              'financials': {
                'subtotal': 2300.0,
                'discount': 0.0,
                'additional_charges': 0.0,
                'grand_total': 2300.0,
              },
            },
          },
          proofPicker: () async => PickedPaymentProof(
            bytes: Uint8List.fromList([1, 2, 3]),
            name: 'bank_receipt.pdf',
            mimeType: 'application/pdf',
          ),
          onSubmitPurchase: (payload) async {
            submittedPayload = payload;
            return {'id': 'pur-123'};
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch Payment Status -> Partial
    await tester.ensureVisible(find.text('Unpaid'));
    await tester.tap(find.text('Unpaid'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Partial').last);
    await tester.pumpAndSettle();

    // Default payment date is today's date
    final todayLabel = DateFormat('dd MMM yyyy').format(DateTime.now());
    expect(find.text(todayLabel), findsOneWidget);
    expect(find.text('Partial Payment Amount (₹) *'), findsOneWidget);
    expect(find.text('Transaction No. *'), findsOneWidget);
    expect(find.text('Upload Payment Proof (Image or PDF)'), findsOneWidget);

    // Enter over-limit amount -> shows validation error
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Partial Payment Amount (₹) *'),
      '3000',
    );
    await tester.pumpAndSettle();
    expect(find.text('Cannot exceed ₹2300.00'), findsOneWidget);

    // Enter valid partial amount 1000 -> reduces remaining due to 1300 and keeps status Partial
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Partial Payment Amount (₹) *'),
      '1000',
    );
    await tester.pumpAndSettle();
    expect(find.text('Status: Partial'), findsOneWidget);
    expect(find.text('Remaining Due: ₹1300.00'), findsOneWidget);

    // Enter full amount 2300 -> automatically updates status to Paid & Remaining Due to 0.00
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Partial Payment Amount (₹) *'),
      '2300',
    );
    await tester.pumpAndSettle();
    expect(find.text('Status: Paid'), findsOneWidget);
    expect(find.text('Remaining Due: ₹0.00'), findsOneWidget);

    // Set back to Partial 1000, enter Transaction No. & upload proof
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Partial Payment Amount (₹) *'),
      '1000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Transaction No. *'),
      'UTR998877',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Upload Payment Proof (Image or PDF)'));
    await tester.tap(find.text('Upload Payment Proof (Image or PDF)'));
    await tester.pumpAndSettle();
    expect(find.text('bank_receipt.pdf'), findsOneWidget);

    // Switch Payment Mode -> Cheque (numeric-only Cheque No.)
    await tester.ensureVisible(find.text('Bank Transfer'));
    await tester.tap(find.text('Bank Transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cheque').last);
    await tester.pumpAndSettle();
    expect(find.text('Cheque No. *'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Cheque No. *'), '12ab34');
    await tester.pumpAndSettle();
    expect(find.text('1234'), findsOneWidget);

    // Switch Payment Mode -> Cash (Remarks optional)
    await tester.tap(find.text('Cheque'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();
    expect(find.text('Remarks (Optional)'), findsOneWidget);

    // Switch back to Paid + UPI with Txn No & Proof and submit
    await tester.tap(find.text('Partial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paid').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UPI').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Transaction No. *'),
      'UPI123456',
    );
    await tester.tap(find.text('Upload Payment Proof (Image or PDF)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Confirm Purchase (Credit Stock)'));
    await tester.tap(find.text('Confirm Purchase (Credit Stock)'));
    await tester.pumpAndSettle();

    expect(submittedPayload, isNotNull);
    expect(submittedPayload!['paymentStatus'], 'Paid');
    expect(submittedPayload!['paymentMethod'], 'UPI');
    expect(submittedPayload!['paidAmount'], 2300.0);
    expect(submittedPayload!['remainingAmount'], 0.0);
    expect(submittedPayload!['paymentReferenceNo'], 'UPI123456');
    expect(submittedPayload!['paymentAttachmentName'], 'bank_receipt.pdf');
    expect(submittedPayload!['paymentDate'], isNotNull);
  });

  test('OcrExtractionService.resolveExtractedStateCode handles state_code, code, and GSTIN prefix', () {
    expect(OcrExtractionService.resolveExtractedStateCode({'state_code': '18'}), '18');
    expect(OcrExtractionService.resolveExtractedStateCode({'code': '18'}), '18');
    expect(OcrExtractionService.resolveExtractedStateCode({'stateCode': '07'}), '07');
    expect(
      OcrExtractionService.resolveExtractedStateCode({'gstin': '18AZHPJ1221E1ZU'}),
      '18',
    );
  });
}

