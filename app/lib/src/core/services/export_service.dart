import 'package:csv/csv.dart' as csv_pkg;
import 'package:excel/excel.dart' as excel_pkg;
import 'package:intl/intl.dart';
import '../models/analytics_models.dart';

class ExportService {
  static String inventoryToCsv(List<dynamic> items) {
    const header = [
      'ID',
      'Name',
      'Category',
      'Subcategory',
      'Cost Price',
      'Retail Price',
      'Stock',
      'Color',
      'Size',
      'Branch',
      'Created At',
    ];

    final rows = items
        .map(
          (item) => [
            item['id']?.toString() ?? '',
            item['name']?.toString() ?? '',
            item['category']?.toString() ?? '',
            item['subcategory']?.toString() ?? '',
            item['price']?.toString() ?? '0',
            item['retailPrice']?.toString() ?? '0',
            item['stock']?.toString() ?? '0',
            item['color']?.toString() ?? '',
            item['size']?.toString() ?? '',
            item['branch']?.toString() ?? '',
            item['createdAt']?.toString() ?? '',
          ],
        )
        .toList();

    return csv_pkg.Csv().encode([header, ...rows]);
  }

  static const List<String> _salesExportHeaders = [
    'Invoice Number',
    'Date',
    'Time',
    'Branch',
    'Sold By',
    'Customer Name',
    'Customer Phone',
    'Customer Address',
    'Distinct Items',
    'Total Units',
    'Items Summary',
    'Categories',
    'Sub Total',
    'Discount',
    'Extra Charges',
    'Tax Type',
    'SGST (%)',
    'SGST Amount',
    'CGST (%)',
    'CGST Amount',
    'IGST (%)',
    'IGST Amount',
    'Total Tax',
    'Grand Total',
    'Payment Method',
    'Payment Status',
  ];

