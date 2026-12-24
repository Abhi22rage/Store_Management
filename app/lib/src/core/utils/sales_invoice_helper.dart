/// Formats and parses sequential financial-year sales invoice numbers:
/// `PC/INV/<YY-YY>/<0001>` (Indian April-March financial year).
class SalesInvoiceHelper {
  SalesInvoiceHelper._();

  static const String companyCode = 'PC';
  static const String docType = 'INV';

  /// Returns the two-digit Indian financial year range, e.g. `'26-27'` for
  /// dates from 1 April 2026 through 31 March 2027.
  static String financialYearCode(DateTime date) {
    final local = date.toLocal();
    final int fyStart = local.month >= 4 ? local.year : local.year - 1;
    final int fyEnd = fyStart + 1;
    final startTwo = (fyStart % 100).toString().padLeft(2, '0');
    final endTwo = (fyEnd % 100).toString().padLeft(2, '0');
    return '$startTwo-$endTwo';
  }

  /// Formats an invoice number such as `'PC/INV/26-27/0001'`.
  static String formatInvoiceNumber(DateTime date, int serial) {
    final fy = financialYearCode(date);
    final padded = serial.toString().padLeft(4, '0');
    return '$companyCode/$docType/$fy/$padded';
  }

  /// Extracts the numeric serial from an invoice matching `PC/INV/<fy>/<digits>`.
  static int? extractSerialForFy(String invoiceNumber, String fy) {
    final pattern = RegExp(
      '^$companyCode/$docType/${RegExp.escape(fy)}/(\\d+)\$',
      caseSensitive: false,
    );
    final match = pattern.firstMatch(invoiceNumber.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Computes the next sequential invoice number from existing sales records
  /// for [date]'s financial year, starting at `0001`.
  static String nextInvoiceNumberFromSales(
    Iterable<dynamic> existingSales, {
    DateTime? date,
  }) {
    final targetDate = date ?? DateTime.now();
    final fy = financialYearCode(targetDate);
    int maxSerial = 0;

    for (final s in existingSales) {
      if (s is! Map) continue;
      final inv =
          (s['invoiceNumber'] ?? s['invoice_number'] ?? '').toString().trim();
      if (inv.isEmpty) continue;
      final serial = extractSerialForFy(inv, fy);
      if (serial != null && serial > maxSerial) {
        maxSerial = serial;
      }
    }

    return formatInvoiceNumber(targetDate, maxSerial + 1);
  }

  /// Returns the base PDF filename without extension, e.g.
  /// `'Sales_PC-INV-26-27-0001'`.
  static String safePdfBaseName(String invoiceNumber) {
    final sanitized = invoiceNumber
        .trim()
        .replaceAll(RegExp(r'[/\\:*?"<>|]+'), '-');
    return 'Sales_${sanitized.isNotEmpty ? sanitized : 'INV'}';
  }

  /// Sanitizes an invoice number for file names, e.g.
  /// `'Sales_PC-INV-26-27-0001.pdf'`.
  static String safePdfFileName(String invoiceNumber) {
    return '${safePdfBaseName(invoiceNumber)}.pdf';
  }

  /// Parses a sale's effective timestamp and normalizes it to local time so
  /// invoice views and PDFs stay synced with the sales history list.
  static DateTime parseSaleDateLocal(
    Map<String, dynamic> sale, {
    DateTime? fallback,
  }) {
    final primaryRaw = sale['date'] ?? sale['sale_date'];
    final createdRaw = sale['createdAt'] ?? sale['created_at'];

    final primaryStr = primaryRaw?.toString().trim() ?? '';
    final createdStr = createdRaw?.toString().trim() ?? '';

    final primaryParsed =
        primaryStr.isNotEmpty ? DateTime.tryParse(primaryStr)?.toLocal() : null;
    final createdParsed =
        createdStr.isNotEmpty ? DateTime.tryParse(createdStr)?.toLocal() : null;

    if (primaryParsed != null) {
      final isDateOnly = primaryStr.length <= 10 && !primaryStr.contains(':');
      if (isDateOnly &&
          createdParsed != null &&
          primaryParsed.year == createdParsed.year &&
          primaryParsed.month == createdParsed.month &&
          primaryParsed.day == createdParsed.day) {
        return createdParsed;
      }
      return primaryParsed;
    }

    if (createdParsed != null) return createdParsed;
    return fallback ?? DateTime.now();
  }

  /// Normalizes a sale's payment status into `'PAID'`, `'UNPAID'`, or `'PENDING'`
  /// for displaying the invoice status stamp.
  static String resolvePaymentStampStatus(Map<String, dynamic> sale) {
    final rawStatus =
        (sale['paymentStatus'] ?? sale['payment_status'] ?? sale['status'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    final rawMethod =
        (sale['paymentMethod'] ?? sale['payment_method'] ?? '')
            .toString()
            .trim()
            .toLowerCase();

    if (rawStatus == 'unpaid' ||
        rawStatus == 'due' ||
        rawStatus == 'failed' ||
        rawStatus == 'cancelled' ||
        rawStatus == 'canceled') {
      return 'UNPAID';
    }
    if (rawStatus == 'pending' ||
        rawStatus == 'partial' ||
        rawStatus == 'partially paid' ||
        rawStatus == 'partially_paid' ||
        rawStatus == 'processing') {
      return 'PENDING';
    }
    if (rawStatus == 'paid' ||
        rawStatus == 'completed' ||
        rawStatus == 'verified' ||
        rawStatus == 'settled') {
      return 'PAID';
    }

    if (rawMethod == 'credit' || rawMethod == 'due' || rawMethod == 'unpaid') {
      return 'UNPAID';
    }
    if (rawMethod == 'pending') {
      return 'PENDING';
    }
    return 'PAID';
  }
}

