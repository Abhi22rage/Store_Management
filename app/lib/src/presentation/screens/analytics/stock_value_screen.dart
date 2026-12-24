import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/utils/stock_value_utils.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_bloc.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_state.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class StockValueScreen extends StatefulWidget {
  final List<dynamic>? initialInventory;
  final bool? isPrivilegedOverride;

  const StockValueScreen({
    super.key,
    this.initialInventory,
    this.isPrivilegedOverride,
  });

  @override
  State<StockValueScreen> createState() => _StockValueScreenState();
}

class _StockValueScreenState extends State<StockValueScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  final DataRepository _repo = DataRepository();
  final NumberFormat _inrFmt = NumberFormat('#,##,##0', 'en_IN');

  bool _loading = true;
  String? _error;
  List<dynamic> _inventory = const [];
  String? _selectedCategoryFilter;
  String _searchQuery = '';
  bool _hideZeroStock = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.initialInventory != null) {
      _inventory = widget.initialInventory!;
      _loading = false;
    } else {
      _loadInventory();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _checkIsPrivileged(BuildContext context) {
    if (widget.isPrivilegedOverride != null) {
      return widget.isPrivilegedOverride!;
    }
    try {
      final userRole = AuthProvider.of(context).currentUser?.role;
      if (userRole != null) {
        final lower = userRole.toLowerCase();
        if (lower == 'owner' || lower == 'manager') return true;
      }
    } catch (_) {}
    try {
      final s = context.read<AnalyticsBloc>().state;
      if (s is AnalyticsLoaded) return s.dashboard.isPrivileged;
    } catch (_) {}
    return false;
  }

  Future<void> _loadInventory({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final branch = BranchService().currentBranch;
      final items = await _repo.getInventory(
        branch: branch.isNotEmpty ? branch : null,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _inventory = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load stock valuation: $e';
        _loading = false;
      });
    }
  }

  String _fmtInr(double value) => '₹${_inrFmt.format(value.round())}';

  @override
  Widget build(BuildContext context) {
    final isPrivileged = _checkIsPrivileged(context);
    if (!isPrivileged) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          elevation: 0,
          title: Text(
            'Stock Value Breakdown',
            style: GoogleFonts.rubik(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Stock cost valuation is only visible to Owners and Managers.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    final breakdown = StockValueUtils.compute(
      _inventory,
      categoryFilter: _selectedCategoryFilter,
    );

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        title: Text(
          'Stock Value',
          style: GoogleFonts.rubik(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
        actions: [
          if (widget.initialInventory == null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
              tooltip: 'Refresh Stock Value',
              onPressed: () => _loadInventory(forceRefresh: true),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(color: AppTheme.error),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () => _loadInventory(forceRefresh: true),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: _buildSummaryCard(breakdown),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildTabBar(),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildCategoriesTab(breakdown),
                          _buildItemsVariantsTab(breakdown),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildSummaryCard(StockValueBreakdown breakdown) {
    final activeBranch = widget.initialInventory != null
        ? ''
        : BranchService().currentBranch;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'TOTAL STOCK VALUE (COST)',
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white.withValues(alpha: 0.72),
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              if (activeBranch.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    activeBranch,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _fmtInr(breakdown.totalCostValue),
            style: GoogleFonts.manrope(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _summaryChip(
                Icons.inventory_2_outlined,
                '${breakdown.totalUnits} units in stock',
              ),
              _summaryChip(
                Icons.sell_outlined,
                'Retail value: ${_fmtInr(breakdown.totalRetailValue)}',
              ),
              _summaryChip(
                Icons.category_outlined,
                '${breakdown.categories.length} categories',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.secondary),
        const SizedBox(width: 5),
        Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ],
    );
  }

  Widget _buildTabBar() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: TabBar(
        controller: _tabController,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        indicator: BoxDecoration(
          color: AppTheme.primary,
          borderRadius: BorderRadius.circular(10),
        ),
        labelColor: Colors.white,
        unselectedLabelColor: AppTheme.onSurfaceVariant,
        labelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        tabs: const [
          Tab(text: 'Categories', height: 38),
          Tab(text: 'Items × Variants', height: 38),
        ],
      ),
    );
  }

  Widget _buildCategoriesTab(StockValueBreakdown breakdown) {
    final cats = breakdown.categories;
    if (cats.isEmpty) {
      return Center(
        child: Text(
          'No inventory items found',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadInventory(forceRefresh: true),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final cat = cats[index];
          final fraction = (cat.sharePct / 100.0).clamp(0.02, 1.0);
          return Material(
            color: AppTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                setState(() => _selectedCategoryFilter = cat.categoryName);
                _tabController.animateTo(1);
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppTheme.secondary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            '#${index + 1}',
                            style: GoogleFonts.manrope(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.categoryName,
                                style: GoogleFonts.rubik(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                              Text(
                                '${cat.itemCount} items • ${cat.totalUnits} units',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _fmtInr(cat.costValue),
                              style: GoogleFonts.manrope(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primary,
                              ),
                            ),
                            Text(
                              'Retail ${_fmtInr(cat.retailValue)} • ${cat.sharePct.toStringAsFixed(1)}%',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppTheme.outline,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceContainerLow,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          index == 0
                              ? AppTheme.secondary
                              : AppTheme.salesValueColor,
                        ),
                      ),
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

  Widget _buildItemsVariantsTab(StockValueBreakdown breakdown) {
    final query = _searchQuery.trim().toLowerCase();
    final filteredItems = breakdown.items.where((item) {
      if (_hideZeroStock && item.totalUnits <= 0) return false;
      if (query.isEmpty) return true;
      if (item.itemName.toLowerCase().contains(query)) return true;
      if (item.categoryName.toLowerCase().contains(query)) return true;
      return item.variants.any(
        (v) =>
            v.variantName.toLowerCase().contains(query) ||
            v.sizes.any((s) => s.size.toLowerCase().contains(query)),
      );
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: 'Search item, variant or size...',
                    hintStyle: GoogleFonts.inter(
                      fontSize: 13,
                      color: AppTheme.outline,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: AppTheme.outline,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLowest,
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
              const SizedBox(width: 8),
              FilterChip(
                label: Text(
                  'In Stock',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _hideZeroStock ? Colors.white : AppTheme.primary,
                  ),
                ),
                selected: _hideZeroStock,
                selectedColor: AppTheme.primary,
                backgroundColor: AppTheme.surfaceContainerLow,
                checkmarkColor: Colors.white,
                side: BorderSide.none,
                onSelected: (v) => setState(() => _hideZeroStock = v),
              ),
            ],
          ),
        ),
        if (_selectedCategoryFilter != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                InputChip(
                  label: Text(
                    'Category: $_selectedCategoryFilter',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  deleteIcon: const Icon(Icons.close_rounded, size: 16),
                  onDeleted: () =>
                      setState(() => _selectedCategoryFilter = null),
                  backgroundColor: AppTheme.secondaryContainer,
                  side: BorderSide.none,
                ),
              ],
            ),
          ),
        Expanded(
          child: filteredItems.isEmpty
              ? Center(
                  child: Text(
                    'No matching items found',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _loadInventory(forceRefresh: true),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: filteredItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) =>
                        _buildItemCard(filteredItems[index]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildItemCard(ItemStockValue item) {
    final visibleVariants = _hideZeroStock
        ? item.variants.where((v) => v.totalUnits > 0).toList()
        : item.variants;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: item.itemId.isNotEmpty
                ? () => context.push('/analytics/item/${item.itemId}')
                : null,
            borderRadius: BorderRadius.circular(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.itemName,
                        style: GoogleFonts.rubik(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.categoryBadgeBackground,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppTheme.categoryBadgeBorder,
                              ),
                            ),
                            child: Text(
                              item.categoryName,
                              style: GoogleFonts.inter(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.categoryBadgeText,
                              ),
                            ),
                          ),
                          Text(
                            '${item.totalUnits} units',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _fmtInr(item.costValue),
                      style: GoogleFonts.manrope(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primary,
                      ),
                    ),
                    Text(
                      'Retail ${_fmtInr(item.retailValue)}',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppTheme.outlineVariant),
          const SizedBox(height: 10),
          ...visibleVariants.map((variant) => _buildVariantRow(variant)),
        ],
      ),
    );
  }

  Widget _buildVariantRow(VariantStockValue variant) {
    final visibleSizes = _hideZeroStock
        ? variant.sizes.where((s) => s.units > 0).toList()
        : variant.sizes;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  variant.variantName,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              Text(
                '${variant.totalUnits} pcs',
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _fmtInr(variant.costValue),
                    style: GoogleFonts.manrope(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  Text(
                    'Retail ${_fmtInr(variant.retailValue)}',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (visibleSizes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: visibleSizes.map((sz) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: sz.units > 0
                          ? AppTheme.outlineVariant
                          : AppTheme.error.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    'Size ${sz.size}: ${sz.units} pcs • ${_fmtInr(sz.costValue)}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: sz.units > 0
                          ? AppTheme.primary
                          : AppTheme.onSurfaceVariant,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
