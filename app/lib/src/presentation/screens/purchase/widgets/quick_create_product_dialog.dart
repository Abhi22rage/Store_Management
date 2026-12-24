import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

/// Fast creation dialog for unmatched products extracted from supplier purchase bills.
///
/// Immediately creates the product in inventory with 0 initial stock (since confirming
/// the purchase bill will properly credit and audit the inventory).
class QuickCreateProductDialog extends StatefulWidget {
  final String initialName;
  final String initialSku;
  final String initialSize;
  final String initialColour;
  final double initialPurchaseRate;
  final List<dynamic> categories;
  final String? branch;

  const QuickCreateProductDialog({
    super.key,
    required this.initialName,
    required this.initialSku,
    required this.initialSize,
    required this.initialColour,
    required this.initialPurchaseRate,
    required this.categories,
    this.branch,
  });

  @override
  State<QuickCreateProductDialog> createState() => _QuickCreateProductDialogState();
}

class _QuickCreateProductDialogState extends State<QuickCreateProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _apiService = ApiService();

  late TextEditingController _nameController;
  late TextEditingController _skuController;
  late TextEditingController _rateController;
  late TextEditingController _sellingPriceController;
  late TextEditingController _sizeController;
  late TextEditingController _colourController;

  String? _selectedCategory;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _skuController = TextEditingController(
      text: widget.initialSku.isNotEmpty
          ? widget.initialSku
          : 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    _rateController = TextEditingController(
      text: widget.initialPurchaseRate > 0 ? widget.initialPurchaseRate.toStringAsFixed(2) : '',
    );

    // Recommended default retail markup (30% above purchase rate)
    final markupPrice = widget.initialPurchaseRate > 0 ? widget.initialPurchaseRate * 1.35 : 0.0;
    _sellingPriceController = TextEditingController(
      text: markupPrice > 0 ? markupPrice.toStringAsFixed(2) : '',
    );

    _sizeController = TextEditingController(text: widget.initialSize);
    _colourController = TextEditingController(text: widget.initialColour);

    if (widget.categories.isNotEmpty) {
      final firstCat = widget.categories.first;
      _selectedCategory = firstCat is Map ? firstCat['name']?.toString() : firstCat.toString();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _rateController.dispose();
    _sellingPriceController.dispose();
    _sizeController.dispose();
    _colourController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final rate = double.tryParse(_rateController.text.trim()) ?? 0.0;
      final sellingPrice = double.tryParse(_sellingPriceController.text.trim()) ?? (rate * 1.3);
      final size = _sizeController.text.trim();
      final colour = _colourController.text.trim();
      final sku = _skuController.text.trim();

      final newItemPayload = {
        'name': _nameController.text.trim(),
        'category': _selectedCategory ?? 'Clothing',
        'primeCategory': _selectedCategory ?? 'Clothing',
        'price': rate, // Cost / purchase price
        'retailPrice': sellingPrice,
        'stock': 0, // Stock will be credited upon purchase confirmation
        'barcode': sku,
        'color': colour.isNotEmpty ? colour : 'Default',
        'size': size.isNotEmpty ? size : 'Standard',
        'branch': widget.branch ?? 'Main Store',
        'hasVariants': size.isNotEmpty || colour.isNotEmpty,
        'variants': [
          {
            'color': colour.isNotEmpty ? colour : 'Default',
            'sizes': [
              {
                'size': size.isNotEmpty ? size : 'Standard',
                'stock': 0,
                'cost_price': rate,
                'retail_price': sellingPrice,
                'barcode': sku,
              }
            ]
          }
        ],
      };

      final createdItem = await _apiService.createInventoryItem(
        newItemPayload,
        branch: widget.branch,
      );

      DataRepository().invalidateCache('inventory');

      if (mounted) {
        Navigator.of(context).pop(createdItem);
      }
    } catch (e) {
      setState(() {
        _isSaving = false;
        _errorMessage = 'Failed to create product: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580),
        padding: const EdgeInsets.all(28),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.add_box_outlined, color: AppTheme.primary, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Quick Add Product to Inventory',
                          style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Creates product master record; stock is credited upon bill confirmation',
                          style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: GoogleFonts.inter(fontSize: 12, color: Colors.red.shade900),
                        ),
                      ),
                    ],
                  ),
                ),

              // Fields
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Product Name *',
                  prefixIcon: const Icon(Icons.checkroom_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                validator: (val) => val == null || val.trim().isEmpty ? 'Product name is required' : null,
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  // Category Dropdown
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedCategory,
                      decoration: InputDecoration(
                        labelText: 'Category',
                        prefixIcon: const Icon(Icons.category_outlined),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: widget.categories.map((c) {
                        final catName = c is Map ? c['name']?.toString() ?? '' : c.toString();
                        return DropdownMenuItem(value: catName, child: Text(catName));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedCategory = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // SKU
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _skuController,
                      decoration: InputDecoration(
                        labelText: 'SKU / Barcode',
                        prefixIcon: const Icon(Icons.qr_code),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  // Size
                  Expanded(
                    child: TextFormField(
                      controller: _sizeController,
                      decoration: InputDecoration(
                        labelText: 'Size (e.g. M, 32)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Colour
                  Expanded(
                    child: TextFormField(
                      controller: _colourController,
                      decoration: InputDecoration(
                        labelText: 'Colour (e.g. Navy)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  // Purchase Rate
                  Expanded(
                    child: TextFormField(
                      controller: _rateController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Purchase Rate (₹) *',
                        prefixIcon: const Icon(Icons.currency_rupee),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Rate required';
                        if (double.tryParse(val.trim()) == null) return 'Invalid number';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Selling Price
                  Expanded(
                    child: TextFormField(
                      controller: _sellingPriceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Retail Price (₹) *',
                        prefixIcon: const Icon(Icons.sell_outlined),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Selling price required';
                        if (double.tryParse(val.trim()) == null) return 'Invalid number';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _handleSave,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check, size: 18),
                    label: Text(_isSaving ? 'Saving...' : 'Add to Master Inventory'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
