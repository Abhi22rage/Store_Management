import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

/// Header background matching [StockMovementLedgerScreen]'s tab bar.
const Color kLedgerHeaderColor = Color.fromARGB(255, 198, 218, 242);
const Color kLedgerHeaderBackColor = Color.fromARGB(255, 8, 8, 8);
const Color kLedgerHeaderTitleColor = Color.fromARGB(255, 20, 20, 20);
const Color kLedgerHeaderActionColor = Color.fromARGB(255, 24, 24, 24);

/// Top bar matching the layout and color of [StockMovementLedgerScreen].
class LedgerHeaderBar extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> actions;
  final VoidCallback? onBack;

  const LedgerHeaderBar({
    super.key,
    required this.title,
    required this.icon,
    this.iconColor = AppTheme.accent,
    this.actions = const [],
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kLedgerHeaderColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 10, 14),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: kLedgerHeaderBackColor,
                ),
                tooltip: 'Back',
                onPressed: onBack ?? () => context.pop(),
              ),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: kLedgerHeaderTitleColor,
                    height: 1.15,
                  ),
                ),
              ),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded-top [AppTheme.background] body container matching
/// [StockMovementLedgerScreen].
class LedgerRoundedBody extends StatelessWidget {
  final Widget child;

  const LedgerRoundedBody({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        decoration: const BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

