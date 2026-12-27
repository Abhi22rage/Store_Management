import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/export_service.dart';
import 'package:smart_store/src/core/utils/csv_helper.dart';
import 'package:smart_store/src/core/utils/sales_invoice_helper.dart';
import 'package:smart_store/src/presentation/screens/dashboard/widgets/custom_range_picker.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/store_profile_service.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
// import 'package:smart_store/src/core/services/upi_payment_service.dart';
// import 'package:smart_store/src/presentation/screens/sales/widgets/upi_payment_dialog.dart';
import 'package:smart_store/src/presentation/screens/sales/widgets/invoice_receipt_dialog.dart';

enum DateFilter { all, today, singleDate, lastMonth, custom }

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _inventoryItems = [];
  List<dynamic> _salesHistory = [];
  List<dynamic> _categories = [];
  bool _isLoading = true;
  bool _isCompletingSale = false;

  // Cart State: { itemId: { 'item': item, 'quantity': qty } }
  final Map<String, Map<String, dynamic>> _cart = {};
  String _selectedPaymentMethod = 'Cash';

  final TextEditingController _cartSearchController = TextEditingController();
  final FocusNode _cartSearchFocus = FocusNode();
  bool _showCartSuggestions = false;

  final TextEditingController _salesSearchController = TextEditingController();
  bool _isSearchingSales = false;

  final TextEditingController _customerNameCtrl = TextEditingController();
  final TextEditingController _customerPhoneCtrl = TextEditingController();
  final TextEditingController _customerAddressCtrl = TextEditingController();
  final TextEditingController _discountCtrl = TextEditingController(text: '0');
  late String _digitalBillId;

  // Manual Item Entry State
  bool _isManualItemMode = false;
  final TextEditingController _customItemNameCtrl = TextEditingController();
  final TextEditingController _customItemDescCtrl = TextEditingController();
  final TextEditingController _customItemPriceCtrl = TextEditingController();
  int _customItemQty = 1;

  // Tax State
  double _sgstPercent = 0.0;
  double _cgstPercent = 0.0;
  double _igstPercent = 0.0;
  bool _isInterState = false; // Choose IGST vs (CGST+SGST)

  // Persisted across tab/route navigation so selected filter does not reset to All.
  static DateFilter _savedDateFilter = DateFilter.all;
  static DateTime? _savedSingleDate;
  static DateTimeRange? _savedCustomDateRange;

  late DateFilter _selectedDateFilter;
  DateTime? _selectedSingleDate;
  DateTimeRange? _customDateRange;

  // Pagination State (15 rows per page)
  int _currentPage = 1;
  static const int _pageSize = 15;

  @override
  void initState() {
    super.initState();
    _selectedDateFilter = _savedDateFilter;
    _selectedSingleDate = _savedSingleDate;
    _customDateRange = _savedCustomDateRange;
    _digitalBillId = _generateDigitalId();
    _loadTaxSettings();
    _loadData();
    BranchService().addListener(_onBranchChanged);
    DataRepository().addListener(_onDataRepoChanged);
  }

  void _onBranchChanged() {
    if (mounted) {
      _loadData();
    }
  }

  void _onDataRepoChanged() {
    _loadTaxSettings();
    final currentBranch = BranchService().currentBranch;
    final cachedInv = DataRepository().getCachedInventory(currentBranch);
    final cachedSales = DataRepository().getCachedSales(currentBranch);

    if (mounted) {
      setState(() {
        if (cachedInv != null) {
          _inventoryItems = cachedInv;
        }
        if (cachedSales != null) {
          final Map<String, dynamic> merged = {};
          for (var s in cachedSales) {
            final id = (s['id'] ?? s['invoiceNumber'] ?? s['invoice_number'])
                ?.toString();
            if (id != null && id.isNotEmpty) merged[id] = s;
          }
          _salesHistory = merged.values.toList();
          _sortSalesHistory();
        }
        if (cachedInv != null || cachedSales != null) {
          _isLoading = false;
        }
      });
    }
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

  String _formatPct(double val) {
    return val % 1 == 0 ? val.toInt().toString() : val.toString();
  }

  String _generateDigitalId() {
    final cachedSales = DataRepository().getCachedSales(
          BranchService().currentBranch,
        ) ??
        const [];
    return SalesInvoiceHelper.nextInvoiceNumberFromSales([
      ..._salesHistory,
      ...cachedSales,
    ]);
  }

  @override
  void dispose() {
    BranchService().removeListener(_onBranchChanged);
    DataRepository().removeListener(_onDataRepoChanged);
    _cartSearchController.dispose();
    _cartSearchFocus.dispose();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _customerAddressCtrl.dispose();
    _discountCtrl.dispose();
    _salesSearchController.dispose();
    _customItemNameCtrl.dispose();
    _customItemDescCtrl.dispose();
    _customItemPriceCtrl.dispose();
    super.dispose();
  }

  List<dynamic> get _filteredSalesHistory {
    if (_isLoading) {
      return List.generate(
        5,
        (index) => {
          'id': 'dummy_$index',
          'invoiceNumber': SalesInvoiceHelper.formatInvoiceNumber(
            DateTime.now(),
            index + 1,
          ),
          'customerName': 'Loading Customer Name',
          'customerPhone': '1234567890',
          'items': [{}, {}],
          'totalAmount': 1200.0,
          'createdAt': DateTime.now().toIso8601String(),
          'paymentMethod': 'Card',
        },
      );
    }
    final query = _salesSearchController.text.toLowerCase();

    return _salesHistory.where((sale) {
      // 1. Search Query Filter
      bool matchesQuery = true;
      if (query.isNotEmpty) {
        final invoiceNo = (sale['invoiceNumber'] ?? '')
            .toString()
            .toLowerCase();
        final customerName = (sale['customerName'] ?? '')
            .toString()
            .toLowerCase();
        final customerPhone = (sale['customerPhone'] ?? '')
            .toString()
            .toLowerCase();
        matchesQuery =
            invoiceNo.contains(query) ||
            customerName.contains(query) ||
            customerPhone.contains(query);
      }

      if (!matchesQuery) return false;

      // 2. Date Filter
      final saleDateStr = sale['createdAt'] ?? sale['date'];
      if (saleDateStr == null) return _selectedDateFilter == DateFilter.all;

      try {
        final saleDate = DateTime.parse(saleDateStr.toString()).toLocal();
        final now = DateTime.now();

        switch (_selectedDateFilter) {
          case DateFilter.today:
            return saleDate.year == now.year &&
                saleDate.month == now.month &&
                saleDate.day == now.day;
          case DateFilter.singleDate:
            if (_selectedSingleDate == null) return true;
            return saleDate.year == _selectedSingleDate!.year &&
                saleDate.month == _selectedSingleDate!.month &&
                saleDate.day == _selectedSingleDate!.day;
          case DateFilter.lastMonth:
            final thirtyDaysAgo = now.subtract(const Duration(days: 30));
            return saleDate.isAfter(thirtyDaysAgo);
          case DateFilter.custom:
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
              23,
              59,
              59,
            );
            return saleDate.isAtSameMomentAs(start) ||
                saleDate.isAtSameMomentAs(end) ||
                (saleDate.isAfter(start) && saleDate.isBefore(end));
          case DateFilter.all:
            return true;
        }
      } catch (_) {
        return _selectedDateFilter == DateFilter.all;
      }
    }).toList();
  }

  void _sortSalesHistory() {
    _salesHistory.sort((a, b) {
      final dtA =
          DateTime.tryParse((a['createdAt'] ?? a['date'] ?? '').toString()) ??
          DateTime(1970);
      final dtB =
          DateTime.tryParse((b['createdAt'] ?? b['date'] ?? '').toString()) ??
          DateTime(1970);
      return dtB.compareTo(dtA); // Descending order: Newest at top!
    });
  }

  Future<void> _loadData() async {
    final currentBranch = BranchService().currentBranch;
    final cachedInv = DataRepository().getCachedInventory(currentBranch);
    final cachedSales = DataRepository().getCachedSales(currentBranch);
    final cachedCats = DataRepository().getCachedCategories();

    if (cachedInv != null || cachedSales != null) {
      _inventoryItems = cachedInv ?? [];
      _salesHistory = List<dynamic>.from(cachedSales ?? []);
      _sortSalesHistory();
      _categories = cachedCats ?? [];
      _isLoading = false;
    } else {
      setState(() => _isLoading = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      _sgstPercent = prefs.getDouble('sgst_percent') ?? 0.0;
      _cgstPercent = prefs.getDouble('cgst_percent') ?? 0.0;
      _igstPercent = prefs.getDouble('igst_percent') ?? 0.0;

      final results = await Future.wait<dynamic>([
        DataRepository().getInventory(branch: currentBranch),
        DataRepository()
            .getSales(branch: currentBranch)
            .catchError((_) => <dynamic>[]),
        DataRepository().getCategories().catchError((_) => <dynamic>[]),
        _apiService.getNextSalesInvoiceNumber().catchError((_) => ''),
      ]);

      if (!mounted) return;
      setState(() {
        _inventoryItems = results[0] as List<dynamic>;
        final List<dynamic> remoteSales = results[1] as List<dynamic>;
        final Map<String, dynamic> merged = {};
        for (var s in remoteSales) {
          if (s['id'] != null) merged[s['id'].toString()] = s;
        }
        for (var s in _salesHistory) {
          if (s['id'] != null && !merged.containsKey(s['id'].toString())) {
            merged[s['id'].toString()] = s;
          }
        }
        _salesHistory = merged.values.toList();
        _sortSalesHistory();
        _categories = results[2] as List<dynamic>;
        final nextInv = (results[3] as String).trim();
        if (!_isCompletingSale) {
          _digitalBillId = nextInv.isNotEmpty ? nextInv : _generateDigitalId();
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportSales(String format) async {
    final salesToExport = _filteredSalesHistory;
    if (salesToExport.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No sales to export')));
      return;
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    bool isDialogOpen = true;
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    ).whenComplete(() => isDialogOpen = false);

    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storeDetails = StoreProfileService().toMap();
      if (format == 'csv') {
        final csvContent = ExportService.salesToCsv(
          salesToExport,
          storeDetails: storeDetails,
        );
        downloadCSV(content: csvContent, filename: 'sales_$timestamp.csv');
      } else {
        final bytes = await ExportService.salesToXlsx(
          salesToExport,
          storeDetails: storeDetails,
        );
        downloadBinaryFile(
          bytes: bytes,
          filename: 'sales_$timestamp.xlsx',
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
      }

      if (isDialogOpen && navigator.canPop()) {
        navigator.pop();
      }
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Downloaded ${salesToExport.length} ${salesToExport.length == 1 ? 'sale' : 'sales'} (${format.toUpperCase()})',
            ),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (isDialogOpen && navigator.canPop()) {
        navigator.pop();
      }
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  void _addToCart(Map<String, dynamic> item) {
    final bool isVariantSelected = item['isVariantSelected'] == true;
    if (!isVariantSelected &&
        (item['hasVariants'] == true ||
            (item['variants'] != null &&
                (item['variants'] as List).isNotEmpty))) {
      _showVariantPickerModal(context, item);
      return;
    }

    _addSingleItemToCart(item);
  }

  void _showVariantPickerModal(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final rawVars = (item['variants'] as List?) ?? [];
    final variants = rawVars
        .map((v) => ItemVariant.fromJson(Map<String, dynamic>.from(v as Map)))
        .toList();

    if (variants.isEmpty) {
      _addSingleItemToCart(item);
      return;
    }

    int selectedVarIndex = 0;
    ItemVariant selectedVar = variants[selectedVarIndex];

    // Multi-select sizes list for current variant
    final List<VariantSize> selectedSizes = [];
    if (selectedVar.sizes.isNotEmpty) {
      final inStock = selectedVar.sizes.firstWhere(
        (s) => s.stock > 0,
        orElse: () => selectedVar.sizes.first,
      );
      if (inStock.stock > 0) {
        selectedSizes.add(inStock);
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final double totalPrice = selectedSizes.fold(0.0, (sum, sz) {
              final price = sz.retailPrice > 0
                  ? sz.retailPrice
                  : (double.tryParse(
                          (item['retailPrice'] ?? item['price'] ?? 0)
                              .toString(),
                        ) ??
                        0.0);
              return sum + price;
            });

            String buttonText;
            if (selectedSizes.isEmpty) {
              buttonText = 'SELECT AT LEAST ONE SIZE';
            } else if (selectedSizes.length == 1) {
              final sz = selectedSizes.first;
              final price = sz.retailPrice > 0
                  ? sz.retailPrice
                  : (double.tryParse(
                          (item['retailPrice'] ?? item['price'] ?? 0)
                              .toString(),
                        ) ??
                        0.0);
              buttonText = 'ADD SIZE ${sz.size} (₹${price.toStringAsFixed(0)})';
            } else {
              buttonText =
                  'ADD ${selectedSizes.length} SIZES (₹${totalPrice.toStringAsFixed(0)})';
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item['name'] ?? 'Select Option',
                          style: GoogleFonts.manrope(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'Select Color / Variant:',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: variants.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final v = entry.value;
                      final isSel = idx == selectedVarIndex;
                      return ChoiceChip(
                        label: Text(v.color),
                        selected: isSel,
                        selectedColor: AppTheme.primary,
                        checkmarkColor: Colors.white,
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : AppTheme.onSurface,
                          fontWeight: isSel
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (sel) {
                          if (sel && selectedVarIndex != idx) {
                            setModalState(() {
                              selectedVarIndex = idx;
                              selectedVar = v;
                              selectedSizes.clear();
                              if (v.sizes.isNotEmpty) {
                                final inStock = v.sizes.firstWhere(
                                  (s) => s.stock > 0,
                                  orElse: () => v.sizes.first,
                                );
                                if (inStock.stock > 0) {
                                  selectedSizes.add(inStock);
                                }
                              }
                            });
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'Select Size & Stock:',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (selectedVar.sizes.isEmpty)
                    Text(
                      'No sizes configured for this variant.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: selectedVar.sizes.map((sz) {
                        final isSel = selectedSizes.any(
                          (s) =>
                              s.size.trim().toLowerCase() ==
                              sz.size.trim().toLowerCase(),
                        );
                        final isOut = sz.stock <= 0;
                        return ChoiceChip(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          label: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                sz.size,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isSel
                                      ? Colors.white
                                      : AppTheme.onSurface,
                                ),
                              ),
                              Text(
                                '₹${sz.retailPrice > 0 ? sz.retailPrice.toStringAsFixed(0) : item['retailPrice']} (${sz.stock} left)',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isSel
                                      ? Colors.white70
                                      : (isOut
                                            ? AppTheme.error
                                            : AppTheme.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                          selected: isSel,
                          selectedColor: AppTheme.primary,
                          checkmarkColor: Colors.white,
                          onSelected: isOut
                              ? null
                              : (sel) {
                                  setModalState(() {
                                    if (sel) {
                                      if (!selectedSizes.any(
                                        (s) =>
                                            s.size.trim().toLowerCase() ==
                                            sz.size.trim().toLowerCase(),
                                      )) {
                                        selectedSizes.add(sz);
                                      }
                                    } else {
                                      selectedSizes.removeWhere(
                                        (s) =>
                                            s.size.trim().toLowerCase() ==
                                            sz.size.trim().toLowerCase(),
                                      );
                                    }
                                  });
                                },
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.add_shopping_cart),
                      label: Text(buttonText),
                      onPressed: selectedSizes.isEmpty
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              for (final sz in selectedSizes) {
                                final variantItemId =
                                    '${item['id']}_${selectedVar.color}_${sz.size}';
                                final variantItemMap = <String, dynamic>{
                                  ...Map<String, dynamic>.from(item as Map),
                                  'id': variantItemId,
                                  'itemSizeId': sz.id,
                                  'name':
                                      '${item['name']} (${selectedVar.color} - ${sz.size})',
                                  'color': selectedVar.color,
                                  'size': sz.size,
                                  'price': sz.costPrice > 0
                                      ? sz.costPrice
                                      : item['price'],
                                  'costPrice': sz.costPrice > 0
                                      ? sz.costPrice
                                      : (double.tryParse(
                                              (item['costPrice'] ??
                                                      item['cost_price'] ??
                                                      item['price'] ??
                                                      0)
                                                  .toString(),
                                            ) ??
                                            0.0),
                                  'retailPrice': sz.retailPrice > 0
                                      ? sz.retailPrice
                                      : item['retailPrice'],
                                  'stock': sz.stock,
                                  'barcode': sz.barcode,
                                  'isVariantSelected': true,
                                };
                                _addSingleItemToCart(variantItemMap);
                              }
                              setState(() {
                                _cartSearchController.clear();
                                _showCartSuggestions = false;
                              });
                            },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _handleBarcodeSubmitted(String input) {
    final query = input.trim();
    if (query.isEmpty) return;

    // 1. Search for exact size barcode in variants matrix
    for (var item in _inventoryItems) {
      if (item['variants'] != null && (item['variants'] as List).isNotEmpty) {
        final rawVars = item['variants'] as List;
        for (var vMap in rawVars) {
          final color = vMap['color'] ?? '';
          final sizes = (vMap['sizes'] as List?) ?? [];
          for (var szMap in sizes) {
            final barcode = (szMap['barcode'] ?? '').toString();
            if (barcode.isNotEmpty &&
                barcode.toLowerCase() == query.toLowerCase()) {
              final variantItemId = '${item['id']}_${color}_${szMap['size']}';
              final variantItemMap = <String, dynamic>{
                ...Map<String, dynamic>.from(item as Map),
                'id': variantItemId,
                'itemSizeId': szMap['id']?.toString(),
                'name': '${item['name']} ($color - ${szMap['size']})',
                'color': color,
                'size': szMap['size']?.toString() ?? '',
                'price':
                    double.tryParse((szMap['cost_price'] ?? szMap['costPrice'] ?? '0').toString()) ??
                    item['price'],
                'costPrice':
                    double.tryParse((szMap['cost_price'] ?? szMap['costPrice'] ?? '0').toString()) ??
                    item['price'],
                'retailPrice':
                    double.tryParse(szMap['retail_price']?.toString() ?? '0') ??
                    item['retailPrice'],
                'stock': int.tryParse(szMap['stock']?.toString() ?? '0') ?? 0,
                'barcode': barcode,
                'isVariantSelected': true,
              };
              _addSingleItemToCart(variantItemMap);
              _cartSearchController.clear();
              setState(() => _showCartSuggestions = false);
              return;
            }
          }
        }
      }
      // 2. Direct item barcode match
      final itemBarcode = (item['barcode'] ?? '').toString();
      if (itemBarcode.isNotEmpty &&
          itemBarcode.toLowerCase() == query.toLowerCase()) {
        _addToCart(item);
        _cartSearchController.clear();
        setState(() => _showCartSuggestions = false);
        return;
      }
    }
  }

  void _addSingleItemToCart(Map<String, dynamic> item) {
    setState(() {
      final id = item['id'].toString();
      final stock = item['stock'] ?? 0;

      int currentQtyInCart = _cart[id]?['quantity'] ?? 0;

      if (currentQtyInCart < stock) {
        if (_cart.containsKey(id)) {
          _cart[id]!['quantity']++;
        } else {
          _cart[id] = {'item': item, 'quantity': 1};
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Not enough stock available for selected option!'),
          ),
        );
      }
    });
  }

  void _removeFromCart(String id) {
    setState(() {
      if (_cart.containsKey(id)) {
        if (_cart[id]!['quantity'] > 1) {
          _cart[id]!['quantity']--;
        } else {
          _cart.remove(id);
        }
      }
    });
  }

  double get _subtotal {
    return _cart.values.fold(0, (sum, entry) {
      final item = entry['item'];
      final double cost =
          double.tryParse(item['price']?.toString() ?? '0') ?? 0;
      final double ret =
          double.tryParse(item['retailPrice']?.toString() ?? '0') ?? 0;
      final double effectivePrice = ret > 0 ? ret : (cost > 0 ? cost * 2.0 : 0);
      return sum + (effectivePrice * entry['quantity']);
    });
  }

  double get _sgst => _isInterState ? 0 : (_subtotal * _sgstPercent / 100);
  double get _cgst => _isInterState ? 0 : (_subtotal * _cgstPercent / 100);
  double get _igst => _isInterState ? (_subtotal * _igstPercent / 100) : 0;
  double get _totalTax => _sgst + _cgst + _igst;
  double get _discount => double.tryParse(_discountCtrl.text) ?? 0.0;
  double get _total => (_subtotal + _totalTax) - _discount;

  Future<void> _completeSale() async {
    if (_cart.isEmpty || _isCompletingSale) return;

    final double payableAmount = _total;
    if (payableAmount < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid payable amount'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    // STEP 1: Dynamic UPI Payment Screen if UPI payment is selected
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
          invoiceNumber: _digitalBillId,
          payableAmount: payableAmount,
          storeName: merchantConfig['upiName'] ?? 'Smart Counter',
          merchantUpiId: merchantConfig['upiId'] ?? 'smartdukan@okhdfcbank',
          isSandbox: merchantConfig['gatewayStatus'] == 'SANDBOX',
        ),
      );

      // If user cancelled, abort gracefully without inserting or deducting stock
      if (result == null) {
        return;
      }
      verifiedUpiTxn = result;
    }
    */

    setState(() => _isCompletingSale = true);
    try {
      final invoice = {
        'invoiceNumber': _digitalBillId,
        'date': DateTime.now().toUtc().toIso8601String(),
        'customerName': _customerNameCtrl.text.isEmpty
            ? 'Walk-in Customer'
            : _customerNameCtrl.text,
        'customerPhone': _customerPhoneCtrl.text,
        'customerAddress': _customerAddressCtrl.text.trim(),
        'items': _cart.values.map((entry) {
          final item = entry['item'];
          final double cost =
              double.tryParse(
                (item['costPrice'] ??
                        item['cost_price'] ??
                        item['price'] ??
                        '0')
                    .toString(),
              ) ??
              0;
          final double ret =
              double.tryParse(
                (item['retailPrice'] ?? item['retail_price'] ?? '0').toString(),
              ) ??
              0;
          final double effectivePrice = ret > 0
              ? ret
              : (cost > 0 ? cost * 2.0 : 0);

          String? itemSizeId = (item['itemSizeId'] ?? item['item_size_id'])?.toString();
          if ((itemSizeId == null || itemSizeId.isEmpty) && item['variants'] is List) {
            final vars = item['variants'] as List;
            if (vars.length == 1 && vars.first is Map && vars.first['sizes'] is List) {
              final szList = vars.first['sizes'] as List;
              if (szList.length == 1 && szList.first is Map) {
                itemSizeId = szList.first['id']?.toString();
              }
            }
          }

          return {
            'itemId': item['id'].toString(),
            if (itemSizeId != null && itemSizeId.isNotEmpty) 'itemSizeId': itemSizeId,
            'name': item['name'],
            'color': item['color']?.toString() ?? '',
            'size': item['size']?.toString() ?? '',
            'quantity': entry['quantity'],
            'costPrice': cost,
            'pricePerPiece': effectivePrice,
            'totalPrice': effectivePrice * entry['quantity'],
          };
        }).toList(),
        'subTotal': _subtotal,
        'taxDetails': {
          'sgst': _sgst,
          'cgst': _cgst,
          'igst': _igst,
          'totalTax': _totalTax,
          'isInterState': _isInterState,
          'sgstPercent': _sgstPercent,
          'cgstPercent': _cgstPercent,
          'igstPercent': _igstPercent,
        },
        'discount': _discount,
        'grandTotal': _total,
        'paymentMethod': _selectedPaymentMethod,
        'paymentStatus': 'PAID',
      };

      dynamic createdSale;
      try {
        createdSale = await _apiService
            .createInvoiceSale(invoice, branch: BranchService().currentBranch)
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () {
                debugPrint(
                  '[SalesScreen] createInvoiceSale timed out, falling back to local invoice',
                );
                return invoice;
              },
            );
      } catch (err) {
        debugPrint(
          '[SalesScreen] createInvoiceSale error, falling back to local invoice: $err',
        );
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

      setState(() {
        _salesHistory.insert(0, saleData);
        _sortSalesHistory();
        _currentPage = 1;
        _cart.clear();
        _customerNameCtrl.clear();
        _customerPhoneCtrl.clear();
        _customerAddressCtrl.clear();
        _discountCtrl.text = '0';
        _selectedPaymentMethod = 'Cash';
        _digitalBillId = _generateDigitalId();
        _isCompletingSale = false;
      });

      // Background data sync so stock & history update without blocking UI
      _loadData();

      // Show final invoice screen with Print, Download & Share
      _showFinalInvoiceDialog(saleData);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCompletingSale = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error completing sale: $e'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  void _showFinalInvoiceDialog(Map<String, dynamic> sale) async {
    final prefs = await SharedPreferences.getInstance();
    final storeDetails = {
      ...StoreProfileService().toMap(),
      'store_name':
          prefs.getString('store_name') ?? StoreProfileService().displayName,
      'owner_name':
          prefs.getString('owner_name') ?? StoreProfileService().ownerName,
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
      builder: (ctx) => InvoiceReceiptDialog(
        saleData: sale,
        storeDetails: storeDetails,
        onNewSale: () {
          // Ready for new sale
        },
      ),
    );
  }

  bool get _hasActiveSalesFilters {
    return _salesSearchController.text.trim().isNotEmpty ||
        _selectedDateFilter != DateFilter.all;
  }

  void _persistSalesDateFilter() {
    _savedDateFilter = _selectedDateFilter;
    _savedSingleDate = _selectedSingleDate;
    _savedCustomDateRange = _customDateRange;
  }

  void _resetSalesFilters() {
    _salesSearchController.clear();
    setState(() {
      _isSearchingSales = false;
      _selectedDateFilter = DateFilter.all;
      _selectedSingleDate = null;
      _customDateRange = null;
      _currentPage = 1;
      _persistSalesDateFilter();
    });
  }

  Future<void> _selectSalesDateFilter(DateFilter filter) async {
    if (filter == DateFilter.singleDate) {
      final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: _selectedSingleDate ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(2030),
      );
      if (picked != null && mounted) {
        setState(() {
          _selectedDateFilter = DateFilter.singleDate;
          _selectedSingleDate = picked;
          _currentPage = 1;
          _persistSalesDateFilter();
        });
      }
      return;
    }

    if (filter == DateFilter.custom) {
      final DateTimeRange? picked = await showDialog<DateTimeRange>(
        context: context,
        builder: (context) => CustomRangePicker(
          initialStart:
              _customDateRange?.start ??
              DateTime.now().subtract(const Duration(days: 30)),
          initialEnd: _customDateRange?.end ?? DateTime.now(),
          allowSingleDate: false,
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _selectedDateFilter = DateFilter.custom;
          _customDateRange = picked;
          _currentPage = 1;
          _persistSalesDateFilter();
        });
      }
      return;
    }

    setState(() {
      _selectedDateFilter = filter;
      if (filter != DateFilter.singleDate) _selectedSingleDate = null;
      if (filter != DateFilter.custom) _customDateRange = null;
      _currentPage = 1;
      _persistSalesDateFilter();
    });
  }

  Widget _buildSalesHistory() {
    final filtered = _filteredSalesHistory;
    final int totalItems = filtered.length;
    final int totalPages = totalItems == 0
        ? 1
        : (totalItems / _pageSize).ceil();
    final int safePage = _currentPage > totalPages
        ? totalPages
        : (_currentPage < 1 ? 1 : _currentPage);
    final int startIndex = (safePage - 1) * _pageSize;
    final pagedSales = filtered.skip(startIndex).take(_pageSize).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSalesSectionHeader(totalItems),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _isSearchingSales
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _buildExpandableSalesSearch(),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: 12),
        _buildJellyDateToggleBar(),
        const SizedBox(height: 14),
        if (filtered.isEmpty)
          _buildSalesEmptyState()
        else ...[
          _buildSalesRecordsCard(pagedSales),
          const SizedBox(height: 14),
          _buildSalesPaginationBar(
            currentPage: safePage,
            totalPages: totalPages,
          ),
        ],
      ],
    );
  }

  Widget _buildSalesSectionHeader(int totalItems) {
    return Row(
      children: [
        const Icon(
          Icons.format_list_bulleted_rounded,
          size: 20,
          color: AppTheme.primary,
        ),
        const SizedBox(width: 8),
        Text(
          'Sales History',
          style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
        const Spacer(),
        InkWell(
          onTap: () {
            setState(() {
              _isSearchingSales = !_isSearchingSales;
              if (!_isSearchingSales &&
                  _salesSearchController.text.isNotEmpty) {
                _salesSearchController.clear();
                _currentPage = 1;
              }
            });
          },
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _isSearchingSales ? AppTheme.primary : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: _isSearchingSales
                    ? AppTheme.primary
                    : AppTheme.outlineVariant,
              ),
            ),
            child: Icon(
              _isSearchingSales ? Icons.close_rounded : Icons.search_rounded,
              size: 18,
              color: _isSearchingSales ? Colors.white : AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          onTap: _loadData,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: const Icon(
              Icons.refresh_rounded,
              size: 18,
              color: AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Text(
            '$totalItems ${totalItems == 1 ? 'invoice' : 'invoices'}',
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

  Widget _buildExpandableSalesSearch() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _salesSearchController,
            autofocus: true,
            onChanged: (_) => setState(() => _currentPage = 1),
            decoration: InputDecoration(
              hintText: 'Search invoice no, customer, or phone...',
              hintStyle: GoogleFonts.inter(
                fontSize: 12.5,
                color: AppTheme.onSurfaceVariant,
              ),
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              suffixIcon: _salesSearchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 17),
                      tooltip: 'Clear Search',
                      onPressed: () {
                        _salesSearchController.clear();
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
                borderSide: const BorderSide(color: AppTheme.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppTheme.primary,
                  width: 1.4,
                ),
              ),
            ),
          ),
        ),
        if (_salesSearchController.text.trim().isNotEmpty) ...[
          const SizedBox(width: 8),
          TextButton(
            onPressed: () {
              _salesSearchController.clear();
              setState(() => _currentPage = 1);
            },
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.secondary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
            child: Text(
              'Clear',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildJellyDateToggleBar() {
    final singleLabel =
        _selectedDateFilter == DateFilter.singleDate &&
            _selectedSingleDate != null
        ? DateFormat('dd MMM yyyy').format(_selectedSingleDate!)
        : 'Select Date';

    final customLabel =
        _selectedDateFilter == DateFilter.custom && _customDateRange != null
        ? (_customDateRange!.start.year == _customDateRange!.end.year &&
                  _customDateRange!.start.month ==
                      _customDateRange!.end.month &&
                  _customDateRange!.start.day == _customDateRange!.end.day
              ? DateFormat('dd/MM').format(_customDateRange!.start)
              : '${DateFormat('dd/MM').format(_customDateRange!.start)} - ${DateFormat('dd/MM').format(_customDateRange!.end)}')
        : 'Custom Range';

    final options = <(DateFilter, String, IconData?)>[
      (DateFilter.all, 'All', null),
      (DateFilter.today, 'Today', null),
      (DateFilter.lastMonth, 'Last 30 Days', null),
      (DateFilter.singleDate, singleLabel, Icons.event_rounded),
      (DateFilter.custom, customLabel, Icons.date_range_rounded),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppTheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final opt in options)
              _JellyTogglePill(
                label: opt.$2,
                icon: opt.$3,
                selected: _selectedDateFilter == opt.$1,
                onTap: () => _selectSalesDateFilter(opt.$1),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSalesEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 52,
            color: AppTheme.outline,
          ),
          const SizedBox(height: 14),
          Text(
            _hasActiveSalesFilters
                ? 'No matching invoices found'
                : 'No sales recorded yet',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _hasActiveSalesFilters
                ? 'Try adjusting your search or date range filter.'
                : 'Completed sales invoices will appear here.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          if (_hasActiveSalesFilters) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _resetSalesFilters,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: const Text('Reset Filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSalesRecordsCard(List<dynamic> pagedSales) {
    final headerStyle = GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: AppTheme.primary,
    );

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
                  child: Text('Date', style: headerStyle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: Text('Invoice No', style: headerStyle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Text('Customer', style: headerStyle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: headerStyle,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < pagedSales.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppTheme.outlineVariant),
            _buildSalesRecordRow(
              Map<String, dynamic>.from(pagedSales[i] as Map),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSalesRecordRow(Map<String, dynamic> sale) {
    String invNum = (sale['invoiceNumber'] ?? '').toString();
    if (invNum.isEmpty || (invNum.length >= 36 && invNum.contains('-'))) {
      final idStr = (sale['id'] ?? '').toString();
      final shortHash = idStr.contains('-') ? idStr.split('-').first : idStr;
      invNum = shortHash.isNotEmpty
          ? 'INV-${shortHash.toUpperCase()}'
          : 'INV-00000000';
    }

    final customer =
        (sale['customerName'] != null &&
            sale['customerName'].toString().trim().isNotEmpty)
        ? sale['customerName'].toString()
        : 'Walk-in Customer';
    final int itemQty = sale['items'] is List
        ? (sale['items'] as List).length
        : 1;
    final String method =
        (sale['paymentMethod'] ?? 'Cash').toString().trim().isEmpty
        ? 'Cash'
        : sale['paymentMethod'].toString();
    final Color methodColor = _getPaymentIconColor(method);

    final rawDate = (sale['createdAt'] ?? sale['date'] ?? '').toString();
    DateTime? dt;
    try {
      dt = DateTime.parse(rawDate).toLocal();
    } catch (_) {}
    final formattedDay = dt != null
        ? DateFormat('dd MMM, yyyy').format(dt)
        : rawDate;
    final formattedTime = dt != null ? DateFormat('hh:mm a').format(dt) : '';

    final amount =
        sale['grandTotal'] ??
        sale['grand_total'] ??
        sale['final_amount'] ??
        sale['totalAmount'] ??
        0;

    return InkWell(
      onTap: () => _showInvoiceDetailsDialog(context, sale),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Date
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formattedDay,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Invoice No
              Expanded(
                flex: 3,
                child: Text(
                  invNum,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.categoryBadgeText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Customer & Payment
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          _getPaymentIcon(method),
                          size: 13,
                          color: methodColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$method • $itemQty ${itemQty == 1 ? 'item' : 'items'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // Amount
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '₹${_formatAmount(amount)}',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSalesPaginationBar({
    required int currentPage,
    required int totalPages,
  }) {
    final canPrev = currentPage > 1;
    final canNext = currentPage < totalPages;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _SalesPaginationCircleButton(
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
        _SalesPaginationCircleButton(
          icon: Icons.chevron_right_rounded,
          enabled: canNext,
          onTap: canNext
              ? () => setState(() => _currentPage = currentPage + 1)
              : null,
        ),
      ],
    );
  }

  String _formatDate(dynamic dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr.toString()).toLocal();
      return DateFormat('dd MMM yyyy, hh:mm a').format(date);
    } catch (_) {
      return dateStr.toString();
    }
  }

  IconData _getPaymentIcon(dynamic method) {
    if (method == 'Card') return Icons.credit_card;
    if (method == 'UPI') return Icons.qr_code_2;
    return Icons.payments;
  }

  Color _getPaymentIconColor(dynamic method) {
    if (method == 'Card') return AppTheme.categoryBadgeText;
    if (method == 'UPI') return AppTheme.salesValueColor;
    return const Color(0xFF15803D);
  }

  void _showInvoiceDetailsDialog(
    BuildContext context,
    Map<String, dynamic> sale,
  ) {
    final items = (sale['items'] as List?) ?? [];
    final bool isInvoice = sale.containsKey('invoiceNumber');
    String invoiceNo = (sale['invoiceNumber'] ?? '').toString();
    if (invoiceNo.isEmpty ||
        (invoiceNo.length >= 36 && invoiceNo.contains('-'))) {
      final idStr = (sale['id'] ?? '').toString();
      final shortHash = idStr.contains('-') ? idStr.split('-').first : idStr;
      invoiceNo = shortHash.isNotEmpty
          ? 'INV-${shortHash.toUpperCase()}'
          : 'INV-00000000';
    }

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.8,
          constraints: const BoxConstraints(maxWidth: 600),
          decoration: BoxDecoration(
            color: AppTheme.background,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.outline.withValues(alpha: 0.1)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isInvoice ? Icons.receipt_long : Icons.shopping_basket,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            invoiceNo,
                            style: GoogleFonts.jetBrainsMono(
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                              color: AppTheme.primary,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            _formatDate(sale['createdAt'] ?? sale['date']),
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Customer Section
                      Text(
                        'CUSTOMER DETAILS',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.outline,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.person_outline,
                            size: 16,
                            color: AppTheme.outline,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            sale['customerName'] ?? 'Walk-in Customer',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      if (sale['customerPhone'] != null &&
                          sale['customerPhone'].toString().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.phone_outlined,
                              size: 16,
                              color: AppTheme.outline,
                            ),
                            const SizedBox(width: 8),
                            Text(sale['customerPhone'].toString()),
                          ],
                        ),
                      ],
                      if ((sale['customerAddress'] ??
                              sale['customer_address'] ??
                              '')
                          .toString()
                          .trim()
                          .isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: AppTheme.outline,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (sale['customerAddress'] ??
                                        sale['customer_address'])
                                    .toString()
                                    .trim(),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Divider(),
                      ),

                      // Items Table
                      Text(
                        'ORDER BREAKDOWN',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.outline,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Table(
                        columnWidths: const {
                          0: FlexColumnWidth(4),
                          1: FlexColumnWidth(1),
                          2: FlexColumnWidth(2.5),
                          3: FlexColumnWidth(2.5),
                        },
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(
                            children: [
                              _buildTableHeader('Item'),
                              _buildTableHeader('Qty'),
                              _buildTableHeader('Price'),
                              _buildTableHeader(
                                'Total',
                                align: TextAlign.right,
                              ),
                            ],
                          ),
                          ...items.map((item) {
                            final primeCat = _resolvePrimeCategory(
                              item['category'] ?? '',
                            );
                            final String rawItemName =
                                (item['name'] ??
                                        item['item_name'] ??
                                        item['description'] ??
                                        '')
                                    .toString()
                                    .trim();
                            final String cleanItemName =
                                (rawItemName.isEmpty ||
                                    rawItemName.toLowerCase() == 'unknown')
                                ? 'Sale Item'
                                : rawItemName;
                            final String displayName =
                                (primeCat.isNotEmpty &&
                                    !cleanItemName.toLowerCase().startsWith(
                                      primeCat.toLowerCase(),
                                    ))
                                ? '$primeCat - $cleanItemName'
                                : cleanItemName;
                            final color = item['color']?.toString() ?? '';
                            final size = item['size']?.toString() ?? '';
                            final List<String> details = [
                              if (color.isNotEmpty) 'Color: $color',
                              if (size.isNotEmpty) 'Size: $size',
                            ];
                            final detailsText = details.join(' • ');

                            return TableRow(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8.0,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (detailsText.isNotEmpty)
                                        Text(
                                          detailsText,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.outline,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8.0,
                                  ),
                                  child: Text(item['quantity'].toString()),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8.0,
                                  ),
                                  child: Text(
                                    '₹${_formatAmount(item['pricePerPiece'] ?? item['price'] ?? item['unitPrice'] ?? 0)}',
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8.0,
                                  ),
                                  child: Text(
                                    '₹${_formatAmount(item['totalPrice'] ?? item['amount'] ?? item['subtotal'] ?? 0)}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ],
                      ),

                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Divider(),
                      ),

                      // Calculate accurate Subtotal, Tax, Discount & Grand Total
                      Builder(
                        builder: (context) {
                          final double gTotal =
                              double.tryParse(
                                (sale['grandTotal'] ??
                                        sale['grand_total'] ??
                                        sale['final_amount'] ??
                                        sale['totalAmount'] ??
                                        0)
                                    .toString(),
                              ) ??
                              0.0;
                          final double discount =
                              double.tryParse(
                                (sale['discount'] ?? 0).toString(),
                              ) ??
                              0.0;
                          final double itemsSum = items.fold<double>(
                            0.0,
                            (sum, it) =>
                                sum +
                                (double.tryParse(
                                      (it['totalPrice'] ??
                                              it['amount'] ??
                                              it['subtotal'] ??
                                              0)
                                          .toString(),
                                    ) ??
                                    0.0),
                          );
                          final double dbSub =
                              double.tryParse(
                                (sale['subTotal'] ?? sale['sub_total'] ?? 0)
                                    .toString(),
                              ) ??
                              0.0;
                          final double effectiveSub = itemsSum > 0
                              ? itemsSum
                              : (dbSub > 0 && dbSub != gTotal ? dbSub : gTotal);
                          final double calculatedTax =
                              (gTotal - effectiveSub + discount).clamp(
                                0.0,
                                double.infinity,
                              );
                          final taxDetails =
                              sale['taxDetails'] ?? sale['tax_details'];

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSummaryRow(
                                'Subtotal',
                                '₹${_formatAmount(effectiveSub)}',
                              ),

                              // Tax Breakdown (Placed above Discount)
                              if (taxDetails != null && taxDetails is Map) ...[
                                if ((double.tryParse(
                                              taxDetails['sgst']?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0 ||
                                    (double.tryParse(
                                              taxDetails['sgstPercent']
                                                      ?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0)
                                  _buildSummaryRow(
                                    'SGST (${_formatPct(double.tryParse(taxDetails['sgstPercent']?.toString() ?? '') ?? _sgstPercent)}%)',
                                    '₹${_formatAmount(taxDetails['sgst'])}',
                                  ),
                                if ((double.tryParse(
                                              taxDetails['cgst']?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0 ||
                                    (double.tryParse(
                                              taxDetails['cgstPercent']
                                                      ?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0)
                                  _buildSummaryRow(
                                    'CGST (${_formatPct(double.tryParse(taxDetails['cgstPercent']?.toString() ?? '') ?? _cgstPercent)}%)',
                                    '₹${_formatAmount(taxDetails['cgst'])}',
                                  ),
                                if ((double.tryParse(
                                              taxDetails['igst']?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0 ||
                                    (double.tryParse(
                                              taxDetails['igstPercent']
                                                      ?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0)
                                  _buildSummaryRow(
                                    'IGST (${_formatPct(double.tryParse(taxDetails['igstPercent']?.toString() ?? '') ?? _igstPercent)}%)',
                                    '₹${_formatAmount(taxDetails['igst'])}',
                                  ),
                                if ((double.tryParse(
                                              taxDetails['totalTax']
                                                      ?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0 &&
                                    (double.tryParse(
                                              taxDetails['sgst']?.toString() ??
                                                  '0',
                                            ) ??
                                            0) ==
                                        0 &&
                                    (double.tryParse(
                                              taxDetails['igst']?.toString() ??
                                                  '0',
                                            ) ??
                                            0) ==
                                        0)
                                  _buildSummaryRow(
                                    'Tax / GST',
                                    '₹${_formatAmount(taxDetails['totalTax'])}',
                                  ),
                              ] else ...[
                                _buildSummaryRow(
                                  calculatedTax > 0 && effectiveSub > 0
                                      ? 'Tax / GST (${((calculatedTax / effectiveSub) * 100).toStringAsFixed(1)}%)'
                                      : 'Tax',
                                  '₹${_formatAmount(calculatedTax)}',
                                ),
                              ],

                              // Discount Box (Placed below Tax)
                              if (discount > 0) ...[
                                const SizedBox(height: 6),
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF16A34A,
                                    ).withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(
                                        0xFF16A34A,
                                      ).withValues(alpha: 0.25),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.local_offer_outlined,
                                            size: 16,
                                            color: Color(0xFF16A34A),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Discount Applied',
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: const Color(0xFF16A34A),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '-₹${_formatAmount(discount)}',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF16A34A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],

                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Grand Total',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                    ),
                                  ),
                                  Text(
                                    '₹${_formatAmount(gTotal)}',
                                    style: GoogleFonts.manrope(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 24,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.secondary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Payment: ${sale['paymentMethod'] ?? 'Cash'}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Actions
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              _showFinalInvoiceDialog(sale);
                            },
                            icon: const Icon(
                              Icons.receipt_long_rounded,
                              size: 18,
                            ),
                            label: const Text('VIEW & PRINT INVOICE'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: AppTheme.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('DONE'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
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

  String _formatAmount(dynamic val) {
    if (val == null) return '0';
    try {
      final double amount = double.parse(val.toString());
      if (amount % 1 == 0) return amount.toInt().toString();
      return amount.toStringAsFixed(2);
    } catch (_) {
      return val.toString();
    }
  }

  Widget _buildTableHeader(String text, {TextAlign align = TextAlign.left}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        text,
        textAlign: align,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: AppTheme.outline,
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: AppTheme.outline)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _resolvePrimeCategory(String categoryName) {
    if (categoryName.isEmpty) return '';
    for (var prime in _categories) {
      final primeName = prime['name']?.toString() ?? '';
      if (primeName.toLowerCase() == categoryName.toLowerCase()) {
        return primeName;
      }

      final List<dynamic> cat2List = prime['subcategories'] ?? [];
      for (var cat2 in cat2List) {
        final cat2Name = cat2 is Map
            ? (cat2['name']?.toString() ?? '')
            : cat2.toString();
        if (cat2Name.toLowerCase() == categoryName.toLowerCase()) {
          return primeName;
        }

        if (cat2 is Map && cat2['subcategories'] != null) {
          final List<dynamic> cat3List = cat2['subcategories'];
          for (var cat3 in cat3List) {
            final cat3Name = cat3.toString();
            if (cat3Name.toLowerCase() == categoryName.toLowerCase()) {
              return primeName;
            }
          }
        }
      }
    }
    return categoryName;
  }

  Widget _buildCartSearchResults() {
    final query = _cartSearchController.text.trim().toLowerCase();
    final results = _inventoryItems
        .where((item) {
          final name = (item['name'] ?? '').toString().toLowerCase();
          final color = (item['color'] ?? '').toString().toLowerCase();
          final size = (item['size'] ?? '').toString().toLowerCase();
          if (name.contains(query) ||
              color.contains(query) ||
              size.contains(query)) {
            return true;
          }

          // Match size matrix barcodes
          if (item['variants'] != null &&
              (item['variants'] as List).isNotEmpty) {
            final rawVars = item['variants'] as List;
            for (var v in rawVars) {
              final sizes = (v['sizes'] as List?) ?? [];
              for (var sz in sizes) {
                final barcode = (sz['barcode'] ?? '').toString().toLowerCase();
                if (barcode.isNotEmpty && barcode == query) return true;
              }
            }
          }
          return false;
        })
        .take(8)
        .toList();

    if (results.isEmpty) return const SizedBox.shrink();

    return Container(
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
        children: results.map((item) {
          final isOutOfStock = (item['stock'] ?? 0) <= 0;
          final primeCat = _resolvePrimeCategory(item['category'] ?? '');
          final size = item['size']?.toString() ?? '';
          final color = item['color']?.toString() ?? '';
          final double retailPriceVal =
              double.tryParse(item['retailPrice']?.toString() ?? '0') ?? 0;
          final double costPriceVal =
              double.tryParse(item['price']?.toString() ?? '0') ?? 0;
          final calculatedRetail = retailPriceVal > 0
              ? retailPriceVal
              : (costPriceVal > 0 ? costPriceVal * 2.0 : 0);

          final List<String> leftDetails = [
            if (primeCat.isNotEmpty) primeCat,
            if (size.isNotEmpty) 'Size: $size',
            if (color.isNotEmpty) 'Color: $color',
          ];
          final detailsText = leftDetails.join(' • ');

          return ListTile(
            dense: true,
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    item['name'] ?? '',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(
                  '₹${calculatedRetail.toStringAsFixed(0)}',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
            subtitle: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    detailsText,
                    style: TextStyle(
                      fontSize: 11,
                      color: isOutOfStock ? AppTheme.error : AppTheme.outline,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Stock: ${item['stock']}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isOutOfStock ? AppTheme.error : AppTheme.outline,
                  ),
                ),
              ],
            ),
            trailing: IconButton(
              icon: Icon(
                Icons.add_shopping_cart,
                size: 18,
                color: isOutOfStock ? AppTheme.outline : AppTheme.primary,
              ),
              onPressed: isOutOfStock
                  ? null
                  : () {
                      _addToCart(item);
                      setState(() {
                        _cartSearchController.clear();
                        _showCartSuggestions = false;
                      });
                      _cartSearchFocus.unfocus();
                    },
            ),
            onTap: isOutOfStock
                ? null
                : () {
                    _addToCart(item);
                    setState(() {
                      _cartSearchController.clear();
                      _showCartSuggestions = false;
                    });
                    _cartSearchFocus.unfocus();
                  },
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        centerTitle: true,
        leading: context.canPop()
            ? IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppTheme.primary,
                ),
                onPressed: () => context.pop(),
              )
            : null,
        title: Text(
          'INVOICE MANAGEMENT',
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: AppTheme.primary,
            letterSpacing: 2.0,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.primary),
            onPressed: _loadData,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: AppTheme.primary),
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: AppTheme.primary),
            onSelected: (val) {
              if (val == 'export_csv') _exportSales('csv');
              if (val == 'export_xlsx') _exportSales('xlsx');
            },
            itemBuilder: (context) => [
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
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/sales/new'),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.onPrimary,
        icon: const Icon(Icons.add),
        label: Text(
          'Daily Sales',
          style: GoogleFonts.inter(fontWeight: FontWeight.bold),
        ),
      ),
      body: Skeletonizer(
        enabled: _isLoading,
        containersColor: AppTheme.outline,
        effect: ShimmerEffect(
          baseColor: AppTheme.surfaceContainerHighest,
          highlightColor: AppTheme.surfaceContainer,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            children: [
              _buildCartSection(context),
              const SizedBox(height: 24),
              _buildSalesHistory(),
              const SizedBox(height: 96),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _salesFieldDecoration({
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

  BoxDecoration _salesCardDecoration() {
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

  Widget _buildCartSection(BuildContext context) {
    final cartEntries = _cart.values.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section Header (matches Sales History header)
        Row(
          children: [
            const Icon(
              Icons.receipt_long_rounded,
              size: 20,
              color: AppTheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'New Sale',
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
                  _digitalBillId,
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Text(
                DateFormat('dd MMM').format(DateTime.now()),
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Card 1: Customer Details, Add Item & Cart Items
        Container(
          decoration: _salesCardDecoration(),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customerNameCtrl,
                      decoration: _salesFieldDecoration(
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
                      decoration: _salesFieldDecoration(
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
              // Customer Address input below name & phone
              TextField(
                controller: _customerAddressCtrl,
                minLines: 1,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: _salesFieldDecoration(
                  hintText: 'Customer address (optional)',
                  prefixIcon: Icons.location_on_outlined,
                ),
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.primary,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: AppTheme.outlineVariant),
              ),
              Row(
                children: [
                  Text(
                    'Add Item',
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
                        _JellyTogglePill(
                          label: 'Search / Scan',
                          selected: !_isManualItemMode,
                          onTap: () {
                            if (_isManualItemMode) {
                              setState(() => _isManualItemMode = false);
                            }
                          },
                        ),
                        _JellyTogglePill(
                          label: 'Manual Item',
                          selected: _isManualItemMode,
                          onTap: () {
                            if (!_isManualItemMode) {
                              setState(() => _isManualItemMode = true);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!_isManualItemMode) ...[
                TextField(
                  controller: _cartSearchController,
                  focusNode: _cartSearchFocus,
                  onChanged: (val) =>
                      setState(() => _showCartSuggestions = val.isNotEmpty),
                  onSubmitted: (val) => _handleBarcodeSubmitted(val),
                  onTap: () => setState(
                    () => _showCartSuggestions =
                        _cartSearchController.text.isNotEmpty,
                  ),
                  decoration: _salesFieldDecoration(
                    hintText: 'Search product or scan size barcode...',
                    prefixIcon: Icons.search_rounded,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_cartSearchController.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 17),
                            tooltip: 'Clear Search',
                            onPressed: () {
                              setState(() {
                                _cartSearchController.clear();
                                _showCartSuggestions = false;
                              });
                            },
                          ),
                        IconButton(
                          icon: const Icon(
                            Icons.qr_code_scanner_rounded,
                            color: AppTheme.primary,
                            size: 20,
                          ),
                          tooltip: 'Focus Barcode Scanner',
                          onPressed: () {
                            _cartSearchFocus.requestFocus();
                            if (_cartSearchController.text.isNotEmpty) {
                              _handleBarcodeSubmitted(
                                _cartSearchController.text,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.primary,
                  ),
                ),
                if (_showCartSuggestions &&
                    _cartSearchController.text.isNotEmpty)
                  _buildCartSearchResults(),
              ] else ...[
                _buildManualItemForm(),
              ],
                  ],
                ),
              ),
              // Cart Items section (merged into Card 1)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  border: Border(
                    top: BorderSide(color: AppTheme.outlineVariant),
                    bottom: BorderSide(color: AppTheme.outlineVariant),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      'Cart Items',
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
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Text(
                        '${_cart.length} ${_cart.length == 1 ? 'item' : 'items'}',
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
              if (cartEntries.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.shopping_cart_outlined,
                        size: 36,
                        color: AppTheme.outline,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No items in cart yet',
                        style: GoogleFonts.outfit(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Search a product, scan a barcode, or add a manual item above.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Column(
                  children: [
                    for (int i = 0; i < cartEntries.length; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          color: AppTheme.outlineVariant,
                        ),
                      _buildCartItem(cartEntries[i]),
                    ],
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Card 2: Checkout Summary, Payment & Complete Sale
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _salesCardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTotalRow(
                'Subtotal',
                '₹${_subtotal.toStringAsFixed(2)}',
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
                        fillColor: Colors.white,
                        filled: true,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: _buildTotalRow(
                  'Total Payable',
                  '₹${_total.toStringAsFixed(2)}',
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
                        _JellyTogglePill(
                          label: 'Local GST',
                          selected: !_isInterState,
                          onTap: () {
                            if (_isInterState) {
                              setState(() => _isInterState = false);
                            }
                          },
                        ),
                        _JellyTogglePill(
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
                      child: _buildPaymentMethod(
                        'Cash',
                        Icons.payments_outlined,
                        _selectedPaymentMethod == 'Cash',
                      ),
                    ),
                    Expanded(
                      child: _buildPaymentMethod(
                        'Card',
                        Icons.credit_card_rounded,
                        _selectedPaymentMethod == 'Card',
                      ),
                    ),
                    Expanded(
                      child: _buildPaymentMethod(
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
                onPressed: (_cart.isEmpty || _isCompletingSale)
                    ? null
                    : _completeSale,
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
                child: _isCompletingSale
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
                            'Processing...',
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
                            'Complete Sale',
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
                              '₹${_formatAmount(_total)}',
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
        ),
      ],
    );
  }

  Widget _buildCartItem(Map<String, dynamic> entry) {
    final item = entry['item'];
    final qty = entry['quantity'];

    final primeCat = _resolvePrimeCategory(item['category'] ?? '');
    final size = item['size']?.toString() ?? '';
    final color = item['color']?.toString() ?? '';
    final double retailPriceVal =
        double.tryParse(item['retailPrice']?.toString() ?? '0') ?? 0;
    final double costPriceVal =
        double.tryParse(item['price']?.toString() ?? '0') ?? 0;
    final calculatedRetail = retailPriceVal > 0
        ? retailPriceVal
        : (costPriceVal > 0 ? costPriceVal * 2.0 : 0);

    final List<String> leftDetails = [
      if (primeCat.isNotEmpty) primeCat,
      if (size.isNotEmpty) 'Size $size',
      if (color.isNotEmpty) color,
      '₹${calculatedRetail.toStringAsFixed(0)} each',
    ];
    final detailsText = leftDetails.join(' • ');
    final lineTotal = calculatedRetail * ((qty as num?)?.toInt() ?? 1);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: const Icon(
              Icons.checkroom_outlined,
              size: 18,
              color: AppTheme.categoryBadgeText,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['name'] ?? 'Unknown',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detailsText,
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
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_rounded, size: 15),
                  onPressed: () => _removeFromCart(item['id'].toString()),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    qty.toString(),
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded, size: 15),
                  onPressed: () => _addSingleItemToCart(item),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '₹${lineTotal.toStringAsFixed(0)}',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                  color: AppTheme.primary,
                ),
              ),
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

  Widget _buildPaymentMethod(String text, IconData icon, bool selected) {
    return _JellyTogglePill(
      label: text,
      icon: icon,
      selected: selected,
      expand: true,
      onTap: () => setState(() => _selectedPaymentMethod = text),
    );
  }

  Widget _buildManualItemForm() {
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isDesktop) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _customItemNameCtrl,
                    decoration: InputDecoration(
                      hintText: 'Item Name *',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: AppTheme.outline.withValues(alpha: 0.6),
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
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _customItemDescCtrl,
                    decoration: InputDecoration(
                      hintText: 'Description / Note (Optional)',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: AppTheme.outline.withValues(alpha: 0.6),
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
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _customItemPriceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: InputDecoration(
                      hintText: 'Price *',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: AppTheme.outline.withValues(alpha: 0.6),
                      ),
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
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Qty',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.outline,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildQuantitySelector(),
                  ],
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: ElevatedButton.icon(
                    onPressed: _addCustomItemToCart,
                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                    label: const Text('Add to Cart'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      backgroundColor: AppTheme.primary,
                      foregroundColor: AppTheme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            TextField(
              controller: _customItemNameCtrl,
              decoration: InputDecoration(
                hintText: 'Item Name *',
                hintStyle: TextStyle(
                  fontSize: 12,
                  color: AppTheme.outline.withValues(alpha: 0.6),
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
            TextField(
              controller: _customItemDescCtrl,
              decoration: InputDecoration(
                hintText: 'Description / Note (Optional)',
                hintStyle: TextStyle(
                  fontSize: 12,
                  color: AppTheme.outline.withValues(alpha: 0.6),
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
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _customItemPriceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: InputDecoration(
                      hintText: 'Price *',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: AppTheme.outline.withValues(alpha: 0.6),
                      ),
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
                ),
                const SizedBox(width: 12),
                _buildQuantitySelector(),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _addCustomItemToCart,
              icon: const Icon(Icons.add_shopping_cart, size: 18),
              label: const Text('Add to Cart'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuantitySelector() {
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
            onPressed: _customItemQty > 1
                ? () => setState(() => _customItemQty--)
                : null,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '$_customItemQty',
              style: GoogleFonts.jetBrainsMono(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppTheme.primary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 16),
            onPressed: () => setState(() => _customItemQty++),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }

  void _addCustomItemToCart() {
    final name = _customItemNameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an item name')),
      );
      return;
    }

    final double price =
        double.tryParse(_customItemPriceCtrl.text.trim()) ?? 0.0;
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid price')),
      );
      return;
    }

    final String desc = _customItemDescCtrl.text.trim();
    final String customId = 'custom_${DateTime.now().millisecondsSinceEpoch}';

    final customItemMap = {
      'id': customId,
      'name': name,
      'category': 'Custom',
      'description': desc,
      'color': desc,
      'size': '',
      'price': price,
      'retailPrice': price,
      'stock': 999999,
      'isCustom': true,
    };

    setState(() {
      if (_cart.containsKey(customId)) {
        _cart[customId]!['quantity'] += _customItemQty;
      } else {
        _cart[customId] = {'item': customItemMap, 'quantity': _customItemQty};
      }

      _customItemNameCtrl.clear();
      _customItemDescCtrl.clear();
      _customItemPriceCtrl.clear();
      _customItemQty = 1;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$name added to cart!'),
        backgroundColor: const Color(0xFF16A34A),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _SalesPaginationCircleButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;

  const _SalesPaginationCircleButton({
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

class _JellyTogglePill extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool expand;
  final VoidCallback onTap;

  const _JellyTogglePill({
    required this.label,
    this.icon,
    required this.selected,
    this.expand = false,
    required this.onTap,
  });

  @override
  State<_JellyTogglePill> createState() => _JellyTogglePillState();
}

class _JellyTogglePillState extends State<_JellyTogglePill> {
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
