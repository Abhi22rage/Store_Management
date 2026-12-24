import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class KpiComparisonGrid extends StatelessWidget {
  final AnalyticsKpis kpis;
  final bool isPrivileged;
  final int periodDays;

  const KpiComparisonGrid({
    super.key,
    required this.kpis,
    required this.isPrivileged,
    required this.periodDays,
  });

  String _formatCurrency(double val) {
    final fmt = NumberFormat('#,##,##0.##', 'en_IN');
    return '₹${fmt.format(val)}';
  }

  String _deltaText(double pct, {String suffix = ''}) {
    final sign = pct > 0 ? '+' : '';
    final periodLabel = periodDays == 1
        ? 'vs prev day'
        : (periodDays == 7 ? 'vs prev 7d' : 'vs prev ${periodDays}d');
    return '$sign${pct.toStringAsFixed(1)}%$suffix $periodLabel';
  }

  @override
  Widget build(BuildContext context) {
    final cards = <_KpiItem>[
      _KpiItem(
        title: 'TOTAL REVENUE',
        value: _formatCurrency(kpis.totalRevenue),
        deltaText: _deltaText(kpis.revenueChangePct),
        isPositive: kpis.revenueChangePct >= 0,
        icon: Icons.payments_outlined,
        accentColor: AppTheme.salesValueColor,
      ),
      _KpiItem(
        title: 'UNITS SOLD',
        value: NumberFormat('#,##,##0', 'en_IN').format(kpis.unitsSold),
        deltaText: _deltaText(kpis.unitsChangePct),
        isPositive: kpis.unitsChangePct >= 0,
        icon: Icons.checkroom_outlined,
        accentColor: const Color(0xFF15803D),
      ),
      _KpiItem(
        title: 'ORDERS',
        value: NumberFormat('#,##,##0', 'en_IN').format(kpis.ordersCount),
        deltaText: _deltaText(kpis.ordersChangePct),
        isPositive: kpis.ordersChangePct >= 0,
        icon: Icons.receipt_long_outlined,
        accentColor: AppTheme.secondary,
      ),
      _KpiItem(
        title: 'AVG ORDER VALUE',
        value: _formatCurrency(kpis.avgOrderValue),
        deltaText: _deltaText(kpis.aovChangePct),
        isPositive: kpis.aovChangePct >= 0,
        icon: Icons.shopping_cart_checkout_outlined,
        accentColor: AppTheme.categoryBadgeText,
      ),
      _KpiItem(
        title: 'ITEMS PER BILL',
        value: kpis.itemsPerBill.toStringAsFixed(2),
        deltaText: _deltaText(kpis.ipbChangePct),
        isPositive: kpis.ipbChangePct >= 0,
        icon: Icons.layers_outlined,
        accentColor: const Color(0xFF0F766E),
      ),
      if (isPrivileged && kpis.grossProfit != null)
        _KpiItem(
          title: 'GROSS PROFIT & MARGIN',
          value: _formatCurrency(kpis.grossProfit!),
          subtitleBadge: '${(kpis.profitMargin ?? 0).toStringAsFixed(1)}% Margin',
          deltaText: _deltaText(kpis.profitChangePct ?? 0),
          isPositive: (kpis.profitChangePct ?? 0) >= 0,
          icon: Icons.trending_up_rounded,
          accentColor: const Color(0xFF059669),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 3 : 2;
        const spacing = 10.0;
        final rows = <Widget>[];

        for (int i = 0; i < cards.length; i += cols) {
          final rowChildren = <Widget>[];
          for (int j = 0; j < cols; j++) {
            final idx = i + j;
            if (j > 0) rowChildren.add(const SizedBox(width: spacing));
            if (idx < cards.length) {
              rowChildren.add(Expanded(child: _KpiCard(item: cards[idx])));
            } else {
              rowChildren.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (rows.isNotEmpty) rows.add(const SizedBox(height: spacing));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rowChildren,
              ),
            ),
          );
        }

        return Column(children: rows);
      },
    );
  }
}

class _KpiItem {
  final String title;
  final String value;
  final String? subtitleBadge;
  final String deltaText;
  final bool isPositive;
  final IconData icon;
  final Color accentColor;

  const _KpiItem({
    required this.title,
    required this.value,
    this.subtitleBadge,
    required this.deltaText,
    required this.isPositive,
    required this.icon,
    required this.accentColor,
  });
}

class _KpiCard extends StatelessWidget {
  final _KpiItem item;

  const _KpiCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final deltaColor =
        item.isPositive ? const Color(0xFF059669) : AppTheme.error;

    return Container(
      constraints: const BoxConstraints(minHeight: 118),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(item.icon, size: 22, color: item.accentColor),
          const SizedBox(height: 8),
          Text(
            item.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.primary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.value,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: item.accentColor,
              ),
              maxLines: 1,
            ),
          ),
          if (item.subtitleBadge != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF059669).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                item.subtitleBadge!,
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF059669),
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                item.isPositive
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                size: 13,
                color: deltaColor,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  item.deltaText,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: deltaColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
