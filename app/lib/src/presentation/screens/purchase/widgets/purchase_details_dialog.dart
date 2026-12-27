import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/bill_attachment_viewer_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_edit_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_payment_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

/// Shows a modal popup with full details of a purchase order.
Future<void> showPurchaseDetailsDialog(
  BuildContext context,
  Map<String, dynamic> initialPurchase, {
  bool showPaymentActions = false,
  bool showInitiateReturn = true,
  bool showEditAction = true,
  Future<PickedPaymentProof?> Function()? proofPicker,
  ValueChanged<String>? onInitiateReturn,
  List<dynamic>? inventoryOverride,
  List<dynamic>? suppliersOverride,
}) {
  final purchaseBloc = context.read<PurchaseBloc>();
  final id = initialPurchase['id']?.toString() ?? '';
  if (id.isNotEmpty) {
    purchaseBloc.add(FetchPurchaseDetails(purchaseId: id));
  }

  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider<PurchaseBloc>.value(
      value: purchaseBloc,
      child: PurchaseDetailsDialog(
        initialPurchase: initialPurchase,
        showPaymentActions: showPaymentActions,
        showInitiateReturn: showInitiateReturn,
        showEditAction: showEditAction,
        proofPicker: proofPicker,
        onInitiateReturn: onInitiateReturn,
        inventoryOverride: inventoryOverride,
        suppliersOverride: suppliersOverride,
      ),
    ),
  );
}

class PurchaseDetailsDialog extends StatelessWidget {
  final Map<String, dynamic> initialPurchase;
  final bool showPaymentActions;
  final bool showInitiateReturn;
  final bool showEditAction;
  final Future<PickedPaymentProof?> Function()? proofPicker;
  final ValueChanged<String>? onInitiateReturn;
  final List<dynamic>? inventoryOverride;
  final List<dynamic>? suppliersOverride;

  const PurchaseDetailsDialog({
    super.key,
    required this.initialPurchase,
    this.showPaymentActions = false,
    this.showInitiateReturn = true,
    this.showEditAction = true,
    this.proofPicker,
    this.onInitiateReturn,
    this.inventoryOverride,
    this.suppliersOverride,
  });

