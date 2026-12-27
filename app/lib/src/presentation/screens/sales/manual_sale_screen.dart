import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/core/utils/sales_invoice_helper.dart';
// import 'package:smart_store/src/core/services/upi_payment_service.dart';
import 'package:smart_store/src/presentation/screens/sales/widgets/invoice_receipt_dialog.dart';

class _LineItem {
  Map<String, dynamic>? selectedItem;
  String? selectedSize;
  String? selectedColor;
  int quantity = 1;
  double pricePerPiece = 0;
  final TextEditingController searchController = TextEditingController();
  final FocusNode searchFocus = FocusNode();
  bool showSuggestions = false;

  // Custom manual item fields
  bool isCustom = false;
  final TextEditingController customNameController = TextEditingController();
  final TextEditingController customDescController = TextEditingController();
  final TextEditingController customPriceController = TextEditingController();

  double get totalPrice => pricePerPiece * quantity;

  void dispose() {
    searchController.dispose();
    searchFocus.dispose();
    customNameController.dispose();
    customDescController.dispose();
    customPriceController.dispose();
  }
}

class ManualSaleScreen extends StatefulWidget {
  const ManualSaleScreen({super.key});

  @override
  State<ManualSaleScreen> createState() => _ManualSaleScreenState();
}

class _ManualSaleScreenState extends State<ManualSaleScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _inventoryItems = [];
  bool _isLoading = true;
  bool _isSaving = false;

  // Tax Settings
  double _sgstPercent = 0.0;
  double _cgstPercent = 0.0;
  double _igstPercent = 0.0;
  bool _isInterState = false;
  String _selectedPaymentMethod = 'Cash';

  // Invoice header
  late String _invoiceNumber;
  DateTime _selectedDate = DateTime.now();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _customerAddressCtrl = TextEditingController();
  final _discountCtrl = TextEditingController(text: '0');

  // Line items
  final List<_LineItem> _lineItems = [];

  @override
  void initState() {
    super.initState();
    _invoiceNumber = _generateInvoiceNumber();
    _lineItems.add(_LineItem());
    BranchService().addListener(_loadData);
    DataRepository().addListener(_onDataRepoChanged);
    _loadData();
  }

  @override
  void dispose() {
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _customerAddressCtrl.dispose();
    _discountCtrl.dispose();
    BranchService().removeListener(_loadData);
    DataRepository().removeListener(_onDataRepoChanged);
    for (var item in _lineItems) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _loadTaxSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _sgstPercent = prefs.getDouble('sgst_percent') ?? 0.0;
      _cgstPercent = prefs.getDouble('cgst_percent') ?? 0.0;
      _igstPercent = prefs.getDouble('igst_percent') ?? 0.0;
    });
  }

  void _onDataRepoChanged() {
    _loadTaxSettings();
    final cachedInv = DataRepository().getCachedInventory(
      BranchService().currentBranch,
    );
    if (cachedInv != null && mounted) {
      setState(() {
        _inventoryItems = cachedInv;
      });
    }
  }

  String _generateInvoiceNumber() {
    final cachedSales = DataRepository().getCachedSales(
          BranchService().currentBranch,
        ) ??
        const [];
    return SalesInvoiceHelper.nextInvoiceNumberFromSales(
      cachedSales,
      date: _selectedDate,
    );
  }

  Future<void> _refreshNextInvoiceNumber() async {
    try {
      final nextInv = await _apiService.getNextSalesInvoiceNumber(
        saleDate: _selectedDate,
      );
      if (mounted && nextInv.isNotEmpty) {
        setState(() => _invoiceNumber = nextInv);
      }
    } catch (_) {}
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _sgstPercent = prefs.getDouble('sgst_percent') ?? 0.0;
      _cgstPercent = prefs.getDouble('cgst_percent') ?? 0.0;
      _igstPercent = prefs.getDouble('igst_percent') ?? 0.0;

      final results = await Future.wait<dynamic>([
        DataRepository().getInventory(branch: BranchService().currentBranch),
        _apiService
            .getNextSalesInvoiceNumber(saleDate: _selectedDate)
            .catchError((_) => ''),
      ]);
      if (!mounted) return;
      final nextInv = (results[1] as String).trim();
      setState(() {
        _inventoryItems = results[0] as List<dynamic>;
        if (nextInv.isNotEmpty) _invoiceNumber = nextInv;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  List<String> _getSizesForItem(Map<String, dynamic> item) {
    List<String> sizes = [];

    if (item['variants'] != null && item['variants'] is List) {
      for (var v in (item['variants'] as List)) {
        if (v is Map && v['sizes'] is List) {
          for (var sz in (v['sizes'] as List)) {
            if (sz is Map) {
              final sName = sz['size']?.toString().trim();
              if (sName != null && sName.isNotEmpty && !sizes.contains(sName)) {
                sizes.add(sName);
              }
            }
          }
        }
      }
    }

    if (item['items_size'] != null && item['items_size'] is List) {
      for (var s in (item['items_size'] as List)) {
        if (s is Map) {
          final sName = s['size']?.toString().trim();
          if (sName != null && sName.isNotEmpty && !sizes.contains(sName)) {
            sizes.add(sName);
          }
        }
      }
    }

    final s = item['size']?.toString();
    if (s != null && s.trim().isNotEmpty && !sizes.contains(s.trim())) {
      sizes.add(s.trim());
    }

    sizes.sort((a, b) => ItemVariant.compareSizes(a, b));
    return sizes;
  }

  List<String> _getColorsForItem(Map<String, dynamic> item) {
    List<String> colors = [];

    if (item['variants'] != null && item['variants'] is List) {
      for (var v in (item['variants'] as List)) {
        if (v is Map) {
          final cName = (v['color'] ?? v['variant_name'] ?? '')
              .toString()
              .trim();
          if (cName.isNotEmpty &&
              cName.toLowerCase() != 'default' &&
              !colors.contains(cName)) {
            colors.add(cName);
          }
        }
      }
    }

    if (item['items_size'] != null && item['items_size'] is List) {
      for (var s in (item['items_size'] as List)) {
        if (s is Map) {
          final cName = (s['variant_name'] ?? s['color'] ?? s['name'] ?? '')
              .toString()
              .trim();
          if (cName.isNotEmpty &&
              cName.toLowerCase() != 'default' &&
              !colors.contains(cName)) {
            colors.add(cName);
          }
        }
      }
    }

    final c = item['color']?.toString();
    if (c != null && c.trim().isNotEmpty && !colors.contains(c.trim())) {
      colors.add(c.trim());
    }

    return colors;
  }

  void _updatePriceForSelectedVariant(_LineItem li) {
    if (li.selectedItem == null || li.isCustom) return;

    final item = li.selectedItem!;
    double? foundPrice;

    if (item['variants'] != null && item['variants'] is List) {
      final List rawVars = item['variants'] as List;
      for (var v in rawVars) {
        if (v is Map) {
          final String colorName =
              (v['color'] ?? v['variant_name'] ?? v['name'] ?? '')
                  .toString()
                  .trim();
          final bool colorMatch =
              li.selectedColor == null ||
              li.selectedColor!.isEmpty ||
              colorName.toLowerCase() == li.selectedColor!.toLowerCase() ||
              colorName.isEmpty ||
              colorName.toLowerCase() == 'default';

          if (colorMatch && v['sizes'] is List) {
            final List sizesList = v['sizes'] as List;
            for (var sz in sizesList) {
              if (sz is Map) {
                final String szName = (sz['size'] ?? '').toString().trim();
                if (li.selectedSize == null ||
                    li.selectedSize!.isEmpty ||
                    szName.toLowerCase() == li.selectedSize!.toLowerCase()) {
                  final double ret =
                      double.tryParse(
                        (sz['retailPrice'] ??
                                sz['retail_price'] ??
                                sz['pricePerPiece'] ??
                                sz['price'] ??
                                0)
                            .toString(),
                      ) ??
                      0.0;
                  final double cost =
                      double.tryParse(
                        (sz['costPrice'] ?? sz['cost_price'] ?? 0).toString(),
                      ) ??
                      0.0;

                  if (ret > 0) {
                    foundPrice = ret;
                    break;
                  } else if (cost > 0) {
                    foundPrice = cost * 2.0;
                    break;
                  }
                }
              }
            }
          }
          if (foundPrice != null) break;
        }
      }
    }

    if (foundPrice == null || foundPrice == 0.0) {
      final double mainRet =
          double.tryParse(
            (item['retailPrice'] ?? item['retail_price'] ?? 0).toString(),
          ) ??
          0.0;
      final double mainCost =
          double.tryParse(
            (item['price'] ?? item['costPrice'] ?? 0).toString(),
          ) ??
          0.0;
      foundPrice = mainRet > 0
          ? mainRet
          : (mainCost > 0 ? mainCost * 2.0 : 0.0);
    }

    li.pricePerPiece = foundPrice;
  }

  Map<String, dynamic>? _resolveMatchedSizeForLineItem(_LineItem li) {
    if (li.isCustom || li.selectedItem == null) return null;
    final item = li.selectedItem!;
    if (item['variants'] is! List) return null;
    for (var v in (item['variants'] as List)) {
      if (v is! Map) continue;
      final String colorName =
          (v['color'] ?? v['variant_name'] ?? v['name'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
      final bool colorMatch =
          li.selectedColor == null ||
          li.selectedColor!.isEmpty ||
          colorName == li.selectedColor!.toLowerCase() ||
          colorName.isEmpty ||
          colorName == 'default';
      if (!colorMatch || v['sizes'] is! List) continue;
      for (var sz in (v['sizes'] as List)) {
        if (sz is! Map) continue;
        final String szName = (sz['size'] ?? '').toString().trim().toLowerCase();
        if (li.selectedSize == null ||
            li.selectedSize!.isEmpty ||
            szName == li.selectedSize!.toLowerCase()) {
          return Map<String, dynamic>.from(sz);
        }
      }
    }
    return null;
  }

  String? _resolveItemSizeIdForLineItem(_LineItem li) {
    final matched = _resolveMatchedSizeForLineItem(li);
    final id = matched?['id']?.toString();
    return (id != null && id.isNotEmpty) ? id : null;
  }

  double _getCostPriceForLineItem(_LineItem li) {
    if (li.isCustom || li.selectedItem == null) return 0.0;
    final matched = _resolveMatchedSizeForLineItem(li);
    if (matched != null) {
      final double cost =
          double.tryParse(
            (matched['costPrice'] ?? matched['cost_price'] ?? 0).toString(),
          ) ??
          0.0;
      if (cost > 0) return cost;
    }
    final item = li.selectedItem!;
    return double.tryParse(
          (item['price'] ?? item['costPrice'] ?? item['cost_price'] ?? 0)
              .toString(),
        ) ??
        0.0;
  }

  double get _subTotal => _lineItems.fold(0, (sum, li) => sum + li.totalPrice);

  double get _discount => double.tryParse(_discountCtrl.text) ?? 0;

  double get _sgst => _isInterState ? 0 : (_subTotal * _sgstPercent / 100);
  double get _cgst => _isInterState ? 0 : (_subTotal * _cgstPercent / 100);
  double get _igst => _isInterState ? (_subTotal * _igstPercent / 100) : 0;
  double get _totalTax => _sgst + _cgst + _igst;

  double get _grandTotal =>
      (_subTotal + _totalTax - _discount).clamp(0, double.infinity);

  void _addLineItem() {
    setState(() => _lineItems.add(_LineItem()));
  }

  void _removeLineItem(int index) {
    if (_lineItems.length <= 1) return;
    setState(() {
      _lineItems[index].dispose();
      _lineItems.removeAt(index);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      if (!mounted) return;
      final TimeOfDay? time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedDate),
      );
      final now = DateTime.now();
      final finalDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        time?.hour ?? now.hour,
        time?.minute ?? now.minute,
        now.second,
      );
      setState(() {
        _selectedDate = finalDate;
        _invoiceNumber = _generateInvoiceNumber();
      });
      _refreshNextInvoiceNumber();
    }
  }

  Future<void> _saveSale({bool shouldPrint = false}) async {
    final validItems = _lineItems.where((li) {
      if (li.isCustom) {
        return li.customNameController.text.trim().isNotEmpty &&
            li.pricePerPiece > 0 &&
            li.quantity > 0;
      }
      return li.selectedItem != null && li.quantity > 0 && li.pricePerPiece > 0;
    }).toList();
    if (validItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter at least one valid item'),
        ),
      );
      return;
    }

    if (_grandTotal < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid payable total amount')),
      );
      return;
    }

    // Dynamic UPI Payment Dialog if UPI is selected
    // UpiPaymentTransaction? verifiedUpiTxn;
    // NOTE: UPI QR Scanner dialog temporarily disabled as requested
    /*
    if (_selectedPaymentMethod == 'UPI') {
      final merchantConfig = await UpiPaymentService().getMerchantPaymentConfig();
      if (!mounted) return;

      final result = await showDialog<UpiPaymentTransaction>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => UpiPaymentDialog(
          invoiceNumber: _invoiceNumber,
          payableAmount: _grandTotal,
          storeName: merchantConfig['upiName'] ?? 'Smart Counter',
          merchantUpiId: merchantConfig['upiId'] ?? 'smartdukan@okhdfcbank',
          isSandbox: merchantConfig['gatewayStatus'] == 'SANDBOX',
        ),
      );

      // If user cancelled, abort without saving or creating sale
      if (result == null) {
        return;
      }
      verifiedUpiTxn = result;
    }
    */

    setState(() => _isSaving = true);

    final invoice = {
      'invoiceNumber': _invoiceNumber,
      'date': _selectedDate.toUtc().toIso8601String(),
      'customerName': _customerNameCtrl.text.isEmpty
          ? 'Walk-in Customer'
          : _customerNameCtrl.text,
      'customerPhone': _customerPhoneCtrl.text,
      'customerAddress': _customerAddressCtrl.text.trim(),
      'items': validItems
          .map(
            (li) => {
              'itemId': li.isCustom
                  ? 'custom_${DateTime.now().millisecondsSinceEpoch}_${validItems.indexOf(li)}'
                  : li.selectedItem!['id'].toString(),
              if (!li.isCustom && _resolveItemSizeIdForLineItem(li) != null)
                'itemSizeId': _resolveItemSizeIdForLineItem(li),
              'name': li.isCustom
                  ? li.customNameController.text.trim()
                  : li.selectedItem!['name'],
              'description': li.isCustom
                  ? li.customDescController.text.trim()
                  : '',
              'size': li.isCustom ? '' : (li.selectedSize ?? ''),
              'color': li.isCustom
                  ? li.customDescController.text.trim()
                  : (li.selectedColor ?? ''),
              'quantity': li.quantity,
              'costPrice': _getCostPriceForLineItem(li),
              'pricePerPiece': li.pricePerPiece,
              'totalPrice': li.totalPrice,
            },
          )
          .toList(),
      'subTotal': _subTotal,
      'taxDetails': {
        'sgst': _sgst,
        'cgst': _cgst,
        'igst': _igst,
        'totalTax': _totalTax,
        'isInterState': _isInterState,
      },
      'discount': _discount,
      'grandTotal': _grandTotal,
      'paymentMethod': _selectedPaymentMethod,
      'paymentStatus': 'PAID',
      'branch': BranchService().currentBranch,
    };

    try {
      dynamic createdSale;
      bool usedLocalFallback = false;
      try {
        createdSale = await _apiService
            .createInvoiceSale(invoice, branch: BranchService().currentBranch)
            .timeout(const Duration(seconds: 15), onTimeout: () {
          usedLocalFallback = true;
          return invoice;
        });
      } catch (err) {
        debugPrint(
          '[ManualSale] createInvoiceSale error, using local invoice fallback: $err',
        );
        usedLocalFallback = true;
        createdSale = invoice;
      }
      if (!mounted) return;

      final saleData = createdSale is Map<String, dynamic>
          ? Map<String, dynamic>.from(createdSale)
          : Map<String, dynamic>.from(invoice);
      final trimmedAddress = _customerAddressCtrl.text.trim();
      if (trimmedAddress.isNotEmpty &&
          (saleData['customerAddress'] ?? '').toString().trim().isEmpty) {
        saleData['customerAddress'] = trimmedAddress;
      }

      if (usedLocalFallback) {
        DataRepository().addLocalSale(
          saleData,
          branch: BranchService().currentBranch,
        );
      }

      // Reset form
      setState(() {
        _invoiceNumber = _generateInvoiceNumber();
        _selectedDate = DateTime.now();
        _customerNameCtrl.clear();
        _customerPhoneCtrl.clear();
        _customerAddressCtrl.clear();
        _discountCtrl.text = '0';
        _selectedPaymentMethod = 'Cash';
        for (var li in _lineItems) {
          li.dispose();
        }
        _lineItems.clear();
        _lineItems.add(_LineItem());
        _isSaving = false;
      });

      // Background data sync so stock & history update without blocking UI
      _loadData();

      // Show final invoice dialog with Print, Download & Share
      _showFinalInvoiceDialog(saleData);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.error),
      );
    }
  }

  void _showFinalInvoiceDialog(Map<String, dynamic> sale) async {
    final prefs = await SharedPreferences.getInstance();
    final storeDetails = {
      'store_name': prefs.getString('store_name') ?? 'Smart Counter',
      'owner_name': prefs.getString('owner_name') ?? '',
      'store_address': prefs.getString('store_address') ?? '',
      'store_phone': prefs.getString('store_phone') ?? '',
      'store_gstin': prefs.getString('store_gstin') ?? '',
      'receipt_tagline':
          prefs.getString('receipt_tagline') ??
          'Thank you for shopping with us!',
    };

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) =>
          InvoiceReceiptDialog(saleData: sale, storeDetails: storeDetails),
    );
  }

  InputDecoration _manualFieldDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      counterText: '',
      hintStyle: GoogleFonts.inter(
        fontSize: 12.5,
        color: AppTheme.onSurfaceVariant.withValues(alpha: 0.75),
      ),
      prefixIcon: Icon(
        prefixIcon,
        size: 18,
        color: AppTheme.onSurfaceVariant,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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

  BoxDecoration _manualCardDecoration() {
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

  String _formatAmount(double value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(2);

  String _formatPct(double val) =>
      val % 1 == 0 ? val.toInt().toString() : val.toString();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
          tooltip: 'Back',
          onPressed: () => context.pop(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long_rounded,
              size: 20,
              color: AppTheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'DAILY SALES RECORD',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: AppTheme.primary,
                letterSpacing: 2.0,
              ),
            ),
          ],
        ),
        actions: const [],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Section header matching Sales screen's New Sale header
                  Row(
                    children: [
                      const Icon(
                        Icons.receipt_long_rounded,
                        size: 20,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Daily Sale',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                      const Spacer(),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: Text(
                            _invoiceNumber,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.categoryBadgeText,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: Text(
                            DateFormat('dd MMM').format(_selectedDate),
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Merged Card 1: Invoice / Customer Details & Items
                  Container(
                    decoration: _manualCardDecoration(),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: _buildInvoiceHeader(),
                        ),
                        // Items header strip (merged inside Card 1)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: const BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            border: Border(
                              top: BorderSide(color: AppTheme.outlineVariant),
                              bottom: BorderSide(
                                color: AppTheme.outlineVariant,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                'Items',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: AppTheme.outlineVariant,
                                  ),
                                ),
                                child: Text(
                                  '${_lineItems.length} ${_lineItems.length == 1 ? 'item' : 'items'}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _buildLineItemsSection(),
                        const Divider(
                          height: 1,
                          color: AppTheme.outlineVariant,
                        ),
                        _buildAddItemButton(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Card 2: Checkout Summary, Payment & Save Sale
                  _buildTotalsFooter(),
                ],
              ),
            ),
    );
  }

  // ─── INVOICE HEADER ───
  Widget _buildInvoiceHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDateField(),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customerNameCtrl,
                decoration: _manualFieldDecoration(
                  hintText: 'Customer name',
                  prefixIcon: Icons.person_outline_rounded,
                ),
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _customerPhoneCtrl,
                keyboardType: TextInputType.number,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: _manualFieldDecoration(
                  hintText: 'Phone number',
                  prefixIcon: Icons.phone_outlined,
                ),
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _customerAddressCtrl,
          minLines: 1,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: _manualFieldDecoration(
            hintText: 'Customer address (optional)',
            prefixIcon: Icons.location_on_outlined,
          ),
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: AppTheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildDateField() {
    return InkWell(
      onTap: _pickDate,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.outlineVariant),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: AppTheme.categoryBadgeText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                DateFormat('dd MMM yyyy, hh:mm a').format(_selectedDate),
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppTheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  // ─── LINE ITEMS ───
  Widget _buildLineItemsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int index = 0; index < _lineItems.length; index++) ...[
          if (index > 0)
            const Divider(height: 1, color: AppTheme.outlineVariant),
          _buildLineItemCard(index),
        ],
      ],
    );
  }

  Widget _buildLineItemCard(int index) {
    final li = _lineItems[index];
    final searchResults =
        li.showSuggestions && li.searchController.text.isNotEmpty
        ? _inventoryItems
              .where((item) {
                final name = (item['name'] ?? '').toString().toLowerCase();
                return name.contains(li.searchController.text.toLowerCase());
              })
              .take(5)
              .toList()
        : [];

    final sizes = li.selectedItem != null
        ? _getSizesForItem(li.selectedItem!)
        : <String>[];

    final colors = li.selectedItem != null
        ? _getColorsForItem(li.selectedItem!)
        : <String>[];

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Item ${index + 1}',
                style: GoogleFonts.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ManualJellyTogglePill(
                      label: 'Search',
                      selected: !li.isCustom,
                      onTap: () {
                        if (li.isCustom) {
                          setState(() {
                            li.isCustom = false;
                            li.selectedItem = null;
                            li.pricePerPiece = 0;
                            li.quantity = 1;
                          });
                        }
                      },
                    ),
                    _ManualJellyTogglePill(
                      label: 'Manual',
                      selected: li.isCustom,
                      onTap: () {
                        if (!li.isCustom) {
                          setState(() {
                            li.isCustom = true;
                            li.selectedItem = null;
                            li.pricePerPiece = 0;
                            li.quantity = 1;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              if (_lineItems.length > 1) ...[
                const SizedBox(width: 6),
                IconButton(
                  onPressed: () => _removeLineItem(index),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  tooltip: 'Remove Item',
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFFFF5F5),
                    foregroundColor: AppTheme.error,
                    side: const BorderSide(color: Color(0xFFFEE2E2)),
                    minimumSize: const Size(30, 30),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          if (!li.isCustom) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Item Name',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.outline,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: li.searchController,
                  focusNode: li.searchFocus,
                  onChanged: (val) =>
                      setState(() => li.showSuggestions = val.isNotEmpty),
                  onTap: () => setState(
                    () => li.showSuggestions =
                        li.searchController.text.isNotEmpty,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search item...',
                    hintStyle: TextStyle(
                      color: AppTheme.outline.withValues(alpha: 0.5),
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 20,
                      color: AppTheme.outline,
                    ),
                    suffixIcon: li.selectedItem != null
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              setState(() {
                                li.selectedItem = null;
                                li.selectedSize = null;
                                li.selectedColor = null;
                                li.pricePerPiece = 0;
                                li.quantity = 1;
                                li.searchController.clear();
                                li.showSuggestions = false;
                              });
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.outlineVariant),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.outlineVariant),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppTheme.primary,
                        width: 2,
                      ),
                    ),
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLowest,
                  ),
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (searchResults.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.outlineVariant),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: searchResults.map((item) {
                        final sizeStr = item['size']?.toString() ?? '';
                        final colorStr = item['color']?.toString() ?? '';
                        final cat =
                            (item['category'] ??
                                    item['category_name'] ??
                                    (item['categories'] is Map
                                        ? item['categories']['name']
                                        : null) ??
                                    item['primeCategory'] ??
                                    '')
                                .toString()
                                .trim();
                        final catDisplay = cat.isNotEmpty
                            ? ' • Category: $cat'
                            : '';
                        return ListTile(
                          dense: true,
                          title: Text(
                            '${item['name'] ?? ''}$catDisplay',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            '₹${(() {
                              final double r = double.tryParse(item['retailPrice']?.toString() ?? '0') ?? 0;
                              final double c = double.tryParse(item['price']?.toString() ?? '0') ?? 0;
                              return (r > 0 ? r : (c > 0 ? c * 2.0 : 0)).toStringAsFixed(0);
                            })()} • Stock: ${item['stock']}'
                            '${colorStr.isNotEmpty ? ' • Variant: $colorStr' : ''}'
                            '${sizeStr.isNotEmpty ? ' • Size: $sizeStr' : ''}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.outline,
                            ),
                          ),
                          trailing: sizeStr.isNotEmpty
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accent.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    sizeStr,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.accent,
                                    ),
                                  ),
                                )
                              : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          onTap: () {
                            setState(() {
                              li.selectedItem = item;
                              li.searchController.text = item['name'] ?? '';
                              li.showSuggestions = false;
                              final itemSizes = _getSizesForItem(item);
                              li.selectedSize = itemSizes.isNotEmpty
                                  ? itemSizes.first
                                  : null;
                              final itemColors = _getColorsForItem(item);
                              li.selectedColor = itemColors.isNotEmpty
                                  ? itemColors.first
                                  : null;
                              li.quantity = 1;
                              _updatePriceForSelectedVariant(li);
                            });
                            li.searchFocus.unfocus();
                          },
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),

            if (li.selectedItem != null) ...[
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 450;
                  final children = [
                    if (sizes.isNotEmpty) _buildSizeSelector(li, sizes, isWide),
                    if (colors.isNotEmpty)
                      _buildColorSelector(li, colors, isWide),
                    _buildQuantitySelector(li, isWide),
                    _buildInfoChip(
                      'Price/pc',
                      '₹${li.pricePerPiece.toStringAsFixed(0)}',
                      isWide,
                    ),
                    _buildInfoChip(
                      'Total',
                      '₹${li.totalPrice.toStringAsFixed(0)}',
                      isWide,
                      highlight: true,
                    ),
                  ];

                  if (isWide) {
                    return Row(
                      children: children
                          .map(
                            (w) => Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: w,
                              ),
                            ),
                          )
                          .toList(),
                    );
                  }
                  return Wrap(spacing: 12, runSpacing: 12, children: children);
                },
              ),
            ],
          ] else ...[
            _buildCustomItemForm(li),
          ],
        ],
      ),
    );
  }

  Widget _buildSizeSelector(_LineItem li, List<String> sizes, bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Size',
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.outline,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: li.selectedSize,
              hint: Text(
                'Select',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.outline.withValues(alpha: 0.5),
                ),
              ),
              isExpanded: true,
              items: sizes
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(s, style: const TextStyle(fontSize: 13)),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                setState(() {
                  li.selectedSize = val;
                  _updatePriceForSelectedVariant(li);
                });
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColorSelector(_LineItem li, List<String> colors, bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Variant',
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.outline,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: li.selectedColor,
              hint: Text(
                'Select',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.outline.withValues(alpha: 0.5),
                ),
              ),
              isExpanded: true,
              items: colors
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(c, style: const TextStyle(fontSize: 13)),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                setState(() {
                  li.selectedColor = val;
                  _updatePriceForSelectedVariant(li);
                });
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuantitySelector(_LineItem li, bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Qty',
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.outline,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: li.quantity > 1
                    ? () => setState(() => li.quantity--)
                    : null,
                icon: const Icon(Icons.remove, size: 16),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
              ),
              SizedBox(
                width: 32,
                child: Text(
                  li.quantity.toString(),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  final maxStock = li.selectedItem?['stock'] ?? 999;
                  if (li.quantity < maxStock) {
                    setState(() => li.quantity++);
                  }
                },
                icon: const Icon(Icons.add, size: 16),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoChip(
    String label,
    String value,
    bool isWide, {
    bool highlight = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.outline,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: isWide ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: highlight
                ? AppTheme.primary.withValues(alpha: 0.08)
                : AppTheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            value,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: highlight ? AppTheme.primary : AppTheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  // ─── ADD ITEM BUTTON ───
  Widget _buildAddItemButton() {
    return InkWell(
      onTap: _addLineItem,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        color: AppTheme.surfaceContainerLow.withValues(alpha: 0.5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.add_circle_outline_rounded,
              size: 18,
              color: AppTheme.categoryBadgeText,
            ),
            const SizedBox(width: 6),
            Text(
              'Add Another Item',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── TOTALS + DISCOUNT FOOTER (Card 2) ───
  Widget _buildTotalsFooter() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _manualCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTotalRow(
            'Subtotal',
            '₹${_subTotal.toStringAsFixed(2)}',
            false,
          ),
          const SizedBox(height: 8),
          if (!_isInterState)
            _buildTotalRow(
              'SGST (${_formatPct(_sgstPercent)}%) + CGST (${_formatPct(_cgstPercent)}%)',
              '₹${(_sgst + _cgst).toStringAsFixed(2)}',
              false,
            )
          else
            _buildTotalRow(
              'IGST (${_formatPct(_igstPercent)}%)',
              '₹${_igst.toStringAsFixed(2)}',
              false,
            ),
          const SizedBox(height: 8),

          // Discount input
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Discount',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              SizedBox(
                width: 104,
                child: TextField(
                  controller: _discountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  onChanged: (_) => setState(() {}),
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                    prefixText: '₹ ',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AppTheme.outlineVariant,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AppTheme.outlineVariant,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AppTheme.primary,
                        width: 1.4,
                      ),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  style: GoogleFonts.outfit(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Highlighted Total Payable strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: _buildTotalRow(
              'Total Payable',
              '₹${_grandTotal.toStringAsFixed(2)}',
              true,
            ),
          ),
          const SizedBox(height: 14),

          // Payment header + GST jelly toggle
          Row(
            children: [
              Text(
                'Payment Method',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ManualJellyTogglePill(
                      label: 'Local GST',
                      selected: !_isInterState,
                      onTap: () {
                        if (_isInterState) {
                          setState(() => _isInterState = false);
                        }
                      },
                    ),
                    _ManualJellyTogglePill(
                      label: 'IGST',
                      selected: _isInterState,
                      onTap: () {
                        if (!_isInterState) {
                          setState(() => _isInterState = true);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Payment jelly toggle track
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
                  child: _buildManualPaymentMethod(
                    'Cash',
                    Icons.payments_outlined,
                    _selectedPaymentMethod == 'Cash',
                  ),
                ),
                Expanded(
                  child: _buildManualPaymentMethod(
                    'Card',
                    Icons.credit_card_rounded,
                    _selectedPaymentMethod == 'Card',
                  ),
                ),
                Expanded(
                  child: _buildManualPaymentMethod(
                    'UPI',
                    Icons.qr_code_2_rounded,
                    _selectedPaymentMethod == 'UPI',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          ElevatedButton(
            onPressed: _isSaving ? null : _saveSale,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              disabledBackgroundColor: AppTheme.outlineVariant,
              disabledForegroundColor: AppTheme.onSurfaceVariant,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _isSaving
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
                        'Saving...',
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
                      Text(
                        'Save Sale',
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
                          '₹${_formatAmount(_grandTotal)}',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalRow(String label, String value, bool isTotal) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: isTotal ? 13 : 12.5,
            fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            color: isTotal ? AppTheme.primary : AppTheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.outfit(
            fontSize: isTotal ? 19 : 13.5,
            fontWeight: isTotal ? FontWeight.w800 : FontWeight.w700,
            color: AppTheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildCustomItemForm(_LineItem li) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isDesktop) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Item Name *',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.outline,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: li.customNameController,
                      decoration: InputDecoration(
                        hintText: 'e.g. Alteration, Special Service',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: AppTheme.outline.withValues(alpha: 0.5),
                        ),
                        prefixIcon: const Icon(
                          Icons.inventory_2_outlined,
                          size: 18,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        filled: true,
                        fillColor: AppTheme.surfaceContainerLowest,
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Description (Optional)',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.outline,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: li.customDescController,
                      decoration: InputDecoration(
                        hintText: 'Details / description',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: AppTheme.outline.withValues(alpha: 0.5),
                        ),
                        prefixIcon: const Icon(Icons.notes_outlined, size: 18),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        filled: true,
                        fillColor: AppTheme.surfaceContainerLowest,
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Price *',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.outline,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: li.customPriceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d*'),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() {
                          li.pricePerPiece = double.tryParse(val) ?? 0.0;
                        });
                      },
                      decoration: InputDecoration(
                        hintText: '0.00',
                        prefixText: '₹ ',
                        prefixStyle: GoogleFonts.jetBrainsMono(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primary,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        filled: true,
                        fillColor: AppTheme.surfaceContainerLowest,
                      ),
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quantity',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.outline,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildManualQuantitySelector(li),
                ],
              ),
              const SizedBox(width: 12),
              _buildManualInfoChip(
                'Total',
                '₹${li.totalPrice.toStringAsFixed(0)}',
              ),
            ],
          ),
        ] else ...[
          Text(
            'Item Name *',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.outline,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: li.customNameController,
            decoration: InputDecoration(
              hintText: 'e.g. Alteration, Custom Dress',
              hintStyle: TextStyle(
                fontSize: 12,
                color: AppTheme.outline.withValues(alpha: 0.5),
              ),
              prefixIcon: const Icon(Icons.inventory_2_outlined, size: 18),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              filled: true,
              fillColor: AppTheme.surfaceContainerLowest,
            ),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 10),
          Text(
            'Description (Optional)',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.outline,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: li.customDescController,
            decoration: InputDecoration(
              hintText: 'Details / description',
              hintStyle: TextStyle(
                fontSize: 12,
                color: AppTheme.outline.withValues(alpha: 0.5),
              ),
              prefixIcon: const Icon(Icons.notes_outlined, size: 18),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              filled: true,
              fillColor: AppTheme.surfaceContainerLowest,
            ),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 10),
          Text(
            'Price *',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.outline,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: li.customPriceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
            ],
            onChanged: (val) {
              setState(() {
                li.pricePerPiece = double.tryParse(val) ?? 0.0;
              });
            },
            decoration: InputDecoration(
              hintText: '0.00',
              prefixText: '₹ ',
              prefixStyle: GoogleFonts.jetBrainsMono(
                fontWeight: FontWeight.bold,
                color: AppTheme.primary,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              filled: true,
              fillColor: AppTheme.surfaceContainerLowest,
            ),
            style: GoogleFonts.jetBrainsMono(
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quantity',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.outline,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _buildManualQuantitySelector(li),
                ],
              ),
              _buildManualInfoChip(
                'Total',
                '₹${li.totalPrice.toStringAsFixed(0)}',
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildManualQuantitySelector(_LineItem li) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove, size: 16),
            onPressed: li.quantity > 1
                ? () => setState(() => li.quantity--)
                : null,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '${li.quantity}',
              style: GoogleFonts.jetBrainsMono(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppTheme.primary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 16),
            onPressed: () => setState(() => li.quantity++),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }

  Widget _buildManualInfoChip(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppTheme.outline,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            value,
            style: GoogleFonts.jetBrainsMono(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: AppTheme.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildManualPaymentMethod(String text, IconData icon, bool selected) {
    return _ManualJellyTogglePill(
      label: text,
      icon: icon,
      selected: selected,
      expand: true,
      onTap: () => setState(() => _selectedPaymentMethod = text),
    );
  }
}

class _ManualJellyTogglePill extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool expand;
  final VoidCallback onTap;

  const _ManualJellyTogglePill({
    required this.label,
    this.icon,
    required this.selected,
    this.expand = false,
    required this.onTap,
  });

  @override
  State<_ManualJellyTogglePill> createState() => _ManualJellyTogglePillState();
}

class _ManualJellyTogglePillState extends State<_ManualJellyTogglePill> {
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
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.22),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 14,
                  color: selected ? Colors.white : AppTheme.categoryBadgeText,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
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
