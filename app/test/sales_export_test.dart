import 'package:excel/excel.dart' as excel_pkg;
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/services/export_service.dart';

void main() {
  final sampleSales = [
    {
      'invoiceNumber': 'PC/INV/26-27/0004',
      'date': '2026-12-23T15:30:00.000Z',
      'branch': 'Main Store',
      'userName': 'Pradip',
      'customerName': 'Ravi Sharma',
      'customerPhone': '9876543210',
      'customerAddress': '12 MG Road, Kolkata',
      'items': [
        {
          'name': 'School Shirt',
          'category': 'Shirts',
          'color': 'White',
          'size': '32',
          'quantity': 2,
          'costPrice': 200.0,
          'pricePerPiece': 320.0,
          'totalPrice': 640.0,
        },
        {
          'name': 'Formal Trousers',
          'category': 'Trousers',
          'color': 'Navy',
          'size': '34',
          'quantity': 1,
          'costPrice': 500.0,
          'pricePerPiece': 820.0,
          'totalPrice': 820.0,
        },
      ],
      'subTotal': 1460.0,
      'discount': 60.0,
      'additionalCharges': 50.0,
      'taxDetails': {
        'isInterState': false,
        'sgstPercent': 2.5,
        'sgst': 36.5,
        'cgstPercent': 2.5,
        'cgst': 36.5,
        'igstPercent': 0.0,
        'igst': 0.0,
        'totalTax': 73.0,
      },
      'grandTotal': 1523.0,
      'paymentMethod': 'UPI',
      'paymentStatus': 'PAID',
    },
  ];

  test('salesToCsv includes customer details, items, taxes, extra charges, and discount', () {
    final csv = ExportService.salesToCsv(sampleSales);

    expect(csv, contains('Customer Address'));
    expect(csv, contains('Extra Charges'));
    expect(csv, contains('Discount'));
    expect(csv, contains('Ravi Sharma'));
    expect(csv, contains('9876543210'));
    expect(csv, contains('12 MG Road, Kolkata'));
    expect(csv, contains('School Shirt (White - 32) x2 @ 320.00 = 640.00'));
    expect(csv, contains('Formal Trousers (Navy - 34) x1 @ 820.00 = 820.00'));
    expect(csv, contains('Local (CGST+SGST)'));
    expect(csv, contains('60.00'));
    expect(csv, contains('50.00'));
    expect(csv, contains('73.00'));
    expect(csv, contains('1523.00'));
  });

  test('salesToXlsx creates Sales Summary and Item Details sheets with all columns', () async {
    final bytes = await ExportService.salesToXlsx(sampleSales);
    final excel = excel_pkg.Excel.decodeBytes(bytes);

    expect(excel.sheets.keys, containsAll(['Sales Summary', 'Item Details']));
    final summary = excel['Sales Summary'];
    final items = excel['Item Details'];

    expect(summary.maxRows, 2);
    expect(items.maxRows, 3);
    expect(summary.row(0)[7]?.value.toString(), 'Customer Address');
    expect(summary.row(1)[7]?.value.toString(), '12 MG Road, Kolkata');
    expect(
      double.tryParse(summary.row(1)[14]?.value.toString() ?? ''),
      50.0,
    );
    expect(items.row(1)[7]?.value.toString(), 'School Shirt');
    expect(items.row(2)[7]?.value.toString(), 'Formal Trousers');
  });

  test('salesToCsv and salesToXlsx include storeDetails header block when provided', () async {
    const storeDetails = {
      'store_name': 'Sharma Garments',
      'owner_name': 'Rajesh Sharma',
      'store_phone': '+91 9876500000',
      'store_address': '45 Park Street, Kolkata',
      'store_gstin': '19ABCDE1234F1Z5',
    };

    final csv = ExportService.salesToCsv(
      sampleSales,
      storeDetails: storeDetails,
    );
    expect(csv, contains('Business Name,Sharma Garments'));
    expect(csv, contains('Owner Name,Rajesh Sharma'));
    expect(csv, contains('GSTIN,19ABCDE1234F1Z5'));

    final bytes = await ExportService.salesToXlsx(
      sampleSales,
      storeDetails: storeDetails,
    );
    final excel = excel_pkg.Excel.decodeBytes(bytes);
    final summary = excel['Sales Summary'];
    expect(summary.row(0)[0]?.value.toString(), 'Business Name');
    expect(summary.row(0)[1]?.value.toString(), 'Sharma Garments');
    expect(summary.row(1)[0]?.value.toString(), 'Owner Name');
    expect(summary.row(1)[1]?.value.toString(), 'Rajesh Sharma');
    expect(summary.row(4)[0]?.value.toString(), 'GSTIN');
    expect(summary.row(4)[1]?.value.toString(), '19ABCDE1234F1Z5');
  });
}
