import 'dart:developer' as dev;
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../models/analytics_models.dart';
import '../utils/pdf_title_helper.dart';
import '../utils/sales_invoice_helper.dart';

class PdfService {
  static Future<void> generateAndPrintInvoice(Map<String, dynamic> sale) async {
    try {
      final invNo =
          (sale['invoiceNumber'] ?? sale['invoice_number'] ?? 'INV').toString();
      final pdf = await _buildPdf(sale);
      await withPdfDocumentTitle(
        SalesInvoiceHelper.safePdfBaseName(invNo),
        () => Printing.layoutPdf(
          onLayout: (PdfPageFormat format) async => pdf.save(),
          name: SalesInvoiceHelper.safePdfFileName(invNo),
        ),
      );
    } catch (e) {
      dev.log('Error generating PDF: $e');
    }
  }

  static Future<void> generateAndShareInvoice(Map<String, dynamic> sale) async {
    try {
      final pdf = await _buildPdf(sale);
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: SalesInvoiceHelper.safePdfFileName(
          (sale['invoiceNumber'] ?? 'INV').toString(),
        ),
      );
    } catch (e) {
      dev.log('Error sharing PDF: $e');
    }
  }

  static double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString()) ?? 0.0;
  }

  static Future<pw.Document> _buildPdf(Map<String, dynamic> sale) async {
    final invNo =
        (sale['invoiceNumber'] ?? sale['invoice_number'] ?? 'INV').toString();
    final pdf = pw.Document(
      title: SalesInvoiceHelper.safePdfBaseName(invNo),
    );
    final prefs = await SharedPreferences.getInstance();

    final storeName = prefs.getString('store_name') ?? 'Smart Counter';
    final storeAddress = (prefs.getString('store_address') ?? '').trim();
    final storePhone = (prefs.getString('store_phone') ?? '').trim();
    final storeGSTIN = (prefs.getString('store_gstin') ?? '').trim();

    final defaultSgstPct = prefs.getDouble('sgst_percent') ?? 0.0;
    final defaultCgstPct = prefs.getDouble('cgst_percent') ?? 0.0;
    final defaultIgstPct = prefs.getDouble('igst_percent') ?? 0.0;

    final items = (sale['items'] as List?) ?? [];
    final date = SalesInvoiceHelper.parseSaleDateLocal(sale);
    final formattedDate = DateFormat('dd-MMM-yyyy HH:mm').format(date);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Header
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(storeName.toUpperCase(), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
                    pw.SizedBox(height: 2),
                    if (storeAddress.isNotEmpty)
                      pw.Text(storeAddress, style: const pw.TextStyle(fontSize: 10)),
                    if (storePhone.isNotEmpty)
                      pw.Text('Phone: $storePhone', style: const pw.TextStyle(fontSize: 10)),
                    if (storeGSTIN.isNotEmpty)
                      pw.Text('GSTIN: $storeGSTIN', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('TAX INVOICE', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                    pw.SizedBox(height: 8),
                    pw.Text('Invoice #: ${sale['invoiceNumber'] ?? sale['id'] ?? 'N/A'}', style: const pw.TextStyle(fontSize: 10)),
                    pw.Text('Date: $formattedDate', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Divider(thickness: 0.5),
            pw.SizedBox(height: 10),

            // Customer Details
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('BILL TO:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.grey600)),
                    pw.Text(sale['customerName']?.toString() ?? 'Walk-in Customer', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    if (sale['customerPhone'] != null && sale['customerPhone'].toString().isNotEmpty)
                      pw.Text('Phone: ${sale['customerPhone']}', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 15),

            // Items Table
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FixedColumnWidth(30),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FixedColumnWidth(50),
                3: const pw.FixedColumnWidth(40),
                4: const pw.FixedColumnWidth(70),
                5: const pw.FixedColumnWidth(70),
              },
              children: [
                // Table Header
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    'S.N.', 'Item Description', 'Size/Colour', 'Qty', 'Rate', 'Amount'
                  ].map((h) => pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text(h, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                  )).toList(),
                ),
                // Table Rows
                ...List.generate(items.length, (index) {
                  final item = items[index];
                  final price = _toDouble(item['pricePerPiece'] ?? item['price']);
                  final total = _toDouble(item['totalPrice'] ?? item['amount']);
                  final s = item['size']?.toString() ?? '-';
                  final c = item['color']?.toString() ?? '';
                  final details = '$s${c.isNotEmpty ? ' ($c)' : ''}';
                  
                  return pw.TableRow(
                    children: [
                      pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('${index + 1}', style: const pw.TextStyle(fontSize: 9))),
                      pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(item['name']?.toString() ?? '', style: const pw.TextStyle(fontSize: 9))),
                      pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(details, style: const pw.TextStyle(fontSize: 9))),
                      pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(item['quantity']?.toString() ?? '0', style: const pw.TextStyle(fontSize: 9))),
                      pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('Rs. ${price.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 9))),
                      pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('Rs. ${total.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    ],
                  );
                }),
              ],
            ),

            pw.SizedBox(height: 15),

            // Summary
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Container(
                  width: 200,
                  child: pw.Column(
                    children: [
                      _buildSummaryRow('Sub Total', 'Rs. ${_toDouble(sale['subTotal'] ?? sale['totalAmount']).toStringAsFixed(2)}'),
                      if (sale['taxDetails'] != null) ...[
                        if (_toDouble(sale['taxDetails']['sgst']) > 0 || _toDouble(sale['taxDetails']['sgstPercent']) > 0)
                          _buildSummaryRow(
                            'SGST (${(_toDouble(sale['taxDetails']['sgstPercent']) > 0 ? _toDouble(sale['taxDetails']['sgstPercent']) : defaultSgstPct) % 1 == 0 ? (_toDouble(sale['taxDetails']['sgstPercent']) > 0 ? _toDouble(sale['taxDetails']['sgstPercent']) : defaultSgstPct).toInt() : (_toDouble(sale['taxDetails']['sgstPercent']) > 0 ? _toDouble(sale['taxDetails']['sgstPercent']) : defaultSgstPct)}%)',
                            'Rs. ${_toDouble(sale['taxDetails']['sgst']).toStringAsFixed(2)}',
                          ),
                        if (_toDouble(sale['taxDetails']['cgst']) > 0 || _toDouble(sale['taxDetails']['cgstPercent']) > 0)
                          _buildSummaryRow(
                            'CGST (${(_toDouble(sale['taxDetails']['cgstPercent']) > 0 ? _toDouble(sale['taxDetails']['cgstPercent']) : defaultCgstPct) % 1 == 0 ? (_toDouble(sale['taxDetails']['cgstPercent']) > 0 ? _toDouble(sale['taxDetails']['cgstPercent']) : defaultCgstPct).toInt() : (_toDouble(sale['taxDetails']['cgstPercent']) > 0 ? _toDouble(sale['taxDetails']['cgstPercent']) : defaultCgstPct)}%)',
                            'Rs. ${_toDouble(sale['taxDetails']['cgst']).toStringAsFixed(2)}',
                          ),
                        if (_toDouble(sale['taxDetails']['igst']) > 0 || _toDouble(sale['taxDetails']['igstPercent']) > 0)
                          _buildSummaryRow(
                            'IGST (${(_toDouble(sale['taxDetails']['igstPercent']) > 0 ? _toDouble(sale['taxDetails']['igstPercent']) : defaultIgstPct) % 1 == 0 ? (_toDouble(sale['taxDetails']['igstPercent']) > 0 ? _toDouble(sale['taxDetails']['igstPercent']) : defaultIgstPct).toInt() : (_toDouble(sale['taxDetails']['igstPercent']) > 0 ? _toDouble(sale['taxDetails']['igstPercent']) : defaultIgstPct)}%)',
                            'Rs. ${_toDouble(sale['taxDetails']['igst']).toStringAsFixed(2)}',
                          ),
                      ],
                      if (sale['discount'] != null && _toDouble(sale['discount']) > 0)
                        _buildSummaryRow('Discount', '-Rs. ${_toDouble(sale['discount']).toStringAsFixed(2)}', color: PdfColors.green700),
                      pw.Divider(thickness: 0.5),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Grand Total', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                          pw.Text('Rs. ${_toDouble(sale['grandTotal'] ?? sale['totalAmount']).toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.blue700)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            pw.SizedBox(height: 40),
            // Footer
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Terms & Conditions:', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                    pw.Text('1. Goods once sold will not be taken back.', style: pw.TextStyle(fontSize: 7)),
                    pw.Text('2. Subject to local jurisdiction.', style: pw.TextStyle(fontSize: 7)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.SizedBox(height: 25, width: 80, child: pw.Divider(thickness: 0.5)),
                    pw.Text('Authorized Signatory', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ];
        },
      ),
    );

    return pdf;
  }

  static pw.Widget _buildSummaryRow(String label, String value, {PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
          pw.Text(value, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  static Future<void> generateAndShareAnalyticsReportPdf({
    required AnalyticsDashboardData dashboard,
    required AnalyticsRankingsData rankings,
    AnalyticsExtraViewsData? extraViews,
    AnalyticsFilter? filter,
    bool hideProfit = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bytes = await buildAnalyticsReportPdfBytes(
        dashboard: dashboard,
        rankings: rankings,
        extraViews: extraViews,
        filter: filter,
        hideProfit: hideProfit,
        storeName: prefs.getString('store_name') ?? 'Smart Counter',
        storeAddress: prefs.getString('store_address') ?? '',
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'Sales_Analytics_${dashboard.dateRange.startDate}_to_${dashboard.dateRange.endDate}.pdf',
      );
    } catch (e) {
      dev.log('Error sharing analytics PDF: $e');
    }
  }

  static Future<void> generateAndPrintAnalyticsReportPdf({
    required AnalyticsDashboardData dashboard,
    required AnalyticsRankingsData rankings,
    AnalyticsExtraViewsData? extraViews,
    AnalyticsFilter? filter,
    bool hideProfit = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bytes = await buildAnalyticsReportPdfBytes(
        dashboard: dashboard,
        rankings: rankings,
        extraViews: extraViews,
        filter: filter,
        hideProfit: hideProfit,
        storeName: prefs.getString('store_name') ?? 'Smart Counter',
        storeAddress: prefs.getString('store_address') ?? '',
      );
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Sales_Analytics_${dashboard.dateRange.startDate}_to_${dashboard.dateRange.endDate}.pdf',
      );
    } catch (e) {
      dev.log('Error printing analytics PDF: $e');
    }
  }

  static Future<Uint8List> buildAnalyticsReportPdfBytes({
    required AnalyticsDashboardData dashboard,
    required AnalyticsRankingsData rankings,
    AnalyticsExtraViewsData? extraViews,
    AnalyticsFilter? filter,
    bool hideProfit = false,
    String storeName = 'Smart Counter',
    String storeAddress = '',
  }) async {
    final pdf = pw.Document();
    final showProfit = dashboard.isPrivileged && !hideProfit;
    final kpis = dashboard.kpis;
    final filterParts = <String>[
      if (filter?.branchName != null && filter!.branchName!.isNotEmpty)
        'Branch: ${filter.branchName}',
      if (filter?.categoryName != null && filter!.categoryName!.isNotEmpty)
        'Category: ${filter.categoryName}',
      if (filter?.paymentMethod != null && filter!.paymentMethod!.isNotEmpty)
        'Payment: ${filter.paymentMethod}',
      if (filter?.staffName != null && filter!.staffName!.isNotEmpty)
        'Staff: ${filter.staffName}',
    ];

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(storeName.toUpperCase(), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
                  if (storeAddress.isNotEmpty)
                    pw.Text(storeAddress, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('SALES ANALYTICS REPORT', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  pw.Text('${dashboard.dateRange.startDate} to ${dashboard.dateRange.endDate} (IST)', style: const pw.TextStyle(fontSize: 9)),
                  pw.Text('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                ],
              ),
            ],
          ),
          if (filterParts.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Text('Filters: ${filterParts.join(' | ')}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ],
          pw.SizedBox(height: 12),
          pw.Divider(thickness: 0.6),
          pw.SizedBox(height: 10),
          pw.Text('KEY PERFORMANCE INDICATORS', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            children: [
              _pdfHeaderRow(['Metric', 'Current Period', 'Previous Period', 'Change']),
              _pdfDataRow(['Total Revenue', 'Rs. ${kpis.totalRevenue.toStringAsFixed(2)}', 'Rs. ${kpis.prevTotalRevenue.toStringAsFixed(2)}', '${kpis.revenueChangePct >= 0 ? '+' : ''}${kpis.revenueChangePct.toStringAsFixed(1)}%']),
              _pdfDataRow(['Units Sold', '${kpis.unitsSold}', '${kpis.prevUnitsSold}', '${kpis.unitsChangePct >= 0 ? '+' : ''}${kpis.unitsChangePct.toStringAsFixed(1)}%']),
              _pdfDataRow(['Orders', '${kpis.ordersCount}', '${kpis.prevOrdersCount}', '${kpis.ordersChangePct >= 0 ? '+' : ''}${kpis.ordersChangePct.toStringAsFixed(1)}%']),
              _pdfDataRow(['Avg Order Value', 'Rs. ${kpis.avgOrderValue.toStringAsFixed(2)}', 'Rs. ${kpis.prevAvgOrderValue.toStringAsFixed(2)}', '${kpis.aovChangePct >= 0 ? '+' : ''}${kpis.aovChangePct.toStringAsFixed(1)}%']),
              _pdfDataRow(['Items / Bill', kpis.itemsPerBill.toStringAsFixed(2), kpis.prevItemsPerBill.toStringAsFixed(2), '${kpis.ipbChangePct >= 0 ? '+' : ''}${kpis.ipbChangePct.toStringAsFixed(1)}%']),
              if (showProfit && kpis.grossProfit != null)
                _pdfDataRow([
                  'Gross Profit & Margin',
                  'Rs. ${kpis.grossProfit!.toStringAsFixed(2)} (${(kpis.profitMargin ?? 0).toStringAsFixed(1)}%)',
                  'Rs. ${(kpis.prevGrossProfit ?? 0).toStringAsFixed(2)}',
                  '${(kpis.profitChangePct ?? 0) >= 0 ? '+' : ''}${(kpis.profitChangePct ?? 0).toStringAsFixed(1)}%',
                ]),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text('RANKINGS (${rankings.level.toUpperCase()} BY ${rankings.sortBy.toUpperCase()})', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (rankings.rankings.isEmpty)
            pw.Text('No sales in this range.', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))
          else
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              children: [
                _pdfHeaderRow([
                  '#',
                  'Name',
                  'Details',
                  'Units',
                  'Revenue',
                  if (showProfit) 'Profit',
                  'Share',
                ]),
                ...rankings.rankings.take(30).map((r) => _pdfDataRow([
                      '${r.rank}',
                      r.name,
                      r.subtitle,
                      '${r.unitsSold}',
                      'Rs. ${r.revenue.toStringAsFixed(0)}',
                      if (showProfit) 'Rs. ${(r.profit ?? 0).toStringAsFixed(0)}',
                      '${r.sharePct.toStringAsFixed(1)}%',
                    ])),
              ],
            ),
          if (extraViews != null && extraViews.categoryShare.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text('CATEGORY REVENUE SHARE', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              children: [
                _pdfHeaderRow(['Category', 'Units', 'Revenue', 'Share']),
                ...extraViews.categoryShare.map((c) => _pdfDataRow([
                      c.categoryName,
                      '${c.unitsSold}',
                      'Rs. ${c.revenue.toStringAsFixed(0)}',
                      '${c.sharePct.toStringAsFixed(1)}%',
                    ])),
              ],
            ),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  static pw.TableRow _pdfHeaderRow(List<String> cells) {
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      children: cells
          .map((c) => pw.Padding(
                padding: const pw.EdgeInsets.all(5),
                child: pw.Text(c, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
              ))
          .toList(),
    );
  }

  static pw.TableRow _pdfDataRow(List<String> cells) {
    return pw.TableRow(
      children: cells
          .map((c) => pw.Padding(
                padding: const pw.EdgeInsets.all(5),
                child: pw.Text(c, style: const pw.TextStyle(fontSize: 8.5)),
              ))
          .toList(),
    );
  }
}
