import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/presentation/common/success_popup.dart';

class ManualStockUploadSheet extends StatefulWidget {
  final VoidCallback? onSuccess;

  const ManualStockUploadSheet({super.key, this.onSuccess});

  @override
  State<ManualStockUploadSheet> createState() => _ManualStockUploadSheetState();
}

class _ManualStockUploadSheetState extends State<ManualStockUploadSheet> {
  final _apiService = ApiService();
  final _repository = DataRepository();

  List<dynamic> _inventoryItems = [];
  bool _isLoadingInventory = true;
  bool _isSubmitting = false;

  String _note = '';
  final List<Map<String, dynamic>> _uploadItems = [];

  @override
  void initState() {
    super.initState();

    final branch = BranchService().currentBranch;
    final cached = _repository.getCachedInventory(branch);
    if (cached != null && cached.isNotEmpty) {
      _inventoryItems = cached;
      _isLoadingInventory = false;
    }

    _loadInventory();
    _addRow(); // Start with one empty row
  }

  Future<void> _loadInventory() async {
    try {
      final branch = BranchService().currentBranch;
      final items = await _repository
          .getInventory(branch: branch)
          .timeout(const Duration(seconds: 6), onTimeout: () => _inventoryItems);
      if (mounted) {
        setState(() {
          _inventoryItems = items;
          _isLoadingInventory = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingInventory = false);
      }
    }
  }

  void _addRow() {
    setState(() {
      _uploadItems.add({
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'itemId': null,
        'name': '',
        'quantity': 1,
        'costPrice': null, // optional
      });
    });
  }

  void _removeRow(int index) {
    setState(() => _uploadItems.removeAt(index));
  }

  bool get _canSubmit =>
      !_isSubmitting &&
      _uploadItems.isNotEmpty &&
      _uploadItems.every((r) => r['itemId'] != null && (r['quantity'] as int) > 0);

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);

    try {
      final branch = BranchService().currentBranch;
      await _apiService.uploadManualStock(
        _uploadItems,
        branch: branch,
        note: _note.trim().isEmpty ? null : _note.trim(),
      );

      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess?.call();
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const SuccessPopup(message: 'Stock uploaded successfully!'),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      padding: EdgeInsets.fromLTRB(
        24, 24, 24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: AppTheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.upload_rounded, color: AppTheme.onPrimaryContainer, size: 22),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quick Stock Upload',
                      style: GoogleFonts.manrope(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primary,
                      ),
                    ),
                    Text(
                      'Manually add received stock to inventory',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Note field
            TextField(
              decoration: InputDecoration(
                labelText: 'Note / Memo (optional)',
                hintText: 'e.g. Cash purchase from local vendor',
                prefixIcon: const Icon(Icons.notes_rounded),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: AppTheme.surfaceContainerLow,
              ),
              onChanged: (v) => _note = v,
            ),

            const SizedBox(height: 24),

            // Section header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ITEMS TO UPLOAD',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.secondary,
                    letterSpacing: 1.5,
                  ),
                ),
                TextButton.icon(
                  onPressed: _addRow,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('ADD ROW'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.primary,
                    textStyle: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            if (_isLoadingInventory)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_uploadItems.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Tap "ADD ROW" to start',
                    style: GoogleFonts.inter(color: AppTheme.outline),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < _uploadItems.length; i++) ...[
                    if (i > 0) const Divider(height: 24),
                    _StockUploadRow(
                      key: ValueKey(_uploadItems[i]['id']),
                      rowData: _uploadItems[i],
                      inventoryItems: _inventoryItems,
                      onDelete: _uploadItems.length > 1 ? () => _removeRow(i) : null,
                      onChanged: (updated) {
                        setState(() => _uploadItems[i] = updated);
                      },
                    ),
                  ],
                ],
              ),

            const SizedBox(height: 28),

            // Submit button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _canSubmit ? _submit : null,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  _isSubmitting ? 'UPLOADING...' : 'UPLOAD TO INVENTORY',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w800, letterSpacing: 1.0),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  disabledBackgroundColor: AppTheme.surfaceContainerHigh,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Individual row widget ────────────────────────────────────────────────────

class _StockUploadRow extends StatefulWidget {
  final Map<String, dynamic> rowData;
  final List<dynamic> inventoryItems;
  final VoidCallback? onDelete;
  final Function(Map<String, dynamic>) onChanged;

