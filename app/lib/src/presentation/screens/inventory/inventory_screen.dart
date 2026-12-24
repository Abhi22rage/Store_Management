import 'dart:convert';
import 'dart:io' as dart_io;
import 'dart:math' as math;
import 'package:skeletonizer/skeletonizer.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/export_service.dart';
import 'package:smart_store/src/core/services/store_profile_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/utils/category_utils.dart';
import 'package:smart_store/src/core/utils/csv_helper.dart';
import 'package:smart_store/src/core/utils/low_stock_utils.dart';
import 'package:smart_store/src/presentation/screens/inventory/widgets/inventory_item_form.dart';
import 'package:smart_store/src/presentation/screens/inventory/widgets/bulk_update_sheet.dart';
import 'package:smart_store/src/presentation/screens/inventory/widgets/bulk_add_sheet.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';

class InventoryScreen extends StatefulWidget {
  final bool showLowStockOnly;
  const InventoryScreen({super.key, this.showLowStockOnly = false});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _allItems = [];
  List<dynamic> _filteredItems = [];
  List<dynamic> _categories = [];
  bool _isLoading = true;
  bool _isSyncingFromRepo = false;
  double _threshold = 10.0;

  // UI State
  bool _isListView = true;
  String _searchQuery = '';
  String _selectedCategory = 'All Collections';
  String _selectedStockStatus = 'All Stock';
  String _selectedSort = 'A to Z';
  late bool _showLowStockOnly;
  bool _lowStockAlertEnabled = true;
  String? _openDropdownId;
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey _filterRowKey = GlobalKey();
  final GlobalKey _categoryFieldKey = GlobalKey();
  final GlobalKey _statusFieldKey = GlobalKey();
  final GlobalKey _sortFieldKey = GlobalKey();

  static const List<String> _stockStatusOptions = [
    'All Stock',
    'In Stock',
    'Low Stock',
    'Out of Stock',
  ];

  static const List<String> _sortOptions = [
    'A to Z',
    'Stock: Low to High',
    'Stock: High to Low',
    'Price: Low to High',
    'Price: High to Low',
  ];

  // Selection State
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  bool get _hasActiveFilters {
    return _searchQuery.trim().isNotEmpty ||
        _selectedCategory != 'All Collections' ||
        _selectedStockStatus != 'All Stock' ||
        _selectedSort != 'A to Z';
  }

