import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class MovementTypeBadge extends StatelessWidget {
  final String type;

  const MovementTypeBadge({super.key, required this.type});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;

    switch (type.toLowerCase()) {
      case 'purchase':
        bg = const Color(0xFFDCFCE7); // Green 100
        fg = const Color(0xFF15803D); // Green 700
        break;
      case 'manual stock in':
      case 'stock_in':
        bg = const Color(0xFFCCFBF1); // Teal 100
        fg = const Color(0xFF0F766E); // Teal 700
        break;
      case 'manual stock out':
      case 'stock_out':
        bg = const Color(0xFFFFEDD5); // Orange 100
        fg = const Color(0xFFC2410C); // Orange 700
        break;
      case 'sales':
      case 'sale':
        bg = const Color(0xFFFEE2E2); // Red 100
        fg = const Color(0xFFB91C1C); // Red 700
        break;
      case 'purchase return':
        bg = const Color(0xFFFEF3C7); // Amber 100
        fg = const Color(0xFFB45309); // Amber 700
        break;
      case 'opening stock':
        bg = const Color(0xFFE0F2FE); // Sky 100
        fg = const Color(0xFF0369A1); // Sky 700
        break;
      case 'transfer in':
        bg = const Color(0xFFCCFBF1); // Teal 100
        fg = const Color(0xFF0F766E); // Teal 700
        break;
      case 'transfer out':
        bg = const Color(0xFFFFEDD5); // Orange 100
        fg = const Color(0xFFC2410C); // Orange 700
        break;
      case 'stock correction':
      default:
        bg = const Color(0xFFF1F5F9); // Slate 100
        fg = const Color(0xFF475569); // Slate 600
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.2)),
      ),
      child: Text(
        type,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
