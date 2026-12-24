import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class MonthlyPurchasesScreen extends StatefulWidget {
  const MonthlyPurchasesScreen({super.key});

  @override
  State<MonthlyPurchasesScreen> createState() => _MonthlyPurchasesScreenState();
}

class _MonthlyPurchasesScreenState extends State<MonthlyPurchasesScreen> {
  static const int _minFilterYear = 2026;

  late int _selectedYear;
  late int _selectedMonth;
  String _selectedSupplier = 'All';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedYear = now.year >= _minFilterYear ? now.year : _minFilterYear;
    _selectedMonth = now.month;
    final bloc = context.read<PurchaseBloc>();
    bloc.add(const FetchSuppliers());
    bloc.add(const FetchPurchases(forceRefresh: true));
  }

  List<int> _buildYearOptions(List<dynamic> purchases) {
    final now = DateTime.now();
    int maxYear = now.year >= _minFilterYear ? now.year : _minFilterYear;
    for (final p in purchases) {
      if (p is Map<String, dynamic>) {
        final dt = PurchaseUiHelpers.parsePurchaseDate(p);
        if (dt != null && dt.year > maxYear) {
          maxYear = dt.year;
        }
      }
    }
    final years = <int>[
      for (int y = _minFilterYear; y <= maxYear; y++) y,
    ];
    if (!years.contains(_selectedYear)) {
      years.add(_selectedYear);
      years.sort();
    }
    return years;
  }

  List<int> get _monthOptions => List<int>.generate(12, (i) => i + 1);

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
          'MONTHLY PURCHASES',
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
          final yearOptions = _buildYearOptions(state.purchases);
          final supplierOptions = PurchaseUiHelpers.extractSupplierOptions(
            state.suppliers,
            state.purchases,
          );
          final activeSupplier = supplierOptions.contains(_selectedSupplier)
              ? _selectedSupplier
              : 'All';

          final filtered = state.purchases.where((p) {
            if (p is! Map<String, dynamic>) return false;
            final status = (p['status'] ?? '').toString().toLowerCase();
            if (status == 'cancelled' || status == 'draft') return false;

            final dt = PurchaseUiHelpers.parsePurchaseDate(p);
            if (dt == null ||
                dt.year != _selectedYear ||
                dt.month != _selectedMonth) {
              return false;
            }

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

          final double totalAmount = filtered.fold<double>(
            0.0,
            (sum, p) =>
                sum + (((p as Map<String, dynamic>)['grandTotal'] as num?)?.toDouble() ?? 0.0),
          );

          final monthLabel = DateFormat(
            'MMMM yyyy',
          ).format(DateTime(_selectedYear, _selectedMonth));

          return Column(
            children: [
              _buildFilterBar(
                yearOptions: yearOptions,
                supplierOptions: supplierOptions,
                activeSupplier: activeSupplier,
              ),
              Expanded(
                child: state.status == PurchaseStatus.loading &&
                        state.purchases.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_month_outlined,
                                size: 56,
                                color: AppTheme.outline,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No purchases for $monthLabel',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Try selecting another month or supplier.',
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
                              rows: filtered.map((p) {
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
                                final amount =
                                    (map['grandTotal'] as num?)?.toDouble() ??
                                    0.0;
                                final paymentStatus =
                                    map['paymentStatus']?.toString() ??
                                    'Unpaid';

                                return DataRow(
                                  onSelectChanged: (_) =>
                                      showPurchaseDetailsDialog(context, map),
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
                                      Text(
                                        '₹${amount.toStringAsFixed(2)}',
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
              _buildTotalFooter(
                monthLabel: monthLabel,
                billCount: filtered.length,
                totalAmount: totalAmount,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFilterBar({
    required List<int> yearOptions,
    required List<String> supplierOptions,
    required String activeSupplier,
  }) {
    final yearDropdown = DropdownButtonFormField<int>(
      key: ValueKey('year_$_selectedYear'),
      initialValue: _selectedYear,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Year',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.outlineVariant),
        ),
      ),
      items: yearOptions
          .map(
            (y) => DropdownMenuItem<int>(
              value: y,
              child: Text(
                y.toString(),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) setState(() => _selectedYear = val);
      },
    );

    final monthDropdown = DropdownButtonFormField<int>(
      key: ValueKey('month_${_selectedYear}_$_selectedMonth'),
      initialValue: _selectedMonth,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Month',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.outlineVariant),
        ),
      ),
      items: _monthOptions
          .map(
            (m) => DropdownMenuItem<int>(
              value: m,
              child: Text(
                DateFormat('MMMM').format(DateTime(_selectedYear, m)),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) setState(() => _selectedMonth = val);
      },
    );

    final supplierDropdown = DropdownButtonFormField<String>(
      key: ValueKey('monthly_supp_$activeSupplier'),
      initialValue: activeSupplier,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Supplier',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.outlineVariant),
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
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 600) {
            return Row(
              children: [
                Expanded(flex: 2, child: yearDropdown),
                const SizedBox(width: 10),
                Expanded(flex: 3, child: monthDropdown),
                const SizedBox(width: 10),
                Expanded(flex: 4, child: supplierDropdown),
              ],
            );
          }
          return Column(
            children: [
              Row(
                children: [
                  Expanded(flex: 2, child: yearDropdown),
                  const SizedBox(width: 10),
                  Expanded(flex: 3, child: monthDropdown),
                ],
              ),
              const SizedBox(height: 10),
              supplierDropdown,
            ],
          );
        },
      ),
    );
  }

  Widget _buildTotalFooter({
    required String monthLabel,
    required int billCount,
    required double totalAmount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.outlineVariant)),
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
                  'Total Purchased ($monthLabel)',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '$billCount ${billCount == 1 ? 'bill' : 'bills'}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppTheme.outline,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '₹${totalAmount.toStringAsFixed(2)}',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

