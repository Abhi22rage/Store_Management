import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/utils/purchase_edit_audit_helper.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/bill_attachment_viewer_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_payment_dialog.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

/// Opens the modal editor for modifying a purchase bill / invoice with audit tracking.
Future<bool?> showPurchaseEditDialog(
  BuildContext context,
  Map<String, dynamic> purchase, {
  Future<PickedPaymentProof?> Function()? proofPicker,
  List<dynamic>? inventoryOverride,
  List<dynamic>? suppliersOverride,
}) {
  final purchaseBloc = context.read<PurchaseBloc>();
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => BlocProvider<PurchaseBloc>.value(
      value: purchaseBloc,
      child: PurchaseEditDialog(
        purchase: purchase,
        proofPicker: proofPicker,
        inventoryOverride: inventoryOverride,
        suppliersOverride: suppliersOverride,
      ),
    ),
  );
}

class _EditableLineItem {
  final String? id;
  String? itemId;
  String itemName;
  String size;
  String colour;
  final TextEditingController qtyCtrl;
  final TextEditingController rateCtrl;
  final TextEditingController discCtrl;

  _EditableLineItem({
    this.id,
    this.itemId,
    required this.itemName,
    required this.size,
    required this.colour,
    required int quantity,
    required double rate,
    required double discount,
  }) : qtyCtrl = TextEditingController(text: '$quantity'),
       rateCtrl = TextEditingController(
         text: rate % 1 == 0
             ? rate.toStringAsFixed(0)
             : rate.toStringAsFixed(2),
       ),
       discCtrl = TextEditingController(
         text: discount == 0
             ? '0'
             : (discount % 1 == 0
                   ? discount.toStringAsFixed(0)
                   : discount.toStringAsFixed(2)),
       );

  int get quantity => int.tryParse(qtyCtrl.text.trim()) ?? 0;
  double get rate => double.tryParse(rateCtrl.text.trim()) ?? 0.0;
  double get discount => double.tryParse(discCtrl.text.trim()) ?? 0.0;
  double get subtotal =>
      ((quantity * rate) - discount).clamp(0.0, double.infinity);

  void dispose() {
    qtyCtrl.dispose();
    rateCtrl.dispose();
    discCtrl.dispose();
  }
}

class PurchaseEditDialog extends StatefulWidget {
  final Map<String, dynamic> purchase;
  final Future<PickedPaymentProof?> Function()? proofPicker;
  final List<dynamic>? inventoryOverride;
  final List<dynamic>? suppliersOverride;

  const PurchaseEditDialog({
    super.key,
    required this.purchase,
    this.proofPicker,
    this.inventoryOverride,
    this.suppliersOverride,
  });

  @override
  State<PurchaseEditDialog> createState() => _PurchaseEditDialogState();
}

