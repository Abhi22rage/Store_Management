import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';

class AddPurchaseScreen extends StatefulWidget {
  final Future<List<dynamic>> Function()? inventoryLoader;

  const AddPurchaseScreen({super.key, this.inventoryLoader});

  /// Generates default purchase invoice number `NP-DDMM-001`, incrementing the
  /// 3-digit serial from existing purchases matching the same `NP-DDMM-` prefix.
  static String generateDefaultInvoiceNo(
    DateTime date,
    Iterable<dynamic> existingPurchases,
  ) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final prefix = 'NP-$dd$mm-';

    var maxSerial = 0;
    for (final raw in existingPurchases) {
      if (raw is! Map) continue;
      final inv = (raw['purchaseNumber'] ??
              raw['invoiceNo'] ??
              raw['invoice_no'] ??
              '')
          .toString()
          .trim()
          .toUpperCase();
      if (!inv.startsWith(prefix)) continue;
      final suffix = inv.substring(prefix.length);
      final match = RegExp(r'^(\d+)$').firstMatch(suffix);
      if (match != null) {
        final serial = int.tryParse(match.group(1)!) ?? 0;
        if (serial > maxSerial) maxSerial = serial;
      }
    }
    final nextSerial = (maxSerial + 1).toString().padLeft(3, '0');
    return '$prefix$nextSerial';
  }

  /// Ensures every invoice number starts with `NP-` (without duplicating `NP-`).
  /// Falls back to [generateDefaultInvoiceNo] when the input is blank.
  static String formatInvoiceNo(
    String rawInput, {
    required DateTime date,
    required Iterable<dynamic> existingPurchases,
  }) {
    var trimmed = rawInput.trim();
    while (trimmed.toUpperCase().startsWith('NP-')) {
      trimmed = trimmed.substring(3).trimLeft();
    }
    if (trimmed.isEmpty) {
      return generateDefaultInvoiceNo(date, existingPurchases);
    }
    return 'NP-$trimmed';
  }

  @override
  State<AddPurchaseScreen> createState() => _AddPurchaseScreenState();
}

class _AddPurchaseScreenState extends State<AddPurchaseScreen> {
  final _formKey = GlobalKey<FormState>();
  final DataRepository _repository = DataRepository();

  String? _selectedSupplierId;
  final String _selectedBranch = 'Main Store';
  DateTime _purchaseDate = DateTime.now();
  final TextEditingController _invoiceNoController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  static const String _noSupplierValue = '__no_supplier__';

  final List<Map<String, dynamic>> _lineItems = [];

  double _discount = 0.0;
  double _additionalCharges = 0.0;
  final TextEditingController _discountController = TextEditingController(
    text: '0',
  );
  final TextEditingController _additionalChargesController =
      TextEditingController(text: '0');

  String _paymentMethod = 'Cash';
  String _paymentStatus = 'Unpaid'; // 'Unpaid', 'Paid', 'Partial'
  double _partialAmount = 0.0;
  final TextEditingController _partialAmountController = TextEditingController();

