import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/ledger_header_bar.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class PurchaseHistoryScreen extends StatefulWidget {
  const PurchaseHistoryScreen({super.key});

  @override
  State<PurchaseHistoryScreen> createState() => _PurchaseHistoryScreenState();
}

class _PurchaseHistoryScreenState extends State<PurchaseHistoryScreen> {
  static const int _pageSize = 15;

  String _selectedStatus = 'All';
  String _selectedPaymentStatus = 'All';
  String _selectedSupplier = 'All';
  String _datePreset = 'All Dates';
  DateTimeRange? _customDateRange;
  int _dateFilterRevision = 0;
  int _currentPage = 1;
  final TextEditingController _searchController = TextEditingController();

  final List<String> _statuses = const [
    'All',
    'Confirmed',
    'Draft',
    'Received',
  ];
  final List<String> _paymentStatuses = const [
    'All',
    'Paid',
    'Unpaid',
    'Partial',
  ];
  final List<String> _datePresets = const [
    'All Dates',
    'Today',
    'Last 7 Days',
    'Last 30 Days',
    'Custom Range',
  ];

  @override
  void initState() {
    super.initState();
    context.read<PurchaseBloc>().add(const FetchSuppliers());
    _fetchPurchases();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _fetchPurchases() {
    context.read<PurchaseBloc>().add(
      const FetchPurchases(forceRefresh: true),
    );
  }

  bool get _hasActiveFilters {
    return _selectedStatus != 'All' ||
        _selectedPaymentStatus != 'All' ||
        _selectedSupplier != 'All' ||
        _datePreset != 'All Dates' ||
        _searchController.text.trim().isNotEmpty;
  }

  void _resetAllFilters() {
    setState(() {
      _searchController.clear();
      _selectedSupplier = 'All';
      _datePreset = 'All Dates';
      _customDateRange = null;
      _selectedStatus = 'All';
      _selectedPaymentStatus = 'All';
      _currentPage = 1;
    });
  }

  bool _matchesDateFilter(Map<String, dynamic> map) {
    if (_datePreset == 'All Dates') return true;
    final dt = PurchaseUiHelpers.parsePurchaseDate(map);
    if (dt == null) return false;

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final purchaseDay = DateTime(dt.year, dt.month, dt.day);

    switch (_datePreset) {
      case 'Today':
        return purchaseDay == todayStart;
      case 'Last 7 Days':
        final start = todayStart.subtract(const Duration(days: 6));
        return !purchaseDay.isBefore(start) && !purchaseDay.isAfter(todayStart);
      case 'Last 30 Days':
        final start = todayStart.subtract(const Duration(days: 29));
        return !purchaseDay.isBefore(start) && !purchaseDay.isAfter(todayStart);
      case 'Custom Range':
        if (_customDateRange == null) return true;
        final start = DateTime(
          _customDateRange!.start.year,
          _customDateRange!.start.month,
          _customDateRange!.start.day,
        );
        final end = DateTime(
          _customDateRange!.end.year,
          _customDateRange!.end.month,
          _customDateRange!.end.day,
        );
        return !purchaseDay.isBefore(start) && !purchaseDay.isAfter(end);
      default:
        return true;
    }
  }

  List<Map<String, dynamic>> _applyFilters(List<dynamic> rawPurchases) {
    final query = _searchController.text.trim().toLowerCase();
    return rawPurchases
        .whereType<Map>()
        .map((p) => Map<String, dynamic>.from(p))
        .where((map) {
          final inv = map['purchaseNumber']?.toString().toLowerCase() ?? '';
          final supp = map['supplierName']?.toString().toLowerCase() ?? '';
          final suppBizLower =
              PurchaseUiHelpers.resolveSupplierCompanyName(map).toLowerCase();
          final payStatus =
              map['paymentStatus']?.toString().toLowerCase() ?? '';
          final rawOrderStatus = map['status']?.toString().trim() ?? '';
          final orderStatus =
              (rawOrderStatus.isNotEmpty ? rawOrderStatus : 'Confirmed')
                  .toLowerCase();

          if (_selectedStatus != 'All' &&
              orderStatus != _selectedStatus.toLowerCase()) {
            return false;
          }

          if (_selectedSupplier != 'All' &&
              suppBizLower != _selectedSupplier.toLowerCase() &&
              supp != _selectedSupplier.toLowerCase()) {
            return false;
          }

          if (_datePreset != 'All Dates' && !_matchesDateFilter(map)) {
            return false;
          }

          if (_selectedPaymentStatus != 'All' &&
              payStatus != _selectedPaymentStatus.toLowerCase()) {
            return false;
          }

          if (query.isEmpty) return true;
          return inv.contains(query) ||
              supp.contains(query) ||
              suppBizLower.contains(query);
        })
        .toList();
  }

  Future<void> _showCustomDateRangePopup() async {
    final now = DateTime.now();
    DateTime tempStart = _customDateRange?.start ??
        now.subtract(const Duration(days: 29));
    DateTime tempEnd = _customDateRange?.end ?? now;
    final dateFmt = DateFormat('dd/MM/yyyy');

    final picked = await showDialog<DateTimeRange>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> pickDate({required bool isStart}) async {
              final current = isStart ? tempStart : tempEnd;
              final chosen = await showDatePicker(
                context: ctx,
                initialDate: current,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (chosen == null) return;
              setDialogState(() {
                if (isStart) {
                  tempStart = chosen;
                  if (tempStart.isAfter(tempEnd)) tempEnd = tempStart;
                } else {
                  tempEnd = chosen;
                  if (tempEnd.isBefore(tempStart)) tempStart = tempEnd;
                }
              });
            }

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 400),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.outlineVariant),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F4FD),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.date_range_rounded,
                            size: 18,
                            color: AppTheme.categoryBadgeText,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Custom Range',
                            style: GoogleFonts.outfit(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Select start and end dates to filter purchase history.',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _DateFieldBox(
                            label: 'From',
                            value: dateFmt.format(tempStart),
                            onTap: () => pickDate(isStart: true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DateFieldBox(
                            label: 'To',
                            value: dateFmt.format(tempEnd),
                            onTap: () => pickDate(isStart: false),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(
                            DateTimeRange(start: tempStart, end: tempEnd),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(96, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'Apply',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (picked != null) {
      setState(() {
        _customDateRange = picked;
        _datePreset = 'Custom Range';
        _dateFilterRevision++;
        _currentPage = 1;
      });
    } else {
      setState(() => _dateFilterRevision++);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLedgerHeaderColor,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/purchase/new'),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.onPrimary,
        icon: const Icon(Icons.add),
        label: Text(
          'New Purchase',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          LedgerHeaderBar(
            title: 'Purchase History',
            icon: Icons.history_rounded,
            actions: [
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: kLedgerHeaderActionColor,
                ),
                tooltip: 'Refresh',
                onPressed: _fetchPurchases,
              ),
            ],
          ),
          LedgerRoundedBody(
            child: BlocBuilder<PurchaseBloc, PurchaseState>(
              builder: (context, state) {
                final filteredPurchases = _applyFilters(state.purchases);

                final totalPages = math.max(
                  1,
                  (filteredPurchases.length / _pageSize).ceil(),
                );
                final safePage = _currentPage.clamp(1, totalPages);
                final startIdx = (safePage - 1) * _pageSize;
                final endIdx = math.min(
                  startIdx + _pageSize,
                  filteredPurchases.length,
                );
                final pagePurchases = filteredPurchases.isEmpty
                    ? const <Map<String, dynamic>>[]
                    : filteredPurchases.sublist(startIdx, endIdx);

                return RefreshIndicator(
                  onRefresh: () async => _fetchPurchases(),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildFilterStrip(state),
                        const SizedBox(height: 18),
                        _buildSectionHeader(filteredPurchases.length),
                        const SizedBox(height: 10),
                        if (state.status == PurchaseStatus.loading &&
                            filteredPurchases.isEmpty)
                          _buildLoadingState()
                        else if (filteredPurchases.isEmpty)
                          _buildEmptyState()
                        else ...[
                          _buildPurchaseRecordsCard(pagePurchases),
                          const SizedBox(height: 14),
                          _buildPaginationBar(
                            currentPage: safePage,
                            totalPages: totalPages,
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _filterInputDecoration({
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppTheme.onSurfaceVariant,
      ),
      hintText: hintText,
      hintStyle: GoogleFonts.inter(
        fontSize: 12.5,
        color: AppTheme.onSurfaceVariant,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.4),
      ),
    );
  }

  Widget _buildFilterStrip(PurchaseState state) {
    final supplierOptions = PurchaseUiHelpers.extractSupplierOptions(
      state.suppliers,
      state.purchases,
    );
    final activeSupplier =
        supplierOptions.contains(_selectedSupplier) ? _selectedSupplier : 'All';

    final searchField = TextField(
      controller: _searchController,
      onChanged: (_) => setState(() => _currentPage = 1),
      decoration: _filterInputDecoration(
        hintText: 'Search by Invoice No or Supplier...',
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded, size: 17),
                tooltip: 'Clear Search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _currentPage = 1);
                },
              )
            : null,
      ),
    );

    final supplierField = DropdownButtonFormField<String>(
      key: ValueKey('supp_filter_$activeSupplier'),
      initialValue: activeSupplier,
      isExpanded: true,
      decoration: _filterInputDecoration(labelText: 'Search by Supplier'),
      style: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.primary,
      ),
      items: supplierOptions
          .map(
            (s) => DropdownMenuItem(
              value: s,
              child: Text(
                s == 'All' ? 'All Suppliers' : s,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) {
          setState(() {
            _selectedSupplier = val;
            _currentPage = 1;
          });
        }
      },
    );

    final dateField = DropdownButtonFormField<String>(
      key: ValueKey('date_filter_${_datePreset}_$_dateFilterRevision'),
      initialValue: _datePreset,
      isExpanded: true,
      decoration: _filterInputDecoration(labelText: 'Date Range'),
      style: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.primary,
      ),
      items: _datePresets
          .map(
            (preset) => DropdownMenuItem(
              value: preset,
              child: Text(preset, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val == null) return;
        if (val == 'Custom Range') {
          _showCustomDateRangePopup();
          return;
        }
        setState(() {
          _datePreset = val;
          _customDateRange = null;
          _dateFilterRevision++;
          _currentPage = 1;
        });
      },
    );

    final statusField = DropdownButtonFormField<String>(
      key: ValueKey('status_filter_$_selectedStatus'),
      initialValue: _selectedStatus,
      isExpanded: true,
      decoration: _filterInputDecoration(labelText: 'Status'),
      style: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.primary,
      ),
      items: _statuses
          .map(
            (s) => DropdownMenuItem(
              value: s,
              child: Text(s, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null && val != _selectedStatus) {
          setState(() {
            _selectedStatus = val;
            _currentPage = 1;
          });
        }
      },
    );

    final paymentField = DropdownButtonFormField<String>(
      key: ValueKey('payment_filter_$_selectedPaymentStatus'),
      initialValue: _selectedPaymentStatus,
      isExpanded: true,
      decoration: _filterInputDecoration(labelText: 'Payment'),
      style: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.primary,
      ),
      items: _paymentStatuses
          .map(
            (s) => DropdownMenuItem(
              value: s,
              child: Text(s, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) {
          setState(() {
            _selectedPaymentStatus = val;
            _currentPage = 1;
          });
        }
      },
    );

    final searchRow = Row(
      children: [
        Expanded(child: searchField),
        if (_hasActiveFilters) ...[
          const SizedBox(width: 8),
          TextButton(
            onPressed: _resetAllFilters,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.secondary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
            child: Text(
              'Reset',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );

    final dateFmt = DateFormat('dd/MM/yyyy');
    final customRangeRow =
        (_datePreset == 'Custom Range' && _customDateRange != null)
        ? Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: _showCustomDateRangePopup,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.date_range_rounded,
                        size: 15,
                        color: AppTheme.categoryBadgeText,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${dateFmt.format(_customDateRange!.start)} – ${dateFmt.format(_customDateRange!.end)}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.edit_outlined,
                        size: 14,
                        color: AppTheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => setState(() {
                          _datePreset = 'All Dates';
                          _customDateRange = null;
                          _dateFilterRevision++;
                          _currentPage = 1;
                        }),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(2),
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: supplierField),
                  const SizedBox(width: 8),
                  Expanded(child: dateField),
                ],
              ),
              customRangeRow,
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: statusField),
                  const SizedBox(width: 8),
                  Expanded(child: paymentField),
                ],
              ),
              const SizedBox(height: 10),
              searchRow,
            ],
          );
        }

        if (constraints.maxWidth < 1050) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(flex: 2, child: supplierField),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: dateField),
                  const SizedBox(width: 8),
                  Expanded(child: statusField),
                  const SizedBox(width: 8),
                  Expanded(child: paymentField),
                ],
              ),
              customRangeRow,
              const SizedBox(height: 10),
              searchRow,
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(flex: 2, child: supplierField),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: dateField),
                const SizedBox(width: 8),
                Expanded(child: statusField),
                const SizedBox(width: 8),
                Expanded(child: paymentField),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: searchField),
                if (_hasActiveFilters) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: _resetAllFilters,
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.secondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    child: Text(
                      'Reset',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            customRangeRow,
          ],
        );
      },
    );
  }

  Widget _buildSectionHeader(int recordCount) {
    return Row(
      children: [
        const Icon(
          Icons.format_list_bulleted_rounded,
          size: 20,
          color: AppTheme.primary,
        ),
        const SizedBox(width: 8),
        Text(
          'Purchase Records',
          style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Text(
            '$recordCount ${recordCount == 1 ? 'record' : 'records'}',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.shopping_bag_outlined,
            size: 54,
            color: AppTheme.outline,
          ),
          const SizedBox(height: 14),
          Text(
            'No purchases found',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Try adjusting your filters or record a new purchase.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          if (_hasActiveFilters) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _resetAllFilters,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: const Text('Reset Filters'),
            ),
          ],
        ],
      ),
    );
  }

  TextStyle get _tableHeaderStyle => GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppTheme.primary,
  );

  Widget _buildPurchaseRecordsCard(List<Map<String, dynamic>> purchases) {
    final amountFmt = NumberFormat('#,##0.00');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: AppTheme.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text('Date & Ref', style: _tableHeaderStyle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Text('Supplier', style: _tableHeaderStyle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: _tableHeaderStyle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Status',
                    textAlign: TextAlign.right,
                    style: _tableHeaderStyle,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < purchases.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppTheme.outlineVariant),
            _buildPurchaseRecordRow(purchases[i], amountFmt),
          ],
        ],
      ),
    );
  }

  Widget _buildPurchaseRecordRow(
    Map<String, dynamic> map,
    NumberFormat amountFmt,
  ) {
    final invoiceNo = map['purchaseNumber']?.toString() ?? '—';
    final supplier = PurchaseUiHelpers.resolveSupplierCompanyName(map);
    final dt = PurchaseUiHelpers.parsePurchaseDate(map);
    final dateStr = map['date']?.toString() ?? '';
    final formattedDate =
        dt != null ? DateFormat('dd MMM, yyyy').format(dt) : dateStr;

    final grandTotal = PurchaseUiHelpers.resolveGrandTotal(map);
    final paymentStatus = map['paymentStatus']?.toString() ?? 'Unpaid';
    final orderStatus = map['status']?.toString() ?? 'Confirmed';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => showPurchaseDetailsDialog(context, map),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formattedDate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        invoiceNo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.categoryBadgeText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        size: 16,
                        color: AppTheme.categoryBadgeText,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          supplier,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '₹${amountFmt.format(grandTotal)}',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: PurchaseUiHelpers.buildPaymentBadge(
                          paymentStatus,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: _buildOrderStatusText(orderStatus),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderStatusText(String status) {
    Color fg;
    switch (status.toLowerCase()) {
      case 'confirmed':
      case 'received':
        fg = AppTheme.categoryBadgeText;
        break;
      case 'cancelled':
        fg = AppTheme.error;
        break;
      case 'draft':
      default:
        fg = AppTheme.onSurfaceVariant;
        break;
    }

    return Text(
      status,
      style: GoogleFonts.inter(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: fg,
      ),
    );
  }

  Widget _buildPaginationBar({
    required int currentPage,
    required int totalPages,
  }) {
    final canPrev = currentPage > 1;
    final canNext = currentPage < totalPages;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _PaginationCircleButton(
          icon: Icons.chevron_left_rounded,
          enabled: canPrev,
          onTap: canPrev
              ? () => setState(() => _currentPage = currentPage - 1)
              : null,
        ),
        const SizedBox(width: 16),
        Text(
          '$currentPage of $totalPages',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.primary,
          ),
        ),
        const SizedBox(width: 16),
        _PaginationCircleButton(
          icon: Icons.chevron_right_rounded,
          enabled: canNext,
          onTap: canNext
              ? () => setState(() => _currentPage = currentPage + 1)
              : null,
        ),
      ],
    );
  }
}

class _PaginationCircleButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;

  const _PaginationCircleButton({
    required this.icon,
    required this.enabled,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.outlineVariant),
        ),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? AppTheme.primary : AppTheme.outline,
        ),
      ),
    );
  }
}

class _DateFieldBox extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateFieldBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppTheme.primary,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: AppTheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
