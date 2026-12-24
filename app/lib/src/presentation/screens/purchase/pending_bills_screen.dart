import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_payment_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class PendingBillsScreen extends StatefulWidget {
  final Future<PickedPaymentProof?> Function()? proofPicker;

  const PendingBillsScreen({super.key, this.proofPicker});

  @override
  State<PendingBillsScreen> createState() => _PendingBillsScreenState();
}

class _PendingBillsScreenState extends State<PendingBillsScreen> {
  String _selectedSupplier = 'All';

  @override
  void initState() {
    super.initState();
    final bloc = context.read<PurchaseBloc>();
    bloc.add(const FetchSuppliers());
    bloc.add(const FetchPurchases(forceRefresh: true));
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
          'PENDING BILLS',
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: AppTheme.primary,
            letterSpacing: 2.0,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              context.read<PurchaseBloc>().add(
                const FetchPurchases(forceRefresh: true),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: BlocBuilder<PurchaseBloc, PurchaseState>(
        builder: (context, state) {
          final supplierOptions = PurchaseUiHelpers.extractSupplierOptions(
            state.suppliers,
            state.purchases,
          );
          final activeSupplier = supplierOptions.contains(_selectedSupplier)
              ? _selectedSupplier
              : 'All';

          final pending = state.purchases.where((p) {
            if (p is! Map<String, dynamic>) return false;
            final status = (p['status'] ?? '').toString().toLowerCase();
            if (status == 'cancelled' || status == 'draft') return false;

            final paymentStatus =
                (p['paymentStatus'] ?? '').toString().toLowerCase();
            final bool isPaymentPending =
                paymentStatus == 'unpaid' || paymentStatus == 'partial';
            if (!isPaymentPending) return false;

            if (activeSupplier != 'All') {
              final company =
                  PurchaseUiHelpers.resolveSupplierCompanyName(p).toLowerCase();
              final contact =
                  (p['supplierName'] ?? '').toString().trim().toLowerCase();
              if (company != activeSupplier.toLowerCase() &&
                  contact != activeSupplier.toLowerCase()) {
                return false;
              }
            }
            return true;
          }).toList();

          final double totalPending = pending.fold<double>(
            0.0,
            (sum, p) =>
                sum +
                PurchaseUiHelpers.resolveRemainingAmount(
                  p as Map<String, dynamic>,
                ),
          );

          return Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                color: Colors.white,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('pending_supp_$activeSupplier'),
                  initialValue: activeSupplier,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Filter by Supplier',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppTheme.outlineVariant,
                      ),
                    ),
                  ),
                  items: supplierOptions
                      .map(
                        (s) => DropdownMenuItem<String>(
                          value: s,
                          child: Text(
                            s == 'All' ? 'All Suppliers' : s,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedSupplier = val);
                  },
                ),
              ),
              Expanded(
                child: state.status == PurchaseStatus.loading &&
                        state.purchases.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : pending.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 56,
                                color: Colors.green,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No pending bills',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'All supplier payments are settled.',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              showCheckboxColumn: false,
                              columnSpacing: 14,
                              horizontalMargin: 12,
                              headingRowColor: WidgetStateProperty.all(
                                AppTheme.surfaceContainerLow,
                              ),
                              headingTextStyle: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.onSurfaceVariant,
                                letterSpacing: 0.3,
                              ),
                              dataTextStyle: GoogleFonts.inter(
                                fontSize: 13,
                                color: AppTheme.onSurface,
                              ),
                              columns: const [
                                DataColumn(label: Text('SUPPLIER')),
                                DataColumn(label: Text('INVOICE')),
                                DataColumn(label: Text('DATE')),
                                DataColumn(label: Text('AMOUNT')),
                                DataColumn(label: Text('PAYMENT STATUS')),
                              ],
                              rows: pending.map((p) {
                                final map = p as Map<String, dynamic>;
                                final supplier =
                                    PurchaseUiHelpers.resolveSupplierCompanyName(
                                      map,
                                    );
                                final invoiceNo =
                                    map['purchaseNumber']?.toString() ?? '—';
                                final dt = PurchaseUiHelpers.parsePurchaseDate(
                                  map,
                                );
                                final formattedDate = dt != null
                                    ? DateFormat('dd MMM yyyy').format(dt)
                                    : (map['date']?.toString() ?? '—');
                                final grandTotal =
                                    PurchaseUiHelpers.resolveGrandTotal(map);
                                final paidAmount =
                                    PurchaseUiHelpers.resolvePaidAmount(map);
                                final remaining =
                                    PurchaseUiHelpers.resolveRemainingAmount(map);
                                final paymentStatus =
                                    map['paymentStatus']?.toString() ??
                                    'Unpaid';

                                return DataRow(
                                  onSelectChanged: (_) =>
                                      showPurchaseDetailsDialog(
                                        context,
                                        map,
                                        showPaymentActions: true,
                                        showInitiateReturn: false,
                                        proofPicker: widget.proofPicker,
                                      ),
                                  cells: [
                                    DataCell(
                                      Text(
                                        supplier,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        invoiceNo,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    DataCell(Text(formattedDate)),
                                    DataCell(
                                      paidAmount > 0.009
                                          ? Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '₹${remaining.toStringAsFixed(2)}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                Text(
                                                  'Paid ₹${paidAmount.toStringAsFixed(0)} of ₹${grandTotal.toStringAsFixed(0)}',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 10,
                                                    color: AppTheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            )
                                          : Text(
                                              '₹${remaining.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                    ),
                                    DataCell(
                                      PurchaseUiHelpers.buildPaymentBadge(
                                        paymentStatus,
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: AppTheme.outlineVariant),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Total Pending Amount',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '${pending.length} ${pending.length == 1 ? 'bill' : 'bills'} unpaid / partial',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppTheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '₹${totalPending.toStringAsFixed(2)}',
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFB91C1C),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