  const _StockUploadRow({
    super.key,
    required this.rowData,
    required this.inventoryItems,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  State<_StockUploadRow> createState() => _StockUploadRowState();
}

class _StockUploadRowState extends State<_StockUploadRow> {
  late TextEditingController _qtyController;
  late TextEditingController _costController;
  List<ItemVariant> _variants = [];
  ItemVariant? _selectedVariant;
  VariantSize? _selectedSize;

  @override
  void initState() {
    super.initState();
    _qtyController = TextEditingController(text: widget.rowData['quantity'].toString());
    _costController = TextEditingController(
      text: widget.rowData['costPrice']?.toString() ?? '',
    );
    if (widget.rowData['itemId'] != null) {
      final Map<String, dynamic> inv = widget.inventoryItems.firstWhere(
        (e) => e['id'] == widget.rowData['itemId'],
        orElse: () => <String, dynamic>{},
      );
      if (inv.isNotEmpty) {
        _variants = _getProductVariants(inv);
        if (_variants.isNotEmpty) {
          _selectedVariant = _variants.first;
          if (_selectedVariant!.sizes.isNotEmpty) {
            _selectedSize = _selectedVariant!.sizes.first;
          }
        }
      }
    }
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

  @override
  void dispose() {
    _qtyController.dispose();
    _costController.dispose();
    super.dispose();
  }

  void _notify() {
    final updated = Map<String, dynamic>.from(widget.rowData);
    updated['quantity'] = int.tryParse(_qtyController.text) ?? 1;
    final cost = double.tryParse(_costController.text);
    updated['costPrice'] = cost;
    if (_selectedVariant != null) {
      updated['variant'] = _selectedVariant!.color;
    }
    if (_selectedSize != null) {
      updated['size'] = _selectedSize!.size;
      updated['itemSizeId'] = _selectedSize!.id;
    }
    widget.onChanged(updated);
  }

  void _onProductSelected(String? itemId) {
    if (itemId == null) return;
    final Map<String, dynamic> inv = widget.inventoryItems.firstWhere(
      (e) => e['id'] == itemId,
      orElse: () => <String, dynamic>{},
    );
    if (inv.isEmpty) return;

    _variants = _getProductVariants(inv);
    _selectedVariant = _variants.isNotEmpty ? _variants.first : null;
    _selectedSize = (_selectedVariant != null && _selectedVariant!.sizes.isNotEmpty)
        ? _selectedVariant!.sizes.first
        : null;

    final price = _selectedSize != null && _selectedSize!.costPrice > 0
        ? _selectedSize!.costPrice
        : (inv['price'] as num?)?.toDouble();
    if (price != null && price > 0) {
      _costController.text = price.toStringAsFixed(2);
    }

    final updated = Map<String, dynamic>.from(widget.rowData);
    updated['itemId'] = itemId;
    updated['name'] = inv['name'];
    updated['costPrice'] = price;
    if (_selectedVariant != null) {
      updated['variant'] = _selectedVariant!.color;
    }
    if (_selectedSize != null) {
      updated['size'] = _selectedSize!.size;
      updated['itemSizeId'] = _selectedSize!.id;
    }
    widget.onChanged(updated);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: widget.rowData['itemId'],
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Select Product',
                  isDense: true,
                  filled: true,
                  fillColor: AppTheme.surfaceContainerLow,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: widget.inventoryItems.map<DropdownMenuItem<String>>((item) {
                  final name = item['name'] ?? 'Product';
                  final cat = item['category'] ??
                      item['category_name'] ??
                      (item['categories'] is Map ? item['categories']['name'] : null) ??
                      item['primeCategory'] ??
                      '';
                  final catStr = cat.toString().trim().isNotEmpty ? ' • Category: ${cat.toString().trim()}' : '';
                  return DropdownMenuItem<String>(
                    value: item['id'],
                    child: Text(
                      '$name$catStr',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontSize: 14),
                    ),
                  );
                }).toList(),
                onChanged: _onProductSelected,
              ),
            ),
            if (widget.onDelete != null) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: AppTheme.error),
                onPressed: widget.onDelete,
              ),
            ],
          ],
        ),
        if (_variants.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<ItemVariant>(
                  key: ValueKey('sheet_var_${widget.rowData['itemId']}_${_selectedVariant?.id}'),
                  initialValue: _variants.contains(_selectedVariant) ? _selectedVariant : _variants.first,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Variant',
                    isDense: true,
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLow,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: _variants.map((v) {
                    return DropdownMenuItem<ItemVariant>(
                      value: v,
                      child: Text(
                        v.color.isNotEmpty ? v.color : 'Default',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(fontSize: 13),
                      ),
                    );
                  }).toList(),
                  onChanged: (v) {
                    setState(() {
                      _selectedVariant = v;
                      _selectedSize = (v != null && v.sizes.isNotEmpty) ? v.sizes.first : null;
                      if (_selectedSize != null && _selectedSize!.costPrice > 0) {
                        _costController.text = _selectedSize!.costPrice.toStringAsFixed(2);
                      }
                    });
                    _notify();
                  },
                ),
              ),
              if (_selectedVariant != null && _selectedVariant!.sizes.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<VariantSize>(
                    key: ValueKey('sheet_sz_${widget.rowData['itemId']}_${_selectedVariant?.id}_${_selectedSize?.id}'),
                    initialValue: _selectedVariant!.sizes.contains(_selectedSize)
                        ? _selectedSize
                        : _selectedVariant!.sizes.first,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Size',
                      isDense: true,
                      filled: true,
                      fillColor: AppTheme.surfaceContainerLow,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: _selectedVariant!.sizes.map((sz) {
                      return DropdownMenuItem<VariantSize>(
                        value: sz,
                        child: Text(
                          'Size: ${sz.size}',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(fontSize: 13),
                        ),
                      );
                    }).toList(),
                    onChanged: (sz) {
                      setState(() {
                        _selectedSize = sz;
                        if (sz != null && sz.costPrice > 0) {
                          _costController.text = sz.costPrice.toStringAsFixed(2);
                        }
                      });
                      _notify();
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            // Qty
            Expanded(
              child: TextField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Qty Received',
                  isDense: true,
                  filled: true,
                  fillColor: AppTheme.surfaceContainerLow,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (_) => _notify(),
              ),
            ),
            const SizedBox(width: 12),
            // Cost price (optional)
            Expanded(
              child: TextField(
                controller: _costController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Cost Price (optional)',
                  prefixText: '₹',
                  isDense: true,
                  filled: true,
                  fillColor: AppTheme.surfaceContainerLow,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (_) => _notify(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
