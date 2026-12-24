import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/models/analytics_models.dart';
import 'package:smart_store/src/presentation/screens/dashboard/widgets/custom_range_picker.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class AnalyticsFilterBar extends StatelessWidget {
  final AnalyticsFilter filter;
  final bool isPrivileged;
  final List<Map<String, dynamic>> branches;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> staffMembers;
  final ValueChanged<AnalyticsFilter> onFilterChanged;

  const AnalyticsFilterBar({
    super.key,
    required this.filter,
    required this.isPrivileged,
    required this.branches,
    required this.categories,
    required this.staffMembers,
    required this.onFilterChanged,
  });

  static const List<String> _paymentModes = ['Cash', 'UPI', 'Card', 'Credit'];

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd MMM yyyy');
    final isSingleDay = _sameDay(filter.startDate, filter.endDate);
    final rangeLabel = isSingleDay
        ? '${df.format(filter.startDate)} (IST)'
        : '${df.format(filter.startDate)} – ${df.format(filter.endDate)} (IST)';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final hasExtraFilters = filter.paymentMethod != null;

    return Container(
      padding: const EdgeInsets.all(16),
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
              const Icon(
                Icons.calendar_today_rounded,
                size: 18,
                color: AppTheme.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  rangeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              if (hasExtraFilters) ...[
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () {
                    onFilterChanged(
                      filter.copyWith(
                        clearCategory: true,
                        clearPaymentMethod: true,
                        clearStaff: true,
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Reset',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              _buildPaymentJellyPill(context),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: _DatePillGlideTrack(
              selectedIndex: _selectedDateIndex(today),
              labels: const ['Today', '7D', '30D', 'This Month', 'Custom Date'],
              icons: const [null, null, null, null, Icons.date_range_rounded],
              onSelected: (index) {
                if (index == 0) {
                  _emitDaysBack(0);
                } else if (index == 1) {
                  _emitDaysBack(6);
                } else if (index == 2) {
                  _emitDaysBack(29);
                } else if (index == 3) {
                  _emitThisMonth();
                } else {
                  _pickCustomRange(context);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  int _selectedDateIndex(DateTime today) {
    if (_sameDay(filter.endDate, today)) {
      if (_sameDay(filter.startDate, today)) return 0;
      if (_sameDay(
        filter.startDate,
        DateTime(today.year, today.month, today.day - 6),
      )) {
        return 1;
      }
      if (_sameDay(
        filter.startDate,
        DateTime(today.year, today.month, today.day - 29),
      )) {
        return 2;
      }
      if (_sameDay(filter.startDate, DateTime(today.year, today.month, 1))) {
        return 3;
      }
    }
    return 4;
  }

  void _emitDaysBack(int daysBack) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetStart = DateTime(today.year, today.month, today.day - daysBack);
    onFilterChanged(filter.copyWith(startDate: targetStart, endDate: today));
  }

  void _emitThisMonth() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(now.year, now.month, 1);
    onFilterChanged(filter.copyWith(startDate: monthStart, endDate: today));
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _buildPaymentJellyPill(BuildContext context) {
    final label = filter.paymentMethod ?? 'All Payments';

    return DecoratedBox(
      decoration: _jellyOrangeDecoration(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _pickOption(
            context: context,
            title: 'Select Payment Mode',
            allLabel: 'All Payment Modes',
            options: _paymentModes.map((m) => {'id': m, 'name': m}).toList(),
            selectedId: filter.paymentMethod,
            onSelected: (id, _) {
              onFilterChanged(
                id == null
                    ? filter.copyWith(clearPaymentMethod: true)
                    : filter.copyWith(paymentMethod: id),
              );
            },
          ),
          borderRadius: BorderRadius.circular(24),
          splashColor: Colors.white.withValues(alpha: 0.2),
          child: Stack(
            children: [
              Positioned(
                top: 3,
                left: 10,
                right: 10,
                height: 8,
                child: DecoratedBox(decoration: _jellySheenDecoration()),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.payments_outlined,
                      size: 16,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 17,
                      color: Colors.white,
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

  Future<void> _pickCustomRange(BuildContext context) async {
    final range = await showDialog<DateTimeRange>(
      context: context,
      builder: (_) => CustomRangePicker(
        initialStart: filter.startDate,
        initialEnd: filter.endDate,
      ),
    );
    if (range != null) {
      onFilterChanged(
        filter.copyWith(
          startDate: DateTime(
            range.start.year,
            range.start.month,
            range.start.day,
          ),
          endDate: DateTime(range.end.year, range.end.month, range.end.day),
        ),
      );
    }
  }

  Future<void> _pickOption({
    required BuildContext context,
    required String title,
    required String allLabel,
    required List<Map<String, dynamic>> options,
    required String? selectedId,
    required void Function(String? id, String? name) onSelected,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                title,
                style: GoogleFonts.rubik(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    minTileHeight: 48,
                    title: Text(
                      allLabel,
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                    ),
                    trailing: selectedId == null
                        ? const Icon(
                            Icons.check_circle,
                            color: AppTheme.secondary,
                          )
                        : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      onSelected(null, null);
                    },
                  ),
                  ...options.map((opt) {
                    final id = opt['id']?.toString() ?? '';
                    final name = opt['name']?.toString() ?? '';
                    final isSel = id == selectedId;
                    return ListTile(
                      minTileHeight: 48,
                      title: Text(
                        name,
                        style: GoogleFonts.inter(fontWeight: FontWeight.w500),
                      ),
                      trailing: isSel
                          ? const Icon(
                              Icons.check_circle,
                              color: AppTheme.secondary,
                            )
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        onSelected(id, name);
                      },
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DatePillGlideTrack extends StatefulWidget {
  final int selectedIndex;
  final List<String> labels;
  final List<IconData?> icons;
  final ValueChanged<int> onSelected;

  const _DatePillGlideTrack({
    required this.selectedIndex,
    required this.labels,
    required this.icons,
    required this.onSelected,
  });

  @override
  State<_DatePillGlideTrack> createState() => _DatePillGlideTrackState();
}

class _DatePillGlideTrackState extends State<_DatePillGlideTrack>
    with SingleTickerProviderStateMixin {
  final GlobalKey _trackKey = GlobalKey();
  late final List<GlobalKey> _tabKeys;
  late final AnimationController _controller;

  double? _fromLeft;
  double? _fromRight;
  double? _toLeft;
  double? _toRight;
  double _currentLeft = 0;
  double _currentRight = 0;
  bool _hasMeasured = false;
  bool _movingRight = true;

  @override
  void initState() {
    super.initState();
    _tabKeys = List.generate(widget.labels.length, (_) => GlobalKey());
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _scheduleMeasure(animate: false);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _DatePillGlideTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _scheduleMeasure(animate: true);
    }
  }

  void _scheduleMeasure({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final trackCtx = _trackKey.currentContext;
      final tabCtx = _tabKeys[widget.selectedIndex].currentContext;
      if (trackCtx == null || tabCtx == null) return;
      final trackBox = trackCtx.findRenderObject() as RenderBox?;
      final tabBox = tabCtx.findRenderObject() as RenderBox?;
      if (trackBox == null ||
          tabBox == null ||
          !trackBox.hasSize ||
          !tabBox.hasSize) {
        return;
      }
      final targetLeft = tabBox
          .localToGlobal(Offset.zero, ancestor: trackBox)
          .dx;
      final targetRight = targetLeft + tabBox.size.width;

      if (!_hasMeasured || !animate) {
        setState(() {
          _fromLeft = targetLeft;
          _fromRight = targetRight;
          _toLeft = targetLeft;
          _toRight = targetRight;
          _currentLeft = targetLeft;
          _currentRight = targetRight;
          _hasMeasured = true;
        });
        _controller.value = 1.0;
        return;
      }

      if (_toLeft == targetLeft && _toRight == targetRight) return;

      _fromLeft = _currentLeft;
      _fromRight = _currentRight;
      _toLeft = targetLeft;
      _toRight = targetRight;
      _movingRight = targetLeft >= _currentLeft;
      _controller.forward(from: 0.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Stack(
        key: _trackKey,
        children: [
          if (_hasMeasured)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final t = _controller.value;
                final leadT = const Interval(
                  0.0,
                  0.68,
                  curve: Curves.easeOutBack,
                ).transform(t);
                final trailT = const Interval(
                  0.16,
                  1.0,
                  curve: Curves.elasticOut,
                ).transform(t);

                final leftProgress = _movingRight ? trailT : leadT;
                final rightProgress = _movingRight ? leadT : trailT;

                final fL = _fromLeft ?? _currentLeft;
                final fR = _fromRight ?? _currentRight;
                final tL = _toLeft ?? _currentLeft;
                final tR = _toRight ?? _currentRight;

                final left = fL + (tL - fL) * leftProgress;
                final right = fR + (tR - fR) * rightProgress;
                final width = math.max(8.0, right - left);

                _currentLeft = left;
                _currentRight = left + width;

                // Jelly squash & rebound along the vertical axis mid-glide
                final squash = _controller.isAnimating
                    ? math.sin(t * math.pi) * math.exp(-t * 1.4)
                    : 0.0;
                final wobble = _controller.isAnimating
                    ? 0.045 * math.sin(t * math.pi * 3.0) * (1.0 - t)
                    : 0.0;
                final scaleY = (1.0 - 0.16 * squash + wobble).clamp(0.80, 1.12);

                return Positioned(
                  left: left,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: Transform.scale(scaleY: scaleY, child: child),
                );
              },
              child: DecoratedBox(
                decoration: _jellyOrangeDecoration(),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.fromLTRB(10, 3, 10, 0),
                    decoration: _jellySheenDecoration(),
                  ),
                ),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(widget.labels.length, (i) {
              final isSelected = i == widget.selectedIndex;
              final icon = widget.icons[i];

              return Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  key: _tabKeys[i],
                  onTap: () => widget.onSelected(i),
                  borderRadius: BorderRadius.circular(24),
                  splashColor: AppTheme.secondary.withValues(alpha: 0.14),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: (!_hasMeasured && isSelected)
                        ? _jellyOrangeDecoration()
                        : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(
                            icon,
                            size: 16,
                            color: isSelected
                                ? Colors.white
                                : AppTheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                        ],
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? Colors.white
                                : AppTheme.onSurfaceVariant,
                          ),
                          child: Text(widget.labels[i]),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _jellyOrangeDecoration() {
  return BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFBBF24), AppTheme.accent, AppTheme.secondary],
      stops: [0.0, 0.35, 1.0],
    ),
    borderRadius: BorderRadius.circular(24),
    boxShadow: [
      BoxShadow(
        color: AppTheme.secondary.withValues(alpha: 0.34),
        blurRadius: 10,
        offset: const Offset(0, 3),
      ),
    ],
  );
}

BoxDecoration _jellySheenDecoration() {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(12),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white.withValues(alpha: 0.36),
        Colors.white.withValues(alpha: 0.0),
      ],
    ),
  );
}
