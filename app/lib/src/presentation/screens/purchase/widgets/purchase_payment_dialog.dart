import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_ui_helpers.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class PickedPaymentProof {
  final Uint8List bytes;
  final String name;
  final String? mimeType;

  const PickedPaymentProof({
    required this.bytes,
    required this.name,
    this.mimeType,
  });
}

Future<bool?> showPurchasePaymentDialog(
  BuildContext context, {
  required Map<String, dynamic> purchase,
  required bool isPartial,
  Future<PickedPaymentProof?> Function()? proofPicker,
}) {
  final purchaseBloc = context.read<PurchaseBloc>();
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => BlocProvider<PurchaseBloc>.value(
      value: purchaseBloc,
      child: PurchasePaymentDialog(
        purchase: purchase,
        isPartial: isPartial,
        proofPicker: proofPicker,
      ),
    ),
  );
}

class PurchasePaymentDialog extends StatefulWidget {
  final Map<String, dynamic> purchase;
  final bool isPartial;
  final Future<PickedPaymentProof?> Function()? proofPicker;

  const PurchasePaymentDialog({
    super.key,
    required this.purchase,
    required this.isPartial,
    this.proofPicker,
  });

  @override
  State<PurchasePaymentDialog> createState() => _PurchasePaymentDialogState();
}