  static double _asDouble(dynamic value) =>
      double.tryParse((value ?? '0').toString()) ?? 0.0;

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse((value ?? '0').toString()) ?? 0;
  }

  static _SalesExportRow _extractSaleExportRow(dynamic rawSale) {
    final sale = rawSale is Map ? rawSale : const {};
    final items = (sale['items'] as List?) ?? const [];

    final invoiceNo =
        (sale['invoiceNumber'] ?? sale['invoice_number'] ?? sale['id'] ?? '')
            .toString()
            .trim();

    final rawDate =
        (sale['date'] ?? sale['createdAt'] ?? sale['created_at'] ?? '')
            .toString()
            .trim();
    final parsedDt = DateTime.tryParse(rawDate)?.toLocal();
    final dateStr = parsedDt != null
        ? DateFormat('dd MMM yyyy').format(parsedDt)
        : rawDate;
    final timeStr = parsedDt != null
        ? DateFormat('hh:mm a').format(parsedDt)
        : '';

    final branch = (sale['branch'] ?? '').toString().trim();
    final soldBy = (sale['userName'] ?? sale['user_name'] ?? '')
        .toString()
        .trim();

    final rawCustomerName =
        (sale['customerName'] ?? sale['customer_name'] ?? '').toString().trim();
    final customerName = rawCustomerName.isNotEmpty
        ? rawCustomerName
        : 'Walk-in Customer';
    final customerPhone =
        (sale['customerPhone'] ?? sale['customer_phone'] ?? '')
            .toString()
            .trim();
    final customerAddress =
        (sale['customerAddress'] ?? sale['customer_address'] ?? '')
            .toString()
            .trim();

    int totalUnits = 0;
    final itemSummaries = <String>[];
    final categories = <String>{};

    for (final rawItem in items) {
      if (rawItem is! Map) continue;
      final name = (rawItem['name'] ?? rawItem['item_name'] ?? 'Item')
          .toString()
          .trim();
      final color = (rawItem['color'] ?? '').toString().trim();
      final size = (rawItem['size'] ?? '').toString().trim();
      final category = (rawItem['category'] ?? '').toString().trim();
      final qty = _asInt(rawItem['quantity']);
      final unitPrice = _asDouble(
        rawItem['pricePerPiece'] ??
            rawItem['unit_price'] ??
            rawItem['price'] ??
            0,
      );
      final lineTotal = _asDouble(
        rawItem['totalPrice'] ??
            rawItem['amount'] ??
            rawItem['subtotal'] ??
            (unitPrice * qty),
      );

      totalUnits += qty > 0 ? qty : 0;
      if (category.isNotEmpty) categories.add(category);

      final variantParts = [
        if (color.isNotEmpty) color,
        if (size.isNotEmpty) size,
      ].join(' - ');
      final displayName = variantParts.isNotEmpty
          ? '$name ($variantParts)'
          : name;
      itemSummaries.add(
        '$displayName x$qty @ ${unitPrice.toStringAsFixed(2)} = ${lineTotal.toStringAsFixed(2)}',
      );
    }

    final subTotal = _asDouble(
      sale['subTotal'] ?? sale['total_amount'] ?? sale['totalAmount'] ?? 0,
    );
    final discount = _asDouble(sale['discount'] ?? 0);
    final extraCharges = _asDouble(
      sale['additionalCharges'] ??
          sale['additional_charges'] ??
          sale['extraCharges'] ??
          sale['extra_charges'] ??
          sale['otherCharges'] ??
          sale['other_charges'] ??
          sale['shippingCharges'] ??
          sale['shipping_charges'] ??
          0,
    );
    final grandTotal = _asDouble(
      sale['grandTotal'] ??
          sale['grand_total'] ??
          sale['final_amount'] ??
          sale['totalAmount'] ??
          0,
    );

    final rawTax = sale['taxDetails'] ?? sale['tax_details'];
    final taxMap = rawTax is Map ? rawTax : const {};
    final isInterState =
        taxMap['isInterState'] == true || taxMap['is_inter_state'] == true;
    final sgstPct = _asDouble(taxMap['sgstPercent'] ?? taxMap['sgst_percent']);
    final cgstPct = _asDouble(taxMap['cgstPercent'] ?? taxMap['cgst_percent']);
    final igstPct = _asDouble(taxMap['igstPercent'] ?? taxMap['igst_percent']);
    final sgstAmt = _asDouble(taxMap['sgst']);
    final cgstAmt = _asDouble(taxMap['cgst']);
    final igstAmt = _asDouble(taxMap['igst']);
    final totalTax = _asDouble(
      taxMap['totalTax'] ??
          taxMap['total_tax'] ??
          sale['tax_amount'] ??
          (sgstAmt + cgstAmt + igstAmt),
    );
    final taxType = isInterState
        ? 'Interstate (IGST)'
        : (totalTax > 0 || sgstPct > 0 || cgstPct > 0
              ? 'Local (CGST+SGST)'
              : 'None');

    final paymentMethod =
        (sale['paymentMethod'] ?? sale['payment_method'] ?? 'Cash')
            .toString()
            .trim();
    final paymentStatus =
        (sale['paymentStatus'] ?? sale['payment_status'] ?? 'PAID')
            .toString()
            .trim();

    return _SalesExportRow(
      invoiceNumber: invoiceNo,
      date: dateStr,
      time: timeStr,
      branch: branch,
      soldBy: soldBy,
      customerName: customerName,
      customerPhone: customerPhone,
      customerAddress: customerAddress,
      distinctItems: items.length,
      totalUnits: totalUnits,
      itemsSummary: itemSummaries.join(' | '),
      categories: categories.join(', '),
      subTotal: subTotal,
      discount: discount,
      extraCharges: extraCharges,
      taxType: taxType,
      sgstPercent: sgstPct,
      sgstAmount: sgstAmt,
      cgstPercent: cgstPct,
      cgstAmount: cgstAmt,
      igstPercent: igstPct,
      igstAmount: igstAmt,
      totalTax: totalTax,
      grandTotal: grandTotal,
      paymentMethod: paymentMethod.isNotEmpty ? paymentMethod : 'Cash',
      paymentStatus: paymentStatus.isNotEmpty ? paymentStatus : 'PAID',
      items: items,
    );
  }

  static String salesToCsv(
    List<dynamic> sales, {
    Map<String, dynamic>? storeDetails,
  }) {
    final prefixRows = <List<dynamic>>[];
    if (storeDetails != null) {
      final bName = (storeDetails['store_name'] ?? storeDetails['storeName'] ?? '').toString().trim();
      final owner = (storeDetails['owner_name'] ?? storeDetails['ownerName'] ?? '').toString().trim();
      final phone = (storeDetails['store_phone'] ?? storeDetails['phone'] ?? '').toString().trim();
      final address = (storeDetails['store_address'] ?? storeDetails['address'] ?? '').toString().trim();
      final gstin = (storeDetails['store_gstin'] ?? storeDetails['gstin'] ?? '').toString().trim();
      if (bName.isNotEmpty) prefixRows.add(['Business Name', bName]);
      if (owner.isNotEmpty) prefixRows.add(['Owner Name', owner]);
      if (phone.isNotEmpty) prefixRows.add(['Contact', phone]);
      if (address.isNotEmpty) prefixRows.add(['Address', address]);
      if (gstin.isNotEmpty) prefixRows.add(['GSTIN', gstin]);
      if (prefixRows.isNotEmpty) prefixRows.add([]);
    }

    final rows = sales.map((sale) {
      final r = _extractSaleExportRow(sale);
      return [
        r.invoiceNumber,
        r.date,
        r.time,
        r.branch,
        r.soldBy,
        r.customerName,
        r.customerPhone,
        r.customerAddress,
        r.distinctItems.toString(),
        r.totalUnits.toString(),
        r.itemsSummary,
        r.categories,
        r.subTotal.toStringAsFixed(2),
        r.discount.toStringAsFixed(2),
        r.extraCharges.toStringAsFixed(2),
        r.taxType,
        r.sgstPercent.toStringAsFixed(2),
        r.sgstAmount.toStringAsFixed(2),
        r.cgstPercent.toStringAsFixed(2),
        r.cgstAmount.toStringAsFixed(2),
        r.igstPercent.toStringAsFixed(2),
        r.igstAmount.toStringAsFixed(2),
        r.totalTax.toStringAsFixed(2),
        r.grandTotal.toStringAsFixed(2),
        r.paymentMethod,
        r.paymentStatus,
      ];
    }).toList();

    return csv_pkg.Csv().encode([...prefixRows, _salesExportHeaders, ...rows]);
  }

  static String purchasesToCsv(List<dynamic> purchases) {
    const header = [
      'Purchase Number',
      'Date',
      'Supplier',
      'Items Count',
      'Sub Total',
      'Discount',
      'Grand Total',
      'Payment Method',
      'Status',
      'Branch',
    ];

    final rows = purchases.map((purchase) {
      final items = purchase['items'] as List? ?? [];
      return [
        purchase['purchaseNumber']?.toString() ?? '',
        purchase['date']?.toString() ?? purchase['createdAt']?.toString() ?? '',
        purchase['supplierName']?.toString() ?? 'Unknown',
        items.length.toString(),
        purchase['subTotal']?.toString() ?? '0',
        purchase['discount']?.toString() ?? '0',
        purchase['grandTotal']?.toString() ?? '0',
        purchase['paymentMethod']?.toString() ?? 'Cash',
        purchase['status']?.toString() ?? 'Received',
        purchase['branch']?.toString() ?? '',
      ];
    }).toList();

    return csv_pkg.Csv().encode([header, ...rows]);
  }

  static String suppliersToCsv(List<dynamic> suppliers) {
    const header = [
      'ID',
      'Name',
      'Phone',
      'Email',
      'GSTIN',
      'Address',
      'Branch',
    ];

    final rows = suppliers
        .map(
          (supplier) => [
            supplier['id']?.toString() ?? '',
            supplier['name']?.toString() ?? '',
            supplier['phone']?.toString() ?? '',
            supplier['email']?.toString() ?? '',
            supplier['gstin']?.toString() ?? '',
            supplier['address']?.toString() ?? '',
            supplier['branch']?.toString() ?? '',
          ],
        )
        .toList();

    return csv_pkg.Csv().encode([header, ...rows]);
  }

  static Future<List<int>> inventoryToXlsx(List<dynamic> items) async {
    final excel = excel_pkg.Excel.createExcel();
    final sheet = excel['Inventory'];

    sheet.appendRow([
      excel_pkg.TextCellValue('ID'),
      excel_pkg.TextCellValue('Name'),
      excel_pkg.TextCellValue('Category'),
      excel_pkg.TextCellValue('Subcategory'),
      excel_pkg.TextCellValue('Cost Price'),
      excel_pkg.TextCellValue('Retail Price'),
      excel_pkg.TextCellValue('Stock'),
      excel_pkg.TextCellValue('Color'),
      excel_pkg.TextCellValue('Size'),
      excel_pkg.TextCellValue('Branch'),
    ]);

    for (final item in items) {
      sheet.appendRow([
        excel_pkg.TextCellValue(item['id']?.toString() ?? ''),
        excel_pkg.TextCellValue(item['name']?.toString() ?? ''),
        excel_pkg.TextCellValue(item['category']?.toString() ?? ''),
        excel_pkg.TextCellValue(item['subcategory']?.toString() ?? ''),
        excel_pkg.DoubleCellValue(
          double.tryParse(item['price']?.toString() ?? '0') ?? 0,
        ),
        excel_pkg.DoubleCellValue(
          double.tryParse(item['retailPrice']?.toString() ?? '0') ?? 0,
        ),
        excel_pkg.IntCellValue(
          int.tryParse(item['stock']?.toString() ?? '0') ?? 0,
        ),
        excel_pkg.TextCellValue(item['color']?.toString() ?? ''),
        excel_pkg.TextCellValue(item['size']?.toString() ?? ''),
        excel_pkg.TextCellValue(item['branch']?.toString() ?? ''),
      ]);
    }

    return excel.encode()!;
  }

  static Future<List<int>> salesToXlsx(
    List<dynamic> sales, {
    Map<String, dynamic>? storeDetails,
  }) async {
    final excel = excel_pkg.Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Sales Summary');
    excel.setDefaultSheet('Sales Summary');
    final summarySheet = excel['Sales Summary'];
    final itemsSheet = excel['Item Details'];

    if (storeDetails != null) {
      final bName = (storeDetails['store_name'] ?? storeDetails['storeName'] ?? '').toString().trim();
      final owner = (storeDetails['owner_name'] ?? storeDetails['ownerName'] ?? '').toString().trim();
      final phone = (storeDetails['store_phone'] ?? storeDetails['phone'] ?? '').toString().trim();
      final address = (storeDetails['store_address'] ?? storeDetails['address'] ?? '').toString().trim();
      final gstin = (storeDetails['store_gstin'] ?? storeDetails['gstin'] ?? '').toString().trim();
      bool addedMeta = false;
      void addMeta(String k, String v) {
        if (v.isEmpty) return;
        addedMeta = true;
        summarySheet.appendRow([
          excel_pkg.TextCellValue(k),
          excel_pkg.TextCellValue(v),
        ]);
      }

      addMeta('Business Name', bName);
      addMeta('Owner Name', owner);
      addMeta('Contact', phone);
      addMeta('Address', address);
      addMeta('GSTIN', gstin);
      if (addedMeta) {
        summarySheet.appendRow([]);
      }
    }

    summarySheet.appendRow(
      _salesExportHeaders.map((h) => excel_pkg.TextCellValue(h)).toList(),
    );

    itemsSheet.appendRow([
      excel_pkg.TextCellValue('Invoice Number'),
      excel_pkg.TextCellValue('Date'),
      excel_pkg.TextCellValue('Time'),
      excel_pkg.TextCellValue('Branch'),
      excel_pkg.TextCellValue('Customer Name'),
      excel_pkg.TextCellValue('Customer Phone'),
      excel_pkg.TextCellValue('Customer Address'),
      excel_pkg.TextCellValue('Item Name'),
      excel_pkg.TextCellValue('Category'),
      excel_pkg.TextCellValue('Color / Variant'),
      excel_pkg.TextCellValue('Size'),
      excel_pkg.TextCellValue('Quantity'),
      excel_pkg.TextCellValue('Unit Price'),
      excel_pkg.TextCellValue('Cost Price'),
      excel_pkg.TextCellValue('Line Total'),
      excel_pkg.TextCellValue('Payment Method'),
      excel_pkg.TextCellValue('Payment Status'),
    ]);

    for (final sale in sales) {
      final r = _extractSaleExportRow(sale);
      summarySheet.appendRow([
        excel_pkg.TextCellValue(r.invoiceNumber),
        excel_pkg.TextCellValue(r.date),
        excel_pkg.TextCellValue(r.time),
        excel_pkg.TextCellValue(r.branch),
        excel_pkg.TextCellValue(r.soldBy),
        excel_pkg.TextCellValue(r.customerName),
        excel_pkg.TextCellValue(r.customerPhone),
        excel_pkg.TextCellValue(r.customerAddress),
        excel_pkg.IntCellValue(r.distinctItems),
        excel_pkg.IntCellValue(r.totalUnits),
        excel_pkg.TextCellValue(r.itemsSummary),
        excel_pkg.TextCellValue(r.categories),
        excel_pkg.DoubleCellValue(r.subTotal),
        excel_pkg.DoubleCellValue(r.discount),
        excel_pkg.DoubleCellValue(r.extraCharges),
        excel_pkg.TextCellValue(r.taxType),
        excel_pkg.DoubleCellValue(r.sgstPercent),
        excel_pkg.DoubleCellValue(r.sgstAmount),
        excel_pkg.DoubleCellValue(r.cgstPercent),
        excel_pkg.DoubleCellValue(r.cgstAmount),
        excel_pkg.DoubleCellValue(r.igstPercent),
        excel_pkg.DoubleCellValue(r.igstAmount),
        excel_pkg.DoubleCellValue(r.totalTax),
        excel_pkg.DoubleCellValue(r.grandTotal),
        excel_pkg.TextCellValue(r.paymentMethod),
        excel_pkg.TextCellValue(r.paymentStatus),
      ]);

      for (final rawItem in r.items) {
        if (rawItem is! Map) continue;
        final qty = _asInt(rawItem['quantity']);
        final unitPrice = _asDouble(
          rawItem['pricePerPiece'] ??
              rawItem['unit_price'] ??
              rawItem['price'] ??
              0,
        );
        final costPrice = _asDouble(
          rawItem['costPrice'] ??
              rawItem['unitCost'] ??
              rawItem['unit_cost'] ??
              rawItem['cost_price'] ??
              0,
        );
        final lineTotal = _asDouble(
          rawItem['totalPrice'] ??
              rawItem['amount'] ??
              rawItem['subtotal'] ??
              (unitPrice * qty),
        );

        itemsSheet.appendRow([
          excel_pkg.TextCellValue(r.invoiceNumber),
          excel_pkg.TextCellValue(r.date),
          excel_pkg.TextCellValue(r.time),
          excel_pkg.TextCellValue(r.branch),
          excel_pkg.TextCellValue(r.customerName),
          excel_pkg.TextCellValue(r.customerPhone),
          excel_pkg.TextCellValue(r.customerAddress),
          excel_pkg.TextCellValue(
            (rawItem['name'] ?? rawItem['item_name'] ?? 'Item').toString(),
          ),
          excel_pkg.TextCellValue((rawItem['category'] ?? '').toString()),
          excel_pkg.TextCellValue((rawItem['color'] ?? '').toString()),
          excel_pkg.TextCellValue((rawItem['size'] ?? '').toString()),
          excel_pkg.IntCellValue(qty),
          excel_pkg.DoubleCellValue(unitPrice),
          excel_pkg.DoubleCellValue(costPrice),
          excel_pkg.DoubleCellValue(lineTotal),
          excel_pkg.TextCellValue(r.paymentMethod),
          excel_pkg.TextCellValue(r.paymentStatus),
        ]);
      }
    }

    return excel.encode()!;
  }

  static String bulkAddTemplateCsv({
    String? defaultBranch,
    String? defaultCategory,
  }) {
    final b = (defaultBranch != null && defaultBranch.isNotEmpty)
        ? defaultBranch
        : 'Main Store';
    final c = (defaultCategory != null && defaultCategory.isNotEmpty)
        ? defaultCategory
        : 'Apparel';
    const header = [
      'Branch',
      'Category',
      'Item Name',
      'Varient/Color',
      'Size',
      'Cost Price',
      'Retail Price',
      'Stock',
      'Barcode',
    ];
    final sampleRows = [
      [
        b,
        c,
        'Cotton Casual T-Shirt',
        'Black',
        'L',
        '250',
        '399',
        '50',
        'TSHIRT-BLK-L',
      ],
      [
        b,
        c,
        'Slim Fit Denim Jeans',
        'Blue',
        '32',
        '650',
        '1099',
        '30',
        'JEANS-BLU-32',
      ],
    ];
    return csv_pkg.Csv().encode([header, ...sampleRows]);
  }

  static Future<List<int>> bulkAddTemplateXlsx({
    String? defaultBranch,
    String? defaultCategory,
  }) async {
    final b = (defaultBranch != null && defaultBranch.isNotEmpty)
        ? defaultBranch
        : 'Main Store';
    final c = (defaultCategory != null && defaultCategory.isNotEmpty)
        ? defaultCategory
        : 'Apparel';
    final excel = excel_pkg.Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Inventory Template');
    excel.setDefaultSheet('Inventory Template');
    final sheet = excel['Inventory Template'];

    sheet.appendRow([
      excel_pkg.TextCellValue('Branch'),
      excel_pkg.TextCellValue('Category'),
      excel_pkg.TextCellValue('Item Name'),
      excel_pkg.TextCellValue('Varient/Color'),
      excel_pkg.TextCellValue('Size'),
      excel_pkg.TextCellValue('Cost Price'),
      excel_pkg.TextCellValue('Retail Price'),
      excel_pkg.TextCellValue('Stock'),
      excel_pkg.TextCellValue('Barcode'),
    ]);

    sheet.appendRow([
      excel_pkg.TextCellValue(b),
      excel_pkg.TextCellValue(c),
      excel_pkg.TextCellValue('Cotton Casual T-Shirt'),
      excel_pkg.TextCellValue('Black'),
      excel_pkg.TextCellValue('L'),
      excel_pkg.DoubleCellValue(250.00),
      excel_pkg.DoubleCellValue(399.00),
      excel_pkg.IntCellValue(50),
      excel_pkg.TextCellValue('TSHIRT-BLK-L'),
    ]);

    sheet.appendRow([
      excel_pkg.TextCellValue(b),
      excel_pkg.TextCellValue(c),
      excel_pkg.TextCellValue('Slim Fit Denim Jeans'),
      excel_pkg.TextCellValue('Blue'),
      excel_pkg.TextCellValue('32'),
      excel_pkg.DoubleCellValue(650.00),
      excel_pkg.DoubleCellValue(1099.00),
      excel_pkg.IntCellValue(30),
      excel_pkg.TextCellValue('JEANS-BLU-32'),
    ]);

    return excel.encode()!;
  }

  static String analyticsReportToCsv({
    required AnalyticsDashboardData dashboard,
    required AnalyticsRankingsData rankings,
    AnalyticsFilter? filter,
    bool hideProfit = false,
  }) {
    final showProfit = dashboard.isPrivileged && !hideProfit;
    final rows = <List<dynamic>>[
      ['Sales Analytics Report'],
      [
        'Date Range (IST)',
        '${dashboard.dateRange.startDate} to ${dashboard.dateRange.endDate}',
      ],
      if (filter?.branchName != null && filter!.branchName!.isNotEmpty)
        ['Branch', filter.branchName!],
      if (filter?.categoryName != null && filter!.categoryName!.isNotEmpty)
        ['Category', filter.categoryName!],
      if (filter?.paymentMethod != null && filter!.paymentMethod!.isNotEmpty)
        ['Payment Mode', filter.paymentMethod!],
      if (filter?.staffName != null && filter!.staffName!.isNotEmpty)
        ['Staff', filter.staffName!],
      [],
      ['KPI', 'Current Value', 'Previous Period', 'Change (%)'],
      [
        'Total Revenue',
        dashboard.kpis.totalRevenue.toStringAsFixed(2),
        dashboard.kpis.prevTotalRevenue.toStringAsFixed(2),
        '${dashboard.kpis.revenueChangePct.toStringAsFixed(1)}%',
      ],
      [
        'Units Sold',
        dashboard.kpis.unitsSold,
        dashboard.kpis.prevUnitsSold,
        '${dashboard.kpis.unitsChangePct.toStringAsFixed(1)}%',
      ],
      [
        'Orders',
        dashboard.kpis.ordersCount,
        dashboard.kpis.prevOrdersCount,
        '${dashboard.kpis.ordersChangePct.toStringAsFixed(1)}%',
      ],
      [
        'Average Order Value',
        dashboard.kpis.avgOrderValue.toStringAsFixed(2),
        dashboard.kpis.prevAvgOrderValue.toStringAsFixed(2),
        '${dashboard.kpis.aovChangePct.toStringAsFixed(1)}%',
      ],
      [
        'Items per Bill',
        dashboard.kpis.itemsPerBill.toStringAsFixed(2),
        dashboard.kpis.prevItemsPerBill.toStringAsFixed(2),
        '${dashboard.kpis.ipbChangePct.toStringAsFixed(1)}%',
      ],
      if (showProfit && dashboard.kpis.grossProfit != null)
        [
          'Gross Profit',
          dashboard.kpis.grossProfit!.toStringAsFixed(2),
          (dashboard.kpis.prevGrossProfit ?? 0).toStringAsFixed(2),
          '${(dashboard.kpis.profitChangePct ?? 0).toStringAsFixed(1)}%',
        ],
      if (showProfit && dashboard.kpis.profitMargin != null)
        [
          'Profit Margin',
          '${dashboard.kpis.profitMargin!.toStringAsFixed(1)}%',
          '${(dashboard.kpis.prevProfitMargin ?? 0).toStringAsFixed(1)}%',
          '${(dashboard.kpis.marginChangePct ?? 0).toStringAsFixed(1)}%',
        ],
      [],
      [
        'Rankings (${rankings.level.toUpperCase()} - sorted by ${rankings.sortBy.toUpperCase()})',
      ],
      [
        'Rank',
        'Name',
        'Details',
        'Units Sold',
        'Revenue',
        if (showProfit) 'Profit',
        'Share (%)',
      ],
      ...rankings.rankings.map(
        (entry) => [
          entry.rank,
          entry.name,
          entry.subtitle,
          entry.unitsSold,
          entry.revenue.toStringAsFixed(2),
          if (showProfit) (entry.profit ?? 0).toStringAsFixed(2),
          '${entry.sharePct.toStringAsFixed(1)}%',
        ],
      ),
    ];

    if (rankings.notSold.isNotEmpty) {
      rows.addAll([
        [],
        ['Not Sold in This Period'],
        [
          'Item Name',
          'Category',
          'Current Stock',
          if (showProfit) 'Stock Value',
        ],
        ...rankings.notSold.map(
          (item) => [
            item.itemName,
            item.categoryName,
            item.currentStock,
            if (showProfit) (item.stockValue ?? 0).toStringAsFixed(2),
          ],
        ),
      ]);
    }

    return csv_pkg.Csv().encode(rows);
  }
}

