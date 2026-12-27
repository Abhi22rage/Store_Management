import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/presentation/screens/dashboard/widgets/custom_range_picker.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class SalesTrendLineChart extends StatefulWidget {
  final List<AnalyticsTrendPoint> trend;
  final AnalyticsGranularity granularity;
  final ValueChanged<AnalyticsGranularity>? onGranularityChanged;
  final DateTimeRange? customRange;
  final ValueChanged<DateTimeRange?>? onCustomRangeChanged;
  final String title;
  final String? subtitle;
  final bool isLoading;

  const SalesTrendLineChart({
    super.key,
    required this.trend,
    required this.granularity,
    this.onGranularityChanged,
    this.customRange,
    this.onCustomRangeChanged,
    this.title = 'Sales Trend',
    this.subtitle,
    this.isLoading = false,
  });

  static String independentWindowLabel(
    AnalyticsGranularity granularity, {
    DateTimeRange? customRange,
    DateTime? referenceDate,
  }) {
    if (customRange != null) {
      final df = DateFormat('dd MMM yyyy');
      final sameDay = customRange.start.year == customRange.end.year &&
          customRange.start.month == customRange.end.month &&
          customRange.start.day == customRange.end.day;
      return sameDay
          ? df.format(customRange.start)
          : '${df.format(customRange.start)} – ${df.format(customRange.end)}';
    }
    switch (granularity) {
      case AnalyticsGranularity.day:
        return 'Last 30 days';
      case AnalyticsGranularity.week:
        return 'Last 12 weeks';
      case AnalyticsGranularity.month:
        final year = (referenceDate ?? DateTime.now()).year;
        return 'Jan – Dec $year';
    }
  }

  static const List<double> _yAxisSteps = [
    1000,
    2000,
    5000,
    10000,
    20000,
    25000,
    50000,
    100000,
    200000,
    500000,
    1000000,
  ];

  /// Computes a clean Y-axis `(yMax, step)` using gaps of 1,000 up to ₹6,000
  /// and scaling to clean round multiples of 1,000 beyond that so labels stay
  /// readable.
  static ({double yMax, double step}) computeYAxis(double maxRevenue) {
    if (maxRevenue <= 0) {
      return (yMax: 1000.0, step: 1000.0);
    }
    for (final step in _yAxisSteps) {
      final intervals = (maxRevenue / step).ceil();
      if (intervals <= 6) {
        return (yMax: intervals * step, step: step);
      }
    }
    final step = _yAxisSteps.last;
    final intervals = (maxRevenue / step).ceil();
    return (yMax: intervals * step, step: step);
  }

  static String formatAxisLabel(double v) {
    if (v <= 0) return '0';
    if (v >= 100000) {
      final lakhs = v / 100000;
      return '${lakhs.toStringAsFixed(lakhs % 1 == 0 ? 0 : 1)}L';
    }
    if (v >= 1000) {
      final k = v / 1000;
      return '${k.toStringAsFixed(k % 1 == 0 ? 0 : 1)}k';
    }
    return v.toInt().toString();
  }

  @override
  State<SalesTrendLineChart> createState() => _SalesTrendLineChartState();
}

