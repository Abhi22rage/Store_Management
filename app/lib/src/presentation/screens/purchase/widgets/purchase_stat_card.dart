import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class PurchaseStatCard extends StatefulWidget {
  final String title;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final Color? valueColor;
  final Color? subtitleColor;
  final bool centered;
  final bool uppercaseTitle;
  final VoidCallback? onTap;

  const PurchaseStatCard({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    required this.icon,
    this.iconColor = AppTheme.secondary,
    this.iconBgColor = AppTheme.secondaryContainer,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.valueColor,
    this.subtitleColor,
    this.centered = false,
    this.uppercaseTitle = true,
    this.onTap,
  });

  @override
  State<PurchaseStatCard> createState() => _PurchaseStatCardState();
}

class _PurchaseStatCardState extends State<PurchaseStatCard> {
  bool _isPressed = false;
  bool _isHovered = false;

  bool get _isInteractive => widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    final baseBorder = widget.borderColor ??
        (_isInteractive
            ? widget.iconColor.withValues(alpha: 0.35)
            : AppTheme.outlineVariant.withValues(alpha: 0.8));
    final borderColor = (_isInteractive && _isHovered)
        ? widget.iconColor.withValues(alpha: 0.65)
        : baseBorder;
    final radius = widget.centered ? 16.0 : 12.0;
    final effectiveBorderWidth = _isInteractive && _isHovered
        ? widget.borderWidth + 0.4
        : widget.borderWidth;
    final innerRadius =
        (radius - effectiveBorderWidth).clamp(0.0, radius);
    final cardBg = widget.backgroundColor ?? Colors.white;
    final displayTitle =
        widget.uppercaseTitle ? widget.title.toUpperCase() : widget.title;

    return AnimatedScale(
      scale: (_isInteractive && _isPressed) ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: borderColor,
            width: effectiveBorderWidth,
          ),
          boxShadow: [
            BoxShadow(
              color: _isInteractive
                  ? widget.iconColor.withValues(alpha: _isHovered ? 0.12 : 0.05)
                  : Colors.black.withValues(alpha: 0.02),
              blurRadius: _isInteractive && _isHovered ? 10 : 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(innerRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            mouseCursor: _isInteractive
                ? SystemMouseCursors.click
                : MouseCursor.defer,
            splashColor: _isInteractive
                ? widget.iconColor.withValues(alpha: 0.16)
                : Colors.transparent,
            highlightColor: _isInteractive
                ? widget.iconColor.withValues(alpha: 0.08)
                : Colors.transparent,
            hoverColor: _isInteractive
                ? widget.iconColor.withValues(alpha: 0.05)
                : Colors.transparent,
            onTapDown: _isInteractive
                ? (_) => setState(() => _isPressed = true)
                : null,
            onTapUp: _isInteractive
                ? (_) => setState(() => _isPressed = false)
                : null,
            onTapCancel: _isInteractive
                ? () => setState(() => _isPressed = false)
                : null,
            onHover: _isInteractive
                ? (hovered) => setState(() => _isHovered = hovered)
                : null,
            child: widget.centered
                ? _buildCenteredContent(displayTitle)
                : _buildCompactContent(displayTitle),
          ),
        ),
      ),
    );
  }

  Widget _buildCenteredContent(String displayTitle) {
    final effectiveSubtitleColor = widget.subtitleColor ??
        (_isInteractive ? widget.iconColor : AppTheme.onSurfaceVariant);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 112),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(widget.icon, size: 22, color: widget.iconColor),
            const SizedBox(height: 8),
            Text(
              displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.value,
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: widget.valueColor ?? AppTheme.primary,
                ),
              ),
            ),
            if (widget.subtitle != null || _isInteractive) ...[
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.subtitle != null)
                    Flexible(
                      child: Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: effectiveSubtitleColor,
                        ),
                      ),
                    ),
                  if (_isInteractive) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 10,
                      color: effectiveSubtitleColor,
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompactContent(String displayTitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  displayTitle,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurfaceVariant,
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: widget.iconBgColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  widget.icon,
                  size: 16,
                  color: widget.iconColor,
                ),
              ),
            ],
          ),
          Text(
            widget.value,
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: widget.valueColor ?? AppTheme.primary,
              letterSpacing: -0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (widget.subtitle != null || _isInteractive)
            Row(
              children: [
                if (widget.subtitle != null)
                  Expanded(
                    child: Text(
                      widget.subtitle!,
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: widget.subtitleColor ??
                            (_isInteractive
                                ? widget.iconColor
                                : AppTheme.onSurfaceVariant.withValues(
                                    alpha: 0.8,
                                  )),
                        fontWeight: _isInteractive
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const Spacer(),
                if (_isInteractive) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 11,
                    color: widget.subtitleColor ?? widget.iconColor,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
