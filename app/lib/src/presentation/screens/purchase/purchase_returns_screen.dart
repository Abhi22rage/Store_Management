import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/ledger_header_bar.dart';

class PurchaseReturnsScreen extends StatefulWidget {
  const PurchaseReturnsScreen({super.key});

  @override
  State<PurchaseReturnsScreen> createState() => _PurchaseReturnsScreenState();
}

class _PurchaseReturnsScreenState extends State<PurchaseReturnsScreen> {
  String _selectedStatus = 'All';
  final List<String> _statuses = ['All', 'Pending', 'Approved', 'Rejected'];

  @override
  void initState() {
    super.initState();
    _fetchReturns();
  }

  void _fetchReturns() {
    context.read<PurchaseBloc>().add(
          FetchPurchaseReturnsEvent(
            status: _selectedStatus == 'All' ? null : _selectedStatus,
            forceRefresh: true,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLedgerHeaderColor,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/purchase/returns/new');
          if (mounted) _fetchReturns();
        },
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.onPrimary,
        icon: const Icon(Icons.assignment_return_outlined),
        label: Text('New Return', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          LedgerHeaderBar(
            title: 'Purchase Returns',
            icon: Icons.assignment_return_rounded,
            actions: [
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: kLedgerHeaderActionColor,
                ),
                tooltip: 'Refresh',
                onPressed: _fetchReturns,
              ),
            ],
          ),
          LedgerRoundedBody(
            child: BlocConsumer<PurchaseBloc, PurchaseState>(
        listener: (context, state) {
          if (state.actionSuccessMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.actionSuccessMessage!),
                backgroundColor: Colors.green.shade700,
              ),
            );
          } else if (state.errorMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                backgroundColor: AppTheme.error,
              ),
            );
          }
        },
        builder: (context, state) {
          final returns =
              ApiService.normalizePurchaseReturnNumbers(state.purchaseReturns);

          return Column(
            children: [
              _buildFilterBar(),
              Expanded(
                child: returns.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.assignment_return_outlined, size: 64, color: AppTheme.outline),
                            const SizedBox(height: 16),
                            Text(
                              'No purchase returns found',
                              style: GoogleFonts.outfit(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Returned items to suppliers will be tracked and approved here.',
                              style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 760) {
                            return ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                              itemCount: returns.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, index) =>
                                  _buildMobileReturnCard(returns[index]),
                            );
                          }

                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppTheme.outlineVariant),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.02),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: DataTable(
                                  showCheckboxColumn: false,
                                  headingRowColor: WidgetStateProperty.all(
                                    AppTheme.surfaceContainerLow,
                                  ),
                                  columns: const [
                                    DataColumn(label: Text('RETURN NO')),
                                    DataColumn(label: Text('SUPPLIER')),
                                    DataColumn(label: Text('ORIGINAL INVOICE')),
                                    DataColumn(label: Text('DATE')),
                                    DataColumn(label: Text('RETURN QTY')),
                                    DataColumn(label: Text('RETURN AMOUNT')),
                                    DataColumn(label: Text('STATUS')),
                                    DataColumn(label: Text('ACTIONS')),
                                  ],
                                  rows: returns.map((ret) {
                                    final id = ret['id']?.toString() ?? '';
                                    final returnNo =
                                        ret['return_number']?.toString() ?? 'PR-N/A';
                                    final supplierCompany =
                                        _resolveSupplierCompanyName(ret);
                                    final invoiceNo =
                                        ret['purchases']?['invoice_no'] ?? '—';
                                    final formattedDate =
                                        _formatReturnDate(ret['created_at']);
                                    final totalQty = ret['total_quantity'] ?? 0;
                                    final totalAmount =
                                        (ret['total_amount'] as num?)?.toDouble() ??
                                            0.0;
                                    final status =
                                        ret['status']?.toString() ?? 'Pending';

                                    return DataRow(
                                      onSelectChanged: (_) =>
                                          _showReturnDetailsDialog(ret),
                                      cells: [
                                        DataCell(
                                          Text(
                                            returnNo,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            supplierCompany,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        DataCell(Text(invoiceNo.toString())),
                                        DataCell(Text(formattedDate)),
                                        DataCell(Text('$totalQty pcs')),
                                        DataCell(
                                          Text(
                                            '₹${totalAmount.toStringAsFixed(2)}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        DataCell(_buildStatusBadge(status)),
                                        DataCell(
                                          status.toLowerCase() == 'pending'
                                              ? Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    ElevatedButton.icon(
                                                      onPressed: () =>
                                                          _confirmApproval(
                                                        id,
                                                        returnNo,
                                                      ),
                                                      icon: const Icon(
                                                        Icons.check,
                                                        size: 14,
                                                      ),
                                                      label: const Text(
                                                        'Approve & Deduct Stock',
                                                      ),
                                                      style: ElevatedButton.styleFrom(
                                                        backgroundColor:
                                                            Colors.green.shade700,
                                                        foregroundColor:
                                                            Colors.white,
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 12,
                                                          vertical: 8,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    OutlinedButton.icon(
                                                      onPressed: () =>
                                                          _confirmRejection(
                                                        id,
                                                        returnNo,
                                                      ),
                                                      icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 14,
                                                      ),
                                                      label: const Text('Reject'),
                                                      style: OutlinedButton.styleFrom(
                                                        foregroundColor:
                                                            Colors.red.shade700,
                                                        side: BorderSide(
                                                          color:
                                                              Colors.red.shade300,
                                                        ),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 12,
                                                          vertical: 8,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                )
                                              : Builder(
                                                  builder: (_) {
                                                    final rem = (ret['remarks'] ??
                                                            '')
                                                        .toString()
                                                        .trim();
                                                    return Text(
                                                      rem.isNotEmpty
                                                          ? rem
                                                          : 'Processed',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: Colors
                                                            .grey.shade600,
                                                        fontSize: 12,
                                                      ),
                                                    );
                                                  },
                                                ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
          ),
        ],
      ),
    );
  }

  String _formatReturnDate(dynamic rawDate) {
    final dateStr = rawDate?.toString() ?? '';
    if (dateStr.isEmpty) return '—';
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return dateStr;
    }
  }

  String _resolveSupplierCompanyName(Map<String, dynamic> ret) {
    final supplierMap = ret['suppliers'] is Map ? ret['suppliers'] as Map : null;
    final biz = (supplierMap?['business_name'] ??
            supplierMap?['businessName'] ??
            ret['supplierBusinessName'] ??
            '')
        .toString()
        .trim();
    if (biz.isNotEmpty) return biz;
    final name = (supplierMap?['name'] ?? ret['supplierName'] ?? '').toString().trim();
    return name.isNotEmpty ? name : 'Supplier';
  }

  Widget _buildMobileReturnCard(Map<String, dynamic> ret) {
    final id = ret['id']?.toString() ?? '';
    final returnNo = ret['return_number']?.toString() ?? 'PR-N/A';
    final supplierCompany = _resolveSupplierCompanyName(ret);
    final invoiceNo = (ret['purchases']?['invoice_no'] ?? '—').toString();
    final formattedDate = _formatReturnDate(ret['created_at']);
    final totalQty = ret['total_quantity'] ?? 0;
    final totalAmount = (ret['total_amount'] as num?)?.toDouble() ?? 0.0;
    final status = ret['status']?.toString() ?? 'Pending';
    final remarks = (ret['remarks'] ?? '').toString().trim();
    final isPending = status.toLowerCase() == 'pending';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showReturnDetailsDialog(ret),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          returnNo,
                          style: GoogleFonts.manrope(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          supplierCompany,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildStatusBadge(status),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.outline,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Invoice: $invoiceNo\n$formattedDate • $totalQty pcs',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppTheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                    Text(
                      '₹${totalAmount.toStringAsFixed(2)}',
                      style: GoogleFonts.manrope(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              if (remarks.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Remarks: $remarks',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (isPending) ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => _confirmApproval(id, returnNo),
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text('Approve & Deduct Stock'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _confirmRejection(id, returnNo),
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text('Reject'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    side: BorderSide(color: Colors.red.shade300),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showReturnDetailsDialog(Map<String, dynamic> ret) {
    final id = ret['id']?.toString() ?? '';
    final returnNo = ret['return_number']?.toString() ?? 'PR-N/A';
    final status = ret['status']?.toString() ?? 'Pending';
    final isPending = status.toLowerCase() == 'pending';

    showDialog(
      context: context,
      builder: (dialogCtx) => _PurchaseReturnDetailsDialog(
        ret: ret,
        supplierCompany: _resolveSupplierCompanyName(ret),
        statusBadge: _buildStatusBadge(status),
        onApprove: isPending
            ? () {
                Navigator.pop(dialogCtx);
                _confirmApproval(id, returnNo);
              }
            : null,
        onReject: isPending
            ? () {
                Navigator.pop(dialogCtx);
                _confirmRejection(id, returnNo);
              }
            : null,
      ),
    );
  }

  void _confirmApproval(String returnId, String returnNo) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Approve Purchase Return?'),
        content: Text('Approving return $returnNo will permanently deduct the returned quantities from inventory and record stock movements.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.read<PurchaseBloc>().add(
                    ApprovePurchaseReturnEvent(
                      returnId: returnId,
                      branch: BranchService().currentBranch,
                    ),
                  );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700, foregroundColor: Colors.white),
            child: const Text('Confirm Approval'),
          ),
        ],
      ),
    );
  }

  void _confirmRejection(String returnId, String returnNo) {
    showDialog(
      context: context,
      builder: (_) => _RejectReturnDialog(
        returnNo: returnNo,
        onConfirm: (remarks) {
          context.read<PurchaseBloc>().add(
                RejectPurchaseReturnEvent(
                  returnId: returnId,
                  remarks: remarks,
                  branch: BranchService().currentBranch,
                ),
              );
        },
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    switch (status.toLowerCase()) {
      case 'approved':
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF15803D);
        break;
      case 'rejected':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFB91C1C);
        break;
      case 'pending':
      default:
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        status.toUpperCase(),
        style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      color: Colors.white,
      child: Row(
        children: [
          Text('Filter by Status: ', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedStatus,
                  isExpanded: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: _statuses.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatus = val);
                      _fetchReturns();
                    }
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RejectReturnDialog extends StatefulWidget {
  final String returnNo;
  final ValueChanged<String> onConfirm;

  const _RejectReturnDialog({
    required this.returnNo,
    required this.onConfirm,
  });

  @override
  State<_RejectReturnDialog> createState() => _RejectReturnDialogState();
}

class _RejectReturnDialogState extends State<_RejectReturnDialog> {
  final _formKey = GlobalKey<FormState>();
  final _remarksController = TextEditingController();

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final remarks = _remarksController.text.trim();
    Navigator.pop(context);
    widget.onConfirm(remarks);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Reject Purchase Return?'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Rejecting return ${widget.returnNo} will mark it as Rejected with no stock deduction.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _remarksController,
                maxLines: 3,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Rejection Remarks *',
                  hintText: 'Enter reason for rejecting this return...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please enter rejection remarks';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            foregroundColor: Colors.white,
          ),
          child: const Text('Confirm Rejection'),
        ),
      ],
    );
  }
}

class _PurchaseReturnDetailsDialog extends StatelessWidget {
  final Map<String, dynamic> ret;
  final String supplierCompany;
  final Widget statusBadge;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const _PurchaseReturnDetailsDialog({
    required this.ret,
    required this.supplierCompany,
    required this.statusBadge,
    this.onApprove,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final returnNo = (ret['return_number'] ?? 'PR-N/A').toString();
    final supplierMap =
        ret['suppliers'] is Map ? ret['suppliers'] as Map : const {};
    final contactName =
        (supplierMap['name'] ?? ret['supplierName'] ?? '').toString().trim();
    final phone = (supplierMap['phone'] ?? '').toString().trim();
    final gstin = (supplierMap['gstin'] ?? '').toString().trim();
    final purchaseMap =
        ret['purchases'] is Map ? ret['purchases'] as Map : const {};
    final invoiceNo = (purchaseMap['invoice_no'] ?? '—').toString();
    final createdBy = (ret['user_name'] ?? '').toString().trim();
    final remarks = (ret['remarks'] ?? '').toString().trim();
    final totalQty = ret['total_quantity'] ?? 0;
    final totalAmount = (ret['total_amount'] as num?)?.toDouble() ?? 0.0;

    final rawDate = (ret['created_at'] ?? '').toString();
    DateTime? dt;
    try {
      dt = DateTime.parse(rawDate).toLocal();
    } catch (_) {}
    final dateLabel = dt != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(dt)
        : (rawDate.isNotEmpty ? rawDate : '—');

    final items = (ret['purchase_return_items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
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
                      Icons.assignment_return_outlined,
                      color: AppTheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          returnNo,
                          style: GoogleFonts.manrope(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          dateLabel,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  statusBadge,
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SUPPLIER & RETURN INFO',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.onSurfaceVariant,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            supplierCompany,
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                          if (contactName.isNotEmpty &&
                              contactName.toLowerCase() !=
                                  supplierCompany.toLowerCase())
                            Text(
                              'Contact: $contactName',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          if (phone.isNotEmpty)
                            Text(
                              'Phone: $phone',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          if (gstin.isNotEmpty)
                            Text(
                              'GSTIN: $gstin',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          const Divider(height: 16),
                          Text(
                            'Original Invoice: $invoiceNo',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurface,
                            ),
                          ),
                          if (createdBy.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Initiated by: $createdBy',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          if (remarks.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Remarks: $remarks',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'RETURNED ITEMS (${items.length})',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'No returned item rows recorded.',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: AppTheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final it = items[idx];
                            final name =
                                (it['item_name'] ?? 'Product').toString();
                            final sz = (it['size'] ?? '').toString().trim();
                            final col = (it['colour'] ?? '').toString().trim();
                            final qty = it['quantity'] ?? 0;
                            final rate =
                                (it['unit_price'] as num?)?.toDouble() ?? 0.0;
                            final sub =
                                (it['subtotal'] as num?)?.toDouble() ??
                                    ((int.tryParse('$qty') ?? 0) * rate);
                            final reason =
                                (it['reason'] ?? '').toString().trim();
                            final itemRemarks =
                                (it['remarks'] ?? '').toString().trim();

                            final variantParts = [
                              if (sz.isNotEmpty) 'Size: $sz',
                              if (col.isNotEmpty &&
                                  col.toLowerCase() != 'default')
                                'Colour: $col',
                            ].join(' • ');

                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: GoogleFonts.inter(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                        ),
                                        if (variantParts.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            variantParts,
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              color: AppTheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              '$qty pcs × ₹${rate.toStringAsFixed(2)}',
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.onSurface,
                                              ),
                                            ),
                                            if (reason.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.amber.shade50,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: Colors.amber.shade200,
                                                  ),
                                                ),
                                                child: Text(
                                                  'Reason: $reason',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.amber.shade900,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (itemRemarks.isNotEmpty)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 4),
                                            child: Text(
                                              'Note: $itemRemarks',
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                fontStyle: FontStyle.italic,
                                                color: AppTheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '₹${sub.toStringAsFixed(2)}',
                                    style: GoogleFonts.outfit(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Total Return ($totalQty pcs)',
                              style: GoogleFonts.manrope(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '₹${totalAmount.toStringAsFixed(2)}',
                            style: GoogleFonts.manrope(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  if (onReject != null)
                    OutlinedButton.icon(
                      onPressed: onReject,
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade300),
                      ),
                    ),
                  if (onApprove != null)
                    ElevatedButton.icon(
                      onPressed: onApprove,
                      icon: const Icon(Icons.check_circle_outline_rounded,
                          size: 16),
                      label: const Text('Approve & Deduct Stock'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