  List<dynamic> _inventoryItems = [];
  bool _isLoadingInventory = true;
  XFile? _billFile;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _addLineItem();
  }

  @override
  void dispose() {
    _invoiceNoController.dispose();
    _notesController.dispose();
    _discountController.dispose();
    _additionalChargesController.dispose();
    _partialAmountController.dispose();
    for (final item in _lineItems) {
      _disposeLineItemControllers(item);
    }
    super.dispose();
  }

  void _disposeLineItemControllers(Map<String, dynamic> item) {
    (item['sizeCtrl'] as TextEditingController?)?.dispose();
    (item['colourCtrl'] as TextEditingController?)?.dispose();
    (item['qtyCtrl'] as TextEditingController?)?.dispose();
    (item['rateCtrl'] as TextEditingController?)?.dispose();
  }

  void _syncRowControllers(Map<String, dynamic> item) {
    final sizeText = (item['size'] ?? '').toString();
    final colourText = (item['colour'] ?? '').toString();
    final price = (item['unitPrice'] as num?)?.toDouble() ?? 0.0;
    final rateText = price == 0
        ? ''
        : (price == price.roundToDouble()
              ? price.toInt().toString()
              : price.toString());

    (item['sizeCtrl'] as TextEditingController?)?.text = sizeText;
    (item['colourCtrl'] as TextEditingController?)?.text = colourText;
    (item['rateCtrl'] as TextEditingController?)?.text = rateText;
  }

  Future<void> _loadInitialData() async {
    context.read<PurchaseBloc>().add(const FetchSuppliers());
    try {
      final items = widget.inventoryLoader != null
          ? await widget.inventoryLoader!()
          : await _repository.getInventory(
              branch: BranchService().currentBranch,
            );
      if (mounted) {
        setState(() {
          _inventoryItems = items;
          _isLoadingInventory = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingInventory = false);
    }
  }

  void _addLineItem() {
    setState(() {
      _lineItems.add({
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'itemId': null,
        'itemName': '',
        'size': '',
        'colour': '',
        'quantity': 1,
        'unitPrice': 0.0,
        'discount': 0.0,
        'subtotal': 0.0,
        'sizeCtrl': TextEditingController(),
        'colourCtrl': TextEditingController(),
        'qtyCtrl': TextEditingController(text: '1'),
        'rateCtrl': TextEditingController(),
      });
    });
  }

  void _removeLineItem(int index) {
    if (_lineItems.length <= 1) return;
    setState(() {
      final removed = _lineItems.removeAt(index);
      _disposeLineItemControllers(removed);
    });
  }

  void _updateLineItemTotal(int index) {
    final item = _lineItems[index];
    final qty = (item['quantity'] as num?)?.toInt() ?? 1;
    final rate = (item['unitPrice'] as num?)?.toDouble() ?? 0.0;
    final disc = (item['discount'] as num?)?.toDouble() ?? 0.0;
    item['subtotal'] = (qty * rate) - disc;
    setState(() {});
  }

  List<ItemVariant> _getProductVariants(Map<String, dynamic> product) {
    final rawVars = product['variants'];
    if (rawVars is List && rawVars.isNotEmpty) {
      final List<ItemVariant> parsed = [];
      for (final v in rawVars) {
        try {
          if (v is ItemVariant) {
            parsed.add(v);
          } else if (v is Map) {
            final vMap = Map<String, dynamic>.from(v);
            final rawSizes = vMap['sizes'];
            if (rawSizes is List) {
              vMap['sizes'] = rawSizes
                  .where((s) => s is Map || s is VariantSize)
                  .map((s) => s is VariantSize ? s.toJson() : Map<String, dynamic>.from(s as Map))
                  .toList();
            } else {
              vMap['sizes'] = <dynamic>[];
            }
            parsed.add(ItemVariant.fromJson(vMap));
          }
        } catch (e) {
          debugPrint('[AddPurchase] Skipping malformed variant: $e');
        }
      }
      if (parsed.isNotEmpty) return parsed;
    }
    if (product['items_size'] is List &&
        (product['items_size'] as List).isNotEmpty) {
      final relSizes = product['items_size'] as List;
      final Map<String, List<VariantSize>> colorMap = {};
      for (var s in relSizes) {
        if (s is Map) {
          try {
            final sMap = Map<String, dynamic>.from(s);
            final rawColor =
                (sMap['variant_name'] ??
                        sMap['color'] ??
                        sMap['name'] ??
                        product['color'] ??
                        'Standard')
                    .toString()
                    .trim();
            final colorKey = rawColor.isNotEmpty ? rawColor : 'Standard';
            colorMap
                .putIfAbsent(colorKey, () => [])
                .add(VariantSize.fromJson(sMap));
          } catch (e) {
            debugPrint('[AddPurchase] Skipping malformed item size: $e');
          }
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

  String _formatProductLabel(dynamic inv) {
    final name = (inv['name'] ?? inv['item_name'] ?? 'Product').toString().trim();
    final cat = inv['category'] ??
        inv['category_name'] ??
        (inv['categories'] is Map ? inv['categories']['name'] : null) ??
        inv['primeCategory'] ??
        '';
    final catStr = cat.toString().trim();
    return catStr.isNotEmpty ? '$name ($catStr)' : name;
  }

  List<DropdownMenuItem<String>> _buildProductDropdownItems() {
    final List<DropdownMenuItem<String>> items = [];
    final Set<String> seenIds = {};
    for (final inv in _inventoryItems) {
      if (inv is! Map) continue;
      final id = (inv['id'] ?? inv['item_id'])?.toString().trim() ?? '';
      if (id.isEmpty || !seenIds.add(id)) continue;
      items.add(
        DropdownMenuItem<String>(
          value: id,
          child: Text(
            _formatProductLabel(inv),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return items;
  }

  void _onProductChanged(int index, String? val) {
    if (val == null || val.trim().isEmpty) return;
    final cleanVal = val.trim();
    Map<String, dynamic> matchMap = <String, dynamic>{};
    for (final it in _inventoryItems) {
      if (it is Map &&
          (it['id'] ?? it['item_id'])?.toString().trim() == cleanVal) {
        matchMap = Map<String, dynamic>.from(it);
        break;
      }
    }
    final cat = matchMap['category'] ??
        matchMap['category_name'] ??
        (matchMap['categories'] is Map ? matchMap['categories']['name'] : null) ??
        matchMap['primeCategory'] ??
        '';

    List<ItemVariant> variants = [];
    try {
      if (matchMap.isNotEmpty) {
        variants = _getProductVariants(matchMap);
      }
    } catch (e) {
      debugPrint('[AddPurchase] Variant parse fallback for $cleanVal: $e');
    }

    final defaultVariant = variants.isNotEmpty ? variants.first : null;
    final defaultSize =
        (defaultVariant != null && defaultVariant.sizes.isNotEmpty)
        ? defaultVariant.sizes.first
        : null;

    final double cost = defaultSize != null && defaultSize.costPrice > 0
        ? defaultSize.costPrice
        : (double.tryParse(
                (matchMap['costPrice'] ?? matchMap['price'] ?? 0).toString(),
              ) ??
              0.0);

    setState(() {
      final item = _lineItems[index];
      item['itemId'] = cleanVal;
      item['itemName'] = (matchMap['name'] ?? matchMap['item_name'] ?? 'Product').toString();
      item['category'] = cat.toString();
      item['variants'] = variants;
      item['selectedVariant'] = defaultVariant;
      item['selectedSize'] = defaultSize;
      item['colour'] = defaultVariant?.color ?? '';
      item['size'] = defaultSize?.size ?? '';
      item['unitPrice'] = cost;
      _syncRowControllers(item);
    });
    _updateLineItemTotal(index);
  }

  void _onVariantChanged(int index, ItemVariant? newVariant) {
    setState(() {
      final item = _lineItems[index];
      item['selectedVariant'] = newVariant;
      item['colour'] = newVariant?.color ?? '';
      final newSize = (newVariant != null && newVariant.sizes.isNotEmpty)
          ? newVariant.sizes.first
          : null;
      item['selectedSize'] = newSize;
      item['size'] = newSize?.size ?? '';
      if (newSize != null && newSize.costPrice > 0) {
        item['unitPrice'] = newSize.costPrice;
      }
      _syncRowControllers(item);
    });
    _updateLineItemTotal(index);
  }

  void _onSizeChanged(int index, VariantSize? newSize) {
    setState(() {
      final item = _lineItems[index];
      item['selectedSize'] = newSize;
      item['size'] = newSize?.size ?? '';
      if (newSize != null && newSize.costPrice > 0) {
        item['unitPrice'] = newSize.costPrice;
      }
      _syncRowControllers(item);
    });
    _updateLineItemTotal(index);
  }

  double get _subTotal => _lineItems.fold(
    0.0,
    (sum, item) => sum + ((item['subtotal'] as num?)?.toDouble() ?? 0.0),
  );
  double get _grandTotal =>
      (_subTotal - _discount + _additionalCharges).clamp(0.0, double.infinity);
  double get _effectivePartialAmount => _paymentStatus == 'Partial'
      ? _partialAmount.clamp(0.0, _grandTotal)
      : 0.0;
  double get _balanceDue =>
      (_grandTotal - _effectivePartialAmount).clamp(0.0, double.infinity);
  int get _totalQuantity => _lineItems.fold(
    0,
    (sum, item) => sum + ((item['quantity'] as num?)?.toInt() ?? 0),
  );

  Future<void> _pickBillImage() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.single;
      final bytes = await file.readAsBytes();
      final ext = file.name.contains('.')
          ? file.name.split('.').last.toLowerCase()
          : 'jpg';
      final mime = ext == 'pdf'
          ? 'application/pdf'
          : 'image/${ext == 'jpg' ? 'jpeg' : ext}';
      final xFile = XFile.fromData(
        bytes,
        name: file.name,
        mimeType: mime,
      );
      if (mounted) {
        setState(() => _billFile = xFile);
      }
    }
  }

  void _savePurchase({required bool confirmImmediately}) {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedSupplierId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a supplier.')),
      );
      return;
    }

    final validItems = _lineItems
        .where(
          (it) =>
              it['itemId'] != null && it['itemId'].toString().trim().isNotEmpty,
        )
        .toList();
    if (validItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one valid product line item.'),
        ),
      );
      return;
    }

    final existingPurchases = context.read<PurchaseBloc>().state.purchases;
    final invoiceNo = AddPurchaseScreen.formatInvoiceNo(
      _invoiceNoController.text,
      date: _purchaseDate,
      existingPurchases: existingPurchases,
    );

    final String? resolvedSupplierId =
        _selectedSupplierId == _noSupplierValue ? null : _selectedSupplierId;

    final purchasePayload = {
      'supplierId': resolvedSupplierId,
      'invoiceNo': invoiceNo,
      'purchaseNumber': invoiceNo,
      'date': _purchaseDate.toIso8601String(),
      'paymentMethod': _paymentMethod,
      'paymentStatus': _paymentStatus,
      'paidAmount': _paymentStatus == 'Partial'
          ? _effectivePartialAmount
          : (_paymentStatus == 'Paid' ? _grandTotal : 0.0),
      'discount': _discount,
      'additionalCharges': _additionalCharges,
      'grandTotal': _grandTotal,
      'totalQuantity': _totalQuantity,
      'status': confirmImmediately ? 'Confirmed' : 'Draft',
      'purchaseType': 'manual',
      'notes': _notesController.text.trim(),
      'items': validItems.map((it) {
        return {
          'itemId': it['itemId'],
          'itemName': it['itemName'],
          'size': it['size'],
          'colour': it['colour'],
          'quantity': it['quantity'],
          'unitPrice': it['unitPrice'],
          'discount': it['discount'],
          'subtotal': it['subtotal'],
        };
      }).toList(),
    };

    context.read<PurchaseBloc>().add(
      AddPurchaseOrder(
        purchase: purchasePayload,
        branch: _selectedBranch,
        billFile: _billFile,
      ),
    );
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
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

  InputDecoration _modernDecoration({
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
    BoxConstraints? prefixIconConstraints,
    String? prefixText,
    TextStyle? prefixStyle,
    FloatingLabelBehavior? floatingLabelBehavior,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 12,
    ),
    Color fillColor = Colors.white,
    double radius = 14,
  }) {
    const borderSide = BorderSide(color: AppTheme.outlineVariant);
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      floatingLabelBehavior: floatingLabelBehavior,
      labelStyle: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppTheme.onSurfaceVariant,
      ),
      hintStyle: GoogleFonts.inter(
        fontSize: 12.5,
        color: AppTheme.onSurfaceVariant.withValues(alpha: 0.7),
      ),
      prefixIcon: prefixIcon,
      prefixIconConstraints: prefixIconConstraints,
      prefixText: prefixText,
      prefixStyle: prefixStyle,
      filled: true,
      fillColor: fillColor,
      isDense: true,
      contentPadding: contentPadding,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: borderSide,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: borderSide,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.25),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: const BorderSide(color: AppTheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: const BorderSide(color: AppTheme.error, width: 1.25),
      ),
    );
  }

  Widget _buildStripHeader(
    IconData icon,
    String title, {
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Icon(icon, size: 16, color: AppTheme.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.onSurfaceVariant,
              letterSpacing: 0.9,
            ),
          ),
        ),
        ?trailing,
      ],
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
          context.pop();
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
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded, color: AppTheme.primary),
            onPressed: () => context.pop(),
          ),
          title: Text(
            'NEW PURCHASE ORDER',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
              letterSpacing: 1.4,
            ),
          ),
          actions: [
            if (_billFile != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: Color(0xFF047857),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Bill Attached',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF047857),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: _isLoadingInventory
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, constraints) {
                  final isMobile = constraints.maxWidth < 700;
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      isMobile ? 16 : 20,
                      12,
                      isMobile ? 16 : 20,
                      28,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildDetailsAndItemsCard(isMobile: isMobile),
                              const SizedBox(height: 14),
                              _buildChargesAndSummaryCard(isMobile: isMobile),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildDetailsAndItemsCard({required bool isMobile}) {
    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeaderSection(isMobile: isMobile),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Divider(height: 1, color: AppTheme.outlineVariant),
          ),
          _buildLineItemsSection(isMobile: isMobile),
        ],
      ),
    );
  }

  Widget _buildHeaderSection({required bool isMobile}) {
    final supplierField = BlocBuilder<PurchaseBloc, PurchaseState>(
      builder: (context, state) {
        return DropdownButtonFormField<String>(
          initialValue: _selectedSupplierId,
          decoration: _modernDecoration(
            labelText: 'Supplier *',
            prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
          ),
          isExpanded: true,
          items: [
            DropdownMenuItem<String>(
              value: _noSupplierValue,
              child: Text(
                'No Suppliers associated',
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  color: AppTheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            ...state.suppliers.map((s) {
              final id = s['id']?.toString() ?? '';
              final name = (s['name'] ?? '').toString().trim();
              final business =
                  (s['businessName'] ?? s['business_name'] ?? '')
                      .toString()
                      .trim();
              final label = business.isNotEmpty
                  ? (name.isNotEmpty ? '$business ($name)' : business)
                  : (name.isNotEmpty ? name : 'Supplier');
              return DropdownMenuItem<String>(
                value: id,
                child: Text(label, overflow: TextOverflow.ellipsis),
              );
            }),
          ],
          onChanged: (val) => setState(() => _selectedSupplierId = val),
          validator: (val) => val == null ? 'Select supplier' : null,
        );
      },
    );

    final invoiceNoField = BlocBuilder<PurchaseBloc, PurchaseState>(
      buildWhen: (prev, curr) => prev.purchases != curr.purchases,
      builder: (context, state) {
        final defaultInv = AddPurchaseScreen.generateDefaultInvoiceNo(
          _purchaseDate,
          state.purchases,
        );
        return TextFormField(
          controller: _invoiceNoController,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.primary,
          ),
          decoration: _modernDecoration(
            labelText: 'Invoice / Bill No.',
            hintText: defaultInv.substring(3),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            prefixIcon: const Icon(Icons.tag_outlined, size: 18),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 34,
              minHeight: 34,
            ),
            prefixText: 'NP-',
            prefixStyle: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
        );
      },
    );

    final purchaseDateField = InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: _purchaseDate,
          firstDate: DateTime(2020),
          lastDate: DateTime.now().add(const Duration(days: 30)),
        );
        if (picked != null) {
          final now = DateTime.now();
          setState(
            () => _purchaseDate = DateTime(
              picked.year,
              picked.month,
              picked.day,
              now.hour,
              now.minute,
              now.second,
              now.millisecond,
            ),
          );
        }
      },
      child: InputDecorator(
        decoration: _modernDecoration(
          labelText: 'Purchase Date',
          prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(
          DateFormat('dd MMM yyyy').format(_purchaseDate),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppTheme.onSurface,
          ),
        ),
      ),
    );

    final paymentModeField = DropdownButtonFormField<String>(
      initialValue: _paymentMethod,
      decoration: _modernDecoration(
        labelText: 'Payment Mode',
        prefixIcon: const Icon(Icons.payment_outlined, size: 20),
      ),
      isExpanded: true,
      items: ['Cash', 'UPI', 'Bank Transfer', 'Cheque', 'Credit']
          .map(
            (m) => DropdownMenuItem(
              value: m,
              child: Text(m, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) setState(() => _paymentMethod = val);
      },
    );

    final paymentStatusField = DropdownButtonFormField<String>(
      initialValue: _paymentStatus,
      decoration: _modernDecoration(
        labelText: 'Payment Status',
        prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 20),
      ),
      isExpanded: true,
      items: ['Unpaid', 'Paid', 'Partial']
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
            _paymentStatus = val;
            if (val != 'Partial') {
              _partialAmount = 0.0;
              _partialAmountController.clear();
            }
          });
        }
      },
    );

    final Widget? partialAmountField = _paymentStatus == 'Partial'
        ? TextFormField(
            controller: _partialAmountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            decoration: _modernDecoration(
              labelText: 'Partial Amount (₹) (Optional)',
              hintText: 'Enter amount paid now if any',
              prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 20),
            ),
            onChanged: (val) {
              setState(
                () => _partialAmount = double.tryParse(val.trim()) ?? 0.0,
              );
            },
            validator: (val) {
              final raw = (val ?? '').trim();
              if (raw.isEmpty) return null;
              final parsed = double.tryParse(raw);
              if (parsed == null || parsed < 0) {
                return 'Enter a valid partial amount';
              }
              if (_grandTotal > 0 && parsed > _grandTotal + 0.009) {
                return 'Cannot exceed ₹${_grandTotal.toStringAsFixed(2)}';
              }
              return null;
            },
          )
        : null;

    final hasBill = _billFile != null;
    final attachBillButton = OutlinedButton.icon(
      onPressed: _pickBillImage,
      icon: Icon(
        hasBill ? Icons.check_circle_rounded : Icons.attach_file_rounded,
        size: 18,
      ),
      label: Text(
        hasBill ? 'Bill Attached' : 'Attach Bill (Img/PDF)',
        style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: hasBill ? const Color(0xFF047857) : AppTheme.primary,
        backgroundColor: hasBill ? const Color(0xFFECFDF5) : Colors.white,
        side: BorderSide(
          color: hasBill ? const Color(0xFFA7F3D0) : AppTheme.outlineVariant,
        ),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStripHeader(
          Icons.receipt_long_rounded,
          'SUPPLIER & INVOICE DETAILS',
        ),
        const SizedBox(height: 14),
        if (isMobile) ...[
          supplierField,
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: invoiceNoField),
              const SizedBox(width: 10),
              Expanded(child: purchaseDateField),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: paymentModeField),
              const SizedBox(width: 10),
              Expanded(child: paymentStatusField),
            ],
          ),
          if (partialAmountField != null) ...[
            const SizedBox(height: 12),
            partialAmountField,
          ],
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: attachBillButton),
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: supplierField),
              const SizedBox(width: 14),
              Expanded(child: invoiceNoField),
              const SizedBox(width: 14),
              Expanded(child: purchaseDateField),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: paymentModeField),
              const SizedBox(width: 14),
              Expanded(child: paymentStatusField),
              const SizedBox(width: 14),
              attachBillButton,
            ],
          ),
          if (partialAmountField != null) ...[
            const SizedBox(height: 14),
            partialAmountField,
          ],
        ],
      ],
    );
  }

  Widget _buildLineItemsSection({required bool isMobile}) {
    final itemCount = _lineItems.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStripHeader(
          Icons.inventory_2_outlined,
          'ITEMS',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Text(
                  '$itemCount ${itemCount == 1 ? 'item' : 'items'}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _addLineItem,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  'Add Row',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppTheme.outlineVariant),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  minimumSize: const Size(0, 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _lineItems.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final item = _lineItems[index];
              final List<ItemVariant> variants =
                  (item['variants'] as List<ItemVariant>?) ?? [];
              final ItemVariant? selectedVariant =
                  item['selectedVariant'] as ItemVariant?;
              final List<VariantSize> availableSizes =
                  selectedVariant?.sizes ?? [];
              final VariantSize? selectedSize =
                  item['selectedSize'] as VariantSize?;
              final bool hasVariants = variants.isNotEmpty;

              final productItems = _buildProductDropdownItems();
              final currentItemId = item['itemId']?.toString().trim();
              final safeSelectedItemId = (currentItemId != null &&
                      productItems.any((e) => e.value == currentItemId))
                  ? currentItemId
                  : null;

              return Container(
                key: ValueKey('purchase_line_${item['id']}'),
                padding: EdgeInsets.all(isMobile ? 12 : 14),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.outlineVariant.withValues(alpha: 0.8),
                  ),
                ),
                child: isMobile
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '#${index + 1}',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('mob_prod_${item['id']}_${safeSelectedItemId ?? 'none'}'),
                                  initialValue: safeSelectedItemId,
                                  decoration: _modernDecoration(
                                    hintText: 'Select Product *',
                                    fillColor: Colors.white,
                                    radius: 12,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                  ),
                                  isExpanded: true,
                                  items: productItems,
                                  onChanged: (val) =>
                                      _onProductChanged(index, val),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: Colors.red,
                                ),
                                onPressed: () => _removeLineItem(index),
                                tooltip: 'Remove item',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (hasVariants) ...[
                            Row(
                              children: [
                                Expanded(
                                  flex: 1,
                                  child: DropdownButtonFormField<ItemVariant>(
                                    key: ValueKey(
                                      'mob_var_${index}_${selectedVariant?.id ?? "none"}',
                                    ),
                                    initialValue:
                                        variants.contains(selectedVariant)
                                        ? selectedVariant
                                        : variants.first,
                                    decoration: _modernDecoration(
                                      labelText: 'Variant',
                                      fillColor: Colors.white,
                                      radius: 12,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 10,
                                          ),
                                    ),
                                    isExpanded: true,
                                    items: variants.map((v) {
                                      return DropdownMenuItem<ItemVariant>(
                                        value: v,
                                        child: Text(
                                          v.color.isNotEmpty
                                              ? v.color
                                              : 'Default',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (v) =>
                                        _onVariantChanged(index, v),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 1,
                                  child: DropdownButtonFormField<VariantSize>(
                                    key: ValueKey(
                                      'mob_sz_${index}_${selectedSize?.id ?? "none"}',
                                    ),
                                    initialValue:
                                        availableSizes.contains(selectedSize)
                                        ? selectedSize
                                        : (availableSizes.isNotEmpty
                                              ? availableSizes.first
                                              : null),
                                    decoration: _modernDecoration(
                                      labelText: 'Size',
                                      fillColor: Colors.white,
                                      radius: 12,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 10,
                                          ),
                                    ),
                                    isExpanded: true,
                                    items: availableSizes.map((sz) {
                                      return DropdownMenuItem<VariantSize>(
                                        value: sz,
                                        child: Text(
                                          'Size: ${sz.size}',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (sz) =>
                                        _onSizeChanged(index, sz),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ] else ...[
                            Row(
                              children: [
                                Expanded(
                                  flex: 1,
                                  child: TextFormField(
                                    controller:
                                        item['sizeCtrl']
                                            as TextEditingController?,
                                    decoration: _modernDecoration(
                                      labelText: 'Size',
                                      fillColor: Colors.white,
                                      radius: 12,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 10,
                                          ),
                                    ),
                                    onChanged: (val) =>
                                        item['size'] = val.trim(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 1,
                                  child: TextFormField(
                                    controller:
                                        item['colourCtrl']
                                            as TextEditingController?,
                                    decoration: _modernDecoration(
                                      labelText: 'Colour',
                                      fillColor: Colors.white,
                                      radius: 12,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 10,
                                          ),
                                    ),
                                    onChanged: (val) =>
                                        item['colour'] = val.trim(),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller:
                                      item['qtyCtrl'] as TextEditingController?,
                                  keyboardType: TextInputType.number,
                                  decoration: _modernDecoration(
                                    labelText: 'Qty',
                                    fillColor: Colors.white,
                                    radius: 12,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                  ),
                                  onChanged: (val) {
                                    item['quantity'] =
                                        int.tryParse(val.trim()) ?? 1;
                                    _updateLineItemTotal(index);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller:
                                      item['rateCtrl']
                                          as TextEditingController?,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: _modernDecoration(
                                    labelText: 'Rate ₹',
                                    fillColor: Colors.white,
                                    radius: 12,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                  ),
                                  onChanged: (val) {
                                    item['unitPrice'] =
                                        double.tryParse(val.trim()) ?? 0.0;
                                    _updateLineItemTotal(index);
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                'Item Total: ',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                '₹${((item['subtotal'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)}',
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('web_prod_${item['id']}_${safeSelectedItemId ?? 'none'}'),
                              initialValue: safeSelectedItemId,
                              decoration: _modernDecoration(
                                hintText: 'Select Product *',
                                fillColor: Colors.white,
                                radius: 12,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              isExpanded: true,
                              items: productItems,
                              onChanged: (val) => _onProductChanged(index, val),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (hasVariants) ...[
                            SizedBox(
                              width: 110,
                              child: DropdownButtonFormField<ItemVariant>(
                                key: ValueKey(
                                  'web_var_${index}_${selectedVariant?.id ?? "none"}',
                                ),
                                initialValue: variants.contains(selectedVariant)
                                    ? selectedVariant
                                    : variants.first,
                                decoration: _modernDecoration(
                                  hintText: 'Variant',
                                  fillColor: Colors.white,
                                  radius: 12,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                ),
                                isExpanded: true,
                                items: variants.map((v) {
                                  return DropdownMenuItem<ItemVariant>(
                                    value: v,
                                    child: Text(
                                      v.color.isNotEmpty ? v.color : 'Default',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  );
                                }).toList(),
                                onChanged: (v) => _onVariantChanged(index, v),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 100,
                              child: DropdownButtonFormField<VariantSize>(
                                key: ValueKey(
                                  'web_sz_${index}_${selectedSize?.id ?? "none"}',
                                ),
                                initialValue:
                                    availableSizes.contains(selectedSize)
                                    ? selectedSize
                                    : (availableSizes.isNotEmpty
                                          ? availableSizes.first
                                          : null),
                                decoration: _modernDecoration(
                                  hintText: 'Size',
                                  fillColor: Colors.white,
                                  radius: 12,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                ),
                                isExpanded: true,
                                items: availableSizes.map((sz) {
                                  return DropdownMenuItem<VariantSize>(
                                    value: sz,
                                    child: Text(
                                      sz.size,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  );
                                }).toList(),
                                onChanged: (sz) => _onSizeChanged(index, sz),
                              ),
                            ),
                          ] else ...[
                            SizedBox(
                              width: 80,
                              child: TextFormField(
                                controller:
                                    item['sizeCtrl'] as TextEditingController?,
                                decoration: _modernDecoration(
                                  hintText: 'Size',
                                  fillColor: Colors.white,
                                  radius: 12,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                ),
                                onChanged: (val) => item['size'] = val.trim(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 90,
                              child: TextFormField(
                                controller:
                                    item['colourCtrl']
                                        as TextEditingController?,
                                decoration: _modernDecoration(
                                  hintText: 'Colour',
                                  fillColor: Colors.white,
                                  radius: 12,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                ),
                                onChanged: (val) => item['colour'] = val.trim(),
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 70,
                            child: TextFormField(
                              controller:
                                  item['qtyCtrl'] as TextEditingController?,
                              keyboardType: TextInputType.number,
                              decoration: _modernDecoration(
                                hintText: 'Qty',
                                fillColor: Colors.white,
                                radius: 12,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                              ),
                              onChanged: (val) {
                                item['quantity'] =
                                    int.tryParse(val.trim()) ?? 1;
                                _updateLineItemTotal(index);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 95,
                            child: TextFormField(
                              controller:
                                  item['rateCtrl'] as TextEditingController?,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _modernDecoration(
                                hintText: 'Rate ₹',
                                fillColor: Colors.white,
                                radius: 12,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                              ),
                              onChanged: (val) {
                                item['unitPrice'] =
                                    double.tryParse(val.trim()) ?? 0.0;
                                _updateLineItemTotal(index);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 100,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.centerRight,
                            child: Text(
                              '₹${((item['subtotal'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)}',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: Colors.red,
                            ),
                            onPressed: () => _removeLineItem(index),
                          ),
                        ],
                      ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildChargesAndSummaryCard({required bool isMobile}) {
    final chargesSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStripHeader(
          Icons.tune_rounded,
          'TOTAL CHARGES & REMARKS',
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _discountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _modernDecoration(
                  labelText: 'Overall Discount (₹)',
                  prefixIcon: const Icon(Icons.discount_outlined, size: 18),
                ),
                onChanged: (val) {
                  setState(
                    () => _discount = double.tryParse(val.trim()) ?? 0.0,
                  );
                },
              ),
            ),
            SizedBox(width: isMobile ? 10 : 14),
            Expanded(
              child: TextFormField(
                controller: _additionalChargesController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _modernDecoration(
                  labelText: 'Freight / Charges (₹)',
                  prefixIcon:
                      const Icon(Icons.local_shipping_outlined, size: 18),
                ),
                onChanged: (val) {
                  setState(
                    () =>
                        _additionalCharges = double.tryParse(val.trim()) ?? 0.0,
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _notesController,
          maxLines: 2,
          decoration: _modernDecoration(
            labelText: 'Purchase Notes / Remarks (Internal)',
            hintText: 'Enter purchase terms or remarks',
            prefixIcon: const Icon(Icons.notes_outlined, size: 18),
          ),
        ),
      ],
    );

    final summaryCard = Container(
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'BILL SUMMARY',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.onSurfaceVariant,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          _buildSummaryLine('Total Items', '$_totalQuantity pcs'),
          _buildSummaryLine('Subtotal', '₹${_subTotal.toStringAsFixed(2)}'),
          if (_discount > 0)
            _buildSummaryLine(
              'Discount',
              '-₹${_discount.toStringAsFixed(2)}',
              isNegative: true,
            ),
          if (_additionalCharges > 0)
            _buildSummaryLine(
              'Additional Charges',
              '+₹${_additionalCharges.toStringAsFixed(2)}',
            ),
          if (_paymentStatus == 'Partial' && _effectivePartialAmount > 0) ...[
            _buildSummaryLine(
              'Bill Total',
              '₹${_grandTotal.toStringAsFixed(2)}',
            ),
            _buildSummaryLine(
              'Partial Amount Paid',
              '-₹${_effectivePartialAmount.toStringAsFixed(2)}',
              isNegative: true,
            ),
          ],
          const Divider(height: 22, color: AppTheme.outlineVariant),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _paymentStatus == 'Partial' && _effectivePartialAmount > 0
                      ? 'Grand Total (Balance Due)'
                      : 'Grand Total',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '₹${(_paymentStatus == 'Partial' ? _balanceDue : _grandTotal).toStringAsFixed(2)}',
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.primary,
                ),
                textAlign: TextAlign.right,
              ),
            ],
          ),
        ],
      ),
    );

    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isMobile) ...[
            chargesSection,
            const SizedBox(height: 14),
            summaryCard,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: chargesSection),
                const SizedBox(width: 22),
                Expanded(flex: 2, child: summaryCard),
              ],
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1, color: AppTheme.outlineVariant),
          ),
          _buildActionsFooter(isMobile: isMobile),
        ],
      ),
    );
  }

  Widget _buildSummaryLine(
    String label,
    String value, {
    bool isNegative = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppTheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isNegative ? AppTheme.error : AppTheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsFooter({required bool isMobile}) {
    return BlocBuilder<PurchaseBloc, PurchaseState>(
      builder: (context, state) {
        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: state.isSubmitting
                    ? null
                    : () => _savePurchase(confirmImmediately: true),
                icon: state.isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline_rounded, size: 19),
                label: Text(
                  state.isSubmitting
                      ? 'Saving...'
                      : 'Confirm Purchase (Credit Stock)',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF047857),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: state.isSubmitting
                          ? null
                          : () => context.pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.onSurface,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.outlineVariant),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: state.isSubmitting
                          ? null
                          : () => _savePurchase(confirmImmediately: false),
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Save Draft'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.outlineVariant),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton(
              onPressed: state.isSubmitting ? null : () => context.pop(),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.onSurface,
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppTheme.outlineVariant),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 12),
            // Save as Draft
            OutlinedButton.icon(
              onPressed: state.isSubmitting
                  ? null
                  : () => _savePurchase(confirmImmediately: false),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Save as Draft'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primary,
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppTheme.outlineVariant),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Confirm Purchase & Credit Stock
            ElevatedButton.icon(
              onPressed: state.isSubmitting
                  ? null
                  : () => _savePurchase(confirmImmediately: true),
              icon: state.isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 19),
              label: Text(
                state.isSubmitting
                    ? 'Saving...'
                    : 'Confirm Purchase (Credit Stock)',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF047857),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
