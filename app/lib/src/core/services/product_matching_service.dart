import 'dart:math';

enum ProductMatchStatus { matched, possibleMatch, unmatched }

class ProductMatchingService {
  ProductMatchingService._();
  static final ProductMatchingService instance = ProductMatchingService._();

  /// Matches extracted supplier details against existing suppliers list
  Map<String, dynamic> matchSupplier({
    String? gstin,
    String? name,
    required List<dynamic> existingSuppliers,
  }) {
    final cleanGstin = gstin?.trim().toUpperCase() ?? '';
    final cleanName = name?.trim().toLowerCase() ?? '';

    // 1. Strong match on GSTIN
    if (cleanGstin.isNotEmpty) {
      for (var s in existingSuppliers) {
        final existingGstin = s['gstin']?.toString().trim().toUpperCase() ?? '';
        if (existingGstin.isNotEmpty && existingGstin == cleanGstin) {
          return {
            'status': 'matched',
            'supplier': s,
            'matchType': 'GSTIN Match',
            'confidence': 1.0,
          };
        }
      }
    }

    // 2. Exact match on Name or Business Name
    if (cleanName.isNotEmpty) {
      for (var s in existingSuppliers) {
        final existingName = s['name']?.toString().trim().toLowerCase() ?? '';
        final existingBiz = s['businessName']?.toString().trim().toLowerCase() ?? '';
        if (existingName == cleanName || (existingBiz.isNotEmpty && existingBiz == cleanName)) {
          return {
            'status': 'matched',
            'supplier': s,
            'matchType': 'Exact Name Match',
            'confidence': 0.95,
          };
        }
      }

      // 3. Normalized Name / Business Name match (stripping common suffixes: pvt, ltd, co, enterprises, traders)
      final normExtracted = _normalizeBusinessName(cleanName);
      for (var s in existingSuppliers) {
        final existingName = _normalizeBusinessName(s['name']?.toString().toLowerCase() ?? '');
        final existingBiz = _normalizeBusinessName(s['businessName']?.toString().toLowerCase() ?? '');
        if ((existingName.isNotEmpty &&
                (existingName == normExtracted || normExtracted.contains(existingName))) ||
            (existingBiz.isNotEmpty &&
                (existingBiz == normExtracted || normExtracted.contains(existingBiz)))) {
          return {
            'status': 'matched',
            'supplier': s,
            'matchType': 'Normalized Name Match',
            'confidence': 0.85,
          };
        }
      }
    }

    return {
      'status': 'no_match',
      'supplier': null,
      'matchType': 'None',
      'confidence': 0.0,
    };
  }

