import 'package:intl/intl.dart';

class PurchaseFieldChange {
  final String field;
  final String label;
  final String oldValue;
  final String newValue;

  const PurchaseFieldChange({
    required this.field,
    required this.label,
    required this.oldValue,
    required this.newValue,
  });

  Map<String, dynamic> toJson() => {
        'field': field,
        'label': label,
        'old_value': oldValue,
        'new_value': newValue,
      };

  factory PurchaseFieldChange.fromJson(Map<String, dynamic> json) {
    return PurchaseFieldChange(
      field: (json['field'] ?? '').toString(),
      label: (json['label'] ?? json['field'] ?? 'Field').toString(),
      oldValue: (json['old_value'] ?? json['oldValue'] ?? '—').toString(),
      newValue: (json['new_value'] ?? json['newValue'] ?? '—').toString(),
    );
  }
}

class StockDeltaEntry {
  final String itemId;
  final String itemName;
  final String size;
  final String colour;
  final int quantityDelta;
  final double unitPrice;

  const StockDeltaEntry({
    required this.itemId,
    required this.itemName,
    required this.size,
    required this.colour,
    required this.quantityDelta,
    required this.unitPrice,
  });
}

class PurchaseEditAuditHelper {
  PurchaseEditAuditHelper._();

  static String _normSize(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    return s.isEmpty ? 'Standard' : s;
  }

  static String _normColour(dynamic raw) {
    final c = (raw ?? '').toString().trim();
    return c.isEmpty ? 'Default' : c;
  }

  static double _numVal(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse((raw ?? '').toString().trim()) ?? 0.0;
  }

  static int _intVal(dynamic raw) {
    if (raw is num) return raw.toInt();
    return int.tryParse((raw ?? '').toString().trim()) ?? 0;
  }

  static String _fmtCurrency(double v) => '₹${v.toStringAsFixed(2)}';

  static String _fmtDate(dynamic raw) {
    final str = (raw ?? '').toString().trim();
    if (str.isEmpty) return '—';
    try {
      final dt = DateTime.parse(str).toLocal();
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return str;
    }
  }

  static String _resolveSupplierLabel(
    Map<String, dynamic> purchase, {
    List<dynamic>? suppliers,
  }) {
    final suppId = purchase['supplierId']?.toString().trim() ?? '';
    if (suppId.isNotEmpty && suppliers != null) {
      for (final s in suppliers) {
        if (s is Map && s['id']?.toString().trim() == suppId) {
          final biz = (s['businessName'] ?? s['business_name'] ?? '').toString().trim();
          final name = (s['name'] ?? '').toString().trim();
          if (biz.isNotEmpty) {
            return (name.isNotEmpty && name.toLowerCase() != biz.toLowerCase())
                ? '$biz ($name)'
                : biz;
          }
          if (name.isNotEmpty) return name;
        }
      }
    }
    final supplierMap = purchase['suppliers'] is Map
        ? purchase['suppliers'] as Map
        : const {};
    final biz = (purchase['supplierBusinessName'] ??
            supplierMap['business_name'] ??
            supplierMap['businessName'] ??
            '')
        .toString()
        .trim();
    final name =
        (purchase['supplierName'] ?? supplierMap['name'] ?? '').toString().trim();
    if (biz.isNotEmpty) {
      return (name.isNotEmpty && name.toLowerCase() != biz.toLowerCase())
          ? '$biz ($name)'
          : biz;
    }
    return name.isNotEmpty ? name : (suppId.isNotEmpty ? suppId : '—');
  }

  static String _billAttachmentLabel(Map<String, dynamic> purchase) {
    final explicit = (purchase['billFileName'] ?? '').toString().trim();
    final url = (purchase['billUrl'] ?? purchase['billMediaUrl'] ?? '')
        .toString()
        .trim();
    if (url.isEmpty && explicit.isEmpty) return 'None';
    if (explicit.isNotEmpty) return explicit;
    final path = Uri.tryParse(url)?.path ?? url.split('?').first;
    final segs = path.split('/').where((s) => s.isNotEmpty).toList();
    return segs.isNotEmpty ? Uri.decodeComponent(segs.last) : url;
  }