class _SalesTrendLineChartState extends State<SalesTrendLineChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant SalesTrendLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trend != widget.trend ||
        oldWidget.granularity != widget.granularity) {
      _selectedIndex = null;
    }
  }

  String _formatPointDate(AnalyticsTrendPoint point) {
    final parsed = DateTime.tryParse(point.bucketDate);
    if (parsed != null) {
      switch (widget.granularity) {
        case AnalyticsGranularity.day:
          return DateFormat('dd MMM yyyy').format(parsed);
        case AnalyticsGranularity.week:
          return 'Week of ${DateFormat('dd MMM yyyy').format(parsed)}';
        case AnalyticsGranularity.month:
          return DateFormat('MMM yyyy').format(parsed);
      }
    }
    return point.label;
  }

  @override
  Widget build(BuildContext context) {
    final hasAnySales = widget.trend.any((p) => p.revenue > 0 || p.units > 0);
    final selectedPoint =
        (_selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < widget.trend.length)
        ? widget.trend[_selectedIndex!]
        : null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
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
                      widget.title,
                      style: GoogleFonts.rubik(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                    if (selectedPoint != null)
                      Text(
                        '${_formatPointDate(selectedPoint)}: ₹${NumberFormat('#,##,##0.##', 'en_IN').format(selectedPoint.revenue)} • ${selectedPoint.units} units',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.salesValueColor,
                        ),
                      )
                    else if (widget.onCustomRangeChanged == null &&
                        widget.subtitle != null)
                      Text(
                        widget.subtitle!,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.onGranularityChanged != null)
                _buildGranularityToggle(),
            ],
          ),
          if (widget.onCustomRangeChanged != null) ...[
            const SizedBox(height: 10),
            _buildTrendRangeRow(context),
          ],
          const SizedBox(height: 12),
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
            child: (widget.trend.isEmpty || !hasAnySales)
                ? _buildEmptyState()
                : _buildChartBody(),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTrendRange(BuildContext context) async {
    final fallback = AnalyticsFilter.forTrendGranularity(widget.granularity);
    final picked = await showDialog<DateTimeRange>(
      context: context,
      builder: (_) => CustomRangePicker(
        initialStart: widget.customRange?.start ?? fallback.startDate,
        initialEnd: widget.customRange?.end ?? fallback.endDate,
      ),
    );
    if (picked != null) {
      widget.onCustomRangeChanged?.call(picked);
    }
  }

  Widget _buildTrendRangeRow(BuildContext context) {
    final isCustom = widget.customRange != null;
    final rangeLabel = SalesTrendLineChart.independentWindowLabel(
      widget.granularity,
      customRange: widget.customRange,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Material(
          color: isCustom
              ? AppTheme.primary
              : AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => _pickTrendRange(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.date_range_rounded,
                    size: 14,
                    color: isCustom ? Colors.white : AppTheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    rangeLabel,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isCustom ? Colors.white : AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (isCustom)
          Material(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => widget.onCustomRangeChanged?.call(null),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 34),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppTheme.error,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Reset',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildGranularityToggle() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _toggleBtn('Day', AnalyticsGranularity.day),
          _toggleBtn('Week', AnalyticsGranularity.week),
          _toggleBtn('Month', AnalyticsGranularity.month),
        ],
      ),
    );
  }

  Widget _toggleBtn(String label, AnalyticsGranularity g) {
    final isSelected = widget.granularity == g;
    return GestureDetector(
      onTap: () => widget.onGranularityChanged?.call(g),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : AppTheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.show_chart_rounded,
              size: 44,
              color: AppTheme.outline.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 10),
            Text(
              'No sales in this range',
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartBody() {
    final points = widget.trend;
    final maxRev = points.fold<double>(0, (m, p) => math.max(m, p.revenue));
    final axis = SalesTrendLineChart.computeYAxis(maxRev);
    final yMax = axis.yMax;
    final yStep = axis.step;
    final intervals = (yMax / yStep).round().clamp(1, 100);
    final ticks = List<double>.generate(
      intervals + 1,
      (i) => (intervals - i) * yStep,
    );

    return Column(
      children: [
        SizedBox(
          height: 190,
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: ticks
                      .map(
                        (v) => Text(
                          SalesTrendLineChart.formatAxisLabel(v),
                          style: _axisStyle,
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _selectAtOffset(
                        d.localPosition.dx,
                        constraints.maxWidth,
                      ),
                      onHorizontalDragUpdate: (d) => _selectAtOffset(
                        d.localPosition.dx,
                        constraints.maxWidth,
                      ),
                      child: CustomPaint(
                        size: Size(constraints.maxWidth, 190),
                        painter: _TrendLinePainter(
                          points: points,
                          yMax: yMax,
                          yIntervals: intervals,
                          selectedIndex: _selectedIndex,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 52),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: _buildXAxisLabels(points),
          ),
        ),
      ],
    );
  }

  void _selectAtOffset(double dx, double width) {
    if (widget.trend.isEmpty || width <= 0) return;
    if (widget.trend.length == 1) {
      setState(() => _selectedIndex = 0);
      return;
    }
    const padX = 8.0;
    final usableWidth = math.max(1.0, width - (padX * 2));
    final ratio = ((dx - padX) / usableWidth).clamp(0.0, 1.0);
    final idx = (ratio * (widget.trend.length - 1)).round();
    setState(() => _selectedIndex = idx);
  }

  List<Widget> _buildXAxisLabels(List<AnalyticsTrendPoint> points) {
    if (widget.granularity == AnalyticsGranularity.month &&
        points.length <= 12) {
      return points
          .map(
            (p) => Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Text(
                      p.label.split(' ').first,
                      style: _axisStyle.copyWith(fontSize: 9.5),
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
            ),
          )
          .toList();
    }
    if (points.length == 1) {
      return [
        Expanded(
          child: Center(
            child: Text(
              points.first.label,
              style: _axisStyle,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ];
    }
    if (points.length <= 5) {
      return points
          .map(
            (p) => Text(
              p.label,
              style: _axisStyle,
              overflow: TextOverflow.ellipsis,
            ),
          )
          .toList();
    }
    final indices = <int>{
      0,
      (points.length / 3).round(),
      ((points.length * 2) / 3).round(),
      points.length - 1,
    }.toList()..sort();
    return indices
        .map((i) => Text(points[i].label, style: _axisStyle))
        .toList();
  }

  TextStyle get _axisStyle => GoogleFonts.inter(
    fontSize: 10,
    fontWeight: FontWeight.w700,
    color: AppTheme.outline,
  );
}

class _TrendLinePainter extends CustomPainter {
  final List<AnalyticsTrendPoint> points;
  final double yMax;
  final int yIntervals;
  final int? selectedIndex;

  const _TrendLinePainter({
    required this.points,
    required this.yMax,
    required this.yIntervals,
    this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppTheme.outlineVariant.withValues(alpha: 0.65)
      ..strokeWidth = 1;

    final safeIntervals = math.max(1, yIntervals);
    for (int i = 0; i <= safeIntervals; i++) {
      final y = size.height * (i / safeIntervals);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (points.isEmpty) return;

    const padX = 8.0;
    final usableW = math.max(1.0, size.width - (padX * 2));
    final coords = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? size.width / 2
          : padX + (i / (points.length - 1)) * usableW;
      final normY = (points[i].revenue / yMax).clamp(0.0, 1.0);
      final y = size.height - (normY * (size.height - 12)) - 6;
      coords.add(Offset(x, y));
    }

    if (coords.length >= 2) {
      final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
      for (int i = 1; i < coords.length; i++) {
        linePath.lineTo(coords[i].dx, coords[i].dy);
      }

      final areaPath = Path.from(linePath)
        ..lineTo(coords.last.dx, size.height)
        ..lineTo(coords.first.dx, size.height)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppTheme.salesValueColor.withValues(alpha: 0.22),
            AppTheme.salesValueColor.withValues(alpha: 0.01),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawPath(areaPath, areaPaint);

      final strokePaint = Paint()
        ..color = AppTheme.salesValueColor
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, strokePaint);
    }

    final dotPaint = Paint()..color = AppTheme.salesValueColor;
    final innerDot = Paint()..color = Colors.white;
    final showAllDots = coords.length <= 16;

    for (int i = 0; i < coords.length; i++) {
      final isSel = selectedIndex == i;
      if (!showAllDots && !isSel) continue;
      if (isSel) {
        final guidePaint = Paint()
          ..color = AppTheme.secondary.withValues(alpha: 0.45)
          ..strokeWidth = 1.2;
        canvas.drawLine(
          Offset(coords[i].dx, 0),
          Offset(coords[i].dx, size.height),
          guidePaint,
        );
      }
      canvas.drawCircle(coords[i], isSel ? 6 : 3.5, dotPaint);
      canvas.drawCircle(coords[i], isSel ? 2.5 : 1.5, innerDot);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendLinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.yMax != yMax ||
        oldDelegate.yIntervals != yIntervals ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}