  /// Matches list of extracted invoice line items against inventory
  List<Map<String, dynamic>> matchItems({
    required List<Map<String, dynamic>> extractedItems,
    required List<dynamic> inventoryItems,
  }) {
    return extractedItems.map((extracted) {
      final rawName = extracted['raw_name']?.toString() ?? extracted['name']?.toString() ?? '';
      final sku = extracted['sku']?.toString().trim().toLowerCase() ?? '';
      final extractedSize = extracted['size']?.toString().trim().toLowerCase() ?? '';
      final extractedColour = extracted['colour']?.toString().trim().toLowerCase() ?? '';

      Map<String, dynamic>? bestMatch;
      ProductMatchStatus status = ProductMatchStatus.unmatched;
      double bestScore = 0.0;
      final List<Map<String, dynamic>> candidates = [];

      // Priority 1: Exact SKU match
      if (sku.isNotEmpty) {
        for (var inv in inventoryItems) {
          final invMap = inv as Map<String, dynamic>;
          final invSku = invMap['sku']?.toString().trim().toLowerCase() ?? '';
          if (invSku.isNotEmpty && invSku == sku) {
            bestMatch = invMap;
            status = ProductMatchStatus.matched;
            bestScore = 1.0;
            break;
          }
        }
      }

      // Priority 2: Exact Name match
      if (bestMatch == null && rawName.isNotEmpty) {
        final cleanRaw = rawName.trim().toLowerCase();
        for (var inv in inventoryItems) {
          final invMap = inv as Map<String, dynamic>;
          final invName = invMap['name']?.toString().trim().toLowerCase() ?? '';
          if (invName == cleanRaw) {
            bestMatch = invMap;
            status = ProductMatchStatus.matched;
            bestScore = 0.95;
            break;
          }
        }
      }

      // Priority 3: Normalized & Fuzzy Matching
      if (bestMatch == null && rawName.isNotEmpty) {
        final normRaw = _normalizeProductName(rawName);

        for (var inv in inventoryItems) {
          final invMap = inv as Map<String, dynamic>;
          final invName = invMap['name']?.toString() ?? '';
          final normInv = _normalizeProductName(invName);

          final sim = _calculateSimilarity(normRaw, normInv);
          if (sim > 0.60) {
            candidates.add({'product': invMap, 'score': sim});
          }
          if (sim > bestScore) {
            bestScore = sim;
            bestMatch = invMap;
          }
        }

        if (bestScore >= 0.85) {
          status = ProductMatchStatus.matched;
        } else if (bestScore >= 0.60) {
          status = ProductMatchStatus.possibleMatch;
        } else {
          status = ProductMatchStatus.unmatched;
          bestMatch = null;
        }
      }

      // Sort candidate suggestions by score descending
      candidates.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
      final suggestions = candidates.map((c) => c['product'] as Map<String, dynamic>).take(4).toList();

      // Find matching size variant if product matched
      Map<String, dynamic>? matchedVariant;
      if (bestMatch != null && bestMatch['items_size'] is List) {
        final sizes = bestMatch['items_size'] as List;
        for (var s in sizes) {
          if (s is Map<String, dynamic>) {
            final sSize = s['size']?.toString().trim().toLowerCase() ?? '';
            final sColor = (s['variant_name'] ?? s['color'] ?? '').toString().trim().toLowerCase();
            final matchesSize = extractedSize.isEmpty || sSize == extractedSize;
            final matchesColor = extractedColour.isEmpty || sColor == extractedColour;
            if (matchesSize && (extractedColour.isEmpty || matchesColor)) {
              matchedVariant = s;
              break;
            }
          }
        }
      }

      return {
        ...extracted,
        'matchStatus': status,
        'matchedProduct': bestMatch,
        'matchedVariant': matchedVariant,
        'suggestions': suggestions,
        'matchScore': bestScore,
        'verifiedName': bestMatch?['name'] ?? rawName,
        'verifiedSku': bestMatch?['sku'] ?? sku,
        'verifiedSize': matchedVariant?['size'] ?? extracted['size'] ?? '',
        'verifiedColour': matchedVariant?['variant_name'] ?? extracted['colour'] ?? '',
        'verifiedRate': extracted['rate'] ?? extracted['unitPrice'] ?? 0.0,
        'verifiedQuantity': extracted['quantity'] ?? 1,
        'verifiedDiscount': extracted['discount'] ?? 0.0,
      };
    }).toList();
  }

  static String _normalizeBusinessName(String name) {
    return name
        .replaceAll(RegExp(r'\b(pvt|ltd|limited|private|co|company|enterprises|and sons|traders|agency)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '')
        .trim();
  }

  static String _normalizeProductName(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'\b(size|color|colour|pcs|pack|set|cotton|men|women|kids)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '')
        .trim();
  }

  static double _calculateSimilarity(String s1, String s2) {
    if (s1 == s2) return 1.0;
    if (s1.isEmpty || s2.isEmpty) return 0.0;

    // Token Jaccard / Overlap similarity
    final tokens1 = s1.split(RegExp(r'\s+')).where((t) => t.length > 1).toSet();
    final tokens2 = s2.split(RegExp(r'\s+')).where((t) => t.length > 1).toSet();

    if (tokens1.isEmpty || tokens2.isEmpty) return 0.0;

    final intersection = tokens1.intersection(tokens2).length;
    final union = tokens1.union(tokens2).length;
    final jaccard = union == 0 ? 0.0 : intersection / union;

    // Levenshtein distance similarity
    final dist = _levenshtein(s1, s2);
    final maxLen = max(s1.length, s2.length);
    final levSim = 1.0 - (dist / maxLen);

    return (jaccard * 0.6) + (levSim * 0.4);
  }

  static int _levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    List<int> v0 = List<int>.filled(t.length + 1, 0);
    List<int> v1 = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i < v0.length; i++) {
      v0[i] = i;
    }

    for (int i = 0; i < s.length; i++) {
      v1[0] = i + 1;

      for (int j = 0; j < t.length; j++) {
        int cost = (s[i] == t[j]) ? 0 : 1;
        v1[j + 1] = min(v1[j] + 1, min(v0[j + 1] + 1, v0[j] + cost));
      }

      for (int j = 0; j < v0.length; j++) {
        v0[j] = v1[j];
      }
    }

    return v1[t.length];
  }
}
