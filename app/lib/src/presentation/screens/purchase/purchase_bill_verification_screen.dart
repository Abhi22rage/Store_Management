import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/inventory_transaction_service.dart';
import 'package:smart_store/src/core/services/ocr_extraction_service.dart';
import 'package:smart_store/src/core/services/product_matching_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'widgets/document_preview_viewer.dart';
import 'widgets/purchase_payment_dialog.dart' show PickedPaymentProof;
import 'widgets/quick_create_product_dialog.dart';

/// Purchase Bill Verification Screen.
///
/// Provides a split-screen or stacked interface showing the original document preview
/// on one side and the extracted, editable purchase data on the other.
/// Guarantees that stock is only updated upon explicit user confirmation.
class PurchaseBillVerificationScreen extends StatefulWidget {
  final Map<String, dynamic> arguments;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> supplier)?
  onCreateSupplier;
  final Future<dynamic> Function(Map<String, dynamic> purchasePayload)?
  onSubmitPurchase;
  final Future<PickedPaymentProof?> Function()? proofPicker;

  const PurchaseBillVerificationScreen({
    super.key,
    required this.arguments,
    this.onCreateSupplier,
    this.onSubmitPurchase,
    this.proofPicker,
  });

  @override
  State<PurchaseBillVerificationScreen> createState() =>
      _PurchaseBillVerificationScreenState();
}

