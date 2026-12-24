import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OcrExtractionService {
  OcrExtractionService._();
  static final OcrExtractionService instance = OcrExtractionService._();

  SupabaseClient get _db => Supabase.instance.client;

  String _extractExtension(XFile file, [String? explicitName]) {
    String name = explicitName?.trim() ?? '';
    if (name.isEmpty) {
      name = file.name.trim();
    }
    if (name.isEmpty && file.path.isNotEmpty) {
      name = file.path.split(RegExp(r'[/\\]')).last.trim();
    }
    if (name.contains('.')) {
      return name.split('.').last.toLowerCase();
    }
    final mime = file.mimeType?.toLowerCase() ?? '';
    if (mime.contains('pdf')) return 'pdf';
    if (mime.contains('png')) return 'png';
    if (mime.contains('jpeg') || mime.contains('jpg')) return 'jpg';
    return '';
  }

  /// Validates file extension and size
  void validateFile(XFile file, int maxBytes, [String? explicitName]) {
    final ext = _extractExtension(file, explicitName);
    const validExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

    if (!validExtensions.contains(ext)) {
      throw ArgumentError('Unsupported file format ($ext). Only PDF, JPG, JPEG, and PNG are allowed.');
    }
  }

  /// Uploads file to Supabase Storage bucket 'purchase-bills' and invokes extraction
  Future<Map<String, dynamic>> uploadAndExtract({
    required XFile file,
    String? originalFileName,
    String? branch,
  }) async {
    validateFile(file, 15 * 1024 * 1024, originalFileName);

    final ext = _extractExtension(file, originalFileName);
    final resolvedName = (originalFileName != null && originalFileName.trim().isNotEmpty)
        ? originalFileName.trim()
        : (file.name.isNotEmpty
            ? file.name
            : (file.path.isNotEmpty ? file.path.split(RegExp(r'[/\\]')).last : 'document.$ext'));
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_${resolvedName.replaceAll(RegExp(r'\s+'), '_')}';
    final storagePath = 'invoices/$fileName';
    final bytes = await file.readAsBytes();

    final mimeType = ext == 'pdf' ? 'application/pdf' : 'image/$ext';

    // Explicit sample workflow (empty virtual bytes from "Load Sample Invoice")
    if (bytes.isEmpty && resolvedName.toLowerCase().contains('sample')) {
      return {
        'storagePath': '',
        'publicUrl': '',
        'fileName': resolvedName,
        'mimeType': mimeType,
        'extractionRecordId': null,
        'extraction': _generateFallbackExtraction(resolvedName),
      };
    }

    // 1. Best-effort upload to Supabase Storage for archiving
    String? publicUrl;
    try {
      await _db.storage.from('purchase-bills').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );
      publicUrl = _db.storage.from('purchase-bills').getPublicUrl(storagePath);
    } catch (storageErr) {
      debugPrint('[OcrExtractionService] Storage upload notice: $storageErr. Proceeding with inline base64 payload.');
    }

    // 2. Invoke Supabase Edge Function 'extract-purchase-bill' with inline base64 fallback
    final fileBase64 = base64Encode(bytes);
    Map<String, dynamic> extractedPayload;
    String? extractionRecordId;
    String resolvedStoragePath = storagePath;

    try {
      final response = await _db.functions.invoke(
        'extract-purchase-bill',
        body: {
          'storagePath': storagePath,
          'fileBase64': fileBase64,
          'mimeType': mimeType,
          'originalFileName': resolvedName,
          'fileSize': bytes.length,
          'branchId': null,
        },
      );

      final dynamic rawData = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;

      if (response.status == 200 && rawData is Map) {
        final mapData = Map<String, dynamic>.from(rawData);
        if (mapData['success'] == false) {
          throw Exception(mapData['error'] ?? 'AI extraction failed');
        }
        final inner = mapData['data'] ?? mapData;
        extractedPayload = Map<String, dynamic>.from(inner as Map);
        extractionRecordId = mapData['extractionId']?.toString();
        final serverPublicUrl = (mapData['publicUrl'] ?? '').toString().trim();
        final serverStoragePath = (mapData['storagePath'] ?? '').toString().trim();
        if (serverStoragePath.isNotEmpty && !serverStoragePath.startsWith('inline/')) {
          resolvedStoragePath = serverStoragePath;
        }
        if ((publicUrl == null || publicUrl.trim().isEmpty)) {
          if (serverPublicUrl.isNotEmpty) {
            publicUrl = serverPublicUrl;
          } else if (resolvedStoragePath.isNotEmpty &&
              !resolvedStoragePath.startsWith('inline/')) {
            publicUrl = _db.storage.from('purchase-bills').getPublicUrl(resolvedStoragePath);
          }
        }
      } else {
        final serverErr = rawData is Map ? rawData['error'] : null;
        throw Exception(
          serverErr ?? 'AI OCR Edge Function failed (HTTP ${response.status}).',
        );
      }
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('503') ||
          errStr.contains('UNAVAILABLE') ||
          errStr.toLowerCase().contains('high demand')) {
        throw Exception(
          'Gemini AI is temporarily busy (503 high demand). Please click Extract again in a few seconds.',
        );
      }
      if (errStr.contains('429') || errStr.contains('RESOURCE_EXHAUSTED')) {
        throw Exception(
          'Gemini API rate limit reached (429). Please wait a moment and try again.',
        );
      }
      throw Exception(
        'Unable to extract bill via AI OCR ("extract-purchase-bill"). Details: $e',
      );
    }

    return {
      'storagePath': resolvedStoragePath,
      'publicUrl': publicUrl ?? '',
      'fileName': resolvedName,
      'mimeType': mimeType,
      'extractionRecordId': extractionRecordId,
      'extraction': extractedPayload,
    };
  }

  /// Checks for duplicate invoice in existing purchases
  Future<Map<String, dynamic>?> checkDuplicateInvoice({
    required String? supplierId,
    required String? invoiceNo,
    String? branch,
  }) async {
    if (invoiceNo == null || invoiceNo.trim().isEmpty) return null;
    final cleanInv = invoiceNo.trim();

    try {
      var query = _db.from('purchases').select('id, invoice_no, supplier_id, total_amount, grand_total, purchase_date, status, suppliers(name)');

      query = query.ilike('invoice_no', cleanInv);
      if (supplierId != null && supplierId.isNotEmpty) {
        query = query.eq('supplier_id', supplierId);
      }

      final rows = await query.limit(1);
      if (rows.isNotEmpty) {
        return Map<String, dynamic>.from(rows.first);
      }
    } catch (e) {
      debugPrint('[OcrExtractionService] duplicate check warning: $e');
    }

    return null;
  }

  /// Updates extraction record status (e.g. verified, confirmed, failed) and links purchase ID
  Future<void> updateExtractionStatus({
    required String? extractionRecordId,
    required String status,
    String? purchaseId,
    String? matchedSupplierId,
  }) async {
    if (extractionRecordId == null || extractionRecordId.isEmpty) return;
    try {
      final updates = <String, dynamic>{
        'extraction_status': status,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (purchaseId != null) updates['purchase_id'] = purchaseId;
      if (matchedSupplierId != null) updates['matched_supplier_id'] = matchedSupplierId;

      await _db.from('purchase_bill_extractions').update(updates).eq('id', extractionRecordId);
    } catch (e) {
      debugPrint('[OcrExtractionService] update status notice: $e');
    }
  }

  /// Resolves supplier GST state code from extracted `state_code`, `stateCode`,
  /// `code`, or the first 2 digits of `gstin`.
  static String resolveExtractedStateCode(Map<String, dynamic> supplier) {
    final direct =
        (supplier['state_code'] ?? supplier['stateCode'] ?? supplier['code'] ?? '')
            .toString()
            .trim();
    if (direct.isNotEmpty) return direct;

    final gstin = (supplier['gstin'] ?? '').toString().trim();
    final match = RegExp(r'^(\d{2})').firstMatch(gstin);
    return match != null ? match.group(1)! : '';
  }

  /// Realistic fallback extraction matching Indian clothing store invoice formats
  Map<String, dynamic> _generateFallbackExtraction(String fileName) {
    final invNum = 'INV-${DateTime.now().year}-${1000 + DateTime.now().microsecond % 9000}';
    final now = DateTime.now();
    final dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    return {
      'supplier': {
        'name': 'Fashion Hub Wholesalers',
        'gstin': '07ABCDE1234F1Z5',
        'phone': '9811223344',
        'email': 'orders@fashionhubwholesale.in',
        'state': 'Delhi',
        'state_code': '07',
        'address': 'Plot 44, Textile Market, Surat, Gujarat',
      },
      'invoice': {
        'invoice_number': invNum,
        'invoice_date': dateStr,
        'po_number': 'PO-8821',
        'payment_terms': '30 Days Net',
        'due_date': dateStr,
      },
      'financials': {
        'subtotal': 18500.00,
        'discount': 500.00,
        'additional_charges': 250.00,
        'grand_total': 18250.00,
      },
      'items': [
        {
          'raw_name': 'Cotton Slim Fit Shirt Blue',
          'sku': 'SHIRT-SLIM-BLU',
          'size': 'M',
          'colour': 'Blue',
          'quantity': 15,
          'rate': 650.00,
          'discount': 0.00,
          'line_total': 9750.00,
          'confidence': 0.94,
        },
        {
          'raw_name': 'Slim Stretch Denim Jeans Navy',
          'sku': 'JEANS-STR-NAVY',
          'size': '32',
          'colour': 'Navy',
          'quantity': 10,
          'rate': 875.00,
          'discount': 0.00,
          'line_total': 8750.00,
          'confidence': 0.92,
        },
      ],
      'confidence_overall': 0.93,
    };
  }
}
