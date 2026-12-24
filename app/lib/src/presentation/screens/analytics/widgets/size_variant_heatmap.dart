import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class SizeVariantHeatmap extends StatefulWidget {
  final List<HeatmapCell> cells;

  const SizeVariantHeatmap({super.key, required this.cells});

  @override
  State<SizeVariantHeatmap> createState() => _SizeVariantHeatmapState();
}

class _SizeVariantHeatmapState extends State<SizeVariantHeatmap> {
  HeatmapCell? _selectedCell;

  @override
  Widget build(BuildContext context) {
    if (widget.cells.isEmpty) {
      return const SizedBox.shrink();
    }

    final variants = <String>{};
    final sizes = <String>{};
    final lookup = <String, HeatmapCell>{};
    int maxSold = 1;

    for (final c in widget.cells) {
      variants.add(c.variantName);
      sizes.add(c.size);
      lookup['${c.variantName}::${c.size}'] = c;
      maxSold = math.max(maxSold, c.unitsSold);
    }

    final sortedVariants = variants.toList()..sort();
    final sortedSizes = sizes.toList()..sort(ItemVariant.compareSizes);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Size × Variant Matrix',
                  style: GoogleFonts.rubik(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              Text(
                'Sold (Stock)',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (_selectedCell != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${_selectedCell!.variantName} • Size ${_selectedCell!.size}: ${_selectedCell!.unitsSold} sold (₹${NumberFormat('#,##,##0', 'en_IN').format(_selectedCell!.revenue)}) • ${_selectedCell!.currentStock} left in stock',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Table(
              defaultColumnWidth: const FixedColumnWidth(64),
              columnWidths: const {0: FixedColumnWidth(96)},
              children: [
                TableRow(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox.shrink(),
                    ),
                    ...sortedSizes.map(
                      (s) => Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 4,
                        ),
                        child: Text(
                          s,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                ...sortedVariants.map((variant) {
                  return TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 6,
                        ),
                        child: Text(
                          variant,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...sortedSizes.map((sz) {
                        final cell = lookup['$variant::$sz'];
                        if (cell == null) {
                          return const Padding(
                            padding: EdgeInsets.all(4),
                            child: Center(
                              child: Text(
                                '–',
                                style: TextStyle(color: AppTheme.outline),
                              ),
                            ),
                          );
                        }
                        final intensity = (cell.unitsSold / maxSold).clamp(0.0, 1.0);
                        final bg = cell.unitsSold == 0
                            ? AppTheme.surfaceContainerLow
                            : AppTheme.salesValueColor.withValues(
                                alpha: 0.12 + (intensity * 0.68),
                              );
                        final textColor = intensity > 0.55
                            ? Colors.white
                            : AppTheme.primary;
                        final isSel = _selectedCell?.skuId == cell.skuId;

                        return Padding(
                          padding: const EdgeInsets.all(3),
                          child: InkWell(
                            onTap: () => setState(() => _selectedCell = cell),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 46),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(10),
                                border: isSel
                                    ? Border.all(
                                        color: AppTheme.secondary,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${cell.unitsSold}',
                                    style: GoogleFonts.manrope(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: textColor,
                                    ),
                                  ),
                                  Text(
                                    'stk ${cell.currentStock}',
                                    style: GoogleFonts.inter(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                      color: textColor.withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