class _PurchasePaymentDialogState extends State<PurchasePaymentDialog> {
  static const List<String> _paymentModes = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Credit Card',
    'Cheque',
  ];

  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _remarksController = TextEditingController();

  DateTime _paymentDate = DateTime.now();
  String _paymentMode = 'Cash';
  PickedPaymentProof? _proofFile;
  String? _localError;
  bool _hasSubmitted = false;

  double get _grandTotal =>
      PurchaseUiHelpers.resolveGrandTotal(widget.purchase);
  double get _remainingAmount =>
      PurchaseUiHelpers.resolveRemainingAmount(widget.purchase);

  bool get _isDigitalMode =>
      _paymentMode == 'UPI' ||
      _paymentMode == 'Bank Transfer' ||
      _paymentMode == 'Credit Card';

  bool get _isChequeMode => _paymentMode == 'Cheque';

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      final now = DateTime.now();
      setState(
        () => _paymentDate = DateTime(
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
  }

  Future<void> _pickProofFile() async {
    setState(() => _localError = null);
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
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        final bytes = await file.readAsBytes();
        if (bytes.length > 15 * 1024 * 1024) {
          if (mounted) {
            setState(
              () => _localError = 'Selected file exceeds maximum size of 15MB.',
            );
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
        setState(() => _localError = 'Failed to attach file: $e');
      }
    }
  }

  void _submit() {
    setState(() => _localError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final purchaseId = widget.purchase['id']?.toString() ?? '';
    if (purchaseId.isEmpty) {
      setState(() => _localError = 'Missing purchase identifier.');
      return;
    }

    final double amount = widget.isPartial
        ? (double.tryParse(_amountController.text.trim()) ?? 0.0)
        : _remainingAmount;

    if (amount <= 0) {
      setState(() => _localError = 'Payment amount must be greater than zero.');
      return;
    }

    final refText = (_isDigitalMode || _isChequeMode)
        ? _referenceController.text.trim()
        : null;
    final remarksText =
        _paymentMode == 'Cash' && _remarksController.text.trim().isNotEmpty
        ? _remarksController.text.trim()
        : null;

    final now = DateTime.now();
    final paymentTimestamp = DateTime(
      _paymentDate.year,
      _paymentDate.month,
      _paymentDate.day,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
    );

    setState(() => _hasSubmitted = true);
    context.read<PurchaseBloc>().add(
      RecordPurchasePayment(
        purchaseId: purchaseId,
        amount: amount,
        paymentDate: paymentTimestamp,
        paymentMode: _paymentMode,
        referenceNo: refText,
        remarks: remarksText,
        attachmentBytes: _isDigitalMode ? _proofFile?.bytes : null,
        attachmentName: _isDigitalMode ? _proofFile?.name : null,
        attachmentMime: _isDigitalMode ? _proofFile?.mimeType : null,
        isFullSettlement: !widget.isPartial,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final invoiceNo = widget.purchase['purchaseNumber']?.toString() ?? '—';

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: BlocConsumer<PurchaseBloc, PurchaseState>(
          listener: (context, state) {
            if (!_hasSubmitted) return;
            if (!state.isSubmitting && state.actionSuccessMessage != null) {
              Navigator.of(context).pop(true);
            } else if (!state.isSubmitting && state.errorMessage != null) {
              setState(() {
                _hasSubmitted = false;
                _localError = state.errorMessage;
              });
            }
          },
          builder: (context, state) {
            final isBusy = state.isSubmitting && _hasSubmitted;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (widget.isPartial
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFDCFCE7)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            widget.isPartial
                                ? Icons.payments_outlined
                                : Icons.check_circle_outline_rounded,
                            color: widget.isPartial
                                ? const Color(0xFFB45309)
                                : const Color(0xFF15803D),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.isPartial
                                    ? 'Partial Payment'
                                    : 'Pay Bill',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primary,
                                ),
                              ),
                              Text(
                                'Invoice: $invoiceNo',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: isBusy
                              ? null
                              : () => Navigator.of(context).pop(false),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bill Total',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                '₹${_grandTotal.toStringAsFixed(2)}',
                                style: GoogleFonts.outfit(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                widget.isPartial
                                    ? 'Remaining Balance'
                                    : 'Amount to Pay',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                '₹${_remainingAmount.toStringAsFixed(2)}',
                                style: GoogleFonts.outfit(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: widget.isPartial
                                      ? const Color(0xFFB91C1C)
                                      : const Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (widget.isPartial) ...[
                      TextFormField(
                        controller: _amountController,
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
                              'Max ₹${_remainingAmount.toStringAsFixed(2)}',
                          prefixText: '₹ ',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (val) {
                          final raw = (val ?? '').trim();
                          if (raw.isEmpty) {
                            return 'Enter partial payment amount';
                          }
                          final parsed = double.tryParse(raw);
                          if (parsed == null || parsed <= 0) {
                            return 'Enter a valid amount greater than 0';
                          }
                          if (parsed > _remainingAmount + 0.009) {
                            return 'Amount cannot exceed balance ₹${_remainingAmount.toStringAsFixed(2)}';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Date selector (default today)
                    InkWell(
                      onTap: isBusy ? null : _pickDate,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Payment Date',
                          prefixIcon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 18,
                          ),
                          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          DateFormat('dd MMM yyyy').format(_paymentDate),
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Payment Mode selector
                    DropdownButtonFormField<String>(
                      key: ValueKey('payment_mode_$_paymentMode'),
                      initialValue: _paymentMode,
                      decoration: InputDecoration(
                        labelText: 'Payment Mode',
                        prefixIcon: const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 18,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: _paymentModes
                          .map(
                            (m) => DropdownMenuItem<String>(
                              value: m,
                              child: Text(m),
                            ),
                          )
                          .toList(),
                      onChanged: isBusy
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() {
                                  _paymentMode = val;
                                  _referenceController.clear();
                                  _remarksController.clear();
                                  _proofFile = null;
                                  _localError = null;
                                });
                              }
                            },
                    ),
                    const SizedBox(height: 14),

                    if (_isDigitalMode) ...[
                      TextFormField(
                        controller: _referenceController,
                        decoration: InputDecoration(
                          labelText: 'Transaction No. *',
                          hintText:
                              'Enter $_paymentMode transaction / UTR number',
                          prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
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
                        onPressed: isBusy ? null : _pickProofFile,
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
                            borderRadius: BorderRadius.circular(12),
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
                                tooltip: 'Remove file',
                                onPressed: isBusy
                                    ? null
                                    : () => setState(() => _proofFile = null),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ] else if (_isChequeMode) ...[
                      TextFormField(
                        controller: _referenceController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Cheque No. *',
                          hintText: 'Enter cheque number',
                          prefixIcon: const Icon(
                            Icons.receipt_outlined,
                            size: 18,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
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
                        controller: _remarksController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Remarks (Optional)',
                          hintText: 'Add cash payment remarks if any...',
                          prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],

                    if (_localError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _localError!,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFFB91C1C),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: isBusy
                              ? null
                              : () => Navigator.of(context).pop(false),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton.icon(
                          onPressed: isBusy ? null : _submit,
                          icon: isBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 18),
                          label: Text(
                            widget.isPartial
                                ? 'Save Partial Payment'
                                : 'Confirm Payment',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.isPartial
                                ? AppTheme.primary
                                : Colors.green.shade700,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
