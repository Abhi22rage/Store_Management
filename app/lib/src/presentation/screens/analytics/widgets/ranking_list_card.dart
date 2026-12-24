import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class RankingListCard extends StatefulWidget {
  final AnalyticsRankingsData rankings;
  final AnalyticsRankingLevel level;
  final AnalyticsRankingSort sortBy;
  final ValueChanged<AnalyticsRankingLevel> onLevelChanged;
  final ValueChanged<AnalyticsRankingSort> onSortChanged;
  final ValueChanged<RankingEntry>? onEntryTap;
  final ValueChanged<NotSoldItem>? onNotSoldTap;
  final String title;
  final bool isLoading;

  const RankingListCard({
    super.key,
    required this.rankings,
    required this.level,
    required this.sortBy,
    required this.onLevelChanged,
    required this.onSortChanged,
    this.onEntryTap,
    this.onNotSoldTap,
    this.title = 'Top Selling',
    this.isLoading = false,
  });

  @override
  State<RankingListCard> createState() => _RankingListCardState();
}

class _RankingListCardState extends State<RankingListCard> {
  bool _showAllRankings = false;
  bool _showNotSold = false;

  @override
  Widget build(BuildContext context) {
    final entries = widget.rankings.rankings;
    final visibleEntries =
        _showAllRankings ? entries : entries.take(8).toList();
    final maxValue = entries.isEmpty
        ? 1.0
        : entries
            .map(_metricValue)
            .fold<double>(0, (m, v) => v > m ? v : m)
            .clamp(1.0, double.infinity);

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
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: GoogleFonts.rubik(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              _buildSortToggle(),
            ],
          ),
          const SizedBox(height: 12),
          _buildLevelSwitch(),
          const SizedBox(height: 10),
          if (widget.isLoading)
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: const LinearProgressIndicator(minHeight: 2),
            )
          else
            const SizedBox(height: 2),
          const SizedBox(height: 6),
          AnimatedOpacity(
            opacity: widget.isLoading ? 0.55 : 1.0,
            duration: const Duration(milliseconds: 180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No sales in this range',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else ...[
                  ...visibleEntries.map(
                    (entry) => _buildRankingRow(entry, maxValue),
                  ),
                  if (entries.length > 8)
                    Center(
                      child: TextButton.icon(
                        onPressed: () => setState(
                          () => _showAllRankings = !_showAllRankings,
                        ),
                        icon: Icon(
                          _showAllRankings
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                        ),
                        label: Text(
                          _showAllRankings
                              ? 'Show top 8'
                              : 'Show all ${entries.length}',
                        ),
                      ),
                    ),
                ],
                if (widget.rankings.notSold.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Divider(color: AppTheme.outlineVariant),
                  _buildNotSoldSection(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _metricValue(RankingEntry e) {
    switch (widget.sortBy) {
      case AnalyticsRankingSort.revenue:
        return e.revenue;
      case AnalyticsRankingSort.profit:
        return (e.profit ?? 0).clamp(0, double.infinity);
      case AnalyticsRankingSort.units:
        return e.unitsSold.toDouble();
    }
  }

  String _formattedMetric(RankingEntry e) {
    switch (widget.sortBy) {
      case AnalyticsRankingSort.revenue:
        return '₹${NumberFormat('#,##,##0', 'en_IN').format(e.revenue)}';
      case AnalyticsRankingSort.profit:
        return '₹${NumberFormat('#,##,##0', 'en_IN').format(e.profit ?? 0)}';
      case AnalyticsRankingSort.units:
        return '${e.unitsSold} pcs';
    }
  }

  Widget _buildLevelSwitch() {
    final levels = [
      (AnalyticsRankingLevel.category, 'Category'),
      (AnalyticsRankingLevel.item, 'Item'),
      (AnalyticsRankingLevel.variant, 'Variant'),
      (AnalyticsRankingLevel.size, 'Size'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: levels.map((pair) {
          final isSelected = widget.level == pair.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(pair.$2),
              selected: isSelected,
              onSelected: (_) => widget.onLevelChanged(pair.$1),
              selectedColor: AppTheme.primary,
              backgroundColor: AppTheme.surfaceContainerLow,
              labelStyle: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : AppTheme.primary,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              side: BorderSide.none,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSortToggle() {
    final sorts = [
      (AnalyticsRankingSort.units, 'Units'),
      (AnalyticsRankingSort.revenue, 'Revenue'),
      if (widget.rankings.isPrivileged)
        (AnalyticsRankingSort.profit, 'Profit'),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: sorts.map((pair) {
          final isSel = widget.sortBy == pair.$1;
          return GestureDetector(
            onTap: () => widget.onSortChanged(pair.$1),
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSel ? AppTheme.secondary : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Text(
                pair.$2,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isSel ? Colors.white : AppTheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRankingRow(RankingEntry entry, double maxValue) {
    final fraction = (_metricValue(entry) / maxValue).clamp(0.03, 1.0);
    final canDrill = widget.onEntryTap != null &&
        entry.id != null &&
        entry.id!.isNotEmpty &&
        (widget.level == AnalyticsRankingLevel.category ||
            widget.level == AnalyticsRankingLevel.item ||
            widget.level == AnalyticsRankingLevel.variant);

    const medalColors = [
      Color(0xFFD97706),
      Color(0xFF64748B),
      Color(0xFFB45309),
    ];
    final rankColor =
        entry.rank <= 3 ? medalColors[entry.rank - 1] : AppTheme.outline;

    return InkWell(
      onTap: canDrill ? () => widget.onEntryTap!(entry) : null,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: rankColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '#${entry.rank}',
                    style: GoogleFonts.manrope(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: rankColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.name,
                        style: GoogleFonts.rubik(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (entry.subtitle.isNotEmpty)
                        Text(
                          entry.subtitle,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppTheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _formattedMetric(entry),
                      style: GoogleFonts.manrope(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                    Text(
                      '${entry.sharePct.toStringAsFixed(1)}% share',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (canDrill) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.outline,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: AppTheme.surfaceContainerLow,
                valueColor: AlwaysStoppedAnimation<Color>(
                  entry.rank == 1 ? AppTheme.secondary : AppTheme.salesValueColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotSoldSection() {
    final notSold = widget.rankings.notSold;
    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _showNotSold = !_showNotSold),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              children: [
                const Icon(
                  Icons.inventory_2_outlined,
                  size: 18,
                  color: AppTheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Not sold in this period (${notSold.length})',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                Icon(
                  _showNotSold
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: AppTheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (_showNotSold)
          ...notSold.take(20).map(
                (item) => ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  minTileHeight: 44,
                  onTap: widget.onNotSoldTap != null
                      ? () => widget.onNotSoldTap!(item)
                      : null,
                  title: Text(
                    item.itemName,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    item.categoryName,
                    style: GoogleFonts.inter(fontSize: 11),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${item.currentStock} in stock',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                      if (widget.rankings.isPrivileged &&
                          item.stockValue != null)
                        Text(
                          '₹${NumberFormat('#,##,##0', 'en_IN').format(item.stockValue)}',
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
}
