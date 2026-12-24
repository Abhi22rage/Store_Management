import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class CustomRangePicker extends StatefulWidget {
  final DateTime initialStart;
  final DateTime initialEnd;
  final bool allowSingleDate;

  const CustomRangePicker({
    super.key,
    required this.initialStart,
    required this.initialEnd,
    this.allowSingleDate = true,
  });

  @override
  State<CustomRangePicker> createState() => _CustomRangePickerState();
}

class _CustomRangePickerState extends State<CustomRangePicker> {
  late DateTime _start;
  late DateTime _end;
  late bool _isSingleDate;

  late final List<int> years;
  final List<String> months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'
  ];

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _start = _dateOnly(widget.initialStart);
    _end = _dateOnly(widget.initialEnd);
    _isSingleDate = widget.allowSingleDate && _sameDay(_start, _end);
    final nowYear = DateTime.now().year;
    final yearSet = <int>{
      for (int i = 0; i < 11; i++) nowYear - 10 + i,
      _start.year,
      _end.year,
    };
    years = yearSet.toList()..sort();
  }

  int _daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  String _formatSummary() {
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
    if (_isSingleDate) return fmt(_start);
    final days = _end.difference(_start).inDays + 1;
    if (days <= 0) return 'Invalid range: start must be before end';
    return '${fmt(_start)}  →  ${fmt(_end)}  ($days ${days == 1 ? 'day' : 'days'})';
  }

  @override
  Widget build(BuildContext context) {
    final bool isInvalidRange = !_isSingleDate && _start.isAfter(_end);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.10),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    bottom: BorderSide(color: AppTheme.outlineVariant),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Icon(
                        _isSingleDate
                            ? Icons.event_rounded
                            : Icons.date_range_rounded,
                        size: 19,
                        color: AppTheme.categoryBadgeText,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isSingleDate ? 'Select Date' : 'Custom Range',
                            style: GoogleFonts.outfit(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            _isSingleDate
                                ? 'Pick a single day to filter.'
                                : 'Select start and end dates to filter.',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppTheme.onSurfaceVariant,
                        size: 20,
                      ),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Body
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.allowSingleDate) ...[
                      _buildModeSwitch(),
                      const SizedBox(height: 18),
                    ],
                    _buildDatePickerSection(
                      _isSingleDate ? 'SELECT DATE' : 'START DATE',
                      _start,
                      (newDate) {
                        setState(() {
                          _start = newDate;
                          if (_isSingleDate) {
                            _end = newDate;
                          }
                        });
                      },
                    ),
                    if (!_isSingleDate) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Divider(
                          color: AppTheme.outlineVariant,
                          height: 1,
                        ),
                      ),
                      _buildDatePickerSection('END DATE', _end, (newDate) {
                        setState(() => _end = newDate);
                      }),
                    ],
                    const SizedBox(height: 16),
                    // Live selected range summary pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isInvalidRange
                            ? const Color(0xFFFFF5F5)
                            : AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isInvalidRange
                              ? const Color(0xFFFEE2E2)
                              : AppTheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isInvalidRange
                                ? Icons.error_outline_rounded
                                : Icons.calendar_today_outlined,
                            size: 14,
                            color: isInvalidRange
                                ? AppTheme.error
                                : AppTheme.categoryBadgeText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _formatSummary(),
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isInvalidRange
                                    ? AppTheme.error
                                    : AppTheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.onSurfaceVariant,
                              side: const BorderSide(
                                color: AppTheme.outlineVariant,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              'CANCEL',
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              final startOut = _dateOnly(_start);
                              final endOut = _isSingleDate
                                  ? startOut
                                  : _dateOnly(_end);
                              if (startOut.isAfter(endOut)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Start date must be before end date.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              Navigator.pop(
                                context,
                                DateTimeRange(start: startOut, end: endOut),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              elevation: 0,
                            ),
                            child: Text(
                              'APPLY',
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildModeSwitch() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Row(
        children: [
          _modeButton('Single Date', true),
          _modeButton('Date Range', false),
        ],
      ),
    );
  }

  Widget _modeButton(String label, bool single) {
    final selected = _isSingleDate == single;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() {
            _isSingleDate = single;
            if (single) {
              _end = _start;
            } else if (_end.isBefore(_start)) {
              _end = _start;
            }
          });
        },
        child: AnimatedScale(
          scale: selected ? 1.02 : 1.0,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 38),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppTheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.20),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? Colors.white : AppTheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDatePickerSection(
    String title,
    DateTime current,
    Function(DateTime) onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Row(
          children: [
            // Year Dropdown
            _dropdown<int>(
              items: years,
              value: current.year,
              flex: 3,
              label: (y) => y.toString(),
              onChanged: (y) {
                if (y != null) {
                  final clampedDay = math.min(
                    current.day,
                    _daysInMonth(y, current.month),
                  );
                  onChanged(DateTime(y, current.month, clampedDay));
                }
              },
            ),
            const SizedBox(width: 8),
            // Month Dropdown
            _dropdown<int>(
              items: List.generate(12, (i) => i + 1),
              value: current.month,
              flex: 3,
              label: (m) => months[m - 1],
              onChanged: (m) {
                if (m != null) {
                  final clampedDay = math.min(
                    current.day,
                    _daysInMonth(current.year, m),
                  );
                  onChanged(DateTime(current.year, m, clampedDay));
                }
              },
            ),
            const SizedBox(width: 8),
            // Day Dropdown
            _dropdown<int>(
              items: List.generate(
                _daysInMonth(current.year, current.month),
                (i) => i + 1,
              ),
              value: current.day > _daysInMonth(current.year, current.month)
                  ? _daysInMonth(current.year, current.month)
                  : current.day,
              flex: 2,
              label: (d) => d.toString().padLeft(2, '0'),
              onChanged: (d) {
                if (d != null) {
                  onChanged(DateTime(current.year, current.month, d));
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _dropdown<T>({
    required List<T> items,
    required T value,
    required int flex,
    required String Function(T) label,
    required Function(T?) onChanged,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.outlineVariant),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            dropdownColor: Colors.white,
            borderRadius: BorderRadius.circular(14),
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppTheme.primary,
              size: 18,
            ),
            style: GoogleFonts.inter(
              color: AppTheme.primary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
            items: items.map((T item) {
              return DropdownMenuItem<T>(
                value: item,
                child: Text(label(item)),
              );
            }).toList(),
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}
