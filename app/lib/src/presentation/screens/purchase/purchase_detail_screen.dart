import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';

class PurchaseDetailScreen extends StatefulWidget {
  final String purchaseId;

  const PurchaseDetailScreen({super.key, required this.purchaseId});

  @override
  State<PurchaseDetailScreen> createState() => _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends State<PurchaseDetailScreen> {
  @override
  void initState() {
    super.initState();
    context.read<PurchaseBloc>().add(FetchPurchaseDetails(purchaseId: widget.purchaseId));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'PURCHASE ORDER DETAILS',
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: AppTheme.primary,
            letterSpacing: 2.0,
          ),
        ),
      ),
      body: BlocConsumer<PurchaseBloc, PurchaseState>(
        listener: (context, state) {
          if (state.actionSuccessMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.actionSuccessMessage!),
                backgroundColor: Colors.green.shade700,
              ),
            );
          }
        },
        builder: (context, state) {
          final purchase = state.selectedPurchase;

          if (state.isSubmitting && purchase == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (purchase == null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: AppTheme.outline),
                  const SizedBox(height: 16),
                  Text('Purchase not found', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ElevatedButton(onPressed: () => context.pop(), child: const Text('Back')),
                ],
              ),
            );
          }

          final invoiceNo = purchase['purchaseNumber']?.toString() ?? '—';
          final supplierName = purchase['supplierName']?.toString() ?? 'Supplier';
          final supplierData = purchase['suppliers'] as Map<String, dynamic>? ?? {};
          final dateStr = purchase['date']?.toString() ?? '';
          DateTime? dt;
          try {
            dt = DateTime.parse(dateStr).toLocal();
          } catch (_) {}
          final formattedDate = dt != null ? DateFormat('dd MMM yyyy, hh:mm a').format(dt) : dateStr;

          final status = purchase['status']?.toString() ?? 'Confirmed';
          final paymentStatus = purchase['paymentStatus']?.toString() ?? 'Unpaid';
          final paymentMode = purchase['paymentMethod']?.toString() ?? 'Cash';
          final notes = purchase['notes']?.toString() ?? '';
          final items = purchase['items'] as List? ?? [];

          final subTotal = (purchase['subTotal'] as num?)?.toDouble() ?? 0.0;
          final discount = (purchase['discount'] as num?)?.toDouble() ?? 0.0;
          final additionalCharges = (purchase['additionalCharges'] as num?)?.toDouble() ?? 0.0;
          final grandTotal = (purchase['grandTotal'] as num?)?.toDouble() ?? (subTotal - discount + additionalCharges);
          final paidAmount = PurchaseUiHelpers.resolvePaidAmount(purchase);
          final remainingAmount = PurchaseUiHelpers.resolveRemainingAmount(purchase);
          final payments = PurchaseUiHelpers.resolvePayments(purchase);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header card with Status & Actions
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      invoiceNo,
                                      style: GoogleFonts.outfit(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Date: $formattedDate',
                                      style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _buildBadge(status, isStatus: true),
                                  _buildBadge(paymentStatus, isStatus: false),
                                ],
                              ),
                            ],
                          ),
                          const Divider(height: 32),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('SUPPLIER', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.onSurfaceVariant)),
                                    const SizedBox(height: 4),
                                    Text(supplierName, style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700)),
                                    if (supplierData['phone'] != null)
                                      Text('Phone: ${supplierData['phone']}', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                                    if (supplierData['gstin'] != null && supplierData['gstin'].toString().isNotEmpty)
                                      Text('GSTIN: ${supplierData['gstin']}', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('PAYMENT DETAILS', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.onSurfaceVariant)),
                                    const SizedBox(height: 4),
                                    Text('Payment Mode: $paymentMode', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600)),
                                    Text('Payment Status: $paymentStatus', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                                    if (notes.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text('Notes: $notes', style: GoogleFonts.inter(fontSize: 13, fontStyle: FontStyle.italic)),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Line items table
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              'LINE ITEMS (${items.length})',
                              style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primary),
                            ),
                          ),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              headingRowColor: WidgetStateProperty.all(AppTheme.surfaceContainerLow),
                              columns: const [
                                DataColumn(label: Text('PRODUCT')),
                                DataColumn(label: Text('SIZE / COLOUR')),
                                DataColumn(label: Text('QTY')),
                                DataColumn(label: Text('UNIT RATE')),
                                DataColumn(label: Text('DISCOUNT')),
                                DataColumn(label: Text('SUBTOTAL')),
                              ],
                              rows: items.map((it) {
                                final map = it as Map<String, dynamic>;
                                final name = map['item_name'] ?? map['name'] ?? 'Product';
                                final size = map['size'] ?? '—';
                                final colour = map['colour'] ?? '';
                                final qty = map['quantity'] ?? 1;
                                final rate = (map['unit_price'] as num?)?.toDouble() ?? 0.0;
                                final disc = (map['discount'] as num?)?.toDouble() ?? 0.0;
                                final sub = (map['subtotal'] as num?)?.toDouble() ?? ((qty * rate) - disc);

                                return DataRow(cells: [
                                  DataCell(Text(name.toString(), style: const TextStyle(fontWeight: FontWeight.w600))),
                                  DataCell(Text('$size ${colour.isNotEmpty ? "• $colour" : ""}')),
                                  DataCell(Text('$qty pcs')),
                                  DataCell(Text('₹${rate.toStringAsFixed(2)}')),
                                  DataCell(Text(disc > 0 ? '₹${disc.toStringAsFixed(2)}' : '—')),
                                  DataCell(Text('₹${sub.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                ]);
                              }).toList(),
                            ),
                          ),
                          const Divider(height: 1),
                          // Summary totals
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _buildSummaryLine('Subtotal', '₹${subTotal.toStringAsFixed(2)}'),
                                if (discount > 0)
                                  _buildSummaryLine('Discount', '-₹${discount.toStringAsFixed(2)}', isNegative: true),
                                if (additionalCharges > 0)
                                  _buildSummaryLine('Additional Charges', '+₹${additionalCharges.toStringAsFixed(2)}'),
                                const SizedBox(height: 8),
                                const Divider(),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text('Grand Total: ', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
                                    Text(
                                      '₹${grandTotal.toStringAsFixed(2)}',
                                      style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.primary),
                                    ),
                                  ],
                                ),
                                if (paidAmount > 0.009 || paymentStatus.toLowerCase() == 'partial') ...[
                                  const SizedBox(height: 6),
                                  _buildSummaryLine('Paid Amount', '-₹${paidAmount.toStringAsFixed(2)}'),
                                  _buildSummaryLine('Remaining Balance', '₹${remainingAmount.toStringAsFixed(2)}'),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (payments.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PAYMENT HISTORY (${payments.length})',
                              style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primary),
                            ),
                            const SizedBox(height: 12),
                            ...payments.asMap().entries.map((entry) {
                              final serial = entry.key + 1;
                              final pay = entry.value;
                              final amt = (pay['amount'] as num?)?.toDouble() ?? 0.0;
                              final mode = (pay['paymentMode'] ?? 'Cash').toString();
                              final ref = (pay['referenceNo'] ?? '').toString().trim();
                              final remarks = (pay['remarks'] ?? '').toString().trim();
                              final dateStr = PurchaseUiHelpers.formatPaymentTimestamp(pay);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  [
                                    '#$serial',
                                    '₹${amt.toStringAsFixed(2)}',
                                    mode,
                                    if (dateStr.isNotEmpty) 'on $dateStr',
                                    if (ref.isNotEmpty) '${mode == 'Cheque' ? 'Cheque' : 'Txn'}: $ref',
                                    if (remarks.isNotEmpty) remarks,
                                  ].join(' • '),
                                  style: GoogleFonts.inter(fontSize: 13),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    // Actions Footer
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 520;
                        final backBtn = OutlinedButton.icon(
                          onPressed: () => context.pop(),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Back to History'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        );
                        final Widget? primaryBtn = status.toLowerCase() == 'draft'
                            ? ElevatedButton.icon(
                                onPressed: () {
                                  context.read<PurchaseBloc>().add(
                                        ConfirmPurchaseOrder(
                                          purchaseId: widget.purchaseId,
                                          branch: BranchService().currentBranch,
                                        ),
                                      );
                                },
                                icon: const Icon(Icons.check_circle_rounded),
                                label: const Text('Confirm Purchase & Credit Stock'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green.shade700,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              )
                            : (status.toLowerCase() == 'confirmed' || status.toLowerCase() == 'received')
                                ? ElevatedButton.icon(
                                    onPressed: () => context.push('/purchase/returns/new/${widget.purchaseId}'),
                                    icon: const Icon(Icons.assignment_return_outlined),
                                    label: const Text('Initiate Return'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.secondary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  )
                                : null;

                        if (isNarrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (primaryBtn != null) ...[
                                primaryBtn,
                                const SizedBox(height: 10),
                              ],
                              backBtn,
                            ],
                          );
                        }

                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            backBtn,
                            ?primaryBtn,
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryLine(String label, String value, {bool isNegative = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isNegative ? AppTheme.error : AppTheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(String text, {required bool isStatus}) {
    Color bg;
    Color fg;
    final lower = text.toLowerCase();
    if (isStatus) {
      if (lower == 'confirmed' || lower == 'received') {
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF15803D);
      } else if (lower == 'draft') {
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
      } else {
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
      }
    } else {
      if (lower == 'paid') {
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF15803D);
      } else if (lower == 'partial') {
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
      } else {
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFB91C1C);
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        text.toUpperCase(),
        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}
