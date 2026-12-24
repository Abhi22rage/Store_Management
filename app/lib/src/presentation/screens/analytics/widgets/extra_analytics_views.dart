import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/models/item_variant_model.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class ExtraAnalyticsViews extends StatefulWidget {
  final AnalyticsExtraViewsData data;
  final ValueChanged<String>? onItemTap;

  const ExtraAnalyticsViews({
    super.key,
    required this.data,
    this.onItemTap,
  });

  @override
  State<ExtraAnalyticsViews> createState() => _ExtraAnalyticsViewsState();
}

class _ExtraAnalyticsViewsState extends State<ExtraAnalyticsViews> {
  int _tabIndex = 0;
  int _deadStockDays = 30;

  static const _chartPalette = [
    AppTheme.salesValueColor,
    AppTheme.secondary,
    Color(0xFF059669),
    Color(0xFF0369A1),
    Color(0xFFB45309),
    Color(0xFF475569),
  ];

  @override
  Widget build(BuildContext context) {
    final tabs = [
      'Category Share',
      'Sell-Through',
      'Dead Stock',
      'Restock Alerts',
      'Size Curve',
      'Peak Times',
      'Discounts',
      'Branches',
      if (widget.data.isPrivileged && widget.data.staffSales != null)
        'Staff Sales',
    ];
    final safeIdx = _tabIndex >= tabs.length ? 0 : _tabIndex;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Deep Insights',
            style: GoogleFonts.rubik(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: List.generate(tabs.length, (i) {
                final isSel = safeIdx == i;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(tabs[i]),
                    selected: isSel,
                    onSelected: (_) => setState(() => _tabIndex = i),
                    selectedColor: AppTheme.primary,
                    backgroundColor: AppTheme.surfaceContainerLow,
                    labelStyle: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isSel ? Colors.white : AppTheme.primary,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    side: BorderSide.none,
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 18),
          _buildSelectedView(safeIdx),
        ],
      ),
    );
  }

  Widget _buildSelectedView(int idx) {
    switch (idx) {
      case 0:
        return _buildCategoryShare();
      case 1:
        return _buildSellThrough();
      case 2:
        return _buildSlowMovers();
      case 3:
        return _buildRestockAlerts();
      case 4:
        return _buildSizeCurve();
      case 5:
        return _buildPeakTimes();
      case 6:
        return _buildDiscounts();
      case 7:
        return _buildBranchComparison();
      case 8:
        return _buildStaffSales();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _emptyMsg(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryShare() {
    final items = widget.data.categoryShare;
    if (items.isEmpty) return _emptyMsg('No sales in this range');

    return Column(
      children: [
        SizedBox(
          height: 170,
          child: CustomPaint(
            size: const Size(170, 170),
            painter: _DonutChartPainter(
              shares: items.map((e) => e.sharePct).toList(),
              palette: _chartPalette,
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...items.asMap().entries.map((entry) {
          final color = _chartPalette[entry.key % _chartPalette.length];
          final c = entry.value;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    c.categoryName,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '₹${NumberFormat('#,##,##0', 'en_IN').format(c.revenue)} (${c.sharePct.toStringAsFixed(1)}%)',
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSellThrough() {
    final list = widget.data.sellThrough;
    if (list.isEmpty) return _emptyMsg('No sell-through data available');
    return Column(
      children: list.take(15).map((e) {
        return ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          onTap: widget.onItemTap != null && e.itemId.isNotEmpty
              ? () => widget.onItemTap!(e.itemId)
              : null,
          title: Text(
            e.itemName,
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${e.categoryName} • ${e.unitsSold} sold / ${e.currentStock} in stock',
                style: GoogleFonts.inter(fontSize: 11),
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: (e.sellThroughPct / 100).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: AppTheme.surfaceContainerLow,
                valueColor: const AlwaysStoppedAnimation(Color(0xFF059669)),
              ),
            ],
          ),
          trailing: Text(
            '${e.sellThroughPct.toStringAsFixed(1)}%',
            style: GoogleFonts.manrope(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF059669),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSlowMovers() {
    final list = _deadStockDays == 90
        ? widget.data.slowMovers90
        : (_deadStockDays == 60
            ? widget.data.slowMovers60
            : widget.data.slowMovers30);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [30, 60, 90].map((days) {
            final sel = _deadStockDays == days;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('No sale in ${days}d'),
                selected: sel,
                onSelected: (_) => setState(() => _deadStockDays = days),
                selectedColor: AppTheme.secondary,
                labelStyle: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: sel ? Colors.white : AppTheme.primary,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          _emptyMsg('No dead stock in the last $_deadStockDays days')
        else
          ...list.map(
            (e) => ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              onTap: widget.onItemTap != null && e.itemId.isNotEmpty
                  ? () => widget.onItemTap!(e.itemId)
                  : null,
              title: Text(
                e.itemName,
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${e.categoryName} • Last sold: ${e.lastSoldDate ?? 'Never'}',
                style: GoogleFonts.inter(fontSize: 11),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${e.currentStock} pcs',
                    style: GoogleFonts.manrope(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.error,
                    ),
                  ),
                  if (widget.data.isPrivileged && e.stockValue != null)
                    Text(
                      '₹${NumberFormat('#,##,##0', 'en_IN').format(e.stockValue)}',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRestockAlerts() {
    final list = widget.data.lowStockBestSellers;
    if (list.isEmpty) {
      return _emptyMsg('All top-selling SKUs are well stocked');
    }
    return Column(
      children: list
          .map(
            (e) => ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              onTap: widget.onItemTap != null && e.itemId.isNotEmpty
                  ? () => widget.onItemTap!(e.itemId)
                  : null,
              leading: const CircleAvatar(
                backgroundColor: AppTheme.errorContainer,
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: AppTheme.error,
                  size: 20,
                ),
              ),
              title: Text(
                '${e.itemName} (${e.variantName} • ${e.size})',
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${e.unitsSold} sold in period',
                style: GoogleFonts.inter(fontSize: 11),
              ),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${e.currentStock} left',
                  style: GoogleFonts.manrope(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.error,
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildSizeCurve() {
    final list = widget.data.sizeCurve;
    if (list.isEmpty) return _emptyMsg('No size data in this range');

    final grouped = <String, List<SizeCurveEntry>>{};
    for (final s in list) {
      grouped.putIfAbsent(s.categoryName, () => []).add(s);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: grouped.entries.map((entry) {
        final sorted = List<SizeCurveEntry>.from(entry.value)
          ..sort((a, b) => ItemVariant.compareSizes(a.size, b.size));
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.key,
                style: GoogleFonts.rubik(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: sorted
                    .map(
                      (s) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${s.size}: ${s.unitsSold} (${s.sharePct.toStringAsFixed(0)}%)',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPeakTimes() {
    final cells = widget.data.peakTimes;
    if (cells.isEmpty) return _emptyMsg('No sales in this range');

    final hours = cells.map((c) => c.hourIst).toSet().toList()..sort();
    final maxOrders = cells.fold<int>(1, (m, c) => math.max(m, c.ordersCount));
    final byKey = <String, PeakTimeCell>{
      for (final c in cells) '${c.weekdayNum}_${c.hourIst}': c,
    };
    const days = [
      (1, 'Mon'),
      (2, 'Tue'),
      (3, 'Wed'),
      (4, 'Thu'),
      (5, 'Fri'),
      (6, 'Sat'),
      (0, 'Sun'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Table(
        defaultColumnWidth: const FixedColumnWidth(44),
        columnWidths: const {0: FixedColumnWidth(48)},
        children: [
          TableRow(
            children: [
              const SizedBox.shrink(),
              ...hours.map(
                (h) => Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                    '${h.toString().padLeft(2, '0')}h',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
          ...days.map((d) {
            return TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    d.$2,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ...hours.map((h) {
                  final c = byKey['${d.$1}_$h'];
                  final count = c?.ordersCount ?? 0;
                  final intensity = (count / maxOrders).clamp(0.0, 1.0);
                  return Padding(
                    padding: const EdgeInsets.all(2),
                    child: Container(
                      height: 30,
                      decoration: BoxDecoration(
                        color: count == 0
                            ? AppTheme.surfaceContainerLow
                            : AppTheme.secondary.withValues(
                                alpha: 0.15 + (intensity * 0.75),
                              ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        count == 0 ? '' : '$count',
                        style: GoogleFonts.manrope(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: intensity > 0.55
                              ? Colors.white
                              : AppTheme.primary,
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
    );
  }

  Widget _buildDiscounts() {
    final d = widget.data.discountsAndReturns;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Discounts Given',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '₹${NumberFormat('#,##,##0.##', 'en_IN').format(d.totalDiscount)}',
                    style: GoogleFonts.manrope(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
              Text(
                '${d.avgDiscountPct.toStringAsFixed(1)}% of gross',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Customer sales returns tracking is scheduled for Phase 2.',
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontStyle: FontStyle.italic,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
        if (d.byCategory.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'By Category',
            style: GoogleFonts.rubik(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          ...d.byCategory.map(
            (c) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(c.label),
              trailing: Text(
                '₹${NumberFormat('#,##,##0', 'en_IN').format(c.discountAmount)} (${c.discountPct.toStringAsFixed(1)}%)',
                style: GoogleFonts.manrope(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBranchComparison() {
    final branches = widget.data.branchComparison;
    if (branches.isEmpty) return _emptyMsg('No branches found');

    return Column(
      children: branches.map((b) {
        return ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          title: Text(
            b.branchName,
            style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${b.ordersCount} orders • ${b.unitsSold} units',
            style: GoogleFonts.inter(fontSize: 11.5),
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${NumberFormat('#,##,##0', 'en_IN').format(b.revenue)}',
                style: GoogleFonts.manrope(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
              if (widget.data.isPrivileged && b.profit != null)
                Text(
                  'Profit: ₹${NumberFormat('#,##,##0', 'en_IN').format(b.profit)}',
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF059669),
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildStaffSales() {
    final staff = widget.data.staffSales;
    if (staff == null || staff.isEmpty) {
      return _emptyMsg('No staff sales recorded in this range');
    }

    return Column(
      children: staff.map((s) {
        return ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          leading: CircleAvatar(
            backgroundColor: AppTheme.surfaceContainer,
            child: Text(
              s.staffName.isNotEmpty ? s.staffName[0].toUpperCase() : 'S',
              style: GoogleFonts.manrope(
                fontWeight: FontWeight.w800,
                color: AppTheme.primary,
              ),
            ),
          ),
          title: Text(
            s.staffName,
            style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${s.ordersCount} bills • ${s.unitsSold} pcs • AOV ₹${s.avgOrderValue.toStringAsFixed(0)}',
            style: GoogleFonts.inter(fontSize: 11.5),
          ),
          trailing: Text(
            '₹${NumberFormat('#,##,##0', 'en_IN').format(s.revenue)}',
            style: GoogleFonts.manrope(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppTheme.salesValueColor,
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<double> shares;
  final List<Color> palette;

  const _DonutChartPainter({required this.shares, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final total = shares.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 14;
    final rect = Rect.fromCircle(center: center, radius: radius);

    double startAngle = -math.pi / 2;
    for (int i = 0; i < shares.length; i++) {
      final sweep = (shares[i] / total) * math.pi * 2;
      final paint = Paint()
        ..color = palette[i % palette.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.shares != shares;
  }
}