  /// Resolves payment status after editing `grandTotal`, preserving real paid amounts.
  static String resolveUpdatedPaymentStatus({
    required String requestedPaymentStatus,
    required double paidAmount,
    required double newGrandTotal,
    bool hasRecordedPayments = false,
  }) {
    if (hasRecordedPayments || paidAmount > 0.009) {
      if (paidAmount <= 0.009) return 'Unpaid';
      if (paidAmount >= newGrandTotal - 0.009) return 'Paid';
      return 'Partial';
    }
    return requestedPaymentStatus.trim().isNotEmpty
        ? requestedPaymentStatus.trim()
        : 'Unpaid';
  }

  /// Computes field-by-field and line-item audit diffs between [before] and [after].
  static List<PurchaseFieldChange> computeChanges(
    Map<String, dynamic> before,
    Map<String, dynamic> after, {
    List<dynamic>? suppliers,
  }) {
    final changes = <PurchaseFieldChange>[];

    void compareText(String field, String label, String oldVal, String newVal) {
      final a = oldVal.trim();
      final b = newVal.trim();
      if (a != b) {
        changes.add(PurchaseFieldChange(
          field: field,
          label: label,
          oldValue: a.isEmpty ? '—' : a,
          newValue: b.isEmpty ? '—' : b,
        ));
      }
    }

    void compareMoney(String field, String label, double oldVal, double newVal) {
      if ((oldVal - newVal).abs() > 0.009) {
        changes.add(PurchaseFieldChange(
          field: field,
          label: label,
          oldValue: _fmtCurrency(oldVal),
          newValue: _fmtCurrency(newVal),
        ));
      }
    }

    // Supplier
    final oldSuppId = before['supplierId']?.toString().trim() ?? '';
    final newSuppId = after['supplierId']?.toString().trim() ?? '';
    if (oldSuppId != newSuppId) {
      compareText(
        'supplier',
        'Supplier',
        _resolveSupplierLabel(before, suppliers: suppliers),
        _resolveSupplierLabel(after, suppliers: suppliers),
      );
    }

    // Header text / dates
    compareText(
      'invoiceNo',
      'Invoice / PO No',
      (before['purchaseNumber'] ?? before['invoiceNo'] ?? '').toString(),
      (after['purchaseNumber'] ?? after['invoiceNo'] ?? '').toString(),
    );
    compareText(
      'date',
      'Bill Date',
      _fmtDate(before['date']),
      _fmtDate(after['date']),
    );
    compareText(
      'paymentMethod',
      'Payment Mode',
      (before['paymentMethod'] ?? before['paymentMode'] ?? 'Cash').toString(),
      (after['paymentMethod'] ?? after['paymentMode'] ?? 'Cash').toString(),
    );
    compareText(
      'paymentStatus',
      'Payment Status',
      (before['paymentStatus'] ?? 'Unpaid').toString(),
      (after['paymentStatus'] ?? 'Unpaid').toString(),
    );
    compareMoney(
      'subTotal',
      'Subtotal',
      _numVal(before['subTotal'] ?? before['totalAmount']),
      _numVal(after['subTotal'] ?? after['totalAmount']),
    );
    compareMoney(
      'discount',
      'Bill Discount',
      _numVal(before['discount']),
      _numVal(after['discount']),
    );
    compareMoney(
      'additionalCharges',
      'Additional Charges',
      _numVal(before['additionalCharges']),
      _numVal(after['additionalCharges']),
    );
    compareMoney(
      'grandTotal',
      'Grand Total',
      _numVal(before['grandTotal']),
      _numVal(after['grandTotal']),
    );
    compareText(
      'notes',
      'Notes',
      (before['notes'] ?? '').toString(),
      (after['notes'] ?? '').toString(),
    );

    final oldUrl = (before['billUrl'] ?? before['billMediaUrl'] ?? '')
        .toString()
        .trim();
    final newUrl = (after['billUrl'] ?? after['billMediaUrl'] ?? '')
        .toString()
        .trim();
    final hasNewBytes = after['billBytes'] != null;
    if (hasNewBytes || oldUrl != newUrl) {
      compareText(
        'billUrl',
        'Attached Bill',
        _billAttachmentLabel(before),
        _billAttachmentLabel(after),
      );
    }

    // Line items diff
    final oldItems = (before['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final newItems = (after['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final Map<String, Map<String, dynamic>> oldById = {
      for (final it in oldItems)
        if ((it['id'] ?? '').toString().trim().isNotEmpty)
          it['id'].toString().trim(): it,
    };
    final Set<String> matchedOldIds = {};

    String itemDesc(Map<String, dynamic> it) {
      final name = (it['item_name'] ?? it['itemName'] ?? it['name'] ?? 'Item')
          .toString()
          .trim();
      final sz = _normSize(it['size']);
      final col = _normColour(it['colour'] ?? it['color']);
      return '$name ($sz${col.toLowerCase() == 'default' ? '' : ' • $col'})';
    }

    for (int i = 0; i < newItems.length; i++) {
      final ni = newItems[i];
      final id = (ni['id'] ?? '').toString().trim();
      Map<String, dynamic>? oi;
      if (id.isNotEmpty && oldById.containsKey(id)) {
        oi = oldById[id];
        matchedOldIds.add(id);
      } else if (id.isEmpty && i < oldItems.length) {
        final cand = oldItems[i];
        final candId = (cand['id'] ?? '').toString().trim();
        if (candId.isEmpty &&
            (cand['item_id'] ?? cand['itemId'] ?? '') ==
                (ni['item_id'] ?? ni['itemId'] ?? '')) {
          oi = cand;
        }
      }

      if (oi == null) {
        final q = _intVal(ni['quantity']);
        final r = _numVal(ni['unit_price'] ?? ni['unitPrice'] ?? ni['rate']);
        changes.add(PurchaseFieldChange(
          field: 'item_added',
          label: 'Added Item',
          oldValue: '—',
          newValue: '${itemDesc(ni)}: $q pcs @ ${_fmtCurrency(r)}',
        ));
        continue;
      }

      final oldItemId = (oi['item_id'] ?? oi['itemId'] ?? '').toString();
      final newItemId = (ni['item_id'] ?? ni['itemId'] ?? '').toString();
      if (oldItemId != newItemId) {
        changes.add(PurchaseFieldChange(
          field: 'item_changed',
          label: 'Line Item Product',
          oldValue: itemDesc(oi),
          newValue: itemDesc(ni),
        ));
      } else {
        final oldVar = '${_normSize(oi['size'])} • ${_normColour(oi['colour'] ?? oi['color'])}';
        final newVar = '${_normSize(ni['size'])} • ${_normColour(ni['colour'] ?? ni['color'])}';
        if (oldVar.toLowerCase() != newVar.toLowerCase()) {
          final name = (ni['item_name'] ?? ni['itemName'] ?? 'Item').toString();
          changes.add(PurchaseFieldChange(
            field: 'item_variant',
            label: 'Variant • $name',
            oldValue: oldVar,
            newValue: newVar,
          ));
        }
      }

      final labelBase = itemDesc(ni);
      final oldQ = _intVal(oi['quantity']);
      final newQ = _intVal(ni['quantity']);
      if (oldQ != newQ) {
        changes.add(PurchaseFieldChange(
          field: 'item_qty',
          label: 'Qty • $labelBase',
          oldValue: '$oldQ pcs',
          newValue: '$newQ pcs',
        ));
      }

      final oldR = _numVal(oi['unit_price'] ?? oi['unitPrice'] ?? oi['rate']);
      final newR = _numVal(ni['unit_price'] ?? ni['unitPrice'] ?? ni['rate']);
      if ((oldR - newR).abs() > 0.009) {
        changes.add(PurchaseFieldChange(
          field: 'item_rate',
          label: 'Rate • $labelBase',
          oldValue: _fmtCurrency(oldR),
          newValue: _fmtCurrency(newR),
        ));
      }

      final oldD = _numVal(oi['discount']);
      final newD = _numVal(ni['discount']);
      if ((oldD - newD).abs() > 0.009) {
        changes.add(PurchaseFieldChange(
          field: 'item_discount',
          label: 'Discount • $labelBase',
          oldValue: _fmtCurrency(oldD),
          newValue: _fmtCurrency(newD),
        ));
      }
    }

    for (final oi in oldItems) {
      final id = (oi['id'] ?? '').toString().trim();
      if (id.isNotEmpty && !matchedOldIds.contains(id)) {
        final q = _intVal(oi['quantity']);
        final r = _numVal(oi['unit_price'] ?? oi['unitPrice'] ?? oi['rate']);
        changes.add(PurchaseFieldChange(
          field: 'item_removed',
          label: 'Removed Item',
          oldValue: '${itemDesc(oi)}: $q pcs @ ${_fmtCurrency(r)}',
          newValue: 'Removed',
        ));
      }
    }

    return changes;
  }

  /// Computes net inventory stock deltas (`newQty - oldQty`) per SKU key `(itemId, size, colour)`.
  static List<StockDeltaEntry> computeStockDeltas(
    List<Map<String, dynamic>> oldItems,
    List<Map<String, dynamic>> newItems,
  ) {
    final Map<String, ({String itemId, String itemName, String size, String colour, int qty, double price})>
        buckets = {};

    String keyFor(String itemId, String size, String colour) =>
        '${itemId.trim()}||${size.trim().toLowerCase()}||${colour.trim().toLowerCase()}';

    for (final oi in oldItems) {
      final itemId = (oi['item_id'] ?? oi['itemId'] ?? '').toString().trim();
      if (itemId.isEmpty) continue;
      final size = _normSize(oi['size']);
      final colour = _normColour(oi['colour'] ?? oi['color']);
      final qty = _intVal(oi['quantity']);
      final price = _numVal(oi['unit_price'] ?? oi['unitPrice'] ?? oi['rate']);
      final name = (oi['item_name'] ?? oi['itemName'] ?? oi['name'] ?? 'Product').toString();
      final k = keyFor(itemId, size, colour);
      final prev = buckets[k];
      buckets[k] = (
        itemId: itemId,
        itemName: name,
        size: size,
        colour: colour,
        qty: (prev?.qty ?? 0) - qty,
        price: price > 0 ? price : (prev?.price ?? 0.0),
      );
    }

    for (final ni in newItems) {
      final itemId = (ni['item_id'] ?? ni['itemId'] ?? '').toString().trim();
      if (itemId.isEmpty) continue;
      final size = _normSize(ni['size']);
      final colour = _normColour(ni['colour'] ?? ni['color']);
      final qty = _intVal(ni['quantity']);
      final price = _numVal(ni['unit_price'] ?? ni['unitPrice'] ?? ni['rate']);
      final name = (ni['item_name'] ?? ni['itemName'] ?? ni['name'] ?? 'Product').toString();
      final k = keyFor(itemId, size, colour);
      final prev = buckets[k];
      buckets[k] = (
        itemId: itemId,
        itemName: name,
        size: size,
        colour: colour,
        qty: (prev?.qty ?? 0) + qty,
        price: price > 0 ? price : (prev?.price ?? 0.0),
      );
    }

    return buckets.values
        .where((b) => b.qty != 0)
        .map(
          (b) => StockDeltaEntry(
            itemId: b.itemId,
            itemName: b.itemName,
            size: b.size,
            colour: b.colour,
            quantityDelta: b.qty,
            unitPrice: b.price,
          ),
        )
        .toList();
  }
}

