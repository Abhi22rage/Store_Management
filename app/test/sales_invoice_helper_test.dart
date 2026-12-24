import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/utils/pdf_title_helper.dart';
import 'package:smart_store/src/core/utils/sales_invoice_helper.dart';
import 'package:smart_store/src/presentation/screens/sales/widgets/invoice_receipt_dialog.dart';

void main() {
  test('financialYearCode computes April-March Indian financial years', () {
    expect(SalesInvoiceHelper.financialYearCode(DateTime(2026, 4, 1)), '26-27');
    expect(SalesInvoiceHelper.financialYearCode(DateTime(2026, 12, 15)), '26-27');
    expect(SalesInvoiceHelper.financialYearCode(DateTime(2027, 3, 31)), '26-27');
    expect(SalesInvoiceHelper.financialYearCode(DateTime(2027, 4, 1)), '27-28');
    expect(SalesInvoiceHelper.financialYearCode(DateTime(2026, 1, 15)), '25-26');
  });

  test('formatInvoiceNumber formats PC/INV/<FY>/<4-digit serial>', () {
    expect(
      SalesInvoiceHelper.formatInvoiceNumber(DateTime(2026, 12, 15), 1),
      'PC/INV/26-27/0001',
    );
    expect(
      SalesInvoiceHelper.formatInvoiceNumber(DateTime(2026, 12, 15), 42),
      'PC/INV/26-27/0042',
    );
  });

  test('nextInvoiceNumberFromSales starts at 0001 per FY and ignores legacy prefixes', () {
    final targetDate = DateTime(2026, 12, 15);

    expect(
      SalesInvoiceHelper.nextInvoiceNumberFromSales([
        {'invoiceNumber': 'DIG-20261210-1234'},
        {'invoice_number': 'INV-20261211-005'},
        {'invoiceNumber': 'PC/INV/25-26/0099'},
      ], date: targetDate),
      'PC/INV/26-27/0001',
    );

    expect(
      SalesInvoiceHelper.nextInvoiceNumberFromSales([
        {'invoiceNumber': 'PC/INV/26-27/0001'},
        {'invoice_number': 'PC/INV/26-27/0003'},
        {'invoiceNumber': 'PC/INV/25-26/0099'},
      ], date: targetDate),
      'PC/INV/26-27/0004',
    );
  });

  test('safePdfBaseName and safePdfFileName format Sales_<invoice>.pdf safely', () {
    expect(
      SalesInvoiceHelper.safePdfBaseName('PC/INV/26-27/0001'),
      'Sales_PC-INV-26-27-0001',
    );
    expect(
      SalesInvoiceHelper.safePdfFileName('PC/INV/26-27/0001'),
      'Sales_PC-INV-26-27-0001.pdf',
    );
  });

  test('PdfTitleController keeps invoice title until print preview closes', () async {
    var docTitle = 'Smart Store';
    var attached = false;
    final controller = PdfTitleController(
      getTitle: () => docTitle,
      setTitle: (t) => docTitle = t,
      attachListeners: () => attached = true,
      detachListeners: () => attached = false,
      fallbackDelay: const Duration(milliseconds: 120),
      focusRestoreDelay: const Duration(milliseconds: 20),
      minInteractionDelay: Duration.zero,
    );

    final result = await controller.run('Sales_PC-INV-26-27-0001', () async {
      expect(docTitle, 'Sales_PC-INV-26-27-0001');
      return true;
    });

    expect(result, isTrue);
    // Title MUST remain overridden immediately after layoutPdf returns so
    // async browser Print Preview / Save as PDF uses the invoice filename.
    expect(docTitle, 'Sales_PC-INV-26-27-0001');
    expect(attached, isTrue);

    // Consecutive print keeps 'Smart Store' as the original title to restore.
    await controller.run('Sales_PC-INV-26-27-0002', () async => true);
    expect(docTitle, 'Sales_PC-INV-26-27-0002');

    // User interaction restores the original app title and detaches listeners.
    controller.notifyUserInteraction();
    expect(docTitle, 'Smart Store');
    expect(attached, isFalse);
  });

  test('PdfTitleController restores title after blur/focus or thrown error', () async {
    var docTitle = 'Smart Store';
    final controller = PdfTitleController(
      getTitle: () => docTitle,
      setTitle: (t) => docTitle = t,
      fallbackDelay: const Duration(seconds: 5),
      focusRestoreDelay: const Duration(milliseconds: 20),
    );

    await controller.run('Sales_PC-INV-26-27-0003', () async => true);
    expect(docTitle, 'Sales_PC-INV-26-27-0003');

    controller.notifyBlur();
    controller.notifyFocus();
    expect(docTitle, 'Sales_PC-INV-26-27-0003');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(docTitle, 'Smart Store');

    await expectLater(
      () => controller.run('Sales_PC-INV-26-27-0004', () async {
        throw StateError('boom');
      }),
      throwsStateError,
    );
    expect(docTitle, 'Smart Store');
    expect(await withPdfDocumentTitle('Sales_X', () async => 42), 42);
  });

  test('parseSaleDateLocal converts UTC ISO timestamps to local time', () {
    const utcString = '2026-12-15T18:42:00+00:00';
    final expectedLocal = DateTime.parse(utcString).toLocal();

    expect(
      SalesInvoiceHelper.parseSaleDateLocal({'date': utcString}),
      expectedLocal,
    );
    expect(
      SalesInvoiceHelper.parseSaleDateLocal({
        'date': '2026-12-15',
        'createdAt': '2026-12-15T10:15:00+00:00',
      }),
      DateTime.parse('2026-12-15T10:15:00+00:00').toLocal(),
    );
  });

  testWidgets(
      'InvoiceReceiptDialog syncs local time, puts GSTIN on next line, and hides Payment Verified banner',
      (tester) async {
    const utcIso = '2026-12-15T18:42:00+00:00';
    final expectedFormatted =
        DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(utcIso).toLocal());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InvoiceReceiptDialog(
            saleData: const {
              'invoiceNumber': 'PC/INV/26-27/0002',
              'date': utcIso,
              'customerName': 'Ravi',
              'paymentMethod': 'Cash',
              'subTotal': 840.0,
              'discount': 20.0,
              'grandTotal': 820.0,
              'items': [
                {
                  'name': 'Sweater (Maroon - 28)',
                  'size': '28',
                  'quantity': 2,
                  'pricePerPiece': 420.0,
                  'totalPrice': 840.0,
                },
              ],
            },
            storeDetails: const {
              'store_name': 'Smart Store',
              'store_address': 'Main Road, Sample City',
              'store_phone': '+91 9876543210',
              'store_gstin': '27AAAAA0000A1Z5',
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment Verified Successfully'), findsNothing);
    expect(find.textContaining('Transaction Ref:'), findsNothing);
    expect(find.text('Phone: +91 9876543210'), findsOneWidget);
    expect(find.text('GSTIN: 27AAAAA0000A1Z5'), findsOneWidget);
    expect(find.text(expectedFormatted), findsOneWidget);
    expect(find.text('PAID'), findsOneWidget);
  });

  test('resolvePaymentStampStatus normalizes Paid, Unpaid, and Pending', () {
    expect(SalesInvoiceHelper.resolvePaymentStampStatus({'paymentStatus': 'paid'}), 'PAID');
    expect(SalesInvoiceHelper.resolvePaymentStampStatus({'payment_status': 'Unpaid'}), 'UNPAID');
    expect(SalesInvoiceHelper.resolvePaymentStampStatus({'paymentStatus': 'Pending'}), 'PENDING');
    expect(SalesInvoiceHelper.resolvePaymentStampStatus({'paymentStatus': 'Partial'}), 'PENDING');
    expect(SalesInvoiceHelper.resolvePaymentStampStatus({'paymentMethod': 'Credit'}), 'UNPAID');
    expect(SalesInvoiceHelper.resolvePaymentStampStatus({'paymentMethod': 'Cash'}), 'PAID');
  });

  testWidgets('InvoiceReceiptDialog displays UNPAID and PENDING stamps by status', (tester) async {
    Future<void> pumpWithStatus(String status) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InvoiceReceiptDialog(
              saleData: {
                'invoiceNumber': 'PC/INV/26-27/0003',
                'date': '2026-12-15T18:42:00+00:00',
                'customerName': 'Walk-in',
                'paymentMethod': 'Cash',
                'paymentStatus': status,
                'subTotal': 500.0,
                'grandTotal': 500.0,
                'items': const [],
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpWithStatus('Unpaid');
    expect(find.text('UNPAID'), findsOneWidget);
    expect(find.text('PAID'), findsNothing);

    await pumpWithStatus('Pending');
    expect(find.text('PENDING'), findsOneWidget);
    expect(find.text('UNPAID'), findsNothing);
  });
}

