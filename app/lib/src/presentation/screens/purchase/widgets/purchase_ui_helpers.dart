import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class PurchaseUiHelpers {
  PurchaseUiHelpers._();

  static String resolveSupplierCompanyName(Map<String, dynamic> map) {
    final supplierMap =
        map['suppliers'] is Map ? map['suppliers'] as Map : null;
    final business = (map['supplierBusinessName'] ??
            supplierMap?['business_name'] ??
            supplierMap?['businessName'] ??
            '')
        .toString()
        .trim();
    if (business.isNotEmpty) return business;
    final name =
        (map['supplierName'] ?? supplierMap?['name'] ?? '').toString().trim();
    return name.isNotEmpty ? name : 'Unknown';
  }

  static List<String> extractSupplierOptions(
    List<dynamic> suppliers,
    List<dynamic> purchases,
  ) {
    final Set<String> names = {};
    for (final s in suppliers) {
      if (s is Map) {
        final biz =
            (s['businessName'] ?? s['business_name'] ?? '').toString().trim();
        final name = (s['name'] ?? '').toString().trim();
        final display = biz.isNotEmpty ? biz : name;
        if (display.isNotEmpty) names.add(display);
      }
    }
    for (final p in purchases) {
      if (p is Map<String, dynamic>) {
        final company = resolveSupplierCompanyName(p);
        if (company.isNotEmpty && company != 'Unknown') {
          names.add(company);
        }
      }
    }
    final sorted = names.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return ['All', ...sorted];
  }

  static DateTime? parsePurchaseDate(Map<String, dynamic> map) {
    final dateStr = map['date']?.toString() ?? '';
    if (dateStr.isEmpty) return null;
    try {
      return DateTime.parse(dateStr).toLocal();
    } catch (_) {
      return null;
    }
  }

  static Widget buildPaymentBadge(String status) {
    Color bg;
    Color fg;
    switch (status.toLowerCase()) {
      case 'paid':
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF15803D);
        break;
      case 'partial':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
        break;
      case 'unpaid':
      default:
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFB91C1C);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  /// Resolves the original purchase Grand Total.
  static double resolveGrandTotal(Map<String, dynamic> map) {
    final val = map['grandTotal'] ?? map['grand_total'] ?? map['subTotal'];
    if (val is num) return val.toDouble();
    return double.tryParse((val ?? '0').toString()) ?? 0.0;
  }

  /// Extracts normalized payment records from `payments`, `purchase_payments`,
  /// or fallback JSON inside `paymentDetails`/`payment_details`.
  static List<Map<String, dynamic>> resolvePayments(Map<String, dynamic> map) {
    final List<Map<String, dynamic>> parsed = [];
    final rawList = map['payments'] ?? map['purchase_payments'];
    if (rawList is List && rawList.isNotEmpty) {
      for (final entry in rawList) {
        if (entry is Map) {
          parsed.add(_normalizePaymentEntry(Map<String, dynamic>.from(entry)));
        }
      }
    } else {
      final detailsRaw =
          (map['paymentDetails'] ?? map['payment_details'] ?? '').toString().trim();
      if (detailsRaw.startsWith('{')) {
        try {
          final decoded = jsonDecode(detailsRaw);
          if (decoded is Map && decoded['payments'] is List) {
            for (final entry in (decoded['payments'] as List)) {
              if (entry is Map) {
                parsed.add(
                  _normalizePaymentEntry(Map<String, dynamic>.from(entry)),
                );
              }
            }
          }
        } catch (_) {}
      }
    }

    parsed.sort(comparePaymentsSerially);
    return parsed;
  }

  /// Compares two payment entries chronologically in serial order (1st, 2nd, 3rd):
  /// primary by payment calendar day, tie-broken by creation/payment timestamp.
  static int comparePaymentsSerially(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) {
    final pA = DateTime.tryParse(
      (a['paymentDate'] ?? a['payment_date'] ?? '').toString(),
    )?.toLocal();
    final pB = DateTime.tryParse(
      (b['paymentDate'] ?? b['payment_date'] ?? '').toString(),
    )?.toLocal();

    if (pA != null && pB != null) {
      final dayA = DateTime(pA.year, pA.month, pA.day);
      final dayB = DateTime(pB.year, pB.month, pB.day);
      final dayCmp = dayA.compareTo(dayB);
      if (dayCmp != 0) return dayCmp;
    }

    final cA = DateTime.tryParse(
      (a['createdAt'] ?? a['created_at'] ?? '').toString(),
    )?.toLocal();
    final cB = DateTime.tryParse(
      (b['createdAt'] ?? b['created_at'] ?? '').toString(),
    )?.toLocal();
    final tA = cA ?? pA;
    final tB = cB ?? pB;
    if (tA == null && tB == null) return 0;
    if (tA == null) return 1;
    if (tB == null) return -1;
    final timeCmp = tA.compareTo(tB);
    if (timeCmp != 0) return timeCmp;
    if (pA != null && pB != null) return pA.compareTo(pB);
    return 0;
  }

  /// Resolves payment timestamp for display, restoring time from `createdAt` if
  /// `paymentDate` was saved at midnight (`00:00:00`).
  static DateTime? resolvePaymentTimestamp(Map<String, dynamic> payment) {
    final pDate = DateTime.tryParse(
      (payment['paymentDate'] ?? payment['payment_date'] ?? '').toString(),
    )?.toLocal();
    final cDate = DateTime.tryParse(
      (payment['createdAt'] ?? payment['created_at'] ?? '').toString(),
    )?.toLocal();

    if (pDate != null) {
      final isMidnight =
          pDate.hour == 0 && pDate.minute == 0 && pDate.second == 0;
      if (isMidnight && cDate != null) {
        return DateTime(
          pDate.year,
          pDate.month,
          pDate.day,
          cDate.hour,
          cDate.minute,
          cDate.second,
        );
      }
      return pDate;
    }
    return cDate;
  }

  static String formatPaymentTimestamp(Map<String, dynamic> payment) {
    final dt = resolvePaymentTimestamp(payment);
    if (dt != null) {
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    }
    final raw = (payment['paymentDate'] ?? '').toString();
    return raw.isNotEmpty ? raw : '—';
  }

  static Map<String, dynamic> _normalizePaymentEntry(Map<String, dynamic> p) {
    final amountVal = p['amount'];
    final amount = amountVal is num
        ? amountVal.toDouble()
        : (double.tryParse((amountVal ?? '0').toString()) ?? 0.0);
    return {
      'id': p['id']?.toString() ?? '',
      'amount': amount,
      'paymentDate':
          (p['paymentDate'] ?? p['payment_date'] ?? p['created_at'] ?? '')
              .toString(),
      'createdAt': (p['createdAt'] ?? p['created_at'] ?? '').toString(),
      'paymentMode':
          (p['paymentMode'] ?? p['payment_mode'] ?? 'Cash').toString(),
      'referenceNo':
          (p['referenceNo'] ?? p['reference_no'] ?? '').toString().trim(),
      'remarks': (p['remarks'] ?? '').toString().trim(),
      'attachmentUrl':
          (p['attachmentUrl'] ?? p['attachment_url'] ?? '').toString().trim(),
      'attachmentName':
          (p['attachmentName'] ?? p['attachment_name'] ?? '').toString().trim(),
      'attachmentMime':
          (p['attachmentMime'] ?? p['attachment_mime'] ?? '').toString().trim(),
    };
  }

  /// Resolves total amount already paid against a purchase bill.
  static double resolvePaidAmount(Map<String, dynamic> map) {
    final explicit = map['paidAmount'] ?? map['paid_amount'];
    double paid = 0.0;
    if (explicit is num) {
      paid = explicit.toDouble();
    } else if (explicit != null) {
      paid = double.tryParse(explicit.toString()) ?? 0.0;
    }
    if (paid > 0) return paid;

    final payments = resolvePayments(map);
    if (payments.isNotEmpty) {
      return payments.fold<double>(
        0.0,
        (sum, p) => sum + ((p['amount'] as num?)?.toDouble() ?? 0.0),
      );
    }

    final status = (map['paymentStatus'] ?? map['payment_status'] ?? '')
        .toString()
        .toLowerCase();
    if (status == 'paid') return resolveGrandTotal(map);
    return 0.0;
  }

  /// Resolves remaining balance due (`grandTotal - paidAmount`, 0 if Paid).
  static double resolveRemainingAmount(Map<String, dynamic> map) {
    final status = (map['paymentStatus'] ?? map['payment_status'] ?? '')
        .toString()
        .toLowerCase();
    if (status == 'paid') return 0.0;
    final remaining = resolveGrandTotal(map) - resolvePaidAmount(map);
    return remaining > 0.009 ? remaining : 0.0;
  }
}

