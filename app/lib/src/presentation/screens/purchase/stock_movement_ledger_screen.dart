import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/stock_movement_detail_dialog.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class StockMovementLedgerScreen extends StatefulWidget {
  const StockMovementLedgerScreen({super.key});

  /// Groups individual SKU ledger movements sharing the same transaction reference
  /// (Purchase, Purchase Return, Sale, Transfer Out/In, etc.) while preserving
  /// chronological appearance order and all per-variant/SKU records inside each group.
  static List<List<Map<String, dynamic>>> groupMovementsByReference(
    List<dynamic> rawMovements,
  ) {
    final List<List<Map<String, dynamic>>> groups = [];
    final Map<String, int> keyToIndex = {};

    for (var i = 0; i < rawMovements.length; i++) {
      final raw = rawMovements[i];
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);

      final refType = (m['reference_type'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final movementType = (m['movement_type'] ?? '').toString().trim();
      final movementTypeLower = movementType.toLowerCase();
      final refId = (m['reference_id'] ?? '').toString().trim();
      final refNumber = (m['reference_number'] ?? '').toString().trim();
      final entryId = (m['id'] ?? '').toString().trim();

      final hasDocRef = refId.isNotEmpty || refNumber.isNotEmpty;
      final isGroupableRefType =
          refType == 'purchase' ||
          refType == 'purchase_edit' ||
          refType == 'purchase_return' ||
          refType == 'sale' ||
          refType == 'sales' ||
          refType == 'stock_transfer' ||
          (refType.isEmpty &&
              hasDocRef &&
              (movementTypeLower == 'purchase' ||
                  movementTypeLower == 'purchase edit' ||
                  movementTypeLower == 'purchase return' ||
                  movementTypeLower == 'sales' ||
                  movementTypeLower.startsWith('transfer')));

      String key;
      if (hasDocRef && isGroupableRefType) {
        final effectiveType = refType.isNotEmpty ? refType : movementTypeLower;
        final transferDir =
            (refType == 'stock_transfer' ||
                movementTypeLower.startsWith('transfer'))
            ? movementTypeLower
            : '';
        final refKey = refId.isNotEmpty ? refId : refNumber;
        final editBucket = effectiveType == 'purchase_edit'
            ? (m['created_at'] ?? '').toString().trim().split('.').first
            : '';
        final bucketSuffix = editBucket.length >= 16
            ? editBucket.substring(0, 16)
            : editBucket;
        key = '$effectiveType::$transferDir::$refKey::$bucketSuffix';
      } else {
        key = 'single::${entryId.isNotEmpty ? entryId : i}';
      }

      final existingIdx = keyToIndex[key];
      if (existingIdx != null) {
        groups[existingIdx].add(m);
      } else {
        keyToIndex[key] = groups.length;
        groups.add([m]);
      }
    }

    return groups;
  }

  @override
  State<StockMovementLedgerScreen> createState() =>
      _StockMovementLedgerScreenState();
}

class _StockMovementLedgerScreenState extends State<StockMovementLedgerScreen> {
  static const int _pageSize = 15;
  static const Color _headerBlue = Color.fromARGB(255, 198, 218, 242);

  String _selectedType = 'All';
  String _selectedItem = 'All Items';
  String _datePreset = 'All Dates';
  DateTimeRange? _customDateRange;
  String? _openDropdownId;
  int _currentPage = 1;
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey _filterRowKey = GlobalKey();
  final GlobalKey _itemFieldKey = GlobalKey();
  final GlobalKey _typeFieldKey = GlobalKey();
  final GlobalKey _dateFieldKey = GlobalKey();

  final List<String> _movementTypes = const [
    'All',
    'Purchase',
    'Purchase Edit',
    'Manual Stock In',
    'Manual Stock Out',
    'Sales',
    'Purchase Return',
    'Opening Stock',
    'Stock Correction',
    'Transfer In',
    'Transfer Out',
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
    _fetchMovements();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _fetchMovements() {
    context.read<PurchaseBloc>().add(
      FetchStockMovementsEvent(
        movementType: _selectedType == 'All' ? null : _selectedType,
        forceRefresh: true,
      ),
    );
  }

  bool get _hasActiveFilters {
    return _selectedType != 'All' ||
        _selectedItem != 'All Items' ||
        _datePreset != 'All Dates' ||
        _searchController.text.trim().isNotEmpty;
  }

  Future<void> _pickBoundaryDate({required bool isStart}) async {
    final current = isStart
        ? (_customDateRange?.start ?? DateTime.now())
        : (_customDateRange?.end ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;

    setState(() {
      final existingStart = _customDateRange?.start ?? picked;
      final existingEnd = _customDateRange?.end ?? picked;
      if (isStart) {
        final adjustedEnd = picked.isAfter(existingEnd) ? picked : existingEnd;
        _customDateRange = DateTimeRange(start: picked, end: adjustedEnd);
      } else {
        final adjustedStart = picked.isBefore(existingStart)
            ? picked
            : existingStart;
        _customDateRange = DateTimeRange(start: adjustedStart, end: picked);
      }
      _datePreset = 'Custom Range';
      _currentPage = 1;
    });
  }

  void _resetAllFilters() {
    final typeChanged = _selectedType != 'All';
    setState(() {
      _searchController.clear();
      _selectedItem = 'All Items';
      _selectedType = 'All';
      _datePreset = 'All Dates';
      _customDateRange = null;
      _currentPage = 1;
    });
    if (typeChanged) _fetchMovements();
  }

  List<String> _extractItemOptions(List<dynamic> rawMovements) {
    final names = <String>{};
    for (final raw in rawMovements) {
      if (raw is Map) {
        final name = (raw['item_name'] ?? '').toString().trim();
        if (name.isNotEmpty) names.add(name);
      }
    }
    final sorted = names.toList()..sort();
    return ['All Items', ...sorted];
  }

  bool _matchesDateFilter(Map<String, dynamic> movement) {
    if (_datePreset == 'All Dates') return true;
    final rawDate = movement['created_at']?.toString() ?? '';
    DateTime? dt;
    try {
      dt = DateTime.parse(rawDate).toLocal();
    } catch (_) {}
    if (dt == null) return true;

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final movementDay = DateTime(dt.year, dt.month, dt.day);

    switch (_datePreset) {
      case 'Today':
        return movementDay == todayStart;
      case 'Last 7 Days':
        final start = todayStart.subtract(const Duration(days: 6));
        return !movementDay.isBefore(start) && !movementDay.isAfter(todayStart);
      case 'Last 30 Days':
        final start = todayStart.subtract(const Duration(days: 29));
        return !movementDay.isBefore(start) && !movementDay.isAfter(todayStart);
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
        return !movementDay.isBefore(start) && !movementDay.isAfter(end);
      default:
        return true;
    }
  }

  List<List<Map<String, dynamic>>> _applyFilters(
    List<List<Map<String, dynamic>>> groups,
  ) {
    final query = _searchController.text.trim().toLowerCase();
    return groups.where((group) {
      if (_selectedItem != 'All Items') {
        final matchesItem = group.any(
          (m) => (m['item_name'] ?? '').toString().trim() == _selectedItem,
        );
        if (!matchesItem) return false;
      }

      if (_datePreset != 'All Dates') {
        if (!group.any(_matchesDateFilter)) return false;
      }

      if (query.isEmpty) return true;
      return group.any((m) {
        final name = m['item_name']?.toString().toLowerCase() ?? '';
        final sku = m['sku']?.toString().toLowerCase() ?? '';
        final size = m['size']?.toString().toLowerCase() ?? '';
        final refNo = m['reference_number']?.toString().toLowerCase() ?? '';
        final remarks = m['remarks']?.toString().toLowerCase() ?? '';
        final type = m['movement_type']?.toString().toLowerCase() ?? '';
        return name.contains(query) ||
            sku.contains(query) ||
            size.contains(query) ||
            refNo.contains(query) ||
            remarks.contains(query) ||
            type.contains(query);
      });
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _headerBlue,
      body: BlocBuilder<PurchaseBloc, PurchaseState>(
        builder: (context, state) {
          final itemOptions = _extractItemOptions(state.stockMovements);
          final allGroups = StockMovementLedgerScreen.groupMovementsByReference(
            state.stockMovements,
          );
          final filteredGroups = _applyFilters(allGroups);

          final totalIn = filteredGroups.fold<int>(
            0,
            (sum, group) =>
                sum +
                group.fold<int>(
                  0,
                  (gSum, m) =>
                      gSum + ((m['quantity_in'] as num?)?.toInt() ?? 0),
                ),
          );
          final totalOut = filteredGroups.fold<int>(
            0,
            (sum, group) =>
                sum +
                group.fold<int>(
                  0,
                  (gSum, m) =>
                      gSum + ((m['quantity_out'] as num?)?.toInt() ?? 0),
                ),
          );
          final netStock = totalIn - totalOut;

          final totalPages = math.max(
            1,
            (filteredGroups.length / _pageSize).ceil(),
          );
          final safePage = _currentPage.clamp(1, totalPages);
          final startIdx = (safePage - 1) * _pageSize;
          final endIdx = math.min(startIdx + _pageSize, filteredGroups.length);
          final pageGroups = filteredGroups.isEmpty
              ? const <List<Map<String, dynamic>>>[]
              : filteredGroups.sublist(startIdx, endIdx);

          return Column(
            children: [
              _buildDarkHeader(context),
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: RefreshIndicator(
                    onRefresh: () async => _fetchMovements(),
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildQuickFilterStrip(itemOptions),
                          const SizedBox(height: 14),
                          _buildKpiSummaryRow(
                            totalIn: totalIn,
                            totalOut: totalOut,
                            netStock: netStock,
                          ),
                          const SizedBox(height: 18),
                          _buildSectionHeader(filteredGroups.length),
                          const SizedBox(height: 10),
                          if (filteredGroups.isEmpty)
                            _buildEmptyState()
                          else ...[
                            _buildMovementRecordsCard(pageGroups),
                            const SizedBox(height: 14),
                            _buildPaginationBar(
                              currentPage: safePage,
                              totalPages: totalPages,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDarkHeader(BuildContext context) {
    return Container(
      color: _headerBlue,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 10, 14),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Color.fromARGB(255, 8, 8, 8),
                ),
                tooltip: 'Back',
                onPressed: () => context.pop(),
              ),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: AppTheme.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Stock Movement Ledger',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color.fromARGB(255, 20, 20, 20),
                    height: 1.15,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: Color.fromARGB(255, 24, 24, 24),
                ),
                tooltip: 'Refresh Ledger',
                onPressed: _fetchMovements,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickFilterStrip(List<String> itemOptions) {
    final effectiveItem = itemOptions.contains(_selectedItem)
        ? _selectedItem
        : 'All Items';
    final dateFmt = DateFormat('dd/MM/yyyy');
    final customStart =
        _customDateRange?.start ??
        DateTime.now().subtract(const Duration(days: 29));
    final customEnd = _customDateRange?.end ?? DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          key: _filterRowKey,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildLabeledDropdown(
                fieldKey: _itemFieldKey,
                label: 'Item',
                valueText: effectiveItem,
                isOpen: _openDropdownId == 'item',
                onTap: () => _openHorizontalDropdown(
                  dropdownId: 'item',
                  fieldKey: _itemFieldKey,
                  title: 'Item',
                  currentValue: effectiveItem,
                  options: itemOptions,
                  labelBuilder: (val) => val,
                  iconBuilder: (val) => val == 'All Items'
                      ? Icons.apps_rounded
                      : Icons.inventory_2_outlined,
                  iconColorBuilder: (_) => AppTheme.categoryBadgeText,
                  onSelected: (val) {
                    if (val == _selectedItem) return;
                    setState(() {
                      _selectedItem = val;
                      _currentPage = 1;
                    });
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildLabeledDropdown(
                fieldKey: _typeFieldKey,
                label: 'Movement Type',
                valueText: _selectedType == 'All' ? 'All Types' : _selectedType,
                isOpen: _openDropdownId == 'type',
                onTap: () => _openHorizontalDropdown(
                  dropdownId: 'type',
                  fieldKey: _typeFieldKey,
                  title: 'Movement Type',
                  currentValue: _selectedType,
                  options: _movementTypes,
                  labelBuilder: (val) => val == 'All' ? 'All Types' : val,
                  iconBuilder: (val) =>
                      val == 'All' ? Icons.apps_rounded : _typeIcon(val),
                  iconColorBuilder: (val) =>
                      val == 'All' ? AppTheme.primary : _typeIconColor(val),
                  onSelected: (val) {
                    if (val == _selectedType) return;
                    setState(() {
                      _selectedType = val;
                      _currentPage = 1;
                    });
                    _fetchMovements();
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildLabeledDropdown(
                fieldKey: _dateFieldKey,
                label: 'Date Range',
                valueText: _datePreset,
                isOpen: _openDropdownId == 'date',
                onTap: () => _openHorizontalDropdown(
                  dropdownId: 'date',
                  fieldKey: _dateFieldKey,
                  title: 'Date Range',
                  currentValue: _datePreset,
                  options: _datePresets,
                  labelBuilder: (val) => val,
                  iconBuilder: (val) => val == 'Custom Range'
                      ? Icons.date_range_rounded
                      : Icons.calendar_today_outlined,
                  iconColorBuilder: (_) => AppTheme.categoryBadgeText,
                  onSelected: (val) {
                    setState(() {
                      _datePreset = val;
                      if (val == 'Custom Range') {
                        _customDateRange ??= DateTimeRange(
                          start: DateTime.now().subtract(
                            const Duration(days: 29),
                          ),
                          end: DateTime.now(),
                        );
                      } else {
                        _customDateRange = null;
                      }
                      _currentPage = 1;
                    });
                  },
                ),
              ),
            ),
          ],
        ),
        if (_datePreset == 'Custom Range') ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _DateFieldBox(
                  label: 'From',
                  value: dateFmt.format(customStart),
                  onTap: () => _pickBoundaryDate(isStart: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DateFieldBox(
                  label: 'To',
                  value: dateFmt.format(customEnd),
                  onTap: () => _pickBoundaryDate(isStart: false),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() => _currentPage = 1),
                decoration: InputDecoration(
                  hintText: 'Search item, invoice no, SKU, or remarks...',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppTheme.onSurfaceVariant,
                  ),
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
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppTheme.outlineVariant,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppTheme.outlineVariant,
                    ),
                  ),
                ),
              ),
            ),
            if (_hasActiveFilters) ...[
              const SizedBox(width: 8),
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
      ],
    );
  }

  Future<void> _openHorizontalDropdown({
    required String dropdownId,
    required GlobalKey fieldKey,
    required String title,
    required String currentValue,
    required List<String> options,
    required String Function(String) labelBuilder,
    required IconData Function(String) iconBuilder,
    required Color Function(String) iconColorBuilder,
    required ValueChanged<String> onSelected,
  }) async {
    final fieldCtx = fieldKey.currentContext;
    if (fieldCtx == null) return;
    final fieldBox = fieldCtx.findRenderObject() as RenderBox?;
    if (fieldBox == null || !fieldBox.hasSize) return;

    final screenSize = MediaQuery.of(context).size;
    final fieldOrigin = fieldBox.localToGlobal(Offset.zero);
    final stripBox =
        _filterRowKey.currentContext?.findRenderObject() as RenderBox?;
    final stripLeft = stripBox != null
        ? stripBox.localToGlobal(Offset.zero).dx
        : 16.0;
    final stripWidth = stripBox != null
        ? stripBox.size.width
        : (screenSize.width - 32.0);
    final panelWidth = math.min(stripWidth, 640.0);
    final desiredLeft = fieldOrigin.dx;
    final maxLeft = math.max(stripLeft, stripLeft + stripWidth - panelWidth);
    final panelLeft = desiredLeft.clamp(stripLeft, maxLeft);
    final panelTop = math.min(
      fieldOrigin.dy + fieldBox.size.height + 6,
      screenSize.height - 240,
    );

    setState(() => _openDropdownId = dropdownId);

    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close $title options',
      barrierColor: Colors.black.withValues(alpha: 0.12),
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (dialogCtx, animation, secondaryAnimation) {
        return Stack(
          children: [
            Positioned(
              left: panelLeft,
              top: panelTop,
              width: panelWidth,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.outlineVariant),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: screenSize.height * 0.42,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: options.map((option) {
                              final selected = option == currentValue;
                              return InkWell(
                                onTap: () =>
                                    Navigator.of(dialogCtx).pop(option),
                                borderRadius: BorderRadius.circular(24),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 36,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppTheme.primary
                                        : AppTheme.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: selected
                                          ? AppTheme.primary
                                          : AppTheme.outlineVariant,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        iconBuilder(option),
                                        size: 15,
                                        color: selected
                                            ? Colors.white
                                            : iconColorBuilder(option),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        labelBuilder(option),
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: selected
                                              ? Colors.white
                                              : AppTheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );

    if (!mounted) return;
    setState(() => _openDropdownId = null);
    if (picked != null) {
      onSelected(picked);
    }
  }

  Widget _buildLabeledDropdown({
    required GlobalKey fieldKey,
    required String label,
    required String valueText,
    required bool isOpen,
    required VoidCallback onTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
        ),
        InkWell(
          key: fieldKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isOpen ? AppTheme.primary : AppTheme.outlineVariant,
                width: isOpen ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    valueText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  isOpen
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKpiSummaryRow({
    required int totalIn,
    required int totalOut,
    required int netStock,
  }) {
    final numberFmt = NumberFormat('#,##0');
    return Row(
      children: [
        Expanded(
          child: _LedgerKpiCard(
            title: 'Total In',
            value: numberFmt.format(totalIn),
            unitLabel: 'Units',
            icon: Icons.inventory_2_outlined,
            backgroundColor: const Color(0xFFECFDF5),
            borderColor: const Color(0xFFBBF7D0),
            iconColor: AppTheme.categoryBadgeText,
            valueColor: const Color(0xFF15803D),
            unitColor: const Color(0xFF15803D),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LedgerKpiCard(
            title: 'Total Out',
            value: numberFmt.format(totalOut),
            unitLabel: 'Units',
            icon: Icons.outbox_rounded,
            backgroundColor: const Color(0xFFFFF5F5),
            borderColor: const Color(0xFFFEE2E2),
            iconColor: AppTheme.error,
            valueColor: AppTheme.error,
            unitColor: AppTheme.error,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LedgerKpiCard(
            title: 'Current Stock',
            value: numberFmt.format(netStock),
            unitLabel: 'Units',
            icon: Icons.trending_up_rounded,
            backgroundColor: const Color(0xFFE8F4FD),
            borderColor: const Color(0xFFBFDBFE),
            iconColor: AppTheme.categoryBadgeText,
            valueColor: AppTheme.primary,
            unitColor: AppTheme.categoryBadgeText,
          ),
        ),
      ],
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
          'Movement Records',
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
            Icons.receipt_long_outlined,
            size: 54,
            color: AppTheme.outline,
          ),
          const SizedBox(height: 14),
          Text(
            'No stock movement records found',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Stock modifications from purchases, manual entries, sales, and returns will appear here.',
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

  Widget _buildMovementRecordsCard(List<List<Map<String, dynamic>>> groups) {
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
                  child: Text('Type & Product', style: _tableHeaderStyle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Qty',
                    textAlign: TextAlign.right,
                    style: _tableHeaderStyle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Balance',
                    textAlign: TextAlign.right,
                    style: _tableHeaderStyle,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < groups.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppTheme.outlineVariant),
            _buildMovementRecordRow(groups[i]),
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

  Widget _buildMovementRecordRow(List<Map<String, dynamic>> group) {
    final m = group.first;
    final isGrouped = group.length > 1;
    final dateStr = m['created_at']?.toString() ?? '';
    DateTime? dt;
    try {
      dt = DateTime.parse(dateStr).toLocal();
    } catch (_) {}

    final formattedDay = dt != null
        ? DateFormat('dd MMM, yyyy').format(dt)
        : dateStr;
    final formattedTime = dt != null ? DateFormat('hh:mm a').format(dt) : '';

    final qtyIn = group.fold<int>(
      0,
      (sum, e) => sum + ((e['quantity_in'] as num?)?.toInt() ?? 0),
    );
    final qtyOut = group.fold<int>(
      0,
      (sum, e) => sum + ((e['quantity_out'] as num?)?.toInt() ?? 0),
    );
    final netDelta = qtyIn - qtyOut;
    final isPositive = netDelta > 0 || (netDelta == 0 && qtyIn > 0);
    final updatedStock = (m['updated_stock'] as num?)?.toInt() ?? 0;

    final type = m['movement_type']?.toString() ?? 'N/A';
    final refNumber = (m['reference_number'] ?? '').toString().trim();

    final distinctNames = group
        .map((e) => (e['item_name'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();
    final productDisplay = !isGrouped
        ? (m['item_name']?.toString() ?? 'Product')
        : (distinctNames.length == 1
              ? distinctNames.first
              : (distinctNames.isEmpty
                    ? '${group.length} Products'
                    : '${distinctNames.first} (+${distinctNames.length - 1} items)'));

    final size = m['size']?.toString() ?? '';
    final sku = m['sku']?.toString() ?? '';
    final variantDisplay = isGrouped
        ? '${group.length} variants'
        : (size.isNotEmpty ? 'Size: $size' : (sku.isNotEmpty ? sku : ''));

    final qtyDisplay = qtyIn > 0 && qtyOut == 0
        ? '+$qtyIn'
        : (qtyOut > 0 && qtyIn == 0
              ? '-$qtyOut'
              : (netDelta > 0
                    ? '+$netDelta'
                    : (netDelta < 0 ? '$netDelta' : '0')));

    return InkWell(
      onTap: () =>
          StockMovementDetailDialog.show(context, m, groupedMovements: group),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Date + Reference
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formattedDay,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    if (formattedTime.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        formattedTime,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (refNumber.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        refNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.categoryBadgeText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Type + Product & Variant
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _typeIcon(type),
                          size: 16,
                          color: _typeIconColor(type),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            type,
                            maxLines: 1,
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
                    const SizedBox(height: 5),
                    Text(
                      productDisplay,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    if (variantDisplay.isNotEmpty)
                      Text(
                        variantDisplay,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),

              // Qty Delta
              Expanded(
                flex: 2,
                child: Text(
                  qtyDisplay,
                  textAlign: TextAlign.right,
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: qtyDisplay.startsWith('+')
                        ? const Color(0xFF15803D)
                        : (qtyDisplay.startsWith('-')
                              ? AppTheme.error
                              : (isPositive
                                    ? const Color(0xFF15803D)
                                    : AppTheme.onSurfaceVariant)),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Balance / Updated Stock
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      isGrouped ? 'Multi' : '$updatedStock',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: isGrouped
                            ? AppTheme.onSurfaceVariant
                            : AppTheme.primary,
                      ),
                    ),
                    Text(
                      isGrouped ? '${group.length} SKUs' : 'units',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: AppTheme.outline,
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
  }

  IconData _typeIcon(String type) {
    final t = type.toLowerCase();
    if (t.contains('return')) return Icons.assignment_return_rounded;
    if (t.contains('purchase edit')) return Icons.edit_square;
    if (t.contains('purchase')) return Icons.shopping_cart_rounded;
    if (t.contains('sale')) return Icons.local_offer_rounded;
    if (t.contains('transfer')) return Icons.swap_horizontal_circle_rounded;
    return Icons.edit_square;
  }

  Color _typeIconColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('return')) return AppTheme.secondary;
    if (t.contains('purchase edit')) return AppTheme.salesValueColor;
    if (t.contains('purchase')) return const Color(0xFF16A34A);
    if (t.contains('sale')) return AppTheme.error;
    if (t.contains('transfer')) return const Color(0xFF0F766E);
    return AppTheme.salesValueColor;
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

class _LedgerKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String unitLabel;
  final IconData icon;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color valueColor;
  final Color unitColor;

  const _LedgerKpiCard({
    required this.title,
    required this.value,
    required this.unitLabel,
    required this.icon,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    required this.valueColor,
    required this.unitColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, size: 22, color: iconColor),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            unitLabel,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: unitColor,
            ),
          ),
        ],
      ),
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
