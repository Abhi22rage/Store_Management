import 'dart:convert';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/common/role_badge.dart';

/// Displays a circular user profile photo from a network URL or base64 data URI,
/// falling back cleanly to role-styled initials.
class UserAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String name;
  final String role;
  final double radius;
  final Color? borderColor;
  final double borderWidth;

  const UserAvatar({
    super.key,
    this.avatarUrl,
    required this.name,
    this.role = 'staff',
    this.radius = 20,
    this.borderColor,
    this.borderWidth = 0,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = RoleStyle.backgroundColor(role);
    final fgColor = RoleStyle.foregroundColor(role);
    final cleanName = name.trim();
    final initial = cleanName.isNotEmpty ? cleanName[0].toUpperCase() : 'U';
    final diameter = radius * 2;
    final cleanUrl = avatarUrl?.trim() ?? '';

    Widget fallback = Container(
      width: diameter,
      height: diameter,
      color: bgColor,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: GoogleFonts.outfit(
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w800,
          color: fgColor,
        ),
      ),
    );

    Widget imageContent = fallback;

    if (cleanUrl.isNotEmpty) {
      if (cleanUrl.startsWith('data:image/')) {
        final bytes = _tryDecodeBase64(cleanUrl);
        if (bytes != null) {
          imageContent = Image.memory(
            bytes,
            width: diameter,
            height: diameter,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => fallback,
          );
        }
      } else {
        imageContent = CachedNetworkImage(
          imageUrl: cleanUrl,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
          placeholder: (context, url) => fallback,
          errorWidget: (context, url, error) => fallback,
        );
      }
    }

    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: borderWidth > 0 && borderColor != null
            ? Border.all(color: borderColor!, width: borderWidth)
            : null,
      ),
      child: ClipOval(child: imageContent),
    );
  }

  Uint8List? _tryDecodeBase64(String dataUri) {
    try {
      final parts = dataUri.split(',');
      if (parts.length < 2) return null;
      return base64Decode(parts.last);
    } catch (_) {
      return null;
    }
  }
}