  void _resetAllFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedCategory = 'All Collections';
      _selectedStockStatus = 'All Stock';
      _showLowStockOnly = false;
      _selectedSort = 'A to Z';
      _applyFilters();
    });
  }

  List<InventoryDisplayRow> get _displayRows {
    if (_isLoading) {
      return List.generate(
        6,
        (index) => InventoryDisplayRow(
          item: {
            'id': 'skeleton_$index',
            'name': 'Loading Item Name Placeholder',
            'category': 'Category',
            'primeCategory': 'Prime Category',
            'stock': 100,
            'price': 100.0,
            'retailPrice': 200.0,
          },
          variant: null,
        ),
      );
    }

    final List<InventoryDisplayRow> list = [];
    for (var item in _filteredItems) {
      final rawVars = (item['variants'] as List?) ?? [];
      final bool hasVars = item['hasVariants'] == true || rawVars.isNotEmpty;
      final itemThreshold = LowStockUtils.effectiveThreshold(item, _threshold);

      if (hasVars && rawVars.isNotEmpty) {
        final variants = rawVars
            .map(
              (v) => ItemVariant.fromJson(Map<String, dynamic>.from(v as Map)),
            )
            .toList();
        for (var varObj in variants) {
          if (_selectedStockStatus == 'Low Stock' &&
              !LowStockUtils.isVariantLowStock(varObj, itemThreshold)) {
            continue;
          }
          if (_selectedStockStatus == 'Out of Stock' &&
              !varObj.sizes.any((sz) => sz.stock <= 0) &&
              varObj.totalStock > 0) {
            continue;
          }
          if (_selectedStockStatus == 'In Stock' &&
              !varObj.sizes.any((sz) => sz.stock > 0)) {
            continue;
          }
          list.add(InventoryDisplayRow(item: item, variant: varObj));
        }
      } else {
        list.add(InventoryDisplayRow(item: item, variant: null));
      }
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _showLowStockOnly = widget.showLowStockOnly;
    _selectedStockStatus = _showLowStockOnly ? 'Low Stock' : 'All Stock';
    _loadSettings();
    _loadData();
    BranchService().addListener(_onBranchChanged);
    DataRepository().addListener(_onDataRepositoryChanged);
  }

  @override
  void didUpdateWidget(covariant InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showLowStockOnly != oldWidget.showLowStockOnly) {
      _showLowStockOnly = widget.showLowStockOnly;
      _selectedStockStatus = _showLowStockOnly ? 'Low Stock' : 'All Stock';
      _applyFilters();
    }
  }

  void _onBranchChanged() {
    if (mounted) {
      _loadData();
    }
  }

  Future<void> _onDataRepositoryChanged() async {
    if (!mounted) return;
    _loadSettings();
    final cachedItems = DataRepository().getCachedInventory(
      BranchService().currentBranch,
    );
    if (cachedItems != null) {
      setState(() {
        _allItems = List<dynamic>.from(cachedItems);
        _applyFilters();
        _isLoading = false;
      });
      return;
    }

    if (!_isSyncingFromRepo) {
      _isSyncingFromRepo = true;
      try {
        await _loadData();
      } finally {
        _isSyncingFromRepo = false;
      }
    }
  }

  @override
  void dispose() {
    DataRepository().removeListener(_onDataRepositoryChanged);
    BranchService().removeListener(_onBranchChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final config = await DataRepository().getEffectiveLowStockConfig();
    if (!mounted) return;
    setState(() {
      _threshold = config.threshold;
      _lowStockAlertEnabled = config.alertEnabled;
      _applyFilters();
    });
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    final currentBranch = BranchService().currentBranch;

    if (forceRefresh) {
      DataRepository().invalidateInventory(currentBranch);
    }

    final cachedItems = DataRepository().getCachedInventory(currentBranch);
    final cachedCats = DataRepository().getCachedCategories();

    if (!forceRefresh && cachedItems != null) {
      _allItems = List<dynamic>.from(cachedItems);
      _categories = cachedCats ?? [];
      _applyFilters();
      _isLoading = false;
    } else {
      setState(() => _isLoading = true);
    }

    try {
      final results = await Future.wait([
        DataRepository().getInventory(
          branch: currentBranch,
          forceRefresh: forceRefresh,
          onBackgroundRefreshed: (fresh) {
            if (!mounted) return;
            setState(() {
              _allItems = List<dynamic>.from(fresh);
              _applyFilters();
              _isLoading = false;
            });
          },
        ),
        DataRepository().getCategories(),
      ]);
      if (!mounted) return;
      setState(() {
        _allItems = List<dynamic>.from(results[0]);
        _categories = results[1];
        _applyFilters();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (_allItems.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to load inventory: $e')));
      }
    }
  }

  void _applyFilters() {
    setState(() {
      final query = _searchQuery.trim().toLowerCase();
      _filteredItems = _allItems.where((item) {
        final rawVars = (item['variants'] as List?) ?? [];
        final bool hasVars = item['hasVariants'] == true || rawVars.isNotEmpty;

        if (_selectedStockStatus == 'Low Stock' || _showLowStockOnly) {
          if (!_lowStockAlertEnabled ||
              !LowStockUtils.isItemLowStock(item, _threshold)) {
            return false;
          }
        } else if (_selectedStockStatus == 'Out of Stock') {
          if (hasVars && rawVars.isNotEmpty) {
            final anyOut = rawVars.any((v) {
              final varObj = ItemVariant.fromJson(
                Map<String, dynamic>.from(v as Map),
              );
              return varObj.sizes.any((sz) => sz.stock <= 0) ||
                  varObj.totalStock <= 0;
            });
            if (!anyOut) return false;
          } else {
            final stock = (item['stock'] as num?)?.toInt() ?? 0;
            if (stock > 0) return false;
          }
        } else if (_selectedStockStatus == 'In Stock') {
          if (hasVars && rawVars.isNotEmpty) {
            final anyIn = rawVars.any((v) {
              final varObj = ItemVariant.fromJson(
                Map<String, dynamic>.from(v as Map),
              );
              return varObj.sizes.any((sz) => sz.stock > 0);
            });
            if (!anyIn) return false;
          } else {
            final stock = (item['stock'] as num?)?.toInt() ?? 0;
            if (stock <= 0) return false;
          }
        }

        final name = (item['name'] ?? '').toString().toLowerCase();
        final category = (item['category'] ?? 'Uncategorized').toString();
        final prime = (item['primeCategory'] ?? 'No Prime').toString();
        final barcode = (item['barcode'] ?? '').toString().toLowerCase();

        bool matchesSearch = query.isEmpty ||
            name.contains(query) ||
            category.toLowerCase().contains(query) ||
            prime.toLowerCase().contains(query) ||
            barcode.contains(query);

        if (!matchesSearch && hasVars && rawVars.isNotEmpty) {
          matchesSearch = rawVars.any((v) {
            final map = v is Map ? v : const {};
            final color = (map['color'] ?? '').toString().toLowerCase();
            final sizes = (map['sizes'] as List?) ?? const [];
            if (color.contains(query)) return true;
            return sizes.any((s) {
              if (s is! Map) return false;
              final sBarcode = (s['barcode'] ?? '').toString().toLowerCase();
              final sSize = (s['size'] ?? '').toString().toLowerCase();
              return sBarcode.contains(query) || sSize.contains(query);
            });
          });
        }

        if (_selectedCategory == 'All Collections') {
          return matchesSearch;
        }

        bool matchesCategory =
            (category == _selectedCategory || prime == _selectedCategory);

        // Recursive check if the item's category is a descendant of _selectedCategory
        if (!matchesCategory) {
          matchesCategory =
              CategoryUtils.isDescendant(
                _selectedCategory,
                category,
                _categories,
              ) ||
              CategoryUtils.isDescendant(_selectedCategory, prime, _categories);
        }

        return matchesSearch && matchesCategory;
      }).toList();

      if (_selectedSort == 'A to Z') {
        _filteredItems.sort((a, b) {
          final nameA = (a['name'] ?? '').toString().toLowerCase();
          final nameB = (b['name'] ?? '').toString().toLowerCase();
          return nameA.compareTo(nameB);
        });
      } else if (_selectedSort == 'Stock: Low to High') {
        _filteredItems.sort((a, b) {
          final sA = int.tryParse(a['stock']?.toString() ?? '0') ?? 0;
          final sB = int.tryParse(b['stock']?.toString() ?? '0') ?? 0;
          return sA.compareTo(sB);
        });
      } else if (_selectedSort == 'Stock: High to Low') {
        _filteredItems.sort((a, b) {
          final sA = int.tryParse(a['stock']?.toString() ?? '0') ?? 0;
          final sB = int.tryParse(b['stock']?.toString() ?? '0') ?? 0;
          return sB.compareTo(sA);
        });
      } else if (_selectedSort == 'Price: Low to High') {
        _filteredItems.sort((a, b) {
          final pA =
              double.tryParse(
                a['retailPrice']?.toString() ?? (a['price']?.toString() ?? '0'),
              ) ??
              0.0;
          final pB =
              double.tryParse(
                b['retailPrice']?.toString() ?? (b['price']?.toString() ?? '0'),
              ) ??
              0.0;
          return pA.compareTo(pB);
        });
      } else if (_selectedSort == 'Price: High to Low') {
        _filteredItems.sort((a, b) {
          final pA =
              double.tryParse(
                a['retailPrice']?.toString() ?? (a['price']?.toString() ?? '0'),
              ) ??
              0.0;
          final pB =
              double.tryParse(
                b['retailPrice']?.toString() ?? (b['price']?.toString() ?? '0'),
              ) ??
              0.0;
          return pB.compareTo(pA);
        });
      }
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _isSelectionMode = false;
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _enterSelectionMode(String id) {
    setState(() {
      _isSelectionMode = true;
      _selectedIds.add(id);
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  void _showBulkUpdateSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => BulkUpdateSheet(
        selectedIds: _selectedIds.toList(),
        categories: _categories,
        onSave: () {
          _exitSelectionMode();
          _loadData(forceRefresh: true);
        },
      ),
    );
  }

  Future<void> _confirmBulkDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text('Delete ${_selectedIds.length} items permanently?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _apiService.bulkDeleteInventoryItems(_selectedIds.toList());
        _exitSelectionMode();
        await _loadData(forceRefresh: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Items deleted successfully')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error: $e')));
        }
      }
    }
  }

  PreferredSizeWidget _buildSelectionAppBar() {
    return AppBar(
      backgroundColor: AppTheme.primary,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.close_rounded, color: Colors.white),
        onPressed: _exitSelectionMode,
      ),
      title: Text(
        '${_selectedIds.length} Selected',
        style: GoogleFonts.inter(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(
            Icons.edit_note_rounded,
            color: Colors.white,
            size: 28,
          ),
          onPressed: _showBulkUpdateSheet,
        ),
        IconButton(
          icon: const Icon(
            Icons.delete_outline_rounded,
            color: Colors.white,
            size: 24,
          ),
          onPressed: _confirmBulkDelete,
        ),
        const SizedBox(width: 12),
      ],
    );
  }

  PreferredSizeWidget _buildNormalAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      leading: context.canPop()
          ? IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppTheme.primary,
                size: 20,
              ),
              onPressed: () => context.pop(),
            )
          : null,
      title: Text(
        'ITEMS OVERVIEW',
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w900,
          color: AppTheme.primary,
          letterSpacing: 2.0,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(
            Icons.refresh_rounded,
            color: AppTheme.primary,
          ),
          onPressed: _loadData,
        ),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(
            Icons.settings_outlined,
            color: AppTheme.primary,
          ),
          onPressed: () => context.push('/settings'),
        ),
        PopupMenuButton<String>(
          tooltip: 'More options',
          icon: const Icon(
            Icons.more_vert_rounded,
            color: AppTheme.primary,
          ),
          onSelected: (val) {
            if (val == 'view') {
              setState(() => _isListView = !_isListView);
            }
            if (val == 'categories') {
              context.push('/inventory/categories');
            }
            if (val == 'export_csv') _exportData('csv');
            if (val == 'export_xlsx') _exportData('xlsx');
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'view',
              child: Row(
                children: [
                  Icon(
                    _isListView
                        ? Icons.grid_view_rounded
                        : Icons.view_list_rounded,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Text(_isListView ? 'Grid View' : 'List View'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'categories',
              child: Row(
                children: [
                  Icon(Icons.category_outlined, size: 20),
                  SizedBox(width: 12),
                  Text('Categories'),
                ],
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: 'export_csv',
              child: const Row(
                children: [
                  Icon(Icons.download_rounded, size: 20),
                  SizedBox(width: 12),
                  Text('Export CSV'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'export_xlsx',
              child: const Row(
                children: [
                  Icon(Icons.table_chart_rounded, size: 20),
                  SizedBox(width: 12),
                  Text('Export Excel'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  void _showBulkAddDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => BulkAddSheet(
        categories: _categories,
        onSave: () => _loadData(forceRefresh: true),
      ),
    );
  }

  Future<void> _exportData(String format) async {
    if (_filteredItems.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No items to export')));
      return;
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      if (format == 'csv') {
        final csvContent = ExportService.inventoryToCsv(_filteredItems);
        downloadCSV(content: csvContent, filename: 'inventory_$timestamp.csv');
      } else {
        final bytes = await ExportService.inventoryToXlsx(_filteredItems);
        final tempPath = (await getApplicationDocumentsDirectory()).path;
        final file = dart_io.File('$tempPath/inventory_$timestamp.xlsx');
        await file.writeAsBytes(bytes);
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile(
                file.path,
                mimeType:
                    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              ),
            ],
            subject: '${StoreProfileService().displayName} Inventory Export',
          ),
        );
      }
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Exported ${_filteredItems.length} items'),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Widget _buildModeOption({
    required IconData icon,
    required String title,
    required String desc,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outline.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppTheme.primary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    desc,
                    style: GoogleFonts.inter(
                      color: AppTheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTheme.outline),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Determine screen width for responsive grid
    final screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = 2;
    if (screenWidth > 1200) {
      crossAxisCount = 5;
    } else if (screenWidth > 900) {
      crossAxisCount = 4;
    } else if (screenWidth > 600) {
      crossAxisCount = 3;
    }

    final rows = _displayRows;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _isSelectionMode
          ? _buildSelectionAppBar()
          : _buildNormalAppBar(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Skeletonizer(
          enabled: _isLoading,
          containersColor: AppTheme.outline,
          effect: ShimmerEffect(
            baseColor: AppTheme.surfaceContainerHighest,
            highlightColor: AppTheme.surfaceContainer,
          ),
          child: RefreshIndicator(
            onRefresh: () => _loadData(forceRefresh: true),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildQuickFilterStrip(),
                        const SizedBox(height: 18),
                        _buildSectionHeader(rows.length),
                        const SizedBox(height: 10),
                        if (!_isLoading && rows.isEmpty)
                          _buildEmptyState()
                        else if (_isListView && rows.isNotEmpty)
                          _buildListTableHeader(),
                      ],
                    ),
                  ),
                ),
                if (rows.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: 16.0),
                    sliver: _isListView
                        ? _buildSliverList(rows)
                        : _buildSliverGrid(crossAxisCount, rows),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: _isSelectionMode
          ? null
          : FloatingActionButton.extended(
              isExtended: true,
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (context) => Container(
                    padding: const EdgeInsets.all(24),
                    decoration: const BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildModeOption(
                          icon: Icons.add_circle_outline,
                          title: 'Single Item',
                          desc: 'Add one item manually with full details',
                          onTap: () {
                            Navigator.pop(context);
                            _showAddDialog(context, 'Add New Inventory Item');
                          },
                        ),
                        const SizedBox(height: 16),
                        _buildModeOption(
                          icon: Icons.library_add_rounded,
                          title: 'Bulk / Batch Add',
                          desc: 'Add multiple items at once or import CSV',
                          onTap: () {
                            Navigator.pop(context);
                            _showBulkAddDialog();
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                );
              },
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              icon: const Icon(Icons.add),
              label: const Text('Add New Item'),
            ),
    );
  }

  Widget _buildSliverGrid(
    int crossAxisCount,
    List<InventoryDisplayRow> rows,
  ) {
    double aspectRatio = 0.65;
    if (crossAxisCount >= 4) aspectRatio = 0.72;

    return SliverGrid(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: aspectRatio,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      delegate: SliverChildBuilderDelegate((context, index) {
        if (!_isLoading && index == rows.length) return _buildAddPlaceholder();
        if (index >= rows.length) return const SizedBox.shrink();
        final displayRow = rows[index];
        final String itemId = displayRow.item['id']?.toString() ?? '';

        return VariantItemGridCard(
          key: ValueKey(
            'grid_${displayRow.item['id']}_${displayRow.variant?.id ?? index}',
          ),
          item: displayRow.item,
          variant: displayRow.variant,
          lowStockThreshold: _threshold,
          lowStockAlertEnabled: _lowStockAlertEnabled,
          preferLowStockSize: _showLowStockOnly,
          isSelected: _selectedIds.contains(itemId),
          isSelectionMode: _isSelectionMode,
          onTap: () {
            if (_isSelectionMode) {
              _toggleSelection(itemId);
            }
          },
          onLongPress: () => _enterSelectionMode(itemId),
          onEdit: () => _showItemForm(context: context, item: displayRow.item),
          onDelete: () => _showDeleteConfirmation(displayRow.item),
        );
      }, childCount: rows.length + (_isLoading ? 0 : 1)),
    );
  }

  Widget _buildSliverList(List<InventoryDisplayRow> rows) {
    return SliverList(
      delegate: SliverChildBuilderDelegate((context, index) {
        if (!_isLoading && index == rows.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _buildAddPlaceholder(),
          );
        }
        if (index >= rows.length) return const SizedBox.shrink();
        final displayRow = rows[index];
        final String itemId = displayRow.item['id']?.toString() ?? '';

        return VariantItemRowCard(
          key: ValueKey(
            'list_${displayRow.item['id']}_${displayRow.variant?.id ?? index}',
          ),
          item: displayRow.item,
          variant: displayRow.variant,
          lowStockThreshold: _threshold,
          lowStockAlertEnabled: _lowStockAlertEnabled,
          preferLowStockSize: _showLowStockOnly,
          isSelected: _selectedIds.contains(itemId),
          isSelectionMode: _isSelectionMode,
          groupedInTable: true,
          isLast: index == rows.length - 1,
          onTap: () {
            if (_isSelectionMode) {
              _toggleSelection(itemId);
            }
          },
          onLongPress: () => _enterSelectionMode(itemId),
          onEdit: () => _showItemForm(context: context, item: displayRow.item),
          onDelete: () => _showDeleteConfirmation(displayRow.item),
        );
      }, childCount: rows.length + (_isLoading ? 0 : 1)),
    );
  }

  void _showAddDialog(BuildContext context, String title) {
    _showItemForm(context: context);
  }

  Widget _buildQuickFilterStrip() {
    dynamic activePrime;
    dynamic activeCatL2;
    dynamic activeCatL3;

    for (final p in _categories) {
      final pName = p['name'].toString();
      if (pName == _selectedCategory) {
        activePrime = p;
        break;
      }
      final subsL2 = (p['subcategories'] as List?) ?? const [];
      for (final c2 in subsL2) {
        final c2Name = (c2 is Map ? c2['name'] : c2).toString();
        if (c2Name == _selectedCategory) {
          activePrime = p;
          activeCatL2 = c2;
          break;
        }
        if (c2 is Map) {
          final subsL3 = (c2['subcategories'] as List?) ?? const [];
          for (final c3 in subsL3) {
            if (c3.toString() == _selectedCategory) {
              activePrime = p;
              activeCatL2 = c2;
              activeCatL3 = c3;
              break;
            }
          }
        }
        if (activeCatL2 != null) break;
      }
      if (activePrime != null) break;
    }

    final primeOptions = <String>[
      'All Collections',
      ..._categories.map((c) => c['name'].toString()),
    ];
    final l2Options = activePrime != null
        ? ((activePrime['subcategories'] as List?) ?? const [])
              .map((e) => (e is Map ? e['name'] : e).toString())
              .toList()
        : const <String>[];
    final l3Options = activeCatL2 is Map
        ? ((activeCatL2['subcategories'] as List?) ?? const [])
              .map((e) => e.toString())
              .toList()
        : const <String>[];

    final categoryLabel = _selectedCategory == 'All Collections'
        ? 'All Items'
        : _selectedCategory;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          key: _filterRowKey,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildLabeledDropdown(
                fieldKey: _categoryFieldKey,
                label: 'Category',
                valueText: categoryLabel,
                isOpen: _openDropdownId == 'category',
                onTap: () => _openHorizontalDropdown(
                  dropdownId: 'category',
                  fieldKey: _categoryFieldKey,
                  title: 'Category',
                  currentValue: activePrime != null
                      ? activePrime['name'].toString()
                      : _selectedCategory,
                  options: primeOptions,
                  labelBuilder: (val) =>
                      val == 'All Collections' ? 'All Collections' : val,
                  iconBuilder: (val) => val == 'All Collections'
                      ? Icons.apps_rounded
                      : Icons.category_outlined,
                  iconColorBuilder: (_) => AppTheme.categoryBadgeText,
                  onSelected: (val) {
                    if (val == _selectedCategory) return;
                    setState(() {
                      _selectedCategory = val;
                      _applyFilters();
                    });
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildLabeledDropdown(
                fieldKey: _statusFieldKey,
                label: 'Stock Status',
                valueText: _selectedStockStatus,
                isOpen: _openDropdownId == 'status',
                onTap: () => _openHorizontalDropdown(
                  dropdownId: 'status',
                  fieldKey: _statusFieldKey,
                  title: 'Stock Status',
                  currentValue: _selectedStockStatus,
                  options: _stockStatusOptions,
                  labelBuilder: (val) => val,
                  iconBuilder: _stockStatusIcon,
                  iconColorBuilder: _stockStatusIconColor,
                  onSelected: (val) {
                    if (val == _selectedStockStatus) return;
                    setState(() {
                      _selectedStockStatus = val;
                      _showLowStockOnly = val == 'Low Stock';
                      _applyFilters();
                    });
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildLabeledDropdown(
                fieldKey: _sortFieldKey,
                label: 'Sort By',
                valueText: _selectedSort,
                isOpen: _openDropdownId == 'sort',
                onTap: () => _openHorizontalDropdown(
                  dropdownId: 'sort',
                  fieldKey: _sortFieldKey,
                  title: 'Sort By',
                  currentValue: _selectedSort,
                  options: _sortOptions,
                  labelBuilder: (val) => val,
                  iconBuilder: (_) => Icons.sort_rounded,
                  iconColorBuilder: (_) => AppTheme.primary,
                  onSelected: (val) {
                    if (val == _selectedSort) return;
                    setState(() {
                      _selectedSort = val;
                      _applyFilters();
                    });
                  },
                ),
              ),
            ),
          ],
        ),
        if (l2Options.isNotEmpty || l3Options.isNotEmpty) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                if (activePrime != null)
                  _buildSubFilterChip(
                    label: 'All ${activePrime['name']}',
                    selected: _selectedCategory == activePrime['name'].toString(),
                    onTap: () => setState(() {
                      _selectedCategory = activePrime['name'].toString();
                      _applyFilters();
                    }),
                  ),
                for (final sub in l2Options) ...[
                  const SizedBox(width: 6),
                  _buildSubFilterChip(
                    label: sub,
                    selected:
                        _selectedCategory == sub ||
                        (activeCatL2 is Map &&
                            activeCatL2['name'].toString() == sub),
                    onTap: () => setState(() {
                      _selectedCategory = sub;
                      _applyFilters();
                    }),
                  ),
                ],
                for (final sub3 in l3Options) ...[
                  const SizedBox(width: 6),
                  _buildSubFilterChip(
                    label: sub3,
                    selected:
                        _selectedCategory == sub3 ||
                        activeCatL3?.toString() == sub3,
                    onTap: () => setState(() {
                      _selectedCategory = sub3;
                      _applyFilters();
                    }),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                    _applyFilters();
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search item name, category, barcode, or color...',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppTheme.onSurfaceVariant,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 17),
                          tooltip: 'Clear Search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                              _applyFilters();
                            });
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

  Widget _buildSubFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppTheme.primary : AppTheme.outlineVariant,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppTheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  IconData _stockStatusIcon(String status) {
    switch (status) {
      case 'In Stock':
        return Icons.check_circle_outline_rounded;
      case 'Low Stock':
        return Icons.warning_amber_rounded;
      case 'Out of Stock':
        return Icons.remove_circle_outline_rounded;
      default:
        return Icons.apps_rounded;
    }
  }

  Color _stockStatusIconColor(String status) {
    switch (status) {
      case 'In Stock':
        return const Color(0xFF15803D);
      case 'Low Stock':
        return AppTheme.secondary;
      case 'Out of Stock':
        return AppTheme.error;
      default:
        return AppTheme.primary;
    }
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

  Widget _buildSectionHeader(int recordCount) {
    return Row(
      children: [
        const Icon(
          Icons.format_list_bulleted_rounded,
          size: 20,
          color: AppTheme.primary,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Inventory Items',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: () => context.push('/inventory/categories'),
          icon: const Icon(Icons.category_outlined, size: 15),
          label: Text(
            'Categories',
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.secondary,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
            '$recordCount ${recordCount == 1 ? 'item' : 'items'}',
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

  Widget _buildListTableHeader() {
    final headerStyle = GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: AppTheme.primary,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border.all(color: AppTheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Text('Product & Variant', style: headerStyle),
          ),
          Text('Status & Stock', style: headerStyle),
        ],
      ),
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
            Icons.inventory_2_outlined,
            size: 54,
            color: AppTheme.outline,
          ),
          const SizedBox(height: 14),
          Text(
            'No inventory items found',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Try adjusting your search or filters, or add a new item to inventory.',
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

  void _showDeleteConfirmation(Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Item?'),
        content: Text(
          'Are you sure you want to remove "${item['name']}" from inventory?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final messenger = ScaffoldMessenger.of(context);
              try {
                await _apiService.deleteInventoryItem(item['id']);
                if (!mounted) return;
                await _loadData(forceRefresh: true);
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
            child: const Text(
              'DELETE',
              style: TextStyle(color: AppTheme.error),
            ),
          ),
        ],
      ),
    );
  }

  void _showItemForm({BuildContext? context, Map<String, dynamic>? item}) {
    showModalBottomSheet(
      context: this.context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => InventoryItemForm(
        item: item,
        categories: _categories,
        onSave: () => _loadData(forceRefresh: true),
      ),
    );
  }

  Widget _buildAddPlaceholder() {
    return Container(
      height: 120,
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _showItemForm(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: const Icon(Icons.add, size: 22, color: AppTheme.primary),
              ),
              const SizedBox(height: 10),
              Text(
                'New Item',
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              Text(
                'Register stock arrival',
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class InventoryDisplayRow {
  final Map<String, dynamic> item;
  final ItemVariant? variant;

  InventoryDisplayRow({required this.item, this.variant});
}

void _showEnlargedImage(
  BuildContext context,
  Map<String, dynamic> item, {
  String? imageUrl,
  String? title,
}) {
  final image = (imageUrl != null && imageUrl.isNotEmpty)
      ? imageUrl
      : (item['image'] ?? item['image_url']);
  final String imgStr = image?.toString() ?? '';
  if (imgStr.isEmpty) return;

  final String itemName = title ?? (item['name']?.toString() ?? 'Item Image');

  showDialog(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.85),
    builder: (dialogCtx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    itemName,
                    style: GoogleFonts.manrope(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  icon: const Icon(Icons.close, color: Colors.white, size: 24),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(dialogCtx).size.height * 0.75,
                    maxWidth: MediaQuery.of(dialogCtx).size.width * 0.9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: InteractiveViewer(
                    maxScale: 4.0,
                    minScale: 0.8,
                    child: imgStr.startsWith('data:image/')
                        ? Image.memory(
                            base64Decode(imgStr.split(',').last),
                            fit: BoxFit.contain,
                            errorBuilder: (ctx, err, stack) => const Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: Colors.white70,
                                size: 48,
                              ),
                            ),
                          )
                        : Image.network(
                            imgStr,
                            fit: BoxFit.contain,
                            errorBuilder: (ctx, err, stack) => const Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: Colors.white70,
                                size: 48,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class VariantItemRowCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final ItemVariant? variant;
  final double lowStockThreshold;
  final bool lowStockAlertEnabled;
  final bool preferLowStockSize;
  final bool isSelected;
  final bool isSelectionMode;
  final bool groupedInTable;
  final bool isLast;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const VariantItemRowCard({
    super.key,
    required this.item,
    this.variant,
    this.lowStockThreshold = 10.0,
    this.lowStockAlertEnabled = true,
    this.preferLowStockSize = false,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.groupedInTable = false,
    this.isLast = false,
    this.onTap,
    this.onLongPress,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<VariantItemRowCard> createState() => _VariantItemRowCardState();
}

class _VariantItemRowCardState extends State<VariantItemRowCard> {
  late VariantSize? _selectedSize;

  VariantSize? _pickInitialSize(ItemVariant? variant) {
    if (variant == null || variant.sizes.isEmpty) return null;
    if (widget.preferLowStockSize) {
      final threshold = LowStockUtils.effectiveThreshold(
        widget.item,
        widget.lowStockThreshold,
      );
      for (final sz in variant.sizes) {
        if (sz.stock <= threshold) return sz;
      }
    }
    return variant.sizes.first;
  }

  @override
  void initState() {
    super.initState();
    _selectedSize = _pickInitialSize(widget.variant);
  }

  @override
  void didUpdateWidget(covariant VariantItemRowCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.variant != oldWidget.variant ||
        widget.preferLowStockSize != oldWidget.preferLowStockSize ||
        widget.lowStockThreshold != oldWidget.lowStockThreshold ||
        widget.lowStockAlertEnabled != oldWidget.lowStockAlertEnabled) {
      _selectedSize = _pickInitialSize(widget.variant);
    }
  }

  Widget _buildImageContainer(Map<String, dynamic> item) {
    final variantImg = widget.variant?.imageUrl ?? '';
    final image = variantImg.isNotEmpty ? variantImg : (item['image'] ?? item['image_url']);
    final String imgStr = image?.toString() ?? '';
    final String title = widget.variant != null
        ? '${item['name'] ?? 'Item'} (${widget.variant!.color})'
        : (item['name']?.toString() ?? 'Item Image');
    return GestureDetector(
      onTap: imgStr.isNotEmpty
          ? () => _showEnlargedImage(
                context,
                item,
                imageUrl: imgStr,
                title: title,
              )
          : null,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: imgStr.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: imgStr.startsWith('data:image/')
                          ? Image.memory(
                              base64Decode(imgStr.split(',').last),
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Center(
                                    child: Icon(
                                      Icons.checkroom_outlined,
                                      color: AppTheme.outline,
                                      size: 26,
                                    ),
                                  ),
                            )
                          : Image.network(
                              imgStr,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Center(
                                    child: Icon(
                                      Icons.checkroom_outlined,
                                      color: AppTheme.outline,
                                      size: 26,
                                    ),
                                  ),
                            ),
                    )
                  : const Center(
                      child: Icon(
                        Icons.checkroom_outlined,
                        color: AppTheme.outline,
                        size: 26,
                      ),
                    ),
            ),
            if (widget.isSelectionMode)
              Positioned(
                top: 4,
                left: 4,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 3,
                      ),
                    ],
                  ),
                  child: Icon(
                    widget.isSelected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: widget.isSelected
                        ? AppTheme.primary
                        : AppTheme.outline,
                    size: 18,
                  ),
                ),
              ),
            if (imgStr.isNotEmpty)
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.zoom_in,
                    color: Colors.white,
                    size: 11,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parentName = widget.item['name'] ?? 'Unknown Item';
    final String category =
        widget.item['category']?.toString().isNotEmpty == true
        ? widget.item['category'].toString()
        : (widget.item['primeCategory']?.toString() ?? '');

    final color =
        widget.variant?.color ?? (widget.item['color']?.toString() ?? '');
    final List<VariantSize> sizes = List.from(widget.variant?.sizes ?? []);
    sizes.sort((a, b) => ItemVariant.compareSizes(a.size, b.size));

    VariantSize? activeSize;
    if (widget.variant != null && sizes.isNotEmpty) {
      if (_selectedSize != null) {
        activeSize = sizes.where((s) => s.id == _selectedSize!.id || s.size == _selectedSize!.size).firstOrNull;
      }
      activeSize ??= sizes.first;
    } else {
      activeSize = null;
    }

    double cost = 0.0;
    double retail = 0.0;
    int stock = 0;
    String barcode = '';

    if (activeSize != null) {
      cost = activeSize.costPrice;
      retail = activeSize.retailPrice;
      stock = activeSize.stock;
      barcode = activeSize.barcode;
    } else {
      cost = double.tryParse(widget.item['price']?.toString() ?? '0') ?? 0.0;
      retail =
          double.tryParse(widget.item['retailPrice']?.toString() ?? '0') ?? 0.0;
      if (retail == 0 && cost > 0) {
        retail = cost * 2.0;
      }
      stock = (widget.item['stock'] as num?)?.toInt() ?? 0;
      barcode = widget.item['barcode']?.toString() ?? '';
    }

    String marginStr = '0%';
    if (retail > 0) {
      final double marginVal = ((retail - cost) / retail) * 100;
      marginStr = '${marginVal.toStringAsFixed(0)}%';
    }

    final double effectiveThreshold = LowStockUtils.effectiveThreshold(
      widget.item,
      widget.lowStockThreshold,
    );

    final String statusLabel;
    final Color statusBgColor;
    final Color statusFgColor;
    final Color statusBorderColor;

    if (stock <= 0) {
      statusLabel = 'OUT OF STOCK';
      statusBgColor = const Color(0xFFFEE2E2);
      statusFgColor = AppTheme.error;
      statusBorderColor = const Color(0xFFFECACA);
    } else if (widget.lowStockAlertEnabled && stock <= effectiveThreshold) {
      statusLabel = 'LOW STOCK';
      statusBgColor = const Color(0xFFFEF3C7);
      statusFgColor = const Color(0xFFB45309);
      statusBorderColor = const Color(0xFFFDE68A);
    } else {
      statusLabel = 'IN STOCK';
      statusBgColor = const Color(0xFFDCFCE7);
      statusFgColor = const Color(0xFF15803D);
      statusBorderColor = const Color(0xFFBBF7D0);
    }

    final BoxDecoration cardDecoration = widget.groupedInTable
        ? BoxDecoration(
            color: widget.isSelected
                ? AppTheme.surfaceContainerLow
                : Colors.white,
            borderRadius: widget.isLast
                ? const BorderRadius.vertical(bottom: Radius.circular(18))
                : BorderRadius.zero,
            border: Border(
              left: BorderSide(
                color: widget.isSelected
                    ? AppTheme.primary
                    : AppTheme.outlineVariant,
                width: widget.isSelected ? 1.5 : 1.0,
              ),
              right: BorderSide(
                color: widget.isSelected
                    ? AppTheme.primary
                    : AppTheme.outlineVariant,
                width: widget.isSelected ? 1.5 : 1.0,
              ),
              bottom: BorderSide(
                color: widget.isSelected
                    ? AppTheme.primary
                    : AppTheme.outlineVariant,
                width: widget.isSelected ? 1.5 : 1.0,
              ),
            ),
            boxShadow: widget.isLast
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          )
        : BoxDecoration(
            color: widget.isSelected
                ? AppTheme.surfaceContainerLow
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: widget.isSelected
                  ? AppTheme.primary
                  : AppTheme.outlineVariant,
              width: widget.isSelected ? 1.5 : 1.0,
            ),
            boxShadow: widget.isSelected
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
          );

    return GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Container(
        margin: widget.groupedInTable
            ? EdgeInsets.zero
            : const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildImageContainer(widget.item),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Title, Variant badge, Status badge, 3-dot menu
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Text(
                                  parentName,
                                  style: GoogleFonts.outfit(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (color.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: AppTheme.outlineVariant,
                                      ),
                                    ),
                                    child: Text(
                                      'Variant: $color',
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusBgColor,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: statusBorderColor),
                            ),
                            child: Text(
                              statusLabel,
                              style: GoogleFonts.inter(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: statusFgColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            icon: const Icon(
                              Icons.more_vert,
                              color: AppTheme.primary,
                              size: 18,
                            ),
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 18),
                                    SizedBox(width: 8),
                                    Text('Edit'),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppTheme.error,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Delete',
                                      style: TextStyle(color: AppTheme.error),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            onSelected: (value) {
                              if (value == 'edit') {
                                widget.onEdit();
                              } else if (value == 'delete') {
                                widget.onDelete();
                              }
                            },
                          ),
                        ],
                      ),
                      if (category.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          category,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.categoryBadgeText,
                            letterSpacing: 0.1,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      // Size selector & Barcode / SKU
                      Row(
                        children: [
                          if (sizes.isNotEmpty)
                            _SizeDropdownPill(
                              sizes: sizes,
                              activeSize: activeSize,
                              fontSize: 11,
                              onSelected: (selected) {
                                setState(() => _selectedSize = selected);
                              },
                            )
                          else if (widget.item['size'] != null &&
                              widget.item['size'].toString().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                'Size: ${widget.item['size']}',
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                          if (barcode.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                barcode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.barcodeBadgeText,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Metrics bar (Cost Rate, Margin, Stock, Retail Price)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Row(
                children: [
                  // Cost Rate
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'COST',
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '₹${cost.toStringAsFixed(0)}',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Margin
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MARGIN',
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          marginStr,
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Stock
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STOCK',
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '$stock units',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: stock > 0
                                ? AppTheme.primary
                                : AppTheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Retail Price
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'RETAIL PRICE',
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '₹${retail.toStringAsFixed(2)}',
                        style: GoogleFonts.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VariantItemGridCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final ItemVariant? variant;
  final double lowStockThreshold;
  final bool lowStockAlertEnabled;
  final bool preferLowStockSize;
  final bool isSelected;
  final bool isSelectionMode;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const VariantItemGridCard({
    super.key,
    required this.item,
    this.variant,
    this.lowStockThreshold = 10.0,
    this.lowStockAlertEnabled = true,
    this.preferLowStockSize = false,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.onTap,
    this.onLongPress,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<VariantItemGridCard> createState() => _VariantItemGridCardState();
}

class _VariantItemGridCardState extends State<VariantItemGridCard> {
  late VariantSize? _selectedSize;

  VariantSize? _pickInitialSize(ItemVariant? variant) {
    if (variant == null || variant.sizes.isEmpty) return null;
    if (widget.preferLowStockSize) {
      final threshold = LowStockUtils.effectiveThreshold(
        widget.item,
        widget.lowStockThreshold,
      );
      for (final sz in variant.sizes) {
        if (sz.stock <= threshold) return sz;
      }
    }
    return variant.sizes.first;
  }

  @override
  void initState() {
    super.initState();
    _selectedSize = _pickInitialSize(widget.variant);
  }

  @override
  void didUpdateWidget(covariant VariantItemGridCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.variant != oldWidget.variant ||
        widget.preferLowStockSize != oldWidget.preferLowStockSize ||
        widget.lowStockThreshold != oldWidget.lowStockThreshold ||
        widget.lowStockAlertEnabled != oldWidget.lowStockAlertEnabled) {
      _selectedSize = _pickInitialSize(widget.variant);
    }
  }

  Widget _buildGridBannerImage(Map<String, dynamic> item) {
    final variantImg = widget.variant?.imageUrl ?? '';
    final image = variantImg.isNotEmpty ? variantImg : (item['image'] ?? item['image_url']);
    final String imgStr = image?.toString() ?? '';
    final String title = widget.variant != null
        ? '${item['name'] ?? 'Item'} (${widget.variant!.color})'
        : (item['name']?.toString() ?? 'Item Image');
    return GestureDetector(
      onTap: imgStr.isNotEmpty
          ? () => _showEnlargedImage(
                context,
                item,
                imageUrl: imgStr,
                title: title,
              )
          : null,
      child: Container(
        decoration: const BoxDecoration(color: AppTheme.surfaceContainerLow),
        child: Stack(
          children: [
            Positioned.fill(
              child: imgStr.isNotEmpty
                  ? ClipRRect(
                      child: imgStr.startsWith('data:image/')
                          ? Image.memory(
                              base64Decode(imgStr.split(',').last),
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Center(
                                    child: Icon(
                                      Icons.checkroom_outlined,
                                      color: AppTheme.outline,
                                      size: 48,
                                    ),
                                  ),
                            )
                          : Image.network(
                              imgStr,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Center(
                                    child: Icon(
                                      Icons.checkroom_outlined,
                                      color: AppTheme.outline,
                                      size: 48,
                                    ),
                                  ),
                            ),
                    )
                  : const Center(
                      child: Icon(
                        Icons.checkroom_outlined,
                        color: AppTheme.outline,
                        size: 48,
                      ),
                    ),
            ),
            if (imgStr.isNotEmpty)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.zoom_in,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parentName = widget.item['name'] ?? 'Unknown Item';
    final String category =
        widget.item['category']?.toString().isNotEmpty == true
        ? widget.item['category'].toString()
        : (widget.item['primeCategory']?.toString() ?? '');

    final color =
        widget.variant?.color ?? (widget.item['color']?.toString() ?? '');
    final List<VariantSize> sizes = List.from(widget.variant?.sizes ?? []);
    sizes.sort((a, b) => ItemVariant.compareSizes(a.size, b.size));

    VariantSize? activeSize = _selectedSize;
    if (widget.variant != null && sizes.isNotEmpty) {
      if (activeSize != null && !sizes.any((s) => s.id == activeSize!.id)) {
        activeSize = sizes.where((s) => s.size == activeSize!.size).firstOrNull;
      }
      activeSize ??= sizes.first;
    } else {
      activeSize = null;
    }

    double cost = 0.0;
    double retail = 0.0;
    int stock = 0;
    String barcode = '';

    if (activeSize != null) {
      cost = activeSize.costPrice;
      retail = activeSize.retailPrice;
      stock = activeSize.stock;
      barcode = activeSize.barcode;
    } else {
      cost = double.tryParse(widget.item['price']?.toString() ?? '0') ?? 0.0;
      retail =
          double.tryParse(widget.item['retailPrice']?.toString() ?? '0') ?? 0.0;
      if (retail == 0 && cost > 0) {
        retail = cost * 2.0;
      }
      stock = (widget.item['stock'] as num?)?.toInt() ?? 0;
      barcode = widget.item['barcode']?.toString() ?? '';
    }

    final double effectiveThreshold = LowStockUtils.effectiveThreshold(
      widget.item,
      widget.lowStockThreshold,
    );

    final String statusLabel;
    final Color statusBgColor;
    final Color statusFgColor;
    final Color statusBorderColor;

    if (stock <= 0) {
      statusLabel = 'OUT OF STOCK';
      statusBgColor = const Color(0xFFFEE2E2);
      statusFgColor = AppTheme.error;
      statusBorderColor = const Color(0xFFFECACA);
    } else if (widget.lowStockAlertEnabled && stock <= effectiveThreshold) {
      statusLabel = 'LOW STOCK';
      statusBgColor = const Color(0xFFFEF3C7);
      statusFgColor = const Color(0xFFB45309);
      statusBorderColor = const Color(0xFFFDE68A);
    } else {
      statusLabel = 'IN STOCK';
      statusBgColor = const Color(0xFFDCFCE7);
      statusFgColor = const Color(0xFF15803D);
      statusBorderColor = const Color(0xFFBBF7D0);
    }

    return GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: widget.isSelected
              ? AppTheme.surfaceContainerLow
              : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: widget.isSelected
                ? AppTheme.primary
                : AppTheme.outlineVariant,
            width: widget.isSelected ? 1.8 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.hardEdge,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _buildGridBannerImage(widget.item)),
                  if (widget.isSelectionMode)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          widget.isSelected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: widget.isSelected
                              ? AppTheme.primary
                              : AppTheme.outline,
                          size: 24,
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusBgColor,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: statusBorderColor),
                      ),
                      child: Text(
                        statusLabel,
                        style: GoogleFonts.inter(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: statusFgColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          parentName,
                          style: GoogleFonts.outfit(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (color.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: Text(
                            color,
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (category.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      category,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.categoryBadgeText,
                        letterSpacing: 0.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 6),
                  if (sizes.isNotEmpty)
                    _SizeDropdownPill(
                      sizes: sizes,
                      activeSize: activeSize,
                      fontSize: 11.5,
                      onSelected: (selected) {
                        setState(() => _selectedSize = selected);
                      },
                    )
                  else if (widget.item['size'] != null &&
                      widget.item['size'].toString().isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Text(
                        'Size: ${widget.item['size']}',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  if (barcode.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      barcode,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.barcodeBadgeText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'C: ₹${cost.toStringAsFixed(0)}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            'R: ₹${retail.toStringAsFixed(0)}',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'STOCK',
                            style: GoogleFonts.inter(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$stock',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: stock > 0
                                  ? AppTheme.primary
                                  : AppTheme.error,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      InkWell(
                        onTap: widget.onEdit,
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: widget.onDelete,
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.delete_outline,
                            size: 16,
                            color: AppTheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Anchored size selector that expands downward directly from the clicked pill.
/// Shows the "Size: " prefix on the first row only; subsequent rows show the
/// size value cleanly without repeating "Size".
class _SizeDropdownPill extends StatefulWidget {
  final List<VariantSize> sizes;
  final VariantSize? activeSize;
  final double fontSize;
  final ValueChanged<VariantSize> onSelected;

  const _SizeDropdownPill({
    required this.sizes,
    required this.activeSize,
    required this.fontSize,
    required this.onSelected,
  });

  @override
  State<_SizeDropdownPill> createState() => _SizeDropdownPillState();
}

class _SizeDropdownPillState extends State<_SizeDropdownPill>
    with SingleTickerProviderStateMixin {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  late final AnimationController _animController;
  late final Animation<double> _expandAnim;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _expandAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void deactivate() {
    _removeOverlayImmediate();
    super.deactivate();
  }

  @override
  void dispose() {
    _removeOverlayImmediate();
    _animController.dispose();
    super.dispose();
  }

  void _removeOverlayImmediate() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    _isOpen = false;
  }

  void _toggleMenu() {
    if (_isOpen) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _openMenu() {
    final overlay = Overlay.maybeOf(context);
    final renderBox = context.findRenderObject() as RenderBox?;
    if (overlay == null || renderBox == null || !renderBox.hasSize) return;

    final boxSize = renderBox.size;
    final boxOffset = renderBox.localToGlobal(Offset.zero);
    final media = MediaQuery.of(context);
    final availableBelow =
        media.size.height - (boxOffset.dy + boxSize.height) - media.padding.bottom - 12;
    final availableAbove = boxOffset.dy - media.padding.top - 12;
    final openUpward = availableBelow < 110 && availableAbove > availableBelow;
    final maxMenuHeight = (openUpward ? availableAbove : availableBelow)
        .clamp(80.0, 220.0);
    final menuWidth = boxSize.width < 92 ? 92.0 : boxSize.width;
    final desiredLeft = boxOffset.dx;
    final clampedLeft = desiredLeft.clamp(
      8.0,
      (media.size.width - menuWidth - 8.0).clamp(8.0, double.infinity),
    );
    final dxOffset = clampedLeft - desiredLeft;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeMenu,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: menuWidth,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                targetAnchor:
                    openUpward ? Alignment.topLeft : Alignment.bottomLeft,
                followerAnchor:
                    openUpward ? Alignment.bottomLeft : Alignment.topLeft,
                offset: Offset(dxOffset, openUpward ? -4 : 4),
                child: SizedBox(
                  width: menuWidth,
                  child: Material(
                    color: Colors.transparent,
                    child: FadeTransition(
                      opacity: _expandAnim,
                      child: SizeTransition(
                        sizeFactor: _expandAnim,
                        alignment: openUpward
                            ? Alignment.bottomLeft
                            : Alignment.topLeft,
                        child: Container(
                          width: menuWidth,
                          constraints: BoxConstraints(maxHeight: maxMenuHeight),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.outlineVariant),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.10),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              shrinkWrap: true,
                              itemCount: widget.sizes.length,
                              itemBuilder: (ctx, index) {
                                final sz = widget.sizes[index];
                                final isSelected =
                                    sz.id == widget.activeSize?.id;
                                return InkWell(
                                  onTap: () {
                                    widget.onSelected(sz);
                                    _closeMenu();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    color: isSelected
                                        ? AppTheme.surfaceContainerLow
                                        : Colors.transparent,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: RichText(
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            text: TextSpan(
                                              children: [
                                                if (index == 0)
                                                  TextSpan(
                                                    text: 'Size: ',
                                                    style: GoogleFonts.inter(
                                                      fontSize:
                                                          widget.fontSize - 0.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: AppTheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                TextSpan(
                                                  text: sz.size,
                                                  style: GoogleFonts.inter(
                                                    fontSize: widget.fontSize,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                    color: AppTheme.primary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (isSelected) ...[
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: AppTheme.primary,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(_overlayEntry!);
    setState(() => _isOpen = true);
    _animController.forward(from: 0);
  }

  Future<void> _closeMenu() async {
    if (!_isOpen || _overlayEntry == null) return;
    setState(() => _isOpen = false);
    await _animController.reverse();
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  Widget build(BuildContext context) {
    final activeLabel = widget.activeSize?.size ?? widget.sizes.first.size;
    return CompositedTransformTarget(
      link: _layerLink,
      child: InkWell(
        onTap: _toggleMenu,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _isOpen ? Colors.white : AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isOpen ? AppTheme.primary : AppTheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Size: ',
                style: GoogleFonts.inter(
                  fontSize: widget.fontSize - 0.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              Text(
                activeLabel,
                style: GoogleFonts.inter(
                  fontSize: widget.fontSize,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(width: 2),
              AnimatedRotation(
                turns: _isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppTheme.primary,
                  size: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