class _PurchaseEditDialogState extends State<PurchaseEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _invoiceCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _chargesCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _reasonCtrl;

  late DateTime _billDate;
  String? _selectedSupplierId;
  late String _paymentMode;
  late String _paymentStatus;
  late String _billUrl;
  late String _billFileName;
  PickedPaymentProof? _newBillFile;
  final List<_EditableLineItem> _lineItems = [];

  List<dynamic> _suppliers = [];
  List<dynamic> _inventory = [];
  String? _localError;

  static const List<String> _paymentModes = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Cheque',
    'Credit Card',
  ];
  static const List<String> _paymentStatuses = ['Paid', 'Partial', 'Unpaid'];

  bool get _hasRecordedPayments {
    final payments = widget.purchase['payments'];
    return payments is List && payments.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    final p = widget.purchase;
    _invoiceCtrl = TextEditingController(
      text: (p['purchaseNumber'] ?? p['invoiceNo'] ?? '').toString(),
    );
    final disc = (p['discount'] as num?)?.toDouble() ?? 0.0;
    final charges = (p['additionalCharges'] as num?)?.toDouble() ?? 0.0;
    _discountCtrl = TextEditingController(
      text: disc == 0 ? '0' : disc.toStringAsFixed(2),
    );
    _chargesCtrl = TextEditingController(
      text: charges == 0 ? '0' : charges.toStringAsFixed(2),
    );
    _notesCtrl = TextEditingController(text: (p['notes'] ?? '').toString());
    _reasonCtrl = TextEditingController();

    _billDate =
        DateTime.tryParse((p['date'] ?? '').toString())?.toLocal() ??
        DateTime.now();
    _selectedSupplierId = p['supplierId']?.toString();
    final rawMode = (p['paymentMethod'] ?? 'Cash').toString().trim();
    _paymentMode = _paymentModes.contains(rawMode) ? rawMode : 'Cash';
    final rawPayStatus = (p['paymentStatus'] ?? 'Unpaid').toString().trim();
    _paymentStatus = _paymentStatuses.contains(rawPayStatus)
        ? rawPayStatus
        : 'Unpaid';
    _billUrl = (p['billUrl'] ?? '').toString().trim();
    _billFileName = _billUrl.isNotEmpty
        ? attachmentDisplayName(
            _billUrl,
            fileName: (p['billFileName'] ?? '').toString(),
          )
        : '';

    final items = (p['items'] as List? ?? []);
    for (final raw in items) {
      if (raw is Map) {
        final m = Map<String, dynamic>.from(raw);
        _lineItems.add(
          _EditableLineItem(
            id: m['id']?.toString(),
            itemId: (m['item_id'] ?? m['itemId'])?.toString(),
            itemName: (m['item_name'] ?? m['itemName'] ?? 'Product').toString(),
            size: (m['size'] ?? 'Standard').toString(),
            colour: (m['colour'] ?? m['color'] ?? 'Default').toString(),
            quantity: int.tryParse((m['quantity'] ?? 1).toString()) ?? 1,
            rate:
                double.tryParse(
                  (m['unit_price'] ?? m['unitPrice'] ?? m['rate'] ?? 0)
                      .toString(),
                ) ??
                0.0,
            discount: double.tryParse((m['discount'] ?? 0).toString()) ?? 0.0,
          ),
        );
      }
    }

    _suppliers = List<dynamic>.from(
      widget.suppliersOverride ?? context.read<PurchaseBloc>().state.suppliers,
    );
    _loadReferenceData();
  }

  Future<void> _loadReferenceData() async {
    if (_suppliers.isEmpty && widget.suppliersOverride == null) {
      try {
        final sup = await DataRepository().getSuppliers();
        if (mounted) setState(() => _suppliers = sup);
      } catch (_) {}
    }
    if (widget.inventoryOverride != null) {
      _inventory = List<dynamic>.from(widget.inventoryOverride!);
    } else {
      try {
        final inv = await DataRepository().getInventory(
          branch: BranchService().currentBranch,
        );
        if (mounted) setState(() => _inventory = inv);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _invoiceCtrl.dispose();
    _discountCtrl.dispose();
    _chargesCtrl.dispose();
    _notesCtrl.dispose();
    _reasonCtrl.dispose();
    for (final item in _lineItems) {
      item.dispose();
    }
    super.dispose();
  }

  double get _subTotal =>
      _lineItems.fold<double>(0.0, (s, i) => s + i.subtotal);
  double get _billDiscount => double.tryParse(_discountCtrl.text.trim()) ?? 0.0;
  double get _charges => double.tryParse(_chargesCtrl.text.trim()) ?? 0.0;
  double get _grandTotal =>
      (_subTotal - _billDiscount + _charges).clamp(0.0, double.infinity);

  String _formatSupplierLabel(Map<String, dynamic> sup) {
    final biz = (sup['businessName'] ?? sup['business_name'] ?? '')
        .toString()
        .trim();
    final name = (sup['name'] ?? '').toString().trim();
    if (biz.isNotEmpty) {
      return (name.isNotEmpty && name.toLowerCase() != biz.toLowerCase())
          ? '$biz ($name)'
          : biz;
    }
    return name.isNotEmpty ? name : 'Supplier';
  }

  Future<void> _pickBillDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _billDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        _billDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _billDate.hour,
          _billDate.minute,
        );
      });
    }
  }

  Future<void> _pickAttachment() async {
    PickedPaymentProof? picked;
    if (widget.proofPicker != null) {
      picked = await widget.proofPicker!();
    } else {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result != null && result.files.isNotEmpty) {
        final f = result.files.single;
        final bytes = await f.readAsBytes();
        final ext = (f.extension ?? '').toLowerCase();
        final mime = ext == 'pdf'
            ? 'application/pdf'
            : 'image/${ext == 'jpg' ? 'jpeg' : (ext.isNotEmpty ? ext : 'png')}';
        picked = PickedPaymentProof(bytes: bytes, name: f.name, mimeType: mime);
      }
    }
    if (picked != null && mounted) {
      setState(() {
        _newBillFile = picked;
        _billFileName = picked!.name;
      });
    }
  }

  void _addLineItemRow() {
    String? firstId;
    String firstName = 'Product';
    String firstSize = 'Standard';
    String firstColour = 'Default';
    double firstRate = 0.0;
    if (_inventory.isNotEmpty && _inventory.first is Map) {
      final first = Map<String, dynamic>.from(_inventory.first as Map);
      firstId = first['id']?.toString();
      firstName = (first['name'] ?? first['item_name'] ?? 'Product').toString();
      firstRate = double.tryParse((first['price'] ?? 0).toString()) ?? 0.0;
      firstSize = (first['size'] ?? '').toString().trim().isNotEmpty
          ? first['size'].toString().trim()
          : 'Standard';
    }
    setState(() {
      _lineItems.add(
        _EditableLineItem(
          itemId: firstId,
          itemName: firstName,
          size: firstSize,
          colour: firstColour,
          quantity: 1,
          rate: firstRate,
          discount: 0.0,
        ),
      );
    });
  }

  void _submit() {
    setState(() => _localError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    for (final li in _lineItems) {
      if (li.quantity <= 0) {
        setState(
          () => _localError = 'Every line item quantity must be at least 1.',
        );
        return;
      }
      if (li.rate < 0) {
        setState(() => _localError = 'Item rate cannot be negative.');
        return;
      }
    }

    final purchaseId = widget.purchase['id']?.toString() ?? '';
    if (purchaseId.isEmpty) {
      setState(() => _localError = 'Missing purchase identifier.');
      return;
    }

    final paidAmt = (widget.purchase['paidAmount'] as num?)?.toDouble() ?? 0.0;
    final resolvedPayStatus =
        PurchaseEditAuditHelper.resolveUpdatedPaymentStatus(
          requestedPaymentStatus: _paymentStatus,
          paidAmount: paidAmt,
          newGrandTotal: _grandTotal,
          hasRecordedPayments: _hasRecordedPayments,
        );

    final updatedItems = _lineItems
        .map(
          (li) => <String, dynamic>{
            if (li.id != null && li.id!.isNotEmpty) 'id': li.id,
            if (li.itemId != null && li.itemId!.isNotEmpty)
              'item_id': li.itemId,
            'item_name': li.itemName,
            'size': li.size.trim().isEmpty ? 'Standard' : li.size.trim(),
            'colour': li.colour.trim().isEmpty ? 'Default' : li.colour.trim(),
            'quantity': li.quantity,
            'unit_price': li.rate,
            'discount': li.discount,
            'subtotal': li.subtotal,
          },
        )
        .toList();

    final updatedPayload = <String, dynamic>{
      'id': purchaseId,
      'supplierId': _selectedSupplierId ?? widget.purchase['supplierId'],
      'purchaseNumber': _invoiceCtrl.text.trim(),
      'date': _billDate.toUtc().toIso8601String(),
      'paymentMethod': _paymentMode,
      'paymentStatus': resolvedPayStatus,
      'subTotal': _subTotal,
      'discount': _billDiscount,
      'additionalCharges': _charges,
      'grandTotal': _grandTotal,
      'notes': _notesCtrl.text.trim(),
      'billUrl': _billUrl,
      if (_billFileName.isNotEmpty) 'billFileName': _billFileName,
      if (_newBillFile != null) ...{
        'billBytes': _newBillFile!.bytes,
        'billFileName': _newBillFile!.name,
        'billMimeType': _newBillFile!.mimeType ?? '',
      },
      'items': updatedItems,
    };

    final changes = PurchaseEditAuditHelper.computeChanges(
      widget.purchase,
      updatedPayload,
      suppliers: _suppliers,
    );
    if (changes.isEmpty) {
      setState(() => _localError = 'No changes detected on this bill.');
      return;
    }

    final branch = (widget.purchase['branch'] ?? '').toString().trim();
    context.read<PurchaseBloc>().add(
      UpdatePurchaseOrder(
        purchaseId: purchaseId,
        beforePurchase: Map<String, dynamic>.from(widget.purchase),
        updatedPurchase: updatedPayload,
        editReason: _reasonCtrl.text.trim(),
        branch: branch.isNotEmpty ? branch : BranchService().currentBranch,
        suppliers: _suppliers,
      ),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final bool isConfirmed =
        (widget.purchase['status'] ?? '').toString().trim().toLowerCase() ==
            'confirmed' ||
        (widget.purchase['status'] ?? '').toString().trim().toLowerCase() ==
            'received';
    final List<String?> supplierIds = _suppliers
        .whereType<Map>()
        .map((s) => s['id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .toList();
    final String? dropdownSupplierId = supplierIds.contains(_selectedSupplierId)
        ? _selectedSupplierId
        : null;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 740),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.edit_note_rounded,
                        color: AppTheme.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Edit Purchase / Bill Details',
                            style: GoogleFonts.manrope(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          Text(
                            isConfirmed
                                ? 'Confirmed bill: quantity edits will adjust stock & log audit'
                                : 'Changes will be recorded in the bill audit trail',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_localError != null)
                Container(
                  color: Colors.red.shade50,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: Colors.red.shade700,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _localError!,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: Colors.red.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_suppliers.isNotEmpty) ...[
                        DropdownButtonFormField<String>(
                          key: ValueKey('edit_sup_$dropdownSupplierId'),
                          initialValue: dropdownSupplierId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Supplier',
                            prefixIcon: const Icon(Icons.storefront_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          items: _suppliers.whereType<Map>().map((s) {
                            final map = Map<String, dynamic>.from(s);
                            final id = map['id']?.toString() ?? '';
                            return DropdownMenuItem<String>(
                              value: id,
                              child: Text(
                                _formatSupplierLabel(map),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _selectedSupplierId = v);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _invoiceCtrl,
                              decoration: InputDecoration(
                                labelText: 'Invoice / PO No *',
                                prefixIcon: const Icon(Icons.numbers_rounded),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Invoice number required'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _pickBillDate,
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Bill Date',
                                  prefixIcon: const Icon(
                                    Icons.calendar_today_outlined,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  DateFormat('dd MMM yyyy').format(_billDate),
                                  style: GoogleFonts.inter(fontSize: 13),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _paymentMode,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Payment Mode',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: _paymentModes
                                  .map(
                                    (m) => DropdownMenuItem(
                                      value: m,
                                      child: Text(m),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _paymentMode = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _paymentStatus,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Payment Status',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: _paymentStatuses
                                  .map(
                                    (s) => DropdownMenuItem(
                                      value: s,
                                      child: Text(s),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _hasRecordedPayments
                                  ? null
                                  : (v) {
                                      if (v != null) {
                                        setState(() => _paymentStatus = v);
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                      if (_hasRecordedPayments)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Payment status auto-adjusts against recorded payments when Grand Total changes.',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),

                      // Line Items Section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'LINE ITEMS (${_lineItems.length})',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addLineItemRow,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Item'),
                          ),
                        ],
                      ),
                      ...List.generate(_lineItems.length, (idx) {
                        final li = _lineItems[idx];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.outlineVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _inventory.isNotEmpty
                                        ? DropdownButtonFormField<String>(
                                            initialValue:
                                                _inventory.any(
                                                  (inv) =>
                                                      inv is Map &&
                                                      inv['id']?.toString() ==
                                                          li.itemId,
                                                )
                                                ? li.itemId
                                                : null,
                                            isExpanded: true,
                                            decoration: InputDecoration(
                                              labelText: 'Product',
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            items: _inventory.whereType<Map>().map((
                                              inv,
                                            ) {
                                              final map =
                                                  Map<String, dynamic>.from(
                                                    inv,
                                                  );
                                              final id =
                                                  map['id']?.toString() ?? '';
                                              final name =
                                                  (map['name'] ??
                                                          map['item_name'] ??
                                                          'Item')
                                                      .toString();
                                              final cat =
                                                  (map['category'] ??
                                                          map['primeCategory'] ??
                                                          '')
                                                      .toString()
                                                      .trim();
                                              return DropdownMenuItem<String>(
                                                value: id,
                                                child: Text(
                                                  cat.isNotEmpty
                                                      ? '$name ($cat)'
                                                      : name,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              );
                                            }).toList(),
                                            onChanged: (val) {
                                              if (val == null) return;
                                              for (final inv in _inventory) {
                                                if (inv is Map &&
                                                    inv['id']?.toString() ==
                                                        val) {
                                                  setState(() {
                                                    li.itemId = val;
                                                    li.itemName =
                                                        (inv['name'] ??
                                                                inv['item_name'] ??
                                                                'Product')
                                                            .toString();
                                                  });
                                                  break;
                                                }
                                              }
                                            },
                                          )
                                        : Text(
                                            li.itemName,
                                            style: GoogleFonts.inter(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.primary,
                                            ),
                                          ),
                                  ),
                                  if (_lineItems.length > 1) ...[
                                    const SizedBox(width: 6),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppTheme.error,
                                        size: 20,
                                      ),
                                      tooltip: 'Remove item',
                                      onPressed: () {
                                        setState(() {
                                          final removed = _lineItems.removeAt(
                                            idx,
                                          );
                                          removed.dispose();
                                        });
                                      },
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: li.size,
                                      decoration: InputDecoration(
                                        labelText: 'Size',
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      onChanged: (v) => li.size = v,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: li.colour,
                                      decoration: InputDecoration(
                                        labelText: 'Colour',
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      onChanged: (v) => li.colour = v,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: li.qtyCtrl,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      decoration: InputDecoration(
                                        labelText: 'Qty',
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      controller: li.rateCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d*\.?\d{0,2}'),
                                        ),
                                      ],
                                      decoration: InputDecoration(
                                        labelText: 'Rate (₹)',
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      controller: li.discCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d*\.?\d{0,2}'),
                                        ),
                                      ],
                                      decoration: InputDecoration(
                                        labelText: 'Disc (₹)',
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    'Subtotal: ₹${li.subtotal.toStringAsFixed(2)}',
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _discountCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,2}'),
                                ),
                              ],
                              decoration: InputDecoration(
                                labelText: 'Bill Discount (₹)',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _chargesCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,2}'),
                                ),
                              ],
                              decoration: InputDecoration(
                                labelText: 'Additional Charges / Tax (₹)',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Totals summary bar
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Updated Grand Total',
                              style: GoogleFonts.manrope(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary,
                              ),
                            ),
                            Text(
                              '₹${_grandTotal.toStringAsFixed(2)}',
                              style: GoogleFonts.manrope(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Attachment replace/attach
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.outlineVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.attach_file_rounded,
                              size: 18,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _billFileName.isNotEmpty
                                    ? 'Bill File: $_billFileName'
                                    : 'No PDF / Image attached',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _pickAttachment,
                              icon: const Icon(
                                Icons.upload_file_rounded,
                                size: 16,
                              ),
                              label: Text(
                                _billUrl.isNotEmpty || _newBillFile != null
                                    ? 'Replace File'
                                    : 'Attach File',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Bill Notes',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _reasonCtrl,
                        decoration: InputDecoration(
                          labelText: 'Reason for Edit (Audit Note)',
                          hintText:
                              'e.g., Corrected supplier invoice rate / quantity',
                          prefixIcon: const Icon(Icons.history_edu_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Save Changes'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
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
}