class _PurchaseBillVerificationScreenState
    extends State<PurchaseBillVerificationScreen> {
  final _apiService = ApiService();
  final _repository = DataRepository();
  final _txService = InventoryTransactionService.instance;
  final _ocrService = OcrExtractionService.instance;

  // Document metadata
  late Uint8List? _fileBytes;
  late String _fileName;
  late String _mimeType;
  late String? _publicUrl;
  late String? _extractionRecordId;

  // Extracted data & matching
  late Map<String, dynamic> _extractedData;
  late Map<String, dynamic> _supplierMatch;
  late List<Map<String, dynamic>> _lineItems;
  Map<String, dynamic>? _duplicateRecord;

  // Suppliers & inventory masters
  List<dynamic> _existingSuppliers = [];
  List<dynamic> _inventory = [];
  List<dynamic> _categories = [];
  bool _isLoadingMasters = true;

  // Form controllers & state
  String? _selectedSupplierId;
  String? _selectedSupplierName;
  late TextEditingController _invoiceNoController;
  late TextEditingController _poNoController;
  late TextEditingController _discountController;
  late TextEditingController _additionalChargesController;
  late TextEditingController _notesController;
  final _paymentFormKey = GlobalKey<FormState>();
  final _partialAmountController = TextEditingController();
  final _paymentRefController = TextEditingController();
  final _paymentRemarksController = TextEditingController();
  DateTime _invoiceDate = DateTime.now();
  DateTime _paymentDate = DateTime.now();
  String _paymentMode = 'Bank Transfer';
  String _paymentStatus = 'Unpaid';
  PickedPaymentProof? _proofFile;
  String? _paymentValidationError;

  bool _isSaving = false;
  String? _submissionError;

  bool get _hasPaymentEntry =>
      _paymentStatus == 'Paid' || _paymentStatus == 'Partial';

  bool get _isDigitalPaymentMode =>
      _paymentMode == 'UPI' ||
      _paymentMode == 'Bank Transfer' ||
      _paymentMode == 'Credit Card';

  bool get _isChequePaymentMode => _paymentMode == 'Cheque';

  double get _rawPartialAmount =>
      double.tryParse(_partialAmountController.text.trim()) ?? 0.0;

  double get _effectivePaidAmount {
    if (_paymentStatus == 'Paid') return _calculatedGrandTotal;
    if (_paymentStatus == 'Partial') {
      return _rawPartialAmount.clamp(0.0, _calculatedGrandTotal);
    }
    return 0.0;
  }

  String get _effectivePaymentStatus {
    if (_paymentStatus == 'Partial' &&
        _calculatedGrandTotal > 0 &&
        _rawPartialAmount >= _calculatedGrandTotal - 0.009) {
      return 'Paid';
    }
    return _paymentStatus;
  }

  double get _remainingDue => (_calculatedGrandTotal - _effectivePaidAmount)
      .clamp(0.0, _calculatedGrandTotal);

  @override
  void initState() {
    super.initState();
    _initFromArguments();
    _loadMasterData();
  }

  void _initFromArguments() {
    final args = widget.arguments;
    _fileBytes = args['fileBytes'] as Uint8List?;
    _fileName = args['fileName']?.toString() ?? 'Invoice_Bill.pdf';
    _mimeType = args['mimeType']?.toString() ?? 'application/pdf';
    _publicUrl = args['publicUrl']?.toString();
    _extractionRecordId = args['extractionRecordId']?.toString();

    _extractedData = Map<String, dynamic>.from(
      args['extractedData'] as Map? ?? {},
    );
    _supplierMatch = Map<String, dynamic>.from(
      args['supplierMatch'] as Map? ?? {},
    );
    _duplicateRecord = args['duplicateRecord'] as Map<String, dynamic>?;

    final initialItems = args['matchedItems'] as List? ?? [];
    _lineItems = initialItems
        .map((it) => Map<String, dynamic>.from(it as Map))
        .toList();

    // Initialize invoice details
    final invData = _extractedData['invoice'] as Map<String, dynamic>? ?? {};
    _invoiceNoController = TextEditingController(
      text:
          invData['invoice_number']?.toString() ??
          'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    _poNoController = TextEditingController(
      text: invData['po_number']?.toString() ?? '',
    );

    if (invData['invoice_date'] != null) {
      try {
        _invoiceDate = DateTime.parse(invData['invoice_date'].toString());
      } catch (_) {
        _invoiceDate = DateTime.now();
      }
    }

    final finData = _extractedData['financials'] as Map<String, dynamic>? ?? {};
    final discVal =
        double.tryParse((finData['discount'] ?? '').toString()) ?? 0.0;
    final rawAddVal =
        double.tryParse((finData['additional_charges'] ?? '').toString()) ??
        0.0;
    final taxVal =
        double.tryParse((finData['tax_amount'] ?? '').toString()) ??
        ((double.tryParse((finData['cgst'] ?? '').toString()) ?? 0.0) +
            (double.tryParse((finData['sgst'] ?? '').toString()) ?? 0.0) +
            (double.tryParse((finData['igst'] ?? '').toString()) ?? 0.0));
    final addVal = rawAddVal > 0 ? rawAddVal : taxVal;

    _discountController = TextEditingController(
      text: discVal > 0 ? discVal.toStringAsFixed(2) : '0',
    );
    _additionalChargesController = TextEditingController(
      text: addVal > 0 ? addVal.toStringAsFixed(2) : '0',
    );
    _notesController = TextEditingController(
      text: 'Extracted via AI OCR from $_fileName',
    );

    // Supplier initial mapping
    if (_supplierMatch['supplier'] is Map) {
      final sup = Map<String, dynamic>.from(_supplierMatch['supplier'] as Map);
      _selectedSupplierId = sup['id']?.toString();
      _selectedSupplierName = _formatSupplierDisplayName(sup);
    }

    // Pre-seed suppliers/inventory if passed via arguments (e.g., tests or cache)
    if (args['existingSuppliers'] is List) {
      _existingSuppliers = List<dynamic>.from(
        args['existingSuppliers'] as List,
      );
      _isLoadingMasters = false;
    }
    if (args['inventory'] is List) {
      _inventory = List<dynamic>.from(args['inventory'] as List);
    }
    if (args['categories'] is List) {
      _categories = List<dynamic>.from(args['categories'] as List);
    }
  }

  String _formatSupplierDisplayName(Map<dynamic, dynamic> s) {
    final biz = (s['businessName'] ?? s['business_name'] ?? '')
        .toString()
        .trim();
    final name = (s['name'] ?? '').toString().trim();
    if (biz.isNotEmpty &&
        name.isNotEmpty &&
        biz.toLowerCase() != name.toLowerCase()) {
      return '$biz ($name)';
    }
    if (biz.isNotEmpty) return biz;
    if (name.isNotEmpty) return name;
    return 'Supplier';
  }

  Future<void> _loadMasterData() async {
    if (!_isLoadingMasters) return;
    try {
      final currentBranch = BranchService().currentBranch;
      final results = await Future.wait([
        _repository.getSuppliers(),
        _repository.getInventory(branch: currentBranch),
        _repository.getCategories(),
      ]);

      if (mounted) {
        setState(() {
          _existingSuppliers = results[0];
          _inventory = results[1];
          _categories = results[2];
          _isLoadingMasters = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingMasters = false);
      }
    }
  }

  @override
  void dispose() {
    _invoiceNoController.dispose();
    _poNoController.dispose();
    _discountController.dispose();
    _additionalChargesController.dispose();
    _notesController.dispose();
    _partialAmountController.dispose();
    _paymentRefController.dispose();
    _paymentRemarksController.dispose();
    super.dispose();
  }

  // --- Calculation Helpers ---
  double get _itemsSubtotal {
    return _lineItems.fold<double>(0.0, (sum, it) {
      final qty = int.tryParse(it['verifiedQuantity']?.toString() ?? '1') ?? 1;
      final rate =
          double.tryParse(it['verifiedRate']?.toString() ?? '0') ?? 0.0;
      final disc =
          double.tryParse(it['verifiedDiscount']?.toString() ?? '0') ?? 0.0;
      return sum + ((qty * rate) - disc);
    });
  }

  int get _totalPieces {
    return _lineItems.fold<int>(0, (sum, it) {
      return sum +
          (int.tryParse(it['verifiedQuantity']?.toString() ?? '1') ?? 1);
    });
  }

  double get _overallDiscount =>
      double.tryParse(_discountController.text.trim()) ?? 0.0;
  double get _additionalCharges =>
      double.tryParse(_additionalChargesController.text.trim()) ?? 0.0;
  double get _calculatedGrandTotal =>
      (_itemsSubtotal - _overallDiscount + _additionalCharges).clamp(
        0.0,
        double.infinity,
      );

  double get _extractedGrandTotal {
    final finData = _extractedData['financials'] as Map<String, dynamic>? ?? {};
    return (finData['grand_total'] as num?)?.toDouble() ??
        _calculatedGrandTotal;
  }

  double get _totalDiscrepancy =>
      (_calculatedGrandTotal - _extractedGrandTotal).abs();

  // --- Quick Create Product Dialog ---
  Future<void> _openQuickCreateProductDialog(int itemIndex) async {
    final item = _lineItems[itemIndex];
    final createdProduct = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => QuickCreateProductDialog(
        initialName:
            item['verifiedName']?.toString() ??
            item['raw_name']?.toString() ??
            '',
        initialSku:
            item['verifiedSku']?.toString() ?? item['sku']?.toString() ?? '',
        initialSize:
            item['verifiedSize']?.toString() ?? item['size']?.toString() ?? '',
        initialColour:
            item['verifiedColour']?.toString() ??
            item['colour']?.toString() ??
            '',
        initialPurchaseRate: (item['verifiedRate'] as num?)?.toDouble() ?? 0.0,
        categories: _categories,
        branch: BranchService().currentBranch,
      ),
    );

    if (createdProduct != null && mounted) {
      setState(() {
        _lineItems[itemIndex]['matchStatus'] = ProductMatchStatus.matched;
        _lineItems[itemIndex]['matchedProduct'] = createdProduct;
        _lineItems[itemIndex]['verifiedName'] =
            createdProduct['name'] ?? createdProduct['item_name'];
        _lineItems[itemIndex]['verifiedSku'] =
            createdProduct['barcode'] ?? createdProduct['sku'];
        _lineItems[itemIndex]['itemId'] = createdProduct['id'];
        _inventory.add(createdProduct);
      });
    }
  }

  // --- Quick Add Supplier Dialog (Pre-filled with complete extracted details) ---
  Future<void> _openQuickAddSupplierDialog() async {
    final extSup = _extractedData['supplier'] as Map<String, dynamic>? ?? {};
    final extInv = _extractedData['invoice'] as Map<String, dynamic>? ?? {};

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _QuickAddSupplierDialog(
        extractedSupplier: extSup,
        extractedInvoice: extInv,
        onSave: (payload) async {
          final dynamic created = widget.onCreateSupplier != null
              ? await widget.onCreateSupplier!(payload)
              : await _apiService.createSupplier(payload);
          return created is Map
              ? Map<String, dynamic>.from(created)
              : <String, dynamic>{};
        },
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _existingSuppliers.add(result);
        _selectedSupplierId = result['id']?.toString();
        _selectedSupplierName = _formatSupplierDisplayName(result);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added "$_selectedSupplierName" to Supplier Directory.',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  // --- Purchase Submission (Draft vs Confirmed) ---
  Future<void> _submitPurchase({required bool confirmImmediately}) async {
    if (_lineItems.isEmpty) {
      setState(
        () => _submissionError = 'Cannot save purchase without any line items.',
      );
      return;
    }

    // Check if any items remain unmatched
    final unmatchedCount = _lineItems.where((it) {
      final status = it['matchStatus'];
      final hasId = it['itemId'] != null || it['matchedProduct']?['id'] != null;
      return status == ProductMatchStatus.unmatched && !hasId;
    }).length;

    if (unmatchedCount > 0 && confirmImmediately) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            'Unmatched Items Detected',
            style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
          ),
          content: Text(
            'There are $unmatchedCount items not yet linked to master inventory products. Please link them or quick-add them to inventory so stock can be credited properly.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Review Items'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save as Draft Instead'),
            ),
          ],
        ),
      );

      if (proceed == true) {
        _submitPurchase(confirmImmediately: false);
      }
      return;
    }

    if (_hasPaymentEntry &&
        !(_paymentFormKey.currentState?.validate() ?? true)) {
      setState(() {
        _submissionError =
            _paymentValidationError ??
            'Please complete the required payment details.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _submissionError = null;
      _paymentValidationError = null;
    });

    try {
      final currentBranch = BranchService().currentBranch;

      // Prepare items list
      final itemsPayload = _lineItems.map((it) {
        final matchedProd = it['matchedProduct'] as Map<String, dynamic>?;
        final itemId = it['itemId'] ?? matchedProd?['id'];
        final itemName =
            it['verifiedName'] ??
            matchedProd?['name'] ??
            it['raw_name'] ??
            'Product';
        final qty =
            int.tryParse(it['verifiedQuantity']?.toString() ?? '1') ?? 1;
        final rate =
            double.tryParse(it['verifiedRate']?.toString() ?? '0') ?? 0.0;
        final disc =
            double.tryParse(it['verifiedDiscount']?.toString() ?? '0') ?? 0.0;
        final subtotal = (qty * rate) - disc;

        return {
          'itemId': itemId,
          'itemName': itemName,
          'size': it['verifiedSize'] ?? it['size'] ?? '',
          'colour': it['verifiedColour'] ?? it['colour'] ?? '',
          'quantity': qty,
          'unitPrice': rate,
          'discount': disc,
          'subtotal': subtotal,
        };
      }).toList();

      final resolvedPaymentStatus = _effectivePaymentStatus;
      final paidAmt = _effectivePaidAmount;
      final paymentRef = (_isDigitalPaymentMode || _isChequePaymentMode)
          ? _paymentRefController.text.trim()
          : '';
      final paymentRemarks = _paymentMode == 'Cash'
          ? _paymentRemarksController.text.trim()
          : '';

      final purchasePayload = <String, dynamic>{
        'supplierId': _selectedSupplierId,
        'invoiceNo': _invoiceNoController.text.trim(),
        'date': _invoiceDate.toIso8601String(),
        'totalAmount': _itemsSubtotal,
        'discount': _overallDiscount,
        'additionalCharges': _additionalCharges,
        'grandTotal': _calculatedGrandTotal,
        'paymentMethod': _paymentMode,
        'paymentStatus': resolvedPaymentStatus,
        'paidAmount': paidAmt,
        'remainingAmount': _remainingDue,
        if (_hasPaymentEntry) 'paymentDate': _paymentDate.toIso8601String(),
        if (_hasPaymentEntry && paymentRef.isNotEmpty)
          'paymentReferenceNo': paymentRef,
        if (_hasPaymentEntry && paymentRemarks.isNotEmpty)
          'paymentRemarks': paymentRemarks,
        if (_hasPaymentEntry &&
            _isDigitalPaymentMode &&
            _proofFile != null) ...{
          'paymentAttachmentBytes': _proofFile!.bytes,
          'paymentAttachmentName': _proofFile!.name,
          'paymentAttachmentMime': _proofFile!.mimeType ?? '',
        },
        'status': confirmImmediately ? 'Confirmed' : 'Draft',
        'purchaseType': 'ocr_bill',
        if ((_publicUrl ?? '').trim().isNotEmpty) 'billUrl': _publicUrl!.trim(),
        if ((_publicUrl ?? '').trim().isEmpty &&
            _fileBytes != null &&
            _fileBytes!.isNotEmpty) ...{
          'billBytes': _fileBytes,
          'billFileName': _fileName,
          'billMimeType': _mimeType,
        },
        'notes': _notesController.text.trim(),
        'items': itemsPayload,
      };

      // Call API Service (or injected test handler) to create purchase record
      final res = widget.onSubmitPurchase != null
          ? await widget.onSubmitPurchase!(purchasePayload)
          : await _apiService.createPurchase(
              purchasePayload,
              branch: currentBranch,
            );

      final purchaseId = res is Map ? res['id']?.toString() : res?.toString();

      // If confirmImmediately, call confirmPurchase through InventoryTransactionService to ensure stock updates
      if (widget.onSubmitPurchase == null &&
          confirmImmediately &&
          purchaseId != null) {
        await _txService.confirmPurchase(purchaseId: purchaseId);
      }

      if (widget.onSubmitPurchase == null) {
        DataRepository().invalidatePurchases(currentBranch);
        if (confirmImmediately) {
          DataRepository().invalidateInventory();
          try {
            await DataRepository().getInventory(
              branch: currentBranch,
              forceRefresh: true,
            );
          } catch (_) {}
        }
      }

      // Update OCR extraction record status and link purchase ID
      if (widget.onSubmitPurchase == null && _extractionRecordId != null) {
        await _ocrService.updateExtractionStatus(
          extractionRecordId: _extractionRecordId,
          status: confirmImmediately ? 'confirmed' : 'verified',
          purchaseId: purchaseId,
          matchedSupplierId: _selectedSupplierId,
        );
      }

      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: confirmImmediately
                ? Colors.green.shade700
                : AppTheme.primary,
            content: Row(
              children: [
                Icon(
                  confirmImmediately
                      ? Icons.check_circle_outline
                      : Icons.save_outlined,
                  color: Colors.white,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    confirmImmediately
                        ? 'Purchase confirmed! Inventory stock credited and ledger logged.'
                        : 'Purchase saved as Draft. Inventory has not been modified.',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );

        // Pop back to Purchase Screen
        if (widget.onSubmitPurchase == null) {
          context.go('/purchase');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _submissionError = 'Failed to submit purchase: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1100;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'VERIFY EXTRACTED BILL',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
            letterSpacing: 1.0,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 14,
                  color: Colors.amber.shade900,
                ),
                const SizedBox(width: 5),
                Text(
                  'Zero Stock Change',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber.shade900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoadingMasters
          ? const Center(child: CircularProgressIndicator())
          : isDesktop
          ? _buildDesktopSplitLayout()
          : _buildStackedLayout(),
    );
  }

  Widget _buildDesktopSplitLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left: Document Preview (42%)
        Expanded(
          flex: 42,
          child: Container(
            padding: const EdgeInsets.all(20),
            color: Colors.grey.shade50,
            child: DocumentPreviewViewer(
              fileBytes: _fileBytes,
              fileUrl: _publicUrl,
              fileName: _fileName,
              mimeType: _mimeType,
            ),
          ),
        ),
        const VerticalDivider(width: 1, color: AppTheme.outlineVariant),
        // Right: Verification Form & Line Items (58%)
        Expanded(
          flex: 58,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_duplicateRecord != null) _buildDuplicateAlert(),
                if (_submissionError != null) _buildErrorBanner(),
                _buildSupplierCard(),
                const SizedBox(height: 18),
                _buildInvoiceDetailsCard(),
                const SizedBox(height: 18),
                _buildLineItemsCard(),
                const SizedBox(height: 18),
                _buildFinancialSummaryCard(),
                const SizedBox(height: 24),
                _buildActionsFooter(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStackedLayout() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Document Preview Accordion
          Container(
            height: 320,
            margin: const EdgeInsets.only(bottom: 20),
            child: DocumentPreviewViewer(
              fileBytes: _fileBytes,
              fileUrl: _publicUrl,
              fileName: _fileName,
              mimeType: _mimeType,
            ),
          ),
          if (_duplicateRecord != null) _buildDuplicateAlert(),
          if (_submissionError != null) _buildErrorBanner(),
          _buildSupplierCard(),
          const SizedBox(height: 18),
          _buildInvoiceDetailsCard(),
          const SizedBox(height: 18),
          _buildLineItemsCard(),
          const SizedBox(height: 18),
          _buildFinancialSummaryCard(),
          const SizedBox(height: 24),
          _buildActionsFooter(),
        ],
      ),
    );
  }

  Widget _buildDuplicateAlert() {
    final invNo = _duplicateRecord!['invoice_no'] ?? '';
    final grandTotal = _duplicateRecord!['grand_total'] ?? 0;
    final date = _duplicateRecord!['purchase_date'] ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade400, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: Colors.amber.shade900,
            size: 26,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Potential Duplicate Invoice Detected',
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber.shade900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'An existing purchase with Invoice #$invNo (Grand Total ₹$grandTotal, Date: $date) is already recorded in the system. Please verify to avoid double stock credits.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Colors.amber.shade900,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _submissionError!,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: Colors.red.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupplierCard() {
    final extSup = _extractedData['supplier'] as Map<String, dynamic>? ?? {};
    final isMatched = _selectedSupplierId != null;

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
              Expanded(
                child: Text(
                  '1. Supplier Information',
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isMatched
                      ? Colors.green.shade50
                      : Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isMatched
                        ? Colors.green.shade200
                        : Colors.amber.shade300,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isMatched ? Icons.check_circle : Icons.help_outline,
                      size: 13,
                      color: isMatched
                          ? Colors.green.shade700
                          : Colors.amber.shade900,
                    ),
                    const SizedBox(width: 5),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        isMatched
                            ? (_selectedSupplierName ?? 'Matched Supplier')
                            : 'Unmatched Supplier',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isMatched
                              ? Colors.green.shade800
                              : Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Extracted supplier details pill + direct Add button if not in directory
          Builder(
            builder: (_) {
              final extBiz = (extSup['business_name'] ?? extSup['name'] ?? '')
                  .toString()
                  .trim();
              final extGstin = (extSup['gstin'] ?? '').toString().trim();
              final extPhone = (extSup['phone'] ?? '').toString().trim();
              final extEmail = (extSup['email'] ?? '').toString().trim();
              final extState = (extSup['state'] ?? '').toString().trim();
              final extStateCode =
                  OcrExtractionService.resolveExtractedStateCode(extSup);
              final extAddress = (extSup['address'] ?? '').toString().trim();
              final hasExtractedDetails =
                  extBiz.isNotEmpty ||
                  extGstin.isNotEmpty ||
                  extPhone.isNotEmpty ||
                  extEmail.isNotEmpty ||
                  extAddress.isNotEmpty;

              final detailsLine = [
                if (extGstin.isNotEmpty) 'GSTIN: $extGstin',
                if (extPhone.isNotEmpty) 'Ph: $extPhone',
                if (extEmail.isNotEmpty) extEmail,
                if (extState.isNotEmpty) extState,
                if (extStateCode.isNotEmpty) 'Code: $extStateCode',
              ].join(' • ');

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: !isMatched && hasExtractedDetails
                      ? Colors.amber.shade50.withValues(alpha: 0.6)
                      : AppTheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(10),
                  border: !isMatched && hasExtractedDetails
                      ? Border.all(color: Colors.amber.shade200)
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.receipt_outlined,
                          size: 18,
                          color: AppTheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Extracted from Bill: ${extBiz.isNotEmpty ? extBiz : 'N/A'}',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primary,
                                ),
                              ),
                              if (detailsLine.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  detailsLine,
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: AppTheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (extAddress.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  extAddress,
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: AppTheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!isMatched && hasExtractedDetails) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Supplier not found in directory.',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.amber.shade900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: _openQuickAddSupplierDialog,
                            icon: const Icon(
                              Icons.person_add_alt_1_outlined,
                              size: 15,
                            ),
                            label: const Text('Add Supplier Details'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              textStyle: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          // Supplier Select Dropdown + Quick Add
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedSupplierId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Map to Store Supplier *',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  items: _existingSuppliers.map((s) {
                    final sMap = s is Map ? s : <String, dynamic>{};
                    final sId = sMap['id']?.toString() ?? '';
                    final display = _formatSupplierDisplayName(sMap);
                    return DropdownMenuItem(
                      value: sId,
                      child: Text(display, overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (val) {
                    setState(() {
                      _selectedSupplierId = val;
                      for (final e in _existingSuppliers) {
                        if (e is Map && e['id']?.toString() == val) {
                          _selectedSupplierName = _formatSupplierDisplayName(e);
                          break;
                        }
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _openQuickAddSupplierDialog,
                icon: const Icon(Icons.add_business_outlined, size: 16),
                label: const Text('New Supplier'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInvoiceDetailsCard() {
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
          Text(
            '2. Invoice Identifiers & Terms',
            style: GoogleFonts.outfit(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _invoiceNoController,
                  decoration: InputDecoration(
                    labelText: 'Invoice Number *',
                    prefixIcon: const Icon(Icons.tag),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _invoiceDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 30)),
                    );
                    if (picked != null) setState(() => _invoiceDate = picked);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Invoice Date',
                      prefixIcon: const Icon(Icons.calendar_today_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(DateFormat('yyyy-MM-dd').format(_invoiceDate)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Form(
            key: _paymentFormKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('verify_payment_mode_$_paymentMode'),
                        initialValue: _paymentMode,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Payment Mode',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items:
                            const [
                                  'Cash',
                                  'UPI',
                                  'Bank Transfer',
                                  'Credit Card',
                                  'Cheque',
                                  'Credit',
                                ]
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(
                                      p,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _paymentMode = val;
                              _paymentRefController.clear();
                              _paymentRemarksController.clear();
                              _proofFile = null;
                              _paymentValidationError = null;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('verify_payment_status_$_paymentStatus'),
                        initialValue: _paymentStatus,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Payment Status',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: const ['Unpaid', 'Paid', 'Partial']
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
                              _paymentValidationError = null;
                              if (val != 'Partial') {
                                _partialAmountController.clear();
                              }
                              if (val == 'Unpaid') {
                                _paymentRefController.clear();
                                _paymentRemarksController.clear();
                                _proofFile = null;
                              }
                            });
                          }
                        },
                      ),
                    ),
                  ],
                ),
                if (_hasPaymentEntry) ...[
                  const SizedBox(height: 14),
                  if (_paymentStatus == 'Partial') ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _partialAmountController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            decoration: InputDecoration(
                              labelText: 'Partial Payment Amount (₹) *',
                              hintText:
                                  'Max ₹${_calculatedGrandTotal.toStringAsFixed(2)}',
                              prefixText: '₹ ',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onChanged: (_) => setState(() {}),
                            validator: (val) {
                              final raw = (val ?? '').trim();
                              if (raw.isEmpty) {
                                return 'Enter partial payment amount';
                              }
                              final parsed = double.tryParse(raw);
                              if (parsed == null || parsed <= 0) {
                                return 'Enter an amount greater than 0';
                              }
                              if (_calculatedGrandTotal > 0 &&
                                  parsed > _calculatedGrandTotal + 0.009) {
                                return 'Cannot exceed ₹${_calculatedGrandTotal.toStringAsFixed(2)}';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: _buildPaymentDateField()),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _effectivePaymentStatus == 'Paid'
                            ? Colors.green.shade50
                            : Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _effectivePaymentStatus == 'Paid'
                              ? Colors.green.shade200
                              : Colors.amber.shade300,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Status: $_effectivePaymentStatus',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _effectivePaymentStatus == 'Paid'
                                  ? Colors.green.shade800
                                  : Colors.amber.shade900,
                            ),
                          ),
                          Text(
                            'Remaining Due: ₹${_remainingDue.toStringAsFixed(2)}',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _effectivePaymentStatus == 'Paid'
                                  ? Colors.green.shade800
                                  : const Color(0xFFB91C1C),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ] else ...[
                    _buildPaymentDateField(),
                    const SizedBox(height: 14),
                  ],
                  if (_isDigitalPaymentMode) ...[
                    TextFormField(
                      controller: _paymentRefController,
                      decoration: InputDecoration(
                        labelText: 'Transaction No. *',
                        hintText:
                            'Enter $_paymentMode transaction / UTR number',
                        prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      validator: (val) {
                        if ((val ?? '').trim().isEmpty) {
                          return 'Transaction No. is required for $_paymentMode';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _pickProofFile,
                      icon: Icon(
                        _proofFile != null
                            ? (_proofFile!.name.toLowerCase().endsWith('.pdf')
                                  ? Icons.picture_as_pdf_outlined
                                  : Icons.image_outlined)
                            : Icons.upload_file_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _proofFile != null
                            ? 'Change Proof (${_proofFile!.name})'
                            : 'Upload Payment Proof (Image or PDF)',
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    if (_proofFile != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _proofFile!.name.toLowerCase().endsWith('.pdf')
                                  ? Icons.picture_as_pdf_rounded
                                  : Icons.image_rounded,
                              size: 18,
                              color:
                                  _proofFile!.name.toLowerCase().endsWith(
                                    '.pdf',
                                  )
                                  ? Colors.red.shade700
                                  : AppTheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _proofFile!.name,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 16),
                              constraints: const BoxConstraints(),
                              padding: EdgeInsets.zero,
                              tooltip: 'Remove proof',
                              onPressed: _isSaving
                                  ? null
                                  : () => setState(() => _proofFile = null),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ] else if (_isChequePaymentMode) ...[
                    TextFormField(
                      controller: _paymentRefController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Cheque No. *',
                        hintText: 'Enter cheque number (digits only)',
                        prefixIcon: const Icon(
                          Icons.receipt_outlined,
                          size: 18,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      validator: (val) {
                        final trimmed = (val ?? '').trim();
                        if (trimmed.isEmpty) {
                          return 'Cheque No. is required';
                        }
                        if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
                          return 'Cheque No. must contain numbers only';
                        }
                        return null;
                      },
                    ),
                  ] else ...[
                    TextFormField(
                      controller: _paymentRemarksController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Remarks (Optional)',
                        hintText: 'Add cash payment remarks if any...',
                        prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentDateField() {
    return InkWell(
      onTap: _isSaving
          ? null
          : () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _paymentDate,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null && mounted) {
                final now = DateTime.now();
                setState(() {
                  _paymentDate = DateTime(
                    picked.year,
                    picked.month,
                    picked.day,
                    now.hour,
                    now.minute,
                    now.second,
                    now.millisecond,
                  );
                });
              }
            },
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Payment Date',
          prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Text(
          DateFormat('dd MMM yyyy').format(_paymentDate),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Future<void> _pickProofFile() async {
    setState(() => _paymentValidationError = null);
    try {
      if (widget.proofPicker != null) {
        final picked = await widget.proofPicker!();
        if (picked != null && mounted) {
          setState(() => _proofFile = picked);
        }
        return;
      }

      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        final bytes = await file.readAsBytes();
        if (bytes.length > 15 * 1024 * 1024) {
          if (mounted) {
            setState(() {
              _paymentValidationError =
                  'Selected proof file exceeds maximum size of 15MB.';
            });
          }
          return;
        }
        final ext = file.name.contains('.')
            ? file.name.split('.').last.toLowerCase()
            : 'png';
        final mime = ext == 'pdf'
            ? 'application/pdf'
            : 'image/${ext == 'jpg' ? 'jpeg' : ext}';
        if (mounted) {
          setState(() {
            _proofFile = PickedPaymentProof(
              bytes: bytes,
              name: file.name,
              mimeType: mime,
            );
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _paymentValidationError = 'Failed to attach proof: $e');
      }
    }
  }

  Widget _buildLineItemsCard() {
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
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '3. Extracted Products & Line Items (${_lineItems.length})',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Edit quantities, rates, or quick-add new catalog items before confirmation.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _addNewBlankItemRow,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Row'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _lineItems.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              return _buildItemRowCard(index);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildItemRowCard(int index) {
    final item = _lineItems[index];
    final matchStatus =
        item['matchStatus'] as ProductMatchStatus? ??
        ProductMatchStatus.unmatched;
    final matchedProduct = item['matchedProduct'] as Map<String, dynamic>?;

    final qty = int.tryParse(item['verifiedQuantity']?.toString() ?? '1') ?? 1;
    final rate =
        double.tryParse(item['verifiedRate']?.toString() ?? '0') ?? 0.0;
    final disc =
        double.tryParse(item['verifiedDiscount']?.toString() ?? '0') ?? 0.0;
    final lineTotal = (qty * rate) - disc;

    Color badgeBg;
    Color badgeFg;
    String badgeText;

    switch (matchStatus) {
      case ProductMatchStatus.matched:
        badgeBg = Colors.green.shade50;
        badgeFg = Colors.green.shade800;
        badgeText = 'Matched';
        break;
      case ProductMatchStatus.possibleMatch:
        badgeBg = Colors.amber.shade50;
        badgeFg = Colors.amber.shade900;
        badgeText = 'Possible Match';
        break;
      case ProductMatchStatus.unmatched:
        badgeBg = Colors.red.shade50;
        badgeFg = Colors.red.shade900;
        badgeText = 'Unmatched';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: matchStatus == ProductMatchStatus.unmatched
              ? Colors.red.shade200
              : AppTheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row Header: Status badge & Extracted Raw Name
          // Header Row: Status Badge + Raw Extracted Name + Quick Add / Actions
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: badgeFg.withValues(alpha: 0.3)),
                ),
                child: Text(
                  badgeText,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item['raw_name']?.toString() ??
                      item['name']?.toString() ??
                      'Raw Line Item',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (matchStatus == ProductMatchStatus.unmatched)
                TextButton.icon(
                  onPressed: () => _openQuickCreateProductDialog(index),
                  icon: const Icon(
                    Icons.add_box,
                    size: 14,
                    color: AppTheme.secondary,
                  ),
                  label: Text(
                    'Quick Add',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondary,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: Colors.red,
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => setState(() => _lineItems.removeAt(index)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Product Master Selector / Display (Full Width)
          DropdownButtonFormField<String>(
            initialValue:
                matchedProduct?['id']?.toString() ?? item['itemId']?.toString(),
            decoration: InputDecoration(
              labelText: 'Store Catalog Item *',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            isExpanded: true,
            hint: const Text('Select matching product'),
            items: _inventory.map((inv) {
              final invId = inv['id']?.toString() ?? '';
              final invName =
                  inv['name']?.toString() ?? inv['item_name']?.toString() ?? '';
              final invCat =
                  inv['category'] ??
                  inv['category_name'] ??
                  inv['primeCategory'] ??
                  '';
              final catStr = invCat.toString().isNotEmpty ? ' • $invCat' : '';
              final invSku = inv['barcode'] ?? inv['sku'] ?? '';
              return DropdownMenuItem(
                value: invId,
                child: Text(
                  '$invName$catStr ${invSku.isNotEmpty ? '($invSku)' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (val) {
              dynamic selected;
              for (final e in _inventory) {
                if (e is Map && e['id']?.toString() == val) {
                  selected = e;
                  break;
                }
              }
              if (selected != null) {
                setState(() {
                  _lineItems[index]['itemId'] = val;
                  _lineItems[index]['matchedProduct'] = selected;
                  _lineItems[index]['matchStatus'] = ProductMatchStatus.matched;
                  _lineItems[index]['verifiedName'] =
                      selected['name'] ?? selected['item_name'];
                });
              }
            },
          ),
          const SizedBox(height: 10),
          // Numerical / Size inputs in a flexible, responsive Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Size
              Expanded(
                flex: 2,
                child: TextFormField(
                  initialValue: item['verifiedSize']?.toString() ?? '',
                  decoration: InputDecoration(
                    labelText: 'Size',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (val) =>
                      _lineItems[index]['verifiedSize'] = val.trim(),
                ),
              ),
              const SizedBox(width: 8),
              // Quantity
              Expanded(
                flex: 2,
                child: TextFormField(
                  initialValue: qty.toString(),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Qty',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _lineItems[index]['verifiedQuantity'] =
                          int.tryParse(val.trim()) ?? 1;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              // Rate (₹)
              Expanded(
                flex: 3,
                child: TextFormField(
                  initialValue: rate > 0 ? rate.toStringAsFixed(2) : '',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Rate (₹)',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _lineItems[index]['verifiedRate'] =
                          double.tryParse(val.trim()) ?? 0.0;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              // Line Total
              Expanded(
                flex: 3,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Total',
                        style: GoogleFonts.inter(
                          fontSize: 9,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '₹${lineTotal.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _addNewBlankItemRow() {
    setState(() {
      _lineItems.add({
        'raw_name': 'Manual Item',
        'verifiedName': '',
        'verifiedSize': '',
        'verifiedColour': '',
        'verifiedQuantity': 1,
        'verifiedRate': 0.0,
        'verifiedDiscount': 0.0,
        'matchStatus': ProductMatchStatus.unmatched,
      });
    });
  }

  Widget _buildFinancialSummaryCard() {
    final hasDiscrepancy = _totalDiscrepancy > 1.0;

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
            '4. Financial Verification & Discrepancy Reconciliation',
            style: GoogleFonts.outfit(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          // Discrepancy Alert Banner if items total does not match bill total
          if (hasDiscrepancy)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.balance, color: Colors.amber.shade900, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bill Discrepancy: Extracted Grand Total is ₹${_extractedGrandTotal.toStringAsFixed(2)}, while verified items total ₹${_calculatedGrandTotal.toStringAsFixed(2)} (Diff: ₹${_totalDiscrepancy.toStringAsFixed(2)}). You can adjust Freight / Charges below to reconcile.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _discountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Overall Discount (₹)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextFormField(
                  controller: _additionalChargesController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Freight / Charges (₹)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _buildSummaryLine('Total Items / Pieces', '$_totalPieces pcs'),
                _buildSummaryLine(
                  'Items Subtotal',
                  '₹${_itemsSubtotal.toStringAsFixed(2)}',
                ),
                if (_overallDiscount > 0)
                  _buildSummaryLine(
                    'Overall Discount',
                    '-₹${_overallDiscount.toStringAsFixed(2)}',
                    isNegative: true,
                  ),
                if (_additionalCharges > 0)
                  _buildSummaryLine(
                    'Freight / Charges',
                    '+₹${_additionalCharges.toStringAsFixed(2)}',
                  ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Verified Grand Total',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '₹${_calculatedGrandTotal.toStringAsFixed(2)}',
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primary,
                      ),
                    ),
                  ],
                ),
                if (_hasPaymentEntry) ...[
                  const SizedBox(height: 8),
                  _buildSummaryLine(
                    'Paid Amount ($_effectivePaymentStatus)',
                    '-₹${_effectivePaidAmount.toStringAsFixed(2)}',
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Remaining Due',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _remainingDue > 0.009
                              ? const Color(0xFFB91C1C)
                              : Colors.green.shade800,
                        ),
                      ),
                      Text(
                        '₹${_remainingDue.toStringAsFixed(2)}',
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: _remainingDue > 0.009
                              ? const Color(0xFFB91C1C)
                              : Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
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
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isNegative ? AppTheme.error : AppTheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsFooter() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 620;

        final backButton = OutlinedButton(
          onPressed: _isSaving ? null : () => context.pop(),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Back to Upload'),
        );

        final draftButton = OutlinedButton.icon(
          onPressed: _isSaving
              ? null
              : () => _submitPurchase(confirmImmediately: false),
          icon: const Icon(Icons.save_outlined, size: 18),
          label: const Text('Save as Draft'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );

        final confirmButton = ElevatedButton.icon(
          onPressed: _isSaving
              ? null
              : () => _submitPurchase(confirmImmediately: true),
          icon: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_outline, size: 18),
          label: Text(
            _isSaving ? 'Processing...' : 'Confirm Purchase (Credit Stock)',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              confirmButton,
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: backButton),
                  const SizedBox(width: 12),
                  Expanded(child: draftButton),
                ],
              ),
            ],
          );
        }

        return Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [backButton, draftButton, confirmButton],
        );
      },
    );
  }
}

class _QuickAddSupplierDialog extends StatefulWidget {
  final Map<String, dynamic> extractedSupplier;
  final Map<String, dynamic> extractedInvoice;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)
  onSave;

  const _QuickAddSupplierDialog({
    required this.extractedSupplier,
    required this.extractedInvoice,
    required this.onSave,
  });

  @override
  State<_QuickAddSupplierDialog> createState() =>
      _QuickAddSupplierDialogState();
}

class _QuickAddSupplierDialogState extends State<_QuickAddSupplierDialog> {
  late final TextEditingController _businessNameCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _gstinCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _stateCtrl;
  late final TextEditingController _stateCodeCtrl;
  late final TextEditingController _termsCtrl;
  late final TextEditingController _addrCtrl;

  String? _validationError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final extSup = widget.extractedSupplier;
    final extInv = widget.extractedInvoice;
    final rawBiz = (extSup['business_name'] ?? extSup['name'] ?? '')
        .toString()
        .trim();
    final rawName = (extSup['name'] ?? extSup['business_name'] ?? '')
        .toString()
        .trim();

    _businessNameCtrl = TextEditingController(text: rawBiz);
    _nameCtrl = TextEditingController(text: rawName);
    _gstinCtrl = TextEditingController(
      text: (extSup['gstin'] ?? '').toString().trim(),
    );
    _phoneCtrl = TextEditingController(
      text: (extSup['phone'] ?? '').toString().trim(),
    );
    _emailCtrl = TextEditingController(
      text: (extSup['email'] ?? '').toString().trim(),
    );
    _stateCtrl = TextEditingController(
      text: (extSup['state'] ?? '').toString().trim(),
    );
    _stateCodeCtrl = TextEditingController(
      text: OcrExtractionService.resolveExtractedStateCode(extSup),
    );
    _termsCtrl = TextEditingController(
      text: (extInv['payment_terms'] ?? '').toString().trim(),
    );
    _addrCtrl = TextEditingController(
      text: (extSup['address'] ?? '').toString().trim(),
    );
  }

  @override
  void dispose() {
    _businessNameCtrl.dispose();
    _nameCtrl.dispose();
    _gstinCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _stateCtrl.dispose();
    _stateCodeCtrl.dispose();
    _termsCtrl.dispose();
    _addrCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final biz = _businessNameCtrl.text.trim();
    final contact = _nameCtrl.text.trim();
    final effectiveName = contact.isNotEmpty ? contact : biz;
    if (effectiveName.isEmpty) {
      setState(
        () => _validationError = 'Please enter a Business or Supplier name.',
      );
      return;
    }

    setState(() {
      _validationError = null;
      _isSaving = true;
    });

    try {
      final created = await widget.onSave({
        'businessName': biz.isNotEmpty ? biz : effectiveName,
        'name': effectiveName,
        'gstin': _gstinCtrl.text.trim().toUpperCase(),
        'phone': _phoneCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'state': _stateCtrl.text.trim(),
        'stateCode': _stateCodeCtrl.text.trim(),
        'paymentTerms': _termsCtrl.text.trim(),
        'address': _addrCtrl.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _validationError = 'Failed to save supplier: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Add Supplier to Directory',
        style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_validationError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _validationError!,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.red.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              TextField(
                controller: _businessNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Business / Company Name *',
                  prefixIcon: Icon(Icons.business_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Supplier / Contact Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _gstinCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'GSTIN',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _stateCtrl,
                      decoration: const InputDecoration(
                        labelText: 'State',
                        prefixIcon: Icon(Icons.map_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _stateCodeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'State Code',
                        hintText: 'e.g. 18',
                        prefixIcon: Icon(Icons.pin_outlined),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _termsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Payment Terms',
                  prefixIcon: Icon(Icons.receipt_long_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _addrCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Full Address',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          icon: _isSaving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 16),
          label: const Text('Save Supplier'),
          onPressed: _isSaving ? null : _submit,
        ),
      ],
    );
  }
}
