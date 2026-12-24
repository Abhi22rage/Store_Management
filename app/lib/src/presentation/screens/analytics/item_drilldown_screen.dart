import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_bloc.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_state.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/sales_trend_line_chart.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/size_variant_heatmap.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class ItemDrilldownScreen extends StatefulWidget {
  final String itemId;

  const ItemDrilldownScreen({super.key, required this.itemId});

  @override
  State<ItemDrilldownScreen> createState() => _ItemDrilldownScreenState();
}

class _ItemDrilldownScreenState extends State<ItemDrilldownScreen> {
  final DataRepository _repo = DataRepository();
  bool _loading = true;
  String? _error;
  ItemDrilldownData? _data;
  late AnalyticsFilter _filter;

  @override
  void initState() {
    super.initState();
    final blocState = context.read<AnalyticsBloc>().state;
    _filter = blocState is AnalyticsLoaded
        ? blocState.filter
        : AnalyticsFilter.last30Days();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _repo.getItemAnalyticsDrilldown(widget.itemId, _filter);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load item analytics: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = _data?.item;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        title: Text(
          header?.itemName ?? 'Item Analytics',
          style: GoogleFonts.rubik(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, style: const TextStyle(color: AppTheme.error)),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadData,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : header == null
                  ? const Center(child: Text('Item not found'))
                  : RefreshIndicator(
                      onRefresh: _loadData,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _buildItemHeaderCard(header, _data!.isPrivileged),
                          const SizedBox(height: 16),
                          SalesTrendLineChart(
                            trend: _data!.trend,
                            granularity: AnalyticsGranularity.day,
                            title: 'Item Sales Trend',
                          ),
                          // Skip variant breakdown completely for items without variants
                          if (header.hasVariants && _data!.variants.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildVariantBreakdown(_data!.variants),
                          ],
                          // Hide heatmap if item has only 1 single SKU (no "N/A" clutter)
                          if (header.showHeatmap && _data!.heatmap.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            SizeVariantHeatmap(cells: _data!.heatmap),
                          ],
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
    );
  }

  Widget _buildItemHeaderCard(ItemDrilldownHeader h, bool isPrivileged) {
    final fmt = NumberFormat('#,##,##0', 'en_IN');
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.categoryBadgeBackground,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.categoryBadgeBorder),
                ),
                child: Text(
                  h.categoryName,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.categoryBadgeText,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${h.currentStock} in stock',
                style: GoogleFonts.manrope(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: h.currentStock > 0 ? AppTheme.primary : AppTheme.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _statCol('Units Sold', '${h.unitsSold} pcs'),
              _statCol('Revenue', '₹${fmt.format(h.revenue)}'),
              if (isPrivileged && h.profit != null)
                _statCol(
                  'Profit',
                  '₹${fmt.format(h.profit)}',
                  color: const Color(0xFF059669),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCol(String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: GoogleFonts.manrope(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: color ?? AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVariantBreakdown(List<VariantBreakdownEntry> variants) {
    final maxUnits = variants
        .map((v) => v.unitsSold)
        .fold<int>(1, (m, v) => v > m ? v : m)
        .clamp(1, 1 << 30);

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
          Text(
            'Variant Breakdown',
            style: GoogleFonts.rubik(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          ...variants.map((v) {
            final frac = (v.unitsSold / maxUnits).clamp(0.03, 1.0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        v.variantName,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                      Text(
                        '${v.unitsSold} sold • ₹${NumberFormat('#,##,##0', 'en_IN').format(v.revenue)} • ${v.currentStock} left',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: frac,
                      minHeight: 7,
                      backgroundColor: AppTheme.surfaceContainerLow,
                      valueColor: const AlwaysStoppedAnimation(AppTheme.secondary),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
