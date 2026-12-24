import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/ledger_header_bar.dart';

class StockTransferScreen extends StatefulWidget {
  const StockTransferScreen({super.key});

  @override
  State<StockTransferScreen> createState() => _StockTransferScreenState();
}

class _StockTransferScreenState extends State<StockTransferScreen> {
  final DataRepository _repository = DataRepository();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  List<String> _branches = [];
  String _fromBranch = 'Main Store';
  String _toBranch = 'Warehouse';
  DateTime _transferDate = DateTime.now();

  List<dynamic> _sourceInventory = [];
  bool _isLoadingInventory = true;

  // Currently picked product to add
  Map<String, dynamic>? _selectedProduct;
  ItemVariant? _selectedVariant;
  VariantSize? _selectedSize;
  int _pickedQty = 1;

  // Staged transfer list
  // [{itemId, itemSizeId, itemName, size, color, barcode, availableStock, quantity}]
  final List<Map<String, dynamic>> _transferItems = [];

  @override
  void initState() {
    super.initState();
    DataRepository().addListener(_onDataRepoChanged);
    BranchService().addListener(_onBranchServiceChanged);
    _initBranchesAndData();
  }

  @override
  void dispose() {
    DataRepository().removeListener(_onDataRepoChanged);
    BranchService().removeListener(_onBranchServiceChanged);
    _notesController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onDataRepoChanged() {
    if (!mounted) return;
    final cached = _repository.getCachedInventory(_fromBranch);
    if (cached != null) {
      _syncInventoryWithDataRepo(cached);
    }
  }

  void _onBranchServiceChanged() {
    if (!mounted) return;
    final current = BranchService().currentBranch;
    if (_branches.contains(current) && _fromBranch != current) {
      setState(() {
        _fromBranch = current;
        _toBranch = _branches.firstWhere(
          (b) => b != _fromBranch,
          orElse: () => _fromBranch == 'Main Store' ? 'Warehouse' : 'Main Store',
        );
        _transferItems.clear();
      });
      _loadSourceInventory(forceRefresh: true);
    }
  }

  void _syncInventoryWithDataRepo(List<dynamic> freshItems) {
    if (!mounted) return;
    setState(() {
      _sourceInventory = _deduplicateItems(freshItems);
      _isLoadingInventory = false;

      // 1. Update available stock for items currently staged in the manifest
      for (var item in _transferItems) {
        final itemId = item['item_id']?.toString() ?? item['itemId']?.toString() ?? '';
        final sizeId = item['item_size_id']?.toString() ?? item['itemSizeId']?.toString();
        final sizeVal = item['size']?.toString() ?? '';
        final colorVal = item['color']?.toString() ?? '';

        final matched = _sourceInventory.firstWhere(
          (inv) => (inv['id']?.toString() ?? '') == itemId,
          orElse: () => null,
        );

        if (matched != null) {
          final variants = _getProductVariants(matched);
          int updatedStock = 0;
          for (var v in variants) {
            final vColor = (v.color).toString().toLowerCase().trim();
            final matchesColor = colorVal.isEmpty || vColor == colorVal.toLowerCase().trim() || vColor == 'default';
            if (matchesColor) {
              for (var s in v.sizes) {
                if ((sizeId != null && s.id == sizeId) || s.size == sizeVal) {
                  updatedStock = s.stock;
                  break;
                }
              }
            }
          }
          item['availableStock'] = updatedStock;
        }
      }

      // 2. If a product is currently selected, refresh its variants & sizes
      if (_selectedProduct != null) {
        final pId = _selectedProduct!['id']?.toString();
        final matched = _sourceInventory.firstWhere(
          (inv) => (inv['id']?.toString() ?? '') == pId,
          orElse: () => null,
        );
        if (matched != null) {
          _selectedProduct = Map<String, dynamic>.from(matched);
          final variants = _getProductVariants(_selectedProduct!);
          if (_selectedVariant != null) {
            final refreshedVar = variants.firstWhere(
              (v) => v.color == _selectedVariant!.color,
              orElse: () => variants.isNotEmpty ? variants.first : _selectedVariant!,
            );
            _selectedVariant = refreshedVar;
            if (_selectedSize != null) {
              final refreshedSize = refreshedVar.sizes.firstWhere(
                (s) => s.id == _selectedSize!.id || s.size == _selectedSize!.size,
                orElse: () => refreshedVar.sizes.isNotEmpty ? refreshedVar.sizes.first : _selectedSize!,
              );
              _selectedSize = refreshedSize;
            }
          }
        }
      }
    });
  }

  Future<void> _initBranchesAndData() async {
    try {
      final branchesList = await ApiService().getBranches();
      if (mounted) {
        setState(() {
          _branches = branchesList
              .map((b) => b['name']?.toString() ?? '')
              .where((n) => n.isNotEmpty)
              .toSet()
              .toList();

          if (_branches.isEmpty) {
            _branches = ['Main Store', 'Warehouse'];
          }

          final current = BranchService().currentBranch;
          if (_branches.contains(current)) {
            _fromBranch = current;
          } else {
            _fromBranch = _branches.first;
          }

          final candidateTo = _branches.firstWhere(
            (b) => b != _fromBranch,
            orElse: () => _fromBranch == 'Main Store' ? 'Warehouse' : 'Main Store',
          );
          _toBranch = candidateTo;
        });

        await _loadSourceInventory();
      }
    } catch (e) {
      debugPrint('[StockTransfer] Error loading branches: $e');
      if (mounted) {
        setState(() {
          _branches = ['Main Store', 'Warehouse'];
          _fromBranch = 'Main Store';
          _toBranch = 'Warehouse';
        });
        await _loadSourceInventory();
      }
    }
  }

  Future<void> _loadSourceInventory({bool forceRefresh = false}) async {
    setState(() {
      _isLoadingInventory = true;
      _selectedProduct = null;
      _selectedVariant = null;
      _selectedSize = null;
      _pickedQty = 1;
    });

    try {
      // Check cache first if not forcing refresh
      if (!forceRefresh) {
        final cached = _repository.getCachedInventory(_fromBranch);
        if (cached != null && cached.isNotEmpty && mounted) {
          _syncInventoryWithDataRepo(cached);
        }
      }

      final items = await _repository
          .getInventory(branch: _fromBranch, forceRefresh: forceRefresh)
          .timeout(const Duration(seconds: 8), onTimeout: () => _sourceInventory);

      if (mounted) {
        _syncInventoryWithDataRepo(items);
      }
    } catch (e) {
      debugPrint('[StockTransfer] Error loading inventory for $_fromBranch: $e');
      if (mounted) {
        setState(() => _isLoadingInventory = false);
      }
    }
  }

  List<dynamic> _deduplicateItems(List<dynamic> raw) {
    final map = <String, Map<String, dynamic>>{};
    for (var it in raw) {
      if (it is Map) {
        final id = it['id']?.toString() ?? '';
        if (id.isNotEmpty && !map.containsKey(id)) {
          map[id] = Map<String, dynamic>.from(it);
        }
      }
    }
    return map.values.toList();
  }

  void _swapBranches() {
    if (_fromBranch == _toBranch) return;
    setState(() {
      final temp = _fromBranch;
      _fromBranch = _toBranch;
      _toBranch = temp;
      _transferItems.clear(); // Clear staged items as source branch changed
    });
    _loadSourceInventory();
  }

  List<ItemVariant> _getProductVariants(Map<String, dynamic> product) {
    final rawVars = (product['variants'] as List?) ?? [];
    if (rawVars.isNotEmpty) {
      return rawVars
          .map((v) => ItemVariant.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList();
    }
    if (product['items_size'] is List && (product['items_size'] as List).isNotEmpty) {
      final relSizes = product['items_size'] as List;
      final Map<String, List<VariantSize>> colorMap = {};
      for (var s in relSizes) {
        if (s is Map) {
          final sMap = Map<String, dynamic>.from(s);
          final rawColor = (sMap['variant_name'] ?? sMap['color'] ?? sMap['name'] ?? product['color'] ?? 'Standard').toString().trim();
          final colorKey = rawColor.isNotEmpty ? rawColor : 'Standard';
          colorMap.putIfAbsent(colorKey, () => []).add(VariantSize.fromJson(sMap));
        }
      }
      return colorMap.entries.map((e) {
        return ItemVariant(
          id: '${product['id'] ?? '1'}_${e.key}',
          color: e.key,
          sizes: e.value,
        );
      }).toList();
    }
    return [];
  }

  int get _availableStockForPickedItem {
    if (_selectedSize != null) {
      return _selectedSize!.stock;
    }
    if (_selectedVariant != null) {
      return _selectedVariant!.totalStock;
    }
    if (_selectedProduct != null) {
      return (int.tryParse(_selectedProduct!['stock']?.toString() ?? '0') ?? 0);
    }
    return 0;
  }

  void _onProductSelected(Map<String, dynamic>? product) {
    setState(() {
      _selectedProduct = product;
      _selectedVariant = null;
      _selectedSize = null;
      _pickedQty = 1;
      if (product != null) {
        final variants = _getProductVariants(product);
        if (variants.isNotEmpty) {
          _selectedVariant = variants.first;
          if (_selectedVariant!.sizes.isNotEmpty) {
            _selectedSize = _selectedVariant!.sizes.first;
          }
        }
      }
    });
  }

  void _addItemToTransfer() {
    if (_selectedProduct == null) return;
    final available = _availableStockForPickedItem;
    if (available <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot transfer an item with zero stock.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    if (_pickedQty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a valid quantity greater than zero.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    final pId = _selectedProduct!['id']?.toString() ?? '';
    final pName = (_selectedProduct!['item_name'] ?? _selectedProduct!['name'] ?? 'Product').toString();
    final pBarcode = (_selectedProduct!['barcode'] ?? _selectedProduct!['sku'] ?? '').toString();

    final sizeId = _selectedSize?.id;
    final sizeVal = _selectedSize?.size ?? _selectedProduct!['size']?.toString();
    final colorVal = _selectedVariant?.color ?? _selectedProduct!['color']?.toString();
    final costPrice = _selectedSize?.costPrice ??
        double.tryParse((_selectedProduct!['cost_price'] ?? _selectedProduct!['price'] ?? '0').toString()) ??
        0.0;
    final retailPrice = _selectedSize?.retailPrice ??
        double.tryParse((_selectedProduct!['retail_price'] ?? _selectedProduct!['retailPrice'] ?? '0').toString()) ??
        0.0;

    // Check if already in transfer items list
    final existingIdx = _transferItems.indexWhere((it) {
      if (sizeId != null && sizeId.isNotEmpty) {
        return it['itemSizeId'] == sizeId;
      }
      return it['itemId'] == pId && it['size'] == sizeVal && it['color'] == colorVal;
    });

    if (existingIdx != -1) {
      final currentTotal = (_transferItems[existingIdx]['quantity'] as int) + _pickedQty;
      if (currentTotal > available) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Combined quantity ($currentTotal) exceeds available stock ($available).'),
            backgroundColor: AppTheme.error,
          ),
        );
        return;
      }
      setState(() {
        _transferItems[existingIdx]['quantity'] = currentTotal;
      });
    } else {
      if (_pickedQty > available) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Requested quantity exceeds available stock ($available).'),
            backgroundColor: AppTheme.error,
          ),
        );
        return;
      }
      setState(() {
        _transferItems.add({
          'itemId': pId,
          'item_id': pId,
          'itemSizeId': (sizeId != null && sizeId.isNotEmpty) ? sizeId : null,
          'item_size_id': (sizeId != null && sizeId.isNotEmpty) ? sizeId : null,
          'itemName': pName,
          'barcode': pBarcode,
          'size': sizeVal,
          'color': colorVal,
          'availableStock': available,
          'quantity': _pickedQty,
          'cost_price': costPrice,
          'costPrice': costPrice,
          'retail_price': retailPrice,
          'retailPrice': retailPrice,
        });
      });
    }

    // Reset picker
    setState(() {
      _selectedProduct = null;
      _selectedVariant = null;
      _selectedSize = null;
      _pickedQty = 1;
      _searchController.clear();
    });
  }

  void _submitTransfer() {
    if (_fromBranch == _toBranch) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Source and destination cannot be the same branch.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    if (_transferItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one item to transfer.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    // Show confirmation dialog
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFCCFBF1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.swap_horiz_rounded, color: Color(0xFF0F766E), size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Confirm Stock Transfer',
              style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You are about to transfer ${_transferItems.length} item(s) from "$_fromBranch" to "$_toBranch".',
              style: GoogleFonts.inter(fontSize: 14, color: AppTheme.onSurface),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total Unique Items:', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                      Text('${_transferItems.length}', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total Quantity:', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                      Text(
                        '${_transferItems.fold<int>(0, (sum, it) => sum + (it['quantity'] as int))} pcs',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: const Color(0xFF0F766E)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Stock will be deducted from "$_fromBranch", credited to "$_toBranch", and logged in the Stock Movement Ledger.',
              style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              final idempotencyKey = 'tr-${DateTime.now().millisecondsSinceEpoch}';
              context.read<PurchaseBloc>().add(
                    TransferStockEvent(
                      fromBranch: _fromBranch,
                      toBranch: _toBranch,
                      items: _transferItems,
                      notes: _notesController.text.trim(),
                      idempotencyKey: idempotencyKey,
                    ),
                  );
            },
            child: const Text('Confirm Transfer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<PurchaseBloc, PurchaseState>(
      listener: (context, state) {
        if (state.actionSuccessMessage != null && state.actionSuccessMessage!.contains('transferred')) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(state.actionSuccessMessage!)),
                ],
              ),
              backgroundColor: const Color(0xFF0F766E),
              action: SnackBarAction(
                label: 'View Ledger',
                textColor: Colors.white,
                onPressed: () => context.push('/purchase/stock-ledger'),
              ),
            ),
          );
          setState(() {
            _transferItems.clear();
            _notesController.clear();
          });
          _loadSourceInventory(forceRefresh: true);
          // Also pre-warm destination branch cache so it shows updated stock immediately
          DataRepository().getInventory(branch: _toBranch, forceRefresh: true);
        } else if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(state.errorMessage!)),
                ],
              ),
              backgroundColor: AppTheme.error,
            ),
          );
          _loadSourceInventory(forceRefresh: true);
        }
      },
      child: Scaffold(
        backgroundColor: kLedgerHeaderColor,
        body: Column(
          children: [
            LedgerHeaderBar(
              title: 'Branch Stock Transfer',
              icon: Icons.swap_horiz_rounded,
              actions: [
                IconButton(
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: kLedgerHeaderActionColor,
                  ),
                  tooltip: 'Refresh Stock',
                  onPressed: () => _loadSourceInventory(forceRefresh: true),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.menu_book_rounded,
                    color: kLedgerHeaderActionColor,
                  ),
                  tooltip: 'Stock Movement Ledger',
                  onPressed: () => context.push('/purchase/stock-ledger'),
                ),
              ],
            ),
            LedgerRoundedBody(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isDesktop = constraints.maxWidth >= 900;
                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isDesktop ? 32 : 16,
                      vertical: 20,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildHeaderBanner(),
                            const SizedBox(height: 20),
                            _buildBranchSelectionCard(),
                            const SizedBox(height: 20),
                            _buildItemPickerCard(),
                            const SizedBox(height: 20),
                            _buildStagedItemsCard(),
                            const SizedBox(height: 20),
                            _buildNotesAndSubmitCard(),
                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Multi-Branch Inventory Movement',
                  style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'Relocate stock between stores with automatic ledger tracking and atomic debit/credit balances.',
                  style: GoogleFonts.inter(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBranchSelectionCard() {
    return Container(
      padding: const EdgeInsets.all(20),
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
            children: [
              Text(
                '1. Transfer Route',
                style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
              ),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _transferDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 30)),
                  );
                  if (picked != null) {
                    setState(() => _transferDate = picked);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 14, color: AppTheme.primary),
                      const SizedBox(width: 6),
                      Text(
                        DateFormat('dd MMM yyyy').format(_transferDate),
                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 600;
              final fromDropdown = DropdownButtonFormField<String>(
                key: ValueKey('from_$_fromBranch'),
                initialValue: _fromBranch,
                decoration: InputDecoration(
                  labelText: 'Source Branch (From) *',
                  prefixIcon: const Icon(Icons.store_outlined, color: Color(0xFFC2410C)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  filled: true,
                  fillColor: const Color(0xFFFFF7ED),
                ),
                items: _branches.map((b) {
                  return DropdownMenuItem(value: b, child: Text(b));
                }).toList(),
                onChanged: (val) {
                  if (val != null && val != _fromBranch) {
                    setState(() {
                      _fromBranch = val;
                      _transferItems.clear();
                    });
                    _loadSourceInventory();
                  }
                },
              );

              final toDropdown = DropdownButtonFormField<String>(
                key: ValueKey('to_$_toBranch'),
                initialValue: _toBranch,
                decoration: InputDecoration(
                  labelText: 'Destination Branch (To) *',
                  prefixIcon: const Icon(Icons.storefront_rounded, color: Color(0xFF0F766E)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  filled: true,
                  fillColor: const Color(0xFFF0FDF4),
                ),
                items: _branches.map((b) {
                  return DropdownMenuItem(value: b, child: Text(b));
                }).toList(),
                onChanged: (val) {
                  if (val != null && val != _toBranch) {
                    setState(() => _toBranch = val);
                  }
                },
              );

              final swapBtn = Tooltip(
                message: 'Swap branches',
                child: Material(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(30),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: _swapBranches,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      child: const Icon(Icons.swap_horiz_rounded, color: AppTheme.primary, size: 22),
                    ),
                  ),
                ),
              );

              if (isNarrow) {
                return Column(
                  children: [
                    fromDropdown,
                    const SizedBox(height: 8),
                    Center(child: swapBtn),
                    const SizedBox(height: 8),
                    toDropdown,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: fromDropdown),
                  const SizedBox(width: 8),
                  swapBtn,
                  const SizedBox(width: 8),
                  Expanded(child: toDropdown),
                ],
              );
            },
          ),
          if (_fromBranch == _toBranch) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 16, color: AppTheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Source and destination branches cannot be the same. Please select a different target branch.',
                      style: GoogleFonts.inter(fontSize: 12, color: AppTheme.error, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildItemPickerCard() {
    return Container(
      padding: const EdgeInsets.all(20),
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
            children: [
              Text(
                '2. Pick Items to Transfer',
                style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
              ),
              if (_isLoadingInventory)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Text(
                  '${_sourceInventory.length} products available',
                  style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 16),
          // Searchable Autocomplete Product Selector
          Autocomplete<Map<String, dynamic>>(
            optionsBuilder: (TextEditingValue textEditingValue) {
              if (textEditingValue.text.isEmpty) {
                return _sourceInventory.take(15).cast<Map<String, dynamic>>();
              }
              final query = textEditingValue.text.toLowerCase().trim();
              return _sourceInventory.where((it) {
                if (it is! Map) return false;
                final name = (it['item_name'] ?? it['name'] ?? '').toString().toLowerCase();
                final barcode = (it['barcode'] ?? it['sku'] ?? '').toString().toLowerCase();
                final cat = (it['category'] ?? it['category_name'] ?? '').toString().toLowerCase();
                return name.contains(query) || barcode.contains(query) || cat.contains(query);
              }).take(15).cast<Map<String, dynamic>>();
            },
            displayStringForOption: (option) {
              final name = option['item_name'] ?? option['name'] ?? '';
              final barcode = option['barcode'] ?? option['sku'] ?? '';
              return barcode.isNotEmpty ? '$name ($barcode)' : name.toString();
            },
            onSelected: (option) => _onProductSelected(option),
            fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
              return TextField(
                controller: controller,
                focusNode: focusNode,
                decoration: InputDecoration(
                  labelText: 'Search Product from $_fromBranch *',
                  hintText: 'Type item name or scan barcode...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            controller.clear();
                            _onProductSelected(null);
                          },
                        )
                      : null,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              );
            },
          ),
          if (_selectedProduct != null) ...[
            const SizedBox(height: 16),
            _buildProductVariantSelector(),
            const SizedBox(height: 16),
            _buildStockAndQuantityRow(),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.secondary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _availableStockForPickedItem > 0 ? _addItemToTransfer : null,
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                label: const Text('Add to Transfer List'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProductVariantSelector() {
    final variants = _getProductVariants(_selectedProduct!);
    if (variants.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Variant / Size:',
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.primary),
          ),
          const SizedBox(height: 10),
          // Color Variants Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: variants.map((v) {
              final isSel = _selectedVariant?.color == v.color;
              return ChoiceChip(
                label: Text('${v.color} (${v.totalStock})'),
                selected: isSel,
                onSelected: (selected) {
                  if (selected) {
                    setState(() {
                      _selectedVariant = v;
                      _selectedSize = v.sizes.isNotEmpty ? v.sizes.first : null;
                      _pickedQty = 1;
                    });
                  }
                },
                selectedColor: const Color(0xFFCCFBF1),
                labelStyle: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                  color: isSel ? const Color(0xFF0F766E) : AppTheme.onSurface,
                ),
              );
            }).toList(),
          ),
          if (_selectedVariant != null && _selectedVariant!.sizes.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Size Chips
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _selectedVariant!.sizes.map((s) {
                final isSel = _selectedSize?.id == s.id;
                return ChoiceChip(
                  label: Text('${s.size} [${s.stock} pcs]'),
                  selected: isSel,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() {
                        _selectedSize = s;
                        _pickedQty = 1;
                      });
                    }
                  },
                  selectedColor: const Color(0xFFE0F2FE),
                  labelStyle: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                    color: isSel ? const Color(0xFF0369A1) : AppTheme.onSurface,
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStockAndQuantityRow() {
    final available = _availableStockForPickedItem;

    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: available > 0 ? () => setState(() => _pickedQty = available) : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: available > 0 ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: available > 0 ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    available > 0 ? Icons.inventory_2_outlined : Icons.warning_amber_rounded,
                    size: 20,
                    color: available > 0 ? const Color(0xFF15803D) : AppTheme.error,
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Available in $_fromBranch', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.onSurfaceVariant)),
                      Text(
                        '$available pcs',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: available > 0 ? const Color(0xFF15803D) : AppTheme.error,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Quantity Stepper
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.remove, size: 18),
                onPressed: _pickedQty > 1 ? () => setState(() => _pickedQty--) : null,
              ),
              Container(
                constraints: const BoxConstraints(minWidth: 32),
                alignment: Alignment.center,
                child: Text(
                  '$_pickedQty',
                  style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add, size: 18),
                onPressed: _pickedQty < available ? () => setState(() => _pickedQty++) : null,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Max Button
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: (_pickedQty == available && available > 0)
                ? const Color(0xFF0F766E)
                : const Color(0xFFCCFBF1),
            foregroundColor: (_pickedQty == available && available > 0)
                ? Colors.white
                : const Color(0xFF0F766E),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: const Color(0xFF0F766E).withValues(alpha: 0.3),
              ),
            ),
          ),
          onPressed: (available > 0 && _pickedQty != available)
              ? () => setState(() => _pickedQty = available)
              : null,
          child: Text(
            'Max',
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _buildStagedItemsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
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
            children: [
              Text(
                '3. Transfer Manifest (${_transferItems.length} items)',
                style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
              ),
              if (_transferItems.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _transferItems.clear()),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16, color: AppTheme.error),
                  label: const Text('Clear All', style: TextStyle(color: AppTheme.error)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_transferItems.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.move_to_inbox_rounded, size: 48, color: AppTheme.onSurfaceVariant.withValues(alpha: 0.4)),
                  const SizedBox(height: 10),
                  Text(
                    'No items staged for transfer yet',
                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Search products above and tap "Add to Transfer List"',
                    style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            )
          else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _transferItems.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final it = _transferItems[index];
                final name = it['itemName'] ?? 'Item';
                final color = it['color'];
                final size = it['size'];
                final qty = it['quantity'] as int;
                final available = (it['availableStock'] as int?) ?? qty;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCCFBF1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${index + 1}',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F766E),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.primary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 6,
                              children: [
                                if (color != null && color.isNotEmpty)
                                  Text('Color: $color', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.onSurfaceVariant)),
                                if (size != null && size.isNotEmpty)
                                  Text('• Size: $size', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.onSurfaceVariant)),
                                Text('• Avail: $available pcs', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.onSurfaceVariant)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Stepper inside row
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove, size: 16),
                            onPressed: qty > 1
                                ? () => setState(() => it['quantity'] = qty - 1)
                                : null,
                          ),
                          Text(
                            '$qty',
                            style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add, size: 16),
                            onPressed: qty < available
                                ? () => setState(() => it['quantity'] = qty + 1)
                                : null,
                          ),
                          InkWell(
                            onTap: (available > 0 && qty != available)
                                ? () => setState(() => it['quantity'] = available)
                                : null,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              margin: const EdgeInsets.only(left: 4, right: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                              decoration: BoxDecoration(
                                color: qty == available
                                    ? const Color(0xFF0F766E)
                                    : const Color(0xFFCCFBF1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Max',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: qty == available
                                      ? Colors.white
                                      : const Color(0xFF0F766E),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18, color: AppTheme.error),
                        onPressed: () => setState(() => _transferItems.removeAt(index)),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            // Manifest summary line
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total Transfer Quantity:',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.primary),
                  ),
                  Text(
                    '${_transferItems.fold<int>(0, (sum, it) => sum + (it['quantity'] as int))} units',
                    style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF0F766E)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotesAndSubmitCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '4. Notes & Confirmation',
            style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _notesController,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Transfer Remarks / Reason (Optional)',
              hintText: 'e.g. Stock replenishment, Seasonal store rotation...',
              prefixIcon: const Icon(Icons.notes_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 20),
          BlocBuilder<PurchaseBloc, PurchaseState>(
            builder: (context, state) {
              final canSubmit = _transferItems.isNotEmpty && _fromBranch != _toBranch && !state.isSubmitting;

              return ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                ),
                onPressed: canSubmit ? _submitTransfer : null,
                icon: state.isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.swap_horiz_rounded, size: 20),
                label: Text(
                  state.isSubmitting
                      ? 'Processing Transfer...'
                      : 'Transfer ${_transferItems.fold<int>(0, (sum, it) => sum + (it['quantity'] as int))} Item(s) to $_toBranch',
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
