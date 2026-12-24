import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/ledger_header_bar.dart';

class ManualStockEntryScreen extends StatefulWidget {
  const ManualStockEntryScreen({super.key});

  @override
  State<ManualStockEntryScreen> createState() => _ManualStockEntryScreenState();
}

class _ManualStockEntryScreenState extends State<ManualStockEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final DataRepository _repository = DataRepository();

  List<dynamic> _inventory = [];
  bool _isLoadingInventory = true;

  // Selected state
  Map<String, dynamic>? _selectedProduct;
  ItemVariant? _selectedVariant; // Selected color/variant (e.g. Black, White)
  VariantSize? _selectedSize; // Selected size under variant (e.g. 30, 20)
  String _adjustmentType = 'stock_in'; // 'stock_in' or 'stock_out'
  final TextEditingController _qtyController = TextEditingController(text: '1');
  final TextEditingController _rateController = TextEditingController();
  final TextEditingController _remarksController = TextEditingController();
  String? _selectedSupplierId;
  String? _selectedReason;

  final List<String> _stockInReasons = [
    'Opening Stock',
    'Additional Purchase',
    'Purchase Without Invoice',
    'Customer Return',
    'Other',
  ];

  final List<String> _stockOutReasons = [
    'Damaged Product',
    'Missing Stock',
    'Personal Use',
    'Stock Correction',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _selectedReason = _stockInReasons.first;

    // Immediately hydrate from cache so screen loads instantly without delay
    final currentBranch = BranchService().currentBranch;
    final cached = _repository.getCachedInventory(currentBranch);
    if (cached != null && cached.isNotEmpty) {
      _populateInventory(cached);
      _isLoadingInventory = false;
    }

    _loadData();
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _rateController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  void _populateInventory(List<dynamic> items) {
    final uniqueItems = <String, Map<String, dynamic>>{};
    for (var it in items) {
      if (it is Map) {
        final id = it['id']?.toString() ?? '';
        if (id.isNotEmpty && !uniqueItems.containsKey(id)) {
          uniqueItems[id] = Map<String, dynamic>.from(it);
        }
      }
    }
    _inventory = uniqueItems.values.toList();
    if (_selectedProduct != null) {
      final updated = _inventory.where(
        (it) => it['id']?.toString() == _selectedProduct!['id']?.toString(),
      ).firstOrNull;
      if (updated != null) {
        _selectedProduct = updated;
        final variants = _getProductVariants(updated);
        if (_selectedVariant != null) {
          _selectedVariant = variants.where(
            (v) => (v.id.isNotEmpty && v.id == _selectedVariant!.id) || v.color == _selectedVariant!.color,
          ).firstOrNull ?? (variants.isNotEmpty ? variants.first : _selectedVariant!);
          if (_selectedSize != null && _selectedVariant!.sizes.isNotEmpty) {
            _selectedSize = _selectedVariant!.sizes.where(
              (s) => (s.id.isNotEmpty && s.id == _selectedSize!.id) || s.size == _selectedSize!.size,
            ).firstOrNull ?? _selectedVariant!.sizes.first;
          }
        }
      }
    }
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    try {
      context.read<PurchaseBloc>().add(const FetchSuppliers());
      final currentBranch = BranchService().currentBranch;

      // If still loading and cache is available now, show it immediately
      if (_isLoadingInventory) {
        final cached = _repository.getCachedInventory(currentBranch);
        if (cached != null && cached.isNotEmpty && mounted) {
          setState(() {
            _populateInventory(cached);
            _isLoadingInventory = false;
          });
        }
      }

      // Fetch from repository with a 6-second timeout so the screen never hangs
      final items = await _repository
          .getInventory(branch: currentBranch, forceRefresh: forceRefresh)
          .timeout(const Duration(seconds: 6), onTimeout: () {
        debugPrint('[ManualStockEntry] Inventory fetch timed out, keeping current/cached data.');
        return _inventory;
      });

      if (mounted) {
        setState(() {
          _populateInventory(items);
          _isLoadingInventory = false;
        });
      }
    } catch (e) {
      debugPrint('[ManualStockEntry] Error loading inventory: $e');
      if (mounted) {
        setState(() => _isLoadingInventory = false);
      }
    }
  }

  int get _currentStock {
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

  int get _inputQuantity => int.tryParse(_qtyController.text.trim()) ?? 0;

  int get _projectedStock {
    final cur = _currentStock;
    final qty = _inputQuantity;
    return _adjustmentType == 'stock_in' ? cur + qty : cur - qty;
  }

  String _extractCategory(Map<String, dynamic>? item) {
    if (item == null) return '';
    final cat = item['category'] ??
        item['category_name'] ??
        (item['categories'] is Map ? item['categories']['name'] : null) ??
        item['primeCategory'] ??
        '';
    return cat.toString().trim();
  }

  void _onProductSelected(Map<String, dynamic>? product) {
    setState(() {
      _selectedProduct = product;
      _selectedVariant = null;
      _selectedSize = null;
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

  void _onVariantChanged(ItemVariant? variant) {
    setState(() {
      _selectedVariant = variant;
      _selectedSize = (variant != null && variant.sizes.isNotEmpty)
          ? variant.sizes.first
          : null;
    });
  }

  void _onSizeChanged(VariantSize? size) {
    setState(() {
      _selectedSize = size;
    });
  }

  List<ItemVariant> _getProductVariants(Map<String, dynamic> product) {
    final rawVars = (product['variants'] as List?) ?? [];
    if (rawVars.isNotEmpty) {
      return rawVars
          .map((v) => ItemVariant.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList();
    }
    // Fallback: items_size grouped by color/variant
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

  void _showConfirmationDialog() {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a product first.')),
      );
      return;
    }

    final qty = _inputQuantity;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quantity must be greater than zero.')),
      );
      return;
    }

    if (_adjustmentType == 'stock_out' && _projectedStock < 0 && _selectedReason != 'Stock Correction') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Stock Out quantity ($qty) exceeds current stock ($_currentStock). Use reason "Stock Correction" to allow negative adjustment.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.outlineVariant),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _adjustmentType == 'stock_in'
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _adjustmentType == 'stock_in'
                      ? const Color(0xFFBBF7D0)
                      : const Color(0xFFFED7AA),
                ),
              ),
              child: Icon(
                _adjustmentType == 'stock_in'
                    ? Icons.add_circle_outline_rounded
                    : Icons.remove_circle_outline_rounded,
                color: _adjustmentType == 'stock_in'
                    ? const Color(0xFF15803D)
                    : const Color(0xFFC2410C),
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Confirm Stock Adjustment',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Builder(
              builder: (context) {
                final pName = _selectedProduct!['name']?.toString() ?? '';
                final cName = _extractCategory(_selectedProduct);
                return _buildDialogRow('Product', cName.isNotEmpty ? '$pName : $cName' : pName);
              },
            ),
            if (_selectedVariant != null &&
                _selectedVariant!.color.isNotEmpty &&
                !['standard', 'default', 'none'].contains(_selectedVariant!.color.toLowerCase()))
              _buildDialogRow('Variant', _selectedVariant!.color),
            if (_selectedSize != null &&
                _selectedSize!.size.isNotEmpty &&
                !['standard', 'default', 'none', '-'].contains(_selectedSize!.size.toLowerCase()))
              _buildDialogRow('Size', _selectedSize!.size),
            _buildDialogRow('Direction', _adjustmentType == 'stock_in' ? 'STOCK IN (+)' : 'STOCK OUT (-)'),
            _buildDialogRow('Quantity', '$qty pcs'),
            _buildDialogRow('Reason', _selectedReason ?? 'N/A'),
            const Divider(height: 24),
            _buildDialogRow('Current Stock', '$_currentStock pcs'),
            _buildDialogRow('Projected Stock', '$_projectedStock pcs', isHighlight: true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogCtx);
              _submitAdjustment();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _adjustmentType == 'stock_in' ? Colors.green.shade700 : Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Apply Adjustment'),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogRow(String label, String value, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
              color: isHighlight ? AppTheme.primary : AppTheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  void _submitAdjustment() {
    final idempotencyKey = 'adj-${_selectedProduct!['id']}-${DateTime.now().millisecondsSinceEpoch}';
    final rate = double.tryParse(_rateController.text.trim());

    context.read<PurchaseBloc>().add(
          CreateStockAdjustmentEvent(
            itemId: _selectedProduct!['id'].toString(),
            itemSizeId: _selectedSize?.id,
            adjustmentType: _adjustmentType,
            quantity: _inputQuantity,
            purchaseRate: _adjustmentType == 'stock_in' ? rate : null,
            supplierId: _selectedSupplierId,
            reason: _selectedReason ?? 'Manual Adjustment',
            remarks: _remarksController.text.trim().isNotEmpty ? _remarksController.text.trim() : null,
            branch: BranchService().currentBranch,
            idempotencyKey: idempotencyKey,
          ),
        );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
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
    );
  }

  InputDecoration _modernInputDecoration({
    required String labelText,
    String? hintText,
    required IconData prefixIcon,
    BoxConstraints? prefixIconConstraints,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      labelStyle: GoogleFonts.inter(
        fontSize: 12.5,
        color: AppTheme.onSurfaceVariant,
      ),
      hintStyle: GoogleFonts.inter(
        fontSize: 12.5,
        color: AppTheme.outline,
      ),
      prefixIcon: Icon(
        prefixIcon,
        size: 18,
        color: AppTheme.onSurfaceVariant,
      ),
      prefixIconConstraints: prefixIconConstraints,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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

  Widget _buildStripHeader({
    required IconData icon,
    required String title,
    bool hasTopBorder = false,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        border: Border(
          top: hasTopBorder
              ? const BorderSide(color: AppTheme.outlineVariant)
              : BorderSide.none,
          bottom: const BorderSide(color: AppTheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppTheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<PurchaseBloc, PurchaseState>(
      listener: (context, state) {
        if (state.actionSuccessMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_outline, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(child: Text(state.actionSuccessMessage!)),
                ],
              ),
              backgroundColor: Colors.green.shade700,
            ),
          );
          // Refresh local inventory view
          _loadData();
          // Reset form fields
          _qtyController.text = '1';
          _rateController.clear();
          _remarksController.clear();
        } else if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.errorMessage!),
              backgroundColor: AppTheme.error,
            ),
          );
        }
      },
      child: Scaffold(
        backgroundColor: kLedgerHeaderColor,
        body: Column(
          children: [
            LedgerHeaderBar(
              title: 'Manual Stock Entry',
              icon: Icons.tune_rounded,
              actions: [
                IconButton(
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: kLedgerHeaderActionColor,
                  ),
                  tooltip: 'Refresh Inventory',
                  onPressed: () {
                    setState(() => _isLoadingInventory = true);
                    _loadData(forceRefresh: true);
                  },
                ),
              ],
            ),
            LedgerRoundedBody(
              child: _isLoadingInventory
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 800),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Merged Card 1: Product & Adjustment Details
                                Container(
                                  decoration: _cardDecoration(),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildStripHeader(
                                        icon: Icons.inventory_2_outlined,
                                        title: 'Product & Variant',
                                        trailing: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                              color: AppTheme.outlineVariant,
                                            ),
                                          ),
                                          child: Text(
                                            BranchService().currentBranch,
                                            style: GoogleFonts.inter(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: _buildProductSelectionCard(),
                                      ),
                                      _buildStripHeader(
                                        icon: Icons.tune_rounded,
                                        title: 'Adjustment Details',
                                        hasTopBorder: true,
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: _buildAdjustmentControlsCard(),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                // Card 2: Projected Preview & Submit
                                _buildPreviewAndSubmitCard(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductSelectionCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_inventory.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.amber.shade800, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No inventory products loaded yet. Tap reload to fetch.',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _isLoadingInventory = true);
                    _loadData(forceRefresh: true);
                  },
                  child: const Text('Reload'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        DropdownButtonFormField<String>(
          key: ValueKey('prod_dd_${_selectedProduct?['id']}'),
          initialValue: (_selectedProduct != null &&
                  _inventory.any(
                    (it) =>
                        it['id']?.toString() ==
                        _selectedProduct!['id']?.toString(),
                  ))
              ? _selectedProduct!['id']?.toString()
              : null,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14),
          decoration: _modernInputDecoration(
            labelText: 'Select Product *',
            hintText: 'Select a product',
            prefixIcon: Icons.inventory_2_outlined,
          ),
          isExpanded: true,
          items: _inventory.map((item) {
            final map = item as Map<String, dynamic>;
            final id = map['id']?.toString() ?? '';
            final name = map['name'] ?? 'Unnamed Product';
            final category = _extractCategory(map);
            final displayName = category.isNotEmpty ? '$name : $category' : name;
            return DropdownMenuItem<String>(
              value: id,
              child: Text(
                displayName,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.primary,
                ),
              ),
            );
          }).toList(),
          onChanged: (id) {
            if (id == null) {
              _onProductSelected(null);
              return;
            }
            final match = _inventory
                .where((it) => it['id']?.toString() == id)
                .firstOrNull;
            _onProductSelected(
              match != null ? Map<String, dynamic>.from(match as Map) : null,
            );
          },
          validator: (val) => val == null ? 'Please select a product' : null,
        ),
        if (_selectedProduct != null)
          Builder(
            builder: (context) {
              final variants = _getProductVariants(_selectedProduct!);

              final hasVariants = variants.length > 1 ||
                  (variants.length == 1 &&
                      variants.first.color.trim().isNotEmpty &&
                      !['standard', 'default', 'none', ''].contains(
                        variants.first.color.trim().toLowerCase(),
                      ));

              final sizes = _selectedVariant?.sizes ??
                  (variants.isNotEmpty ? variants.first.sizes : <VariantSize>[]);

              final hasSizes = sizes.isNotEmpty &&
                  !(sizes.length == 1 &&
                      (sizes.first.size.trim().isEmpty ||
                          sizes.first.size.trim() == '-' ||
                          ['standard', 'default', 'none', 'free size'].contains(
                            sizes.first.size.trim().toLowerCase(),
                          )));

              if (!hasVariants && !hasSizes) {
                return const SizedBox.shrink();
              }

              int variantIdx = 0;
              if (_selectedVariant != null) {
                final foundIdx = variants.indexWhere(
                  (v) =>
                      v == _selectedVariant ||
                      (v.color.isNotEmpty &&
                          v.color.toLowerCase() ==
                              _selectedVariant!.color.toLowerCase()) ||
                      (v.id.isNotEmpty && v.id == _selectedVariant!.id),
                );
                if (foundIdx >= 0 && foundIdx < variants.length) {
                  variantIdx = foundIdx;
                }
              }

              Widget buildVariantDropdown() {
                return DropdownButtonFormField<int>(
                  key: ValueKey('variant_dd_${_selectedProduct!['id']}'),
                  initialValue:
                      (variantIdx >= 0 && variantIdx < variants.length)
                          ? variantIdx
                          : 0,
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  decoration: _modernInputDecoration(
                    labelText: 'Variant *',
                    prefixIcon: Icons.palette_outlined,
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                  isExpanded: true,
                  items: variants.asMap().entries.map((entry) {
                    final color = entry.value.color.isNotEmpty
                        ? entry.value.color
                        : 'Default';
                    return DropdownMenuItem<int>(
                      value: entry.key,
                      child: Text(color, overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null && val >= 0 && val < variants.length) {
                      _onVariantChanged(variants[val]);
                    }
                  },
                );
              }

              Widget buildSizeDropdown() {
                final currentSizes = _selectedVariant?.sizes ?? sizes;
                int sizeIdx = 0;
                if (_selectedSize != null) {
                  final foundIdx = currentSizes.indexWhere(
                    (s) =>
                        s == _selectedSize ||
                        (s.size.isNotEmpty &&
                            s.size.toLowerCase() ==
                                _selectedSize!.size.toLowerCase()) ||
                        (s.id.isNotEmpty && s.id == _selectedSize!.id),
                  );
                  if (foundIdx >= 0 && foundIdx < currentSizes.length) {
                    sizeIdx = foundIdx;
                  }
                }

                return DropdownButtonFormField<int>(
                  key: ValueKey(
                    'size_dd_${_selectedProduct!['id']}_${_selectedVariant?.id ?? variantIdx}',
                  ),
                  initialValue:
                      (sizeIdx >= 0 && sizeIdx < currentSizes.length)
                          ? sizeIdx
                          : 0,
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  decoration: _modernInputDecoration(
                    labelText: 'Size *',
                    prefixIcon: Icons.straighten_outlined,
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                  isExpanded: true,
                  items: currentSizes.asMap().entries.map((entry) {
                    return DropdownMenuItem<int>(
                      value: entry.key,
                      child: Text(
                        entry.value.size,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null && val >= 0 && val < currentSizes.length) {
                      _onSizeChanged(currentSizes[val]);
                    }
                  },
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  if (hasVariants && hasSizes)
                    Row(
                      children: [
                        Expanded(child: buildVariantDropdown()),
                        const SizedBox(width: 10),
                        Expanded(child: buildSizeDropdown()),
                      ],
                    )
                  else if (hasVariants)
                    buildVariantDropdown()
                  else if (hasSizes)
                    buildSizeDropdown(),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildAdjustmentControlsCard() {
    final reasons =
        _adjustmentType == 'stock_in' ? _stockInReasons : _stockOutReasons;
    if (!reasons.contains(_selectedReason)) {
      _selectedReason = reasons.first;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Jelly toggle for Stock In / Stock Out
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                child: _StockJellyTogglePill(
                  label: 'Stock In (+)',
                  icon: Icons.add_circle_outline_rounded,
                  selected: _adjustmentType == 'stock_in',
                  activeColor: const Color(0xFF15803D),
                  onTap: () => setState(() => _adjustmentType = 'stock_in'),
                ),
              ),
              Expanded(
                child: _StockJellyTogglePill(
                  label: 'Stock Out (-)',
                  icon: Icons.remove_circle_outline_rounded,
                  selected: _adjustmentType == 'stock_out',
                  activeColor: const Color(0xFFC2410C),
                  onTap: () => setState(() => _adjustmentType = 'stock_out'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Quantity row with circular stepper buttons
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextFormField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                decoration: _modernInputDecoration(
                  labelText: 'Quantity *',
                  prefixIcon: Icons.numbers_outlined,
                ),
                style: GoogleFonts.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
                onChanged: (val) => setState(() {}),
                validator: (val) {
                  final n = int.tryParse(val?.trim() ?? '');
                  if (n == null || n <= 0) return 'Must be > 0';
                  return null;
                },
              ),
            ),
            const SizedBox(width: 8),
            _buildQtyCircleButton(
              icon: Icons.remove_rounded,
              onTap: () {
                final n = _inputQuantity;
                if (n > 1) {
                  setState(() => _qtyController.text = '${n - 1}');
                }
              },
            ),
            const SizedBox(width: 6),
            _buildQtyCircleButton(
              icon: Icons.add_rounded,
              onTap: () {
                final n = _inputQuantity;
                setState(() => _qtyController.text = '${n + 1}');
              },
            ),
          ],
        ),
        if (_adjustmentType == 'stock_in') ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _rateController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: _modernInputDecoration(
              labelText: 'Purchase Rate (₹ per unit) — Optional',
              prefixIcon: Icons.currency_rupee_rounded,
            ),
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          BlocBuilder<PurchaseBloc, PurchaseState>(
            builder: (context, state) {
              return DropdownButtonFormField<String>(
                key: ValueKey('supp_dd_$_selectedSupplierId'),
                initialValue: _selectedSupplierId,
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(14),
                decoration: _modernInputDecoration(
                  labelText: 'Supplier (Optional)',
                  prefixIcon: Icons.storefront_outlined,
                ),
                isExpanded: true,
                items: [
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Text('No Supplier Associated'),
                  ),
                  ...state.suppliers.map((s) {
                    return DropdownMenuItem<String>(
                      value: s['id']?.toString(),
                      child: Text(s['name']?.toString() ?? 'Supplier'),
                    );
                  }),
                ],
                onChanged: (val) => setState(() => _selectedSupplierId = val),
              );
            },
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('reason_dd_$_selectedReason'),
          initialValue: _selectedReason,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14),
          decoration: _modernInputDecoration(
            labelText: 'Adjustment Reason *',
            prefixIcon: Icons.help_outline_rounded,
          ),
          items: reasons.map((r) {
            return DropdownMenuItem<String>(value: r, child: Text(r));
          }).toList(),
          onChanged: (val) => setState(() => _selectedReason = val),
          validator: (val) => val == null ? 'Please select reason' : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _remarksController,
          maxLines: 2,
          decoration: _modernInputDecoration(
            labelText: 'Remarks / Audit Note',
            hintText: 'Enter optional internal notes for this adjustment',
            prefixIcon: Icons.notes_outlined,
          ),
          style: GoogleFonts.inter(
            fontSize: 13,
            color: AppTheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildQtyCircleButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.outlineVariant),
        ),
        child: Icon(icon, size: 19, color: AppTheme.primary),
      ),
    );
  }

  Widget _buildPreviewAndSubmitCard() {
    final cur = _currentStock;
    final qty = _inputQuantity;
    final proj = _projectedStock;
    final isIn = _adjustmentType == 'stock_in';
    final accentColor = isIn ? const Color(0xFF15803D) : const Color(0xFFC2410C);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.preview_outlined,
                size: 18,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Projected Stock Preview',
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatBox('Current', '$cur pcs', AppTheme.onSurfaceVariant),
                Icon(
                  isIn ? Icons.add_circle_rounded : Icons.remove_circle_rounded,
                  color: accentColor,
                  size: 22,
                ),
                _buildStatBox('Adjustment', '${isIn ? '+' : '-'}$qty pcs', accentColor),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppTheme.outline,
                  size: 18,
                ),
                _buildStatBox(
                  'Projected',
                  '$proj pcs',
                  proj < 0 ? AppTheme.error : AppTheme.primary,
                  isBold: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          BlocBuilder<PurchaseBloc, PurchaseState>(
            builder: (context, state) {
              return ElevatedButton(
                onPressed: state.isSubmitting ? null : _showConfirmationDialog,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  disabledBackgroundColor: AppTheme.outlineVariant,
                  disabledForegroundColor: AppTheme.onSurfaceVariant,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: state.isSubmitting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Applying...',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_rounded, size: 19),
                          const SizedBox(width: 8),
                          Text(
                            'Review & Apply',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${isIn ? '+' : '-'}$qty pcs',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatBox(String label, String value, Color color, {bool isBold = false}) {
    return Column(
      children: [
        Text(
          label.toUpperCase(),
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: GoogleFonts.outfit(
            fontSize: 15.5,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _StockJellyTogglePill extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _StockJellyTogglePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  State<_StockJellyTogglePill> createState() => _StockJellyTogglePillState();
}

class _StockJellyTogglePillState extends State<_StockJellyTogglePill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool selected = widget.selected;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.92 : (selected ? 1.02 : 1.0),
        duration: Duration(milliseconds: _pressed ? 90 : 260),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? widget.activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: widget.activeColor.withValues(alpha: 0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 16,
                color: selected ? Colors.white : AppTheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? Colors.white : AppTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
