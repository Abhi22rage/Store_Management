import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared styling and badge helpers for user roles across Profile and User Management screens.
class RoleStyle {
  static Color backgroundColor(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return const Color(0xFFFEF3C7); // Amber 100
      case 'manager':
        return const Color(0xFFE0F2FE); // Sky 100
      case 'cashier':
        return const Color(0xFFCCFBF1); // Teal 100
      case 'inventory_clerk':
      case 'clerk':
        return const Color(0xFFFFEDD5); // Orange 100
      default:
        return const Color(0xFFF1F5F9); // Slate 100
    }
  }

  static Color foregroundColor(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return const Color(0xFFB45309); // Amber 700
      case 'manager':
        return const Color(0xFF0369A1); // Sky 700
      case 'cashier':
        return const Color(0xFF0F766E); // Teal 700
      case 'inventory_clerk':
      case 'clerk':
        return const Color(0xFFC2410C); // Orange 700
      default:
        return const Color(0xFF475569); // Slate 600
    }
  }

  static String format(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return 'Owner';
      case 'manager':
        return 'Store Manager';
      case 'cashier':
        return 'Cashier';
      case 'inventory_clerk':
      case 'clerk':
        return 'Inventory Clerk';
      default:
        return 'Staff';
    }
  }
}

class UserRoleBadge extends StatelessWidget {
  final String role;

  const UserRoleBadge({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final bg = RoleStyle.backgroundColor(role);
    final fg = RoleStyle.foregroundColor(role);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.2)),
      ),
      child: Text(
        RoleStyle.format(role).toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