  @override
  Widget build(BuildContext context) {
    final targetId = initialPurchase['id']?.toString() ?? '';

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 720),
        child: BlocConsumer<PurchaseBloc, PurchaseState>(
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
            final selected = state.selectedPurchase;
            Map<String, dynamic>? listMatch;
            if (targetId.isNotEmpty) {
              for (final item in state.purchases) {
                if (item is Map && item['id']?.toString() == targetId) {
                  listMatch = Map<String, dynamic>.from(item);
                  break;
                }
              }
            }
            final Map<String, dynamic> purchase =
                (selected != null &&
                    selected['id']?.toString() == targetId &&
                    targetId.isNotEmpty)
                ? selected
                : (listMatch ?? initialPurchase);

            final invoiceNo = purchase['purchaseNumber']?.toString() ?? '—';
            final supplierData = purchase['suppliers'] is Map
                ? Map<String, dynamic>.from(purchase['suppliers'] as Map)
                : <String, dynamic>{};
            final supplierContact =
                (purchase['supplierName'] ?? supplierData['name'] ?? 'Supplier')
                    .toString()
                    .trim();
            final supplierBusiness =
                (purchase['supplierBusinessName'] ??
                        supplierData['business_name'] ??
                        supplierData['businessName'] ??
                        '')
                    .toString()
                    .trim();
            final supplierDisplay = supplierBusiness.isNotEmpty
                ? (supplierContact.isNotEmpty &&
                          supplierContact.toLowerCase() !=
                              supplierBusiness.toLowerCase()
                      ? '$supplierBusiness ($supplierContact)'
                      : supplierBusiness)
                : supplierContact;

            final dateStr = purchase['date']?.toString() ?? '';
            DateTime? dt;
            try {
              dt = DateTime.parse(dateStr).toLocal();
            } catch (_) {}
            final formattedDate = dt != null
                ? DateFormat('dd MMM yyyy, hh:mm a').format(dt)
                : (dateStr.isNotEmpty ? dateStr : '—');

            final status = purchase['status']?.toString() ?? 'Confirmed';
            final paymentStatus =
                purchase['paymentStatus']?.toString() ?? 'Unpaid';
            final paymentMode = purchase['paymentMethod']?.toString() ?? 'Cash';
            final notes = (purchase['notes'] ?? '').toString().trim();
            final branch = (purchase['branch'] ?? '').toString().trim();
            final billUrl = (purchase['billUrl'] ?? '').toString().trim();
            final explicitBillName = (purchase['billFileName'] ?? '')
                .toString()
                .trim();
            final billFileNameHint = explicitBillName.isNotEmpty
                ? explicitBillName
                : (RegExp(
                        r'Extracted via AI OCR from\s+([^\r\n]+)',
                        caseSensitive: false,
                      ).firstMatch(notes)?.group(1)?.trim() ??
                      '');
            final items = (purchase['items'] as List?) ?? [];

            final double subTotal =
                (purchase['subTotal'] as num?)?.toDouble() ??
                items.fold<double>(0.0, (sum, it) {
                  final m = it is Map ? it : <String, dynamic>{};
                  final qty =
                      int.tryParse((m['quantity'] ?? 1).toString()) ?? 1;
                  final rate =
                      double.tryParse((m['unit_price'] ?? 0).toString()) ?? 0.0;
                  final disc =
                      double.tryParse((m['discount'] ?? 0).toString()) ?? 0.0;
                  final sub =
                      double.tryParse((m['subtotal'] ?? '').toString()) ??
                      ((qty * rate) - disc);
                  return sum + sub;
                });
            final double discount =
                (purchase['discount'] as num?)?.toDouble() ?? 0.0;
            final double additionalCharges =
                (purchase['additionalCharges'] as num?)?.toDouble() ?? 0.0;
            final double grandTotal =
                (purchase['grandTotal'] as num?)?.toDouble() ??
                (subTotal - discount + additionalCharges);
            final double paidAmount = PurchaseUiHelpers.resolvePaidAmount(
              purchase,
            );
            final double remainingAmount =
                PurchaseUiHelpers.resolveRemainingAmount(purchase);
            final List<Map<String, dynamic>> payments =
                PurchaseUiHelpers.resolvePayments(purchase);
            final bool canPayBill =
                showPaymentActions &&
                (paymentStatus.toLowerCase() == 'unpaid' ||
                    paymentStatus.toLowerCase() == 'partial') &&
                remainingAmount > 0.009 &&
                status.toLowerCase() != 'draft' &&
                status.toLowerCase() != 'cancelled' &&
                targetId.isNotEmpty;
            final int totalQty =
                (purchase['totalQuantity'] as num?)?.toInt() ??
                items.fold<int>(0, (sum, it) {
                  final m = it is Map ? it : <String, dynamic>{};
                  return sum +
                      (int.tryParse((m['quantity'] ?? 0).toString()) ?? 0);
                });

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Popup Header
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                  decoration: const BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.receipt_long_rounded,
                          color: AppTheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Invoice / PO: $invoiceNo',
                              style: GoogleFonts.outfit(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              formattedDate,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildBadge(status, isStatus: true),
                      const SizedBox(width: 6),
                      _buildBadge(paymentStatus, isStatus: false),
                      if (showEditAction && targetId.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: 'Edit Bill',
                          color: AppTheme.primary,
                          onPressed: state.isSubmitting
                              ? null
                              : () => showPurchaseEditDialog(
                                  context,
                                  purchase,
                                  proofPicker: proofPicker,
                                  inventoryOverride: inventoryOverride,
                                  suppliersOverride: suppliersOverride,
                                ),
                        ),
                      ],
                      const SizedBox(width: 2),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                // Scrollable Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Supplier & Payment Meta Card
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isNarrow = constraints.maxWidth < 500;
                            final supplierSection = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SUPPLIER',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.onSurfaceVariant,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  supplierDisplay,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.onSurface,
                                  ),
                                ),
                                if (supplierData['phone'] != null &&
                                    supplierData['phone']
                                        .toString()
                                        .trim()
                                        .isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'Phone: ${supplierData['phone']}',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                if (supplierData['gstin'] != null &&
                                    supplierData['gstin']
                                        .toString()
                                        .trim()
                                        .isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'GSTIN: ${supplierData['gstin']}',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                              ],
                            );

                            final paymentSection = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PAYMENT & ORDER INFO',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.onSurfaceVariant,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Payment Mode: $paymentMode',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (branch.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'Branch: $branch',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                if (notes.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Notes: $notes',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                if (billUrl.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Builder(
                                      builder: (_) {
                                        final isPdf = isPdfAttachment(
                                          billUrl,
                                          fileName: explicitBillName,
                                        );
                                        final resolvedName =
                                            attachmentDisplayName(
                                              billUrl,
                                              fileName: explicitBillName,
                                            );
                                        return InkWell(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          onTap: () =>
                                              showBillAttachmentViewerDialog(
                                                context,
                                                url: billUrl,
                                                title:
                                                    'Invoice / Bill ($invoiceNo)',
                                                fileName: resolvedName,
                                              ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isPdf
                                                  ? Colors.red.shade50
                                                  : AppTheme.primary.withValues(
                                                      alpha: 0.08,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isPdf
                                                    ? Colors.red.shade200
                                                    : AppTheme.primary
                                                          .withValues(
                                                            alpha: 0.25,
                                                          ),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  isPdf
                                                      ? Icons
                                                            .picture_as_pdf_rounded
                                                      : Icons.image_outlined,
                                                  size: 15,
                                                  color: isPdf
                                                      ? Colors.red.shade700
                                                      : AppTheme.primary,
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    isPdf
                                                        ? 'View Attached PDF'
                                                        : 'View Attached Bill',
                                                    style: GoogleFonts.inter(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: isPdf
                                                          ? Colors.red.shade800
                                                          : AppTheme.primary,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            );

                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.outlineVariant,
                                ),
                              ),
                              child: isNarrow
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        supplierSection,
                                        const Divider(height: 20),
                                        paymentSection,
                                      ],
                                    )
                                  : Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(child: supplierSection),
                                        const SizedBox(width: 16),
                                        Expanded(child: paymentSection),
                                      ],
                                    ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),

                        // Line Items Section
                        Text(
                          'LINE ITEMS (${items.length})',
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (items.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              state.isSubmitting
                                  ? 'Loading line items...'
                                  : 'No line items recorded.',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.outlineVariant,
                              ),
                            ),
                            child: ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, idx) {
                                final map = items[idx] is Map
                                    ? Map<String, dynamic>.from(
                                        items[idx] as Map,
                                      )
                                    : <String, dynamic>{};
                                final name =
                                    (map['item_name'] ??
                                            map['itemName'] ??
                                            map['name'] ??
                                            'Product')
                                        .toString();
                                final size = (map['size'] ?? '')
                                    .toString()
                                    .trim();
                                final colour =
                                    (map['colour'] ?? map['color'] ?? '')
                                        .toString()
                                        .trim();
                                final qty =
                                    int.tryParse(
                                      (map['quantity'] ?? 1).toString(),
                                    ) ??
                                    1;
                                final rate =
                                    double.tryParse(
                                      (map['unit_price'] ??
                                              map['unitPrice'] ??
                                              0)
                                          .toString(),
                                    ) ??
                                    0.0;
                                final disc =
                                    double.tryParse(
                                      (map['discount'] ?? 0).toString(),
                                    ) ??
                                    0.0;
                                final sub =
                                    double.tryParse(
                                      (map['subtotal'] ?? '').toString(),
                                    ) ??
                                    ((qty * rate) - disc);

                                final variantParts = [
                                  if (size.isNotEmpty) 'Size: $size',
                                  if (colour.isNotEmpty) colour,
                                ];

                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: GoogleFonts.inter(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              [
                                                if (variantParts.isNotEmpty)
                                                  variantParts.join(' • '),
                                                '$qty pcs × ₹${rate.toStringAsFixed(2)}',
                                                if (disc > 0)
                                                  'Disc: ₹${disc.toStringAsFixed(2)}',
                                              ].join('  |  '),
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                color:
                                                    AppTheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        '₹${sub.toStringAsFixed(2)}',
                                        style: GoogleFonts.outfit(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        const SizedBox(height: 16),

                        // Bill Summary Box
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: Column(
                            children: [
                              _buildSummaryRow(
                                'Total Quantity',
                                '$totalQty pcs',
                              ),
                              _buildSummaryRow(
                                'Subtotal',
                                '₹${subTotal.toStringAsFixed(2)}',
                              ),
                              if (discount > 0)
                                _buildSummaryRow(
                                  'Discount',
                                  '-₹${discount.toStringAsFixed(2)}',
                                  isNegative: true,
                                ),
                              if (additionalCharges > 0)
                                _buildSummaryRow(
                                  'Additional Charges',
                                  '+₹${additionalCharges.toStringAsFixed(2)}',
                                ),
                              const Divider(height: 16),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Grand Total',
                                    style: GoogleFonts.outfit(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '₹${grandTotal.toStringAsFixed(2)}',
                                    style: GoogleFonts.outfit(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                              if (paidAmount > 0.009 ||
                                  paymentStatus.toLowerCase() == 'partial') ...[
                                const SizedBox(height: 6),
                                _buildSummaryRow(
                                  'Paid Amount',
                                  '-₹${paidAmount.toStringAsFixed(2)}',
                                  valueColor: const Color(0xFF15803D),
                                ),
                                const Divider(height: 14),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Remaining Balance',
                                      style: GoogleFonts.outfit(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '₹${remainingAmount.toStringAsFixed(2)}',
                                      style: GoogleFonts.outfit(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        color: remainingAmount > 0.009
                                            ? const Color(0xFFB91C1C)
                                            : const Color(0xFF15803D),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),

                        if (payments.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            'PAYMENT HISTORY (${payments.length})',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.outlineVariant,
                              ),
                            ),
                            child: ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: payments.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, idx) =>
                                  _buildPaymentHistoryTile(
                                    context,
                                    payments[idx],
                                    serialNumber: idx + 1,
                                  ),
                            ),
                          ),
                        ],

                        if (billUrl.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            'ATTACHED BILL',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Builder(
                            builder: (_) {
                              final isPdf = isPdfAttachment(
                                billUrl,
                                fileName: explicitBillName,
                              );
                              final fileName = attachmentDisplayName(
                                billUrl,
                                fileName: explicitBillName,
                              );
                              return Material(
                                color: AppTheme.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => showBillAttachmentViewerDialog(
                                    context,
                                    url: billUrl,
                                    title: 'Invoice / Bill ($invoiceNo)',
                                    fileName: fileName,
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppTheme.outlineVariant
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: isPdf
                                        ? Padding(
                                            padding: const EdgeInsets.all(14),
                                            child: Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.all(
                                                    10,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red.shade50,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .picture_as_pdf_rounded,
                                                    color: Colors.red.shade700,
                                                    size: 24,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        fileName,
                                                        style:
                                                            GoogleFonts.inter(
                                                              fontSize: 13,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: AppTheme
                                                                  .primary,
                                                            ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        'PDF Invoice • Tap to view in app',
                                                        style: GoogleFonts.inter(
                                                          fontSize: 11,
                                                          color: AppTheme
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const Icon(
                                                  Icons.open_in_full_rounded,
                                                  size: 16,
                                                  color: AppTheme.primary,
                                                ),
                                              ],
                                            ),
                                          )
                                        : Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      maxHeight: 220,
                                                    ),
                                                child: Image.network(
                                                  billUrl,
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (_, _, _) => Container(
                                                    padding:
                                                        const EdgeInsets.all(
                                                          16,
                                                        ),
                                                    color: AppTheme
                                                        .surfaceContainerLow,
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        const Icon(
                                                          Icons.image_outlined,
                                                          size: 20,
                                                          color:
                                                              AppTheme.outline,
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          'Tap to open bill ($fileName)',
                                                          style: GoogleFonts.inter(
                                                            fontSize: 12,
                                                            color: AppTheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 8,
                                                    ),
                                                color: AppTheme
                                                    .surfaceContainerLow,
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                      Icons.image_outlined,
                                                      size: 15,
                                                      color: AppTheme.primary,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        fileName,
                                                        style: GoogleFonts.inter(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: AppTheme
                                                              .onSurfaceVariant,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    Text(
                                                      'Tap to view',
                                                      style: GoogleFonts.inter(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: AppTheme.primary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ] else if (targetId.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            'ATTACHED BILL',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.outlineVariant.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.attach_file_rounded,
                                  size: 18,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    billFileNameHint.isNotEmpty
                                        ? 'Original file ($billFileNameHint) not stored in cloud yet.'
                                        : 'No PDF or image invoice attached yet.',
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: AppTheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: state.isSubmitting
                                      ? null
                                      : () async {
                                          PickedPaymentProof? picked;
                                          if (proofPicker != null) {
                                            picked = await proofPicker!();
                                          } else {
                                            final result =
                                                await FilePicker.pickFiles(
                                                  type: FileType.custom,
                                                  allowedExtensions: [
                                                    'pdf',
                                                    'jpg',
                                                    'jpeg',
                                                    'png',
                                                  ],
                                                );
                                            if (result != null && result.files.isNotEmpty) {
                                              final f = result.files.single;
                                              final pickedBytes = await f
                                                  .readAsBytes();
                                              final ext = (f.extension ?? '')
                                                  .toLowerCase();
                                              final mime = ext == 'pdf'
                                                  ? 'application/pdf'
                                                  : 'image/${ext == 'jpg' ? 'jpeg' : (ext.isNotEmpty ? ext : 'png')}';
                                              picked = PickedPaymentProof(
                                                bytes: pickedBytes,
                                                name: f.name,
                                                mimeType: mime,
                                              );
                                            }
                                          }
                                          if (picked != null &&
                                              context.mounted) {
                                            context.read<PurchaseBloc>().add(
                                              AttachPurchaseBill(
                                                purchaseId: targetId,
                                                bytes: picked.bytes,
                                                fileName: picked.name,
                                                mimeType: picked.mimeType,
                                                branch: branch.isNotEmpty
                                                    ? branch
                                                    : BranchService()
                                                          .currentBranch,
                                              ),
                                            );
                                          }
                                        },
                                  icon: const Icon(
                                    Icons.upload_file_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Attach PDF / Image',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if ((purchase['auditLogs'] as List? ?? [])
                            .isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _buildAuditHistorySection(
                            (purchase['auditLogs'] as List)
                                .whereType<Map>()
                                .map((e) => Map<String, dynamic>.from(e))
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const Divider(height: 1),
                // Popup Actions Footer
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Close'),
                      ),
                      if (showEditAction && targetId.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: state.isSubmitting
                              ? null
                              : () => showPurchaseEditDialog(
                                  context,
                                  purchase,
                                  proofPicker: proofPicker,
                                  inventoryOverride: inventoryOverride,
                                  suppliersOverride: suppliersOverride,
                                ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Edit Bill'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                            side: const BorderSide(color: AppTheme.primary),
                          ),
                        ),
                      if (status.toLowerCase() == 'draft' &&
                          targetId.isNotEmpty)
                        ElevatedButton.icon(
                          onPressed: state.isSubmitting
                              ? null
                              : () {
                                  context.read<PurchaseBloc>().add(
                                    ConfirmPurchaseOrder(
                                      purchaseId: targetId,
                                      branch: branch.isNotEmpty
                                          ? branch
                                          : BranchService().currentBranch,
                                    ),
                                  );
                                },
                          icon: const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                          ),
                          label: const Text('Confirm & Credit Stock'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      if (canPayBill) ...[
                        OutlinedButton.icon(
                          onPressed: state.isSubmitting
                              ? null
                              : () => showPurchasePaymentDialog(
                                  context,
                                  purchase: purchase,
                                  isPartial: true,
                                  proofPicker: proofPicker,
                                ),
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: const Text('Partial Payment'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                            side: const BorderSide(color: AppTheme.primary),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: state.isSubmitting
                              ? null
                              : () => showPurchasePaymentDialog(
                                  context,
                                  purchase: purchase,
                                  isPartial: false,
                                  proofPicker: proofPicker,
                                ),
                          icon: const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('Pay Bill'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                      if (showInitiateReturn &&
                          (status.trim().toLowerCase() == 'confirmed' ||
                              status.trim().toLowerCase() == 'received') &&
                          targetId.isNotEmpty)
                        ElevatedButton.icon(
                          onPressed: () {
                            final router = GoRouter.maybeOf(context);
                            Navigator.of(context).pop();
                            if (onInitiateReturn != null) {
                              onInitiateReturn!(targetId);
                            } else {
                              router?.push('/purchase/returns/new/$targetId');
                            }
                          },
                          icon: const Icon(
                            Icons.assignment_return_outlined,
                            size: 18,
                          ),
                          label: const Text('Initiate Return'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.secondary,
                            foregroundColor: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isNegative = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color:
                  valueColor ??
                  (isNegative ? AppTheme.error : AppTheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentHistoryTile(
    BuildContext context,
    Map<String, dynamic> payment, {
    required int serialNumber,
  }) {
    final amount = (payment['amount'] as num?)?.toDouble() ?? 0.0;
    final mode = (payment['paymentMode'] ?? 'Cash').toString();
    final ref = (payment['referenceNo'] ?? '').toString().trim();
    final remarks = (payment['remarks'] ?? '').toString().trim();
    final attachmentUrl = (payment['attachmentUrl'] ?? '').toString().trim();
    final attachmentName = (payment['attachmentName'] ?? '').toString().trim();
    final dateLabel = PurchaseUiHelpers.formatPaymentTimestamp(payment);
    final refLabel = mode == 'Cheque' ? 'Cheque No' : 'Txn No';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '#$serialNumber',
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF15803D),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '₹${amount.toStringAsFixed(2)}',
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF15803D),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        mode,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Paid on $dateLabel',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
                if (ref.isNotEmpty)
                  Text(
                    '$refLabel: $ref',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurface,
                    ),
                  ),
                if (remarks.isNotEmpty)
                  Text(
                    'Remarks: $remarks',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (attachmentUrl.isNotEmpty)
            TextButton.icon(
              onPressed: () => showBillAttachmentViewerDialog(
                context,
                url: attachmentUrl,
                title: 'Payment Proof (#$serialNumber)',
                fileName: attachmentName.isNotEmpty ? attachmentName : null,
              ),
              icon: Icon(
                isPdfAttachment(attachmentUrl, fileName: attachmentName)
                    ? Icons.picture_as_pdf_outlined
                    : Icons.image_outlined,
                size: 16,
              ),
              label: const Text('Proof'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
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
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildAuditHistorySection(List<Map<String, dynamic>> auditLogs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'EDIT AUDIT HISTORY (${auditLogs.length})',
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: auditLogs.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final log = auditLogs[idx];
              final editor = (log['editedByName'] ?? 'Staff').toString();
              final role = (log['editedByRole'] ?? '').toString().trim();
              final reason = (log['editReason'] ?? '').toString().trim();
              final createdRaw = (log['createdAt'] ?? '').toString();
              DateTime? dt;
              try {
                dt = DateTime.parse(createdRaw).toLocal();
              } catch (_) {}
              final timeLabel = dt != null
                  ? DateFormat('dd MMM yyyy, hh:mm a').format(dt)
                  : createdRaw;
              final changes = (log['changes'] as List? ?? [])
                  .whereType<Map>()
                  .map((c) => Map<String, dynamic>.from(c))
                  .toList();

              return Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.history_edu_outlined,
                          size: 16,
                          color: AppTheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            role.isNotEmpty ? '$editor ($role)' : editor,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        Text(
                          timeLabel,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (reason.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Reason: $reason',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (changes.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...changes.map((c) {
                        final label = (c['label'] ?? c['field'] ?? 'Field')
                            .toString();
                        final oldV = (c['old_value'] ?? c['oldValue'] ?? '—')
                            .toString();
                        final newV = (c['new_value'] ?? c['newValue'] ?? '—')
                            .toString();
                        return Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('• ', style: TextStyle(fontSize: 12)),
                              Expanded(
                                child: Text(
                                  '$label: $oldV  →  $newV',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppTheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
