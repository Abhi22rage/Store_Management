import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';

class NewPurchaseReturnScreen extends StatefulWidget {
  final String? initialPurchaseId;

  const NewPurchaseReturnScreen({super.key, this.initialPurchaseId});

  @override
  State<NewPurchaseReturnScreen> createState() => _NewPurchaseReturnScreenState();
}

class _NewPurchaseReturnScreenState extends State<NewPurchaseReturnScreen> {
  final ApiService _apiService = ApiService();

  List<dynamic> _confirmedPurchases = [];
  bool _isLoadingPurchases = true;
  String? _selectedPurchaseId;
  Map<String, dynamic>? _selectedPurchaseDetails;
  bool _isLoadingDetails = false;

  final TextEditingController _remarksController = TextEditingController();
  final Map<String, int> _returnQuantities = {};
  final Map<String, String> _returnReasons = {};

  final List<String> _reasons = [
    'Damaged Goods',
    'Incorrect Size',
    'Incorrect Product',
    'Defective Material',
    'Excess Quantity',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _loadConfirmedPurchases();
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _loadConfirmedPurchases() async {
    try {
      final list = List<dynamic>.from(await _apiService.getPurchases(status: 'Confirmed'));
      final targetId = widget.initialPurchaseId?.trim() ?? '';
      if (targetId.isNotEmpty &&
          !list.any((p) => p is Map && p['id']?.toString() == targetId)) {
        final targetDetails = await _apiService.getPurchaseDetails(targetId);
        if (targetDetails != null) {
          list.insert(0, targetDetails);
        }
      }
      if (mounted) {
        setState(() {
          _confirmedPurchases = list;
          _isLoadingPurchases = false;
        });

        if (targetId.isNotEmpty) {
          _onPurchaseSelected(targetId);
        } else if (_confirmedPurchases.isNotEmpty) {
          _onPurchaseSelected(_confirmedPurchases.first['id']?.toString() ?? '');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingPurchases = false);
    }
  }

  Future<void> _onPurchaseSelected(String purchaseId) async {
    setState(() {
      _selectedPurchaseId = purchaseId;
      _isLoadingDetails = true;
      _returnQuantities.clear();
      _returnReasons.clear();
    });

    try {
      final details = await _apiService.getPurchaseDetails(purchaseId);
      if (mounted) {
        setState(() {
          _selectedPurchaseDetails = details;
          _isLoadingDetails = false;
        });

        // Initialize default return quantities and reasons
        final items = details?['items'] as List? ?? [];
        for (var it in items) {
          final id = it['id']?.toString() ?? '';
          _returnQuantities[id] = 0;
          _returnReasons[id] = _reasons.first;
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingDetails = false);
    }
  }

  int get _totalReturnQty {
    return _returnQuantities.values.fold(0, (sum, q) => sum + q);
  }

  double get _totalReturnAmount {
    if (_selectedPurchaseDetails == null) return 0.0;
    final items = _selectedPurchaseDetails!['items'] as List? ?? [];
    double total = 0.0;

    for (var it in items) {
      final id = it['id']?.toString() ?? '';
      final qty = _returnQuantities[id] ?? 0;
      final rate = (it['unit_price'] as num?)?.toDouble() ?? 0.0;
      total += qty * rate;
    }
    return total;
  }

  void _submitReturn() {
    if (_selectedPurchaseId == null || _selectedPurchaseDetails == null) return;

    if (_totalReturnQty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least 1 item quantity to return.')),
      );
      return;
    }

    final items = _selectedPurchaseDetails!['items'] as List? ?? [];
    final returnItems = <Map<String, dynamic>>[];

    for (var it in items) {
      final pItemId = it['id']?.toString() ?? '';
      final qty = _returnQuantities[pItemId] ?? 0;
      if (qty > 0) {
        final rate = (it['unit_price'] as num?)?.toDouble() ?? 0.0;
        returnItems.add({
          'purchaseItemId': pItemId,
          'itemId': it['item_id'],
          'itemName': it['item_name'] ?? 'Product',
          'size': it['size'] ?? '',
          'colour': it['colour'] ?? '',
          'quantity': qty,
          'unitPrice': rate,
          'subtotal': qty * rate,
          'reason': _returnReasons[pItemId] ?? _reasons.first,
        });
      }
    }

    final invoiceNo =
        (_selectedPurchaseDetails!['purchaseNumber'] ?? _selectedPurchaseId ?? 'INV')
            .toString()
            .trim();
    final returnNumber = ApiService.formatPurchaseReturnNumber(
      invoiceNo: invoiceNo,
      serial: 1,
    );
    final supplierId = _selectedPurchaseDetails!['supplierId']?.toString();

    context.read<PurchaseBloc>().add(
          CreatePurchaseReturnEvent(
            purchaseId: _selectedPurchaseId!,
            supplierId: supplierId,
            returnNumber: returnNumber,
            items: returnItems,
            remarks: _remarksController.text.trim().isNotEmpty ? _remarksController.text.trim() : null,
            branch: BranchService().currentBranch,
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
              content: Text(state.actionSuccessMessage!),
              backgroundColor: Colors.green.shade700,
            ),
          );
          context.pop();
        } else if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.errorMessage!), backgroundColor: AppTheme.error),
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
            onPressed: () => context.pop(),
          ),
          title: Text(
            'NEW PURCHASE RETURN',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: AppTheme.primary,
              letterSpacing: 2.0,
            ),
          ),
        ),
        body: _isLoadingPurchases
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildPurchaseSelectorCard(),
                        const SizedBox(height: 20),
                        if (_isLoadingDetails)
                          const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                        else if (_selectedPurchaseDetails != null) ...[
                          _buildItemsReturnTable(),
                          const SizedBox(height: 20),
                          _buildSummaryAndSubmitCard(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildPurchaseSelectorCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '1. Select Confirmed Purchase Order',
            style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('po_$_selectedPurchaseId'),
            initialValue: _selectedPurchaseId,
            decoration: InputDecoration(
              labelText: 'Purchase Order *',
              prefixIcon: const Icon(Icons.receipt_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            isExpanded: true,
            items: _confirmedPurchases.map((p) {
              final id = p['id']?.toString() ?? '';
              final no = p['purchaseNumber'] ?? id;
              final supp = p['supplierName'] ?? 'Supplier';
              final amt = p['grandTotal'] ?? 0;
              return DropdownMenuItem<String>(
                value: id,
                child: Text('$no — $supp (₹$amt)'),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) _onPurchaseSelected(val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildItemsReturnTable() {
    final items = _selectedPurchaseDetails!['items'] as List? ?? [];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              '2. Select Quantities & Reasons to Return',
              style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
            ),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item = items[index] as Map<String, dynamic>;
              final pItemId = item['id']?.toString() ?? '$index';
              final name = item['item_name'] ?? 'Product';
              final size = item['size'] ?? '';
              final colour = item['colour'] ?? '';
              final purchasedQty = (item['quantity'] as num?)?.toInt() ?? 1;
              final unitPrice = (item['unit_price'] as num?)?.toDouble() ?? 0.0;
              final currentQty = _returnQuantities[pItemId] ?? 0;
              final currentReason = _returnReasons[pItemId] ?? _reasons.first;

              return Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name.toString(), style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 14)),
                          const SizedBox(height: 2),
                          Text('Size: ${size.isNotEmpty ? size : "Standard"} ${colour.isNotEmpty ? "• $colour" : ""}',
                              style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant)),
                          Text('Purchased: $purchasedQty pcs @ ₹${unitPrice.toStringAsFixed(2)}',
                              style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('ret_reason_${pItemId}_$currentReason'),
                        initialValue: currentReason,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Reason',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: _reasons.map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12)))).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _returnReasons[pItemId] = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Row(
                      children: [
                        IconButton.outlined(
                          icon: const Icon(Icons.remove, size: 16),
                          onPressed: currentQty > 0
                              ? () => setState(() => _returnQuantities[pItemId] = currentQty - 1)
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('$currentQty', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        IconButton.outlined(
                          icon: const Icon(Icons.add, size: 16),
                          onPressed: currentQty < purchasedQty
                              ? () => setState(() => _returnQuantities[pItemId] = currentQty + 1)
                              : null,
                        ),
                      ],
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

  Widget _buildSummaryAndSubmitCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '3. Summary & Remarks',
            style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primary),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _remarksController,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Return Remarks (Optional)',
              hintText: 'Enter internal notes about return condition, courier, etc.',
              prefixIcon: const Icon(Icons.notes_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TOTAL RETURN QUANTITY', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text('$_totalReturnQty pcs', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('TOTAL RETURN AMOUNT', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text('₹${_totalReturnAmount.toStringAsFixed(2)}', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.secondary)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          BlocBuilder<PurchaseBloc, PurchaseState>(
            builder: (context, state) {
              return ElevatedButton.icon(
                onPressed: state.isSubmitting ? null : _submitReturn,
                icon: state.isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(
                  state.isSubmitting ? 'Creating Return...' : 'Submit Purchase Return (Pending Approval)',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
