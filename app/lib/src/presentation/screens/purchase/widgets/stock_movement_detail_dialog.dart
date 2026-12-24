import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class StockMovementDetailDialog extends StatelessWidget {
  final Map<String, dynamic> movement;
  final List<Map<String, dynamic>>? groupedMovements;

  const StockMovementDetailDialog({
    super.key,
    required this.movement,
    this.groupedMovements,
  });

  static Future<void> show(
    BuildContext context,
    Map<String, dynamic> movement, {
    List<Map<String, dynamic>>? groupedMovements,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StockMovementDetailDialog(
        movement: movement,
        groupedMovements: groupedMovements,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = movement['created_at']?.toString() ?? '';
    DateTime? dt;
    try {
      dt = DateTime.parse(dateStr).toLocal();
    } catch (_) {}

    final formattedDate = dt != null
        ? DateFormat('dd MMM, yyyy • hh:mm a').format(dt)
        : dateStr;

    final type = movement['movement_type']?.toString() ?? 'Unknown Movement';
    final name = movement['item_name']?.toString() ?? 'Unnamed Product';
    final sku = movement['sku']?.toString() ?? '';
    final size = movement['size']?.toString() ?? '';
    final color = movement['colour']?.toString() ?? '';
    final user = movement['user_name']?.toString() ?? 'System';
    final remarks = movement['remarks']?.toString() ?? '';
    final refType = movement['reference_type']?.toString() ?? '';
    final refId = movement['reference_id']?.toString() ?? '';
    final refNumber = movement['reference_number']?.toString().trim() ?? '';
    final movementId = movement['id']?.toString() ?? '';

    final entries = (groupedMovements != null && groupedMovements!.isNotEmpty)
        ? groupedMovements!
        : <Map<String, dynamic>>[movement];
    final isGrouped = entries.length > 1;

    final prevStock = isGrouped
        ? entries.fold<int>(
            0,
            (sum, e) => sum + ((e['previous_stock'] as num?)?.toInt() ?? 0),
          )
        : (movement['previous_stock'] as num?)?.toInt() ?? 0;
    final qtyIn = isGrouped
        ? entries.fold<int>(
            0,
            (sum, e) => sum + ((e['quantity_in'] as num?)?.toInt() ?? 0),
          )
        : (movement['quantity_in'] as num?)?.toInt() ?? 0;
    final qtyOut = isGrouped
        ? entries.fold<int>(
            0,
            (sum, e) => sum + ((e['quantity_out'] as num?)?.toInt() ?? 0),
          )
        : (movement['quantity_out'] as num?)?.toInt() ?? 0;
    final updatedStock = isGrouped
        ? entries.fold<int>(
            0,
            (sum, e) => sum + ((e['updated_stock'] as num?)?.toInt() ?? 0),
          )
        : (movement['updated_stock'] as num?)?.toInt() ?? 0;
    final rate = (movement['purchase_rate'] as num?)?.toDouble() ?? 0.0;

    final totalValueDelta = entries.fold<double>(0.0, (sum, e) {
      final eRate = (e['purchase_rate'] as num?)?.toDouble() ?? 0.0;
      final eIn = (e['quantity_in'] as num?)?.toInt() ?? 0;
      final eOut = (e['quantity_out'] as num?)?.toInt() ?? 0;
      return sum + (eRate * (eIn > 0 ? eIn : eOut));
    });

    final distinctNames = entries
        .map((e) => (e['item_name'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();
    final headerTitle = !isGrouped
        ? name
        : (distinctNames.length == 1
              ? distinctNames.first
              : (distinctNames.isEmpty
                    ? '${entries.length} SKU Movements'
                    : '${distinctNames.first} + ${distinctNames.length - 1} more'));

    final netDelta = qtyIn - qtyOut;
    final isPositive = isGrouped ? netDelta >= 0 : qtyIn > 0;
    final deltaQty = isGrouped ? netDelta.abs() : (isPositive ? qtyIn : qtyOut);

    final screenWidth = MediaQuery.of(context).size.width;
    final dialogWidth = screenWidth > 580 ? 540.0 : screenWidth * 0.94;

    final distinctCategories = entries
        .map((e) {
          final cat =
              e['category_name'] ??
              e['category'] ??
              (e['categories'] is Map
                  ? (e['categories'] as Map)['name']
                  : null);
          return (cat ?? '').toString().trim();
        })
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
    final categoryDisplay = distinctCategories.isNotEmpty
        ? distinctCategories.join(', ')
        : '—';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      elevation: 16,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── Header ──────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: AppTheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      size: 20,
                      color: AppTheme.primary,
                    ),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Transaction Details',
                      style: GoogleFonts.outfit(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: const Color.fromARGB(255, 111, 143, 226),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AppTheme.onSurfaceVariant,
                    ),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // ─── Scrollable Content ──────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Hero Summary Header
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _typeAccentTint(type),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _typeIcon(type),
                            size: 24,
                            color: _typeIconColor(type),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      type,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.outfit(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primary,
                                      ),
                                    ),
                                  ),
                                  if (isGrouped) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.primary.withValues(
                                          alpha: 0.08,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${entries.length} SKUs',
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                formattedDate,
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  color: AppTheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: 28, color: AppTheme.outlineVariant),

                    // Key-Value Transaction Details
                    _buildDetailRow(label: 'Item Name', value: headerTitle),
                    const SizedBox(height: 10),
                    _buildDetailRow(label: 'Category', value: categoryDisplay),
                    if (!isGrouped && size.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(label: 'Size', value: size),
                    ],
                    if (!isGrouped && color.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(label: 'Color', value: color),
                    ],
                    if (!isGrouped && sku.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(
                        label: 'SKU',
                        value: sku,
                        actionTooltip: 'Copy SKU',
                        onActionTap: () =>
                            _copyToClipboard(context, sku, 'SKU copied'),
                      ),
                    ],
                    if (isGrouped) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(
                        label: 'Variants',
                        value: '${entries.length} variants / SKU entries',
                      ),
                    ],
                    if (!isGrouped && rate > 0) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(
                        label:
                            refType.toLowerCase() == 'sale' ||
                                type.toLowerCase() == 'sales'
                            ? 'Unit Cost'
                            : 'Purchase Rate',
                        value: '₹${rate.toStringAsFixed(2)}',
                      ),
                      const SizedBox(height: 10),
                      _buildDetailRow(
                        label: 'Total Value Delta',
                        value: '₹${(rate * deltaQty).toStringAsFixed(2)}',
                        valueColor: isPositive
                            ? const Color(0xFF15803D)
                            : const Color(0xFFB91C1C),
                      ),
                    ],
                    if (isGrouped && totalValueDelta > 0) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(
                        label: 'Total Value (${entries.length} SKUs)',
                        value: '₹${totalValueDelta.toStringAsFixed(2)}',
                        valueColor: isPositive
                            ? const Color(0xFF15803D)
                            : const Color(0xFFB91C1C),
                      ),
                    ],
                    if (refNumber.isNotEmpty || refId.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _buildDetailRow(
                        label: _referenceLabel(refType, type),
                        value: refNumber.isNotEmpty
                            ? refNumber
                            : (refId.length > 12
                                  ? '${refId.substring(0, 8)}...${refId.substring(refId.length - 4)}'
                                  : refId),
                        actionTooltip: 'Copy ${_referenceLabel(refType, type)}',
                        onActionTap: () => _copyToClipboard(
                          context,
                          refNumber.isNotEmpty ? refNumber : refId,
                          '${_referenceLabel(refType, type)} copied',
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _buildDetailRow(label: 'Logged By', value: user),

                    const SizedBox(height: 18),

                    // Stock Transition Visualizer
                    Text(
                      'STOCK INVENTORY TRANSITION',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.outlineVariant),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          // Previous
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'PREVIOUS',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.outline,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$prevStock',
                                  style: GoogleFonts.outfit(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  'units',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    color: AppTheme.outline,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Directional Indicator
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isPositive
                                  ? const Color(0xFFDCFCE7) // Emerald/Green 100
                                  : const Color(0xFFFEE2E2), // Red 100
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isPositive
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFFCA5A5),
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  isPositive
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  size: 16,
                                  color: isPositive
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB91C1C),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isPositive ? '+$deltaQty' : '-$deltaQty',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: isPositive
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFFB91C1C),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Updated
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'UPDATED',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0F766E), // Teal 700
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$updatedStock',
                                  style: GoogleFonts.outfit(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: const Color(0xFF0F766E), // Teal 700
                                  ),
                                ),
                                Text(
                                  'units balance',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0F766E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    if (isGrouped) ...[
                      Text(
                        'ITEM / SKU MOVEMENTS (${entries.length})',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.outlineVariant),
                        ),
                        child: Column(
                          children: [
                            for (int i = 0; i < entries.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  color: AppTheme.outlineVariant,
                                ),
                              _buildGroupedSkuTile(entries[i]),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    // Remarks / Notes
                    if (remarks.isNotEmpty && remarks != '—') ...[
                      const SizedBox(height: 18),
                      Text(
                        'AUDIT REMARKS & NOTES',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.outlineVariant),
                        ),
                        child: Text(
                          remarks,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            height: 1.45,
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    // Movement Record ID footer
                    if (isGrouped)
                      Center(
                        child: Text(
                          'Grouped ${entries.length} SKU ledger entries by reference',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppTheme.outline,
                          ),
                        ),
                      )
                    else if (movementId.isNotEmpty)
                      Center(
                        child: InkWell(
                          onTap: () => _copyToClipboard(
                            context,
                            movementId,
                            'Movement ID copied',
                          ),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Record ID: ${movementId.length > 18 ? movementId.substring(0, 18) : movementId}...',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: AppTheme.outline,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.copy_rounded,
                                  size: 12,
                                  color: AppTheme.outline,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ─── Footer Action ───────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppTheme.outlineVariant)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primary,
                      side: const BorderSide(color: AppTheme.outlineVariant),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      'Close',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600),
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

  IconData _typeIcon(String type) {
    final t = type.toLowerCase();
    if (t.contains('return')) return Icons.assignment_return_rounded;
    if (t.contains('purchase edit')) return Icons.edit_square;
    if (t.contains('purchase')) return Icons.shopping_cart_rounded;
    if (t.contains('sale')) return Icons.local_offer_rounded;
    if (t.contains('transfer')) return Icons.swap_horizontal_circle_rounded;
    return Icons.edit_square;
  }

  Color _typeIconColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('return')) return AppTheme.secondary;
    if (t.contains('purchase edit')) return AppTheme.salesValueColor;
    if (t.contains('purchase')) return const Color(0xFF16A34A);
    if (t.contains('sale')) return AppTheme.error;
    if (t.contains('transfer')) return const Color(0xFF0F766E);
    return AppTheme.salesValueColor;
  }

  Color _typeAccentTint(String type) {
    final t = type.toLowerCase();
    if (t.contains('return')) return const Color(0xFFFEF3C7);
    if (t.contains('purchase edit')) return const Color(0xFFE0F2FE);
    if (t.contains('purchase')) return const Color(0xFFDCFCE7);
    if (t.contains('sale')) return const Color(0xFFFEE2E2);
    if (t.contains('transfer')) return const Color(0xFFCCFBF1);
    return const Color(0xFFE0F2FE);
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    Color? valueColor,
    String? actionTooltip,
    VoidCallback? onActionTap,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 122,
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Text(
          ':',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: AppTheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppTheme.primary,
            ),
          ),
        ),
        if (onActionTap != null) ...[
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 15),
            tooltip: actionTooltip,
            color: AppTheme.outline,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onActionTap,
          ),
        ],
      ],
    );
  }

  Widget _buildGroupedSkuTile(Map<String, dynamic> entry) {
    final eName = entry['item_name']?.toString() ?? 'Unnamed Product';
    final eSize = entry['size']?.toString() ?? '';
    final eColor = entry['colour']?.toString() ?? '';
    final eSku = entry['sku']?.toString() ?? '';
    final ePrev = (entry['previous_stock'] as num?)?.toInt() ?? 0;
    final eIn = (entry['quantity_in'] as num?)?.toInt() ?? 0;
    final eOut = (entry['quantity_out'] as num?)?.toInt() ?? 0;
    final eUpdated = (entry['updated_stock'] as num?)?.toInt() ?? 0;
    final eRate = (entry['purchase_rate'] as num?)?.toDouble() ?? 0.0;

    final eIsPositive = eIn > 0;
    final eDelta = eIsPositive ? eIn : eOut;
    final variantParts = <String>[
      if (eSize.isNotEmpty) 'Size: $eSize',
      if (eColor.isNotEmpty) 'Color: $eColor',
      if (eSku.isNotEmpty) eSku,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                      eName,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    if (variantParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        variantParts.join(' • '),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: eIsPositive
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  eIsPositive ? '+$eDelta' : '-$eDelta',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: eIsPositive
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB91C1C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'Stock: $ePrev → $eUpdated pcs',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F766E),
                ),
              ),
              if (eRate > 0) ...[
                const Spacer(),
                Text(
                  '₹${eRate.toStringAsFixed(2)}/pc • ₹${(eRate * eDelta).toStringAsFixed(2)}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _referenceLabel(String refType, String movementType) {
    final rt = refType.trim().toLowerCase();
    final mt = movementType.trim().toLowerCase();
    if (rt == 'purchase_return' || mt == 'purchase return') return 'Return No';
    if (rt == 'purchase' ||
        rt == 'purchase_edit' ||
        mt == 'purchase' ||
        mt == 'purchase edit') {
      return 'Invoice No';
    }
    if (rt == 'sale' || rt == 'sales' || mt == 'sales') {
      return 'Sale Invoice No';
    }
    if (rt == 'stock_transfer' || mt.startsWith('transfer')) {
      return 'Transfer Ref';
    }
    return 'Reference ID';
  }

  void _copyToClipboard(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.inter(fontSize: 12)),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