class _SalesExportRow {
  final String invoiceNumber;
  final String date;
  final String time;
  final String branch;
  final String soldBy;
  final String customerName;
  final String customerPhone;
  final String customerAddress;
  final int distinctItems;
  final int totalUnits;
  final String itemsSummary;
  final String categories;
  final double subTotal;
  final double discount;
  final double extraCharges;
  final String taxType;
  final double sgstPercent;
  final double sgstAmount;
  final double cgstPercent;
  final double cgstAmount;
  final double igstPercent;
  final double igstAmount;
  final double totalTax;
  final double grandTotal;
  final String paymentMethod;
  final String paymentStatus;
  final List<dynamic> items;

  const _SalesExportRow({
    required this.invoiceNumber,
    required this.date,
    required this.time,
    required this.branch,
    required this.soldBy,
    required this.customerName,
    required this.customerPhone,
    required this.customerAddress,
    required this.distinctItems,
    required this.totalUnits,
    required this.itemsSummary,
    required this.categories,
    required this.subTotal,
    required this.discount,
    required this.extraCharges,
    required this.taxType,
    required this.sgstPercent,
    required this.sgstAmount,
    required this.cgstPercent,
    required this.cgstAmount,
    required this.igstPercent,
    required this.igstAmount,
    required this.totalTax,
    required this.grandTotal,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.items,
  });
}
