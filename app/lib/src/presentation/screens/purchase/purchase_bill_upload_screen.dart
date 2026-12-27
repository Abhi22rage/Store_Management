import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/ocr_extraction_service.dart';
import 'package:smart_store/src/core/services/product_matching_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'widgets/document_preview_viewer.dart';
import 'widgets/ledger_header_bar.dart';

/// Screen for uploading supplier purchase bills (PDF or image).
///
/// Validates document formats, uploads securely to Supabase Storage,
/// invokes the Gemini Vision OCR service, runs the supplier and product matching engines,
/// and routes to the verification interface.
class PurchaseBillUploadScreen extends StatefulWidget {
  const PurchaseBillUploadScreen({super.key});

  @override
  State<PurchaseBillUploadScreen> createState() =>
      _PurchaseBillUploadScreenState();
}

class _PurchaseBillUploadScreenState extends State<PurchaseBillUploadScreen> {
  final _ocrService = OcrExtractionService.instance;
  final _matchingService = ProductMatchingService.instance;
  final _repository = DataRepository();

  XFile? _selectedFile;
  Uint8List? _fileBytes;
  String? _fileName;
  int _fileSizeBytes = 0;
  bool _isProcessing = false;
  String _processingStep = '';
  double _processingProgress = 0.0;
  String? _errorMessage;

  bool get _isPdf =>
      _fileName != null && _fileName!.toLowerCase().endsWith('.pdf');

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _pickFileWithPicker() async {
    try {
      setState(() => _errorMessage = null);
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );

      if (result != null && result.files.isNotEmpty) {
        final platformFile = result.files.single;
        final bytes = await platformFile.readAsBytes();

        if (bytes.length > 15 * 1024 * 1024) {
          setState(() {
            _errorMessage =
                'Selected file exceeds maximum allowed size of 15MB.';
          });
          return;
        }

        final xFile =
            (platformFile.path != null && platformFile.path!.isNotEmpty)
            ? XFile(platformFile.path!, name: platformFile.name)
            : XFile.fromData(
                bytes,
                name: platformFile.name,
                path: platformFile.name,
              );

        setState(() {
          _selectedFile = xFile;
          _fileBytes = bytes;
          _fileName = platformFile.name;
          _fileSizeBytes = bytes.length;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Failed to select file: $e');
    }
  }

  Future<void> _pickImageWithCamera() async {
    try {
      setState(() => _errorMessage = null);
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );

      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _selectedFile = picked;
          _fileBytes = bytes;
          _fileName = picked.name;
          _fileSizeBytes = bytes.length;
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Camera capture failed: $e');
    }
  }

  void _loadSampleInvoice() {
    setState(() {
      _errorMessage = null;
      _fileName = 'sample_wholesale_invoice.pdf';
      _fileSizeBytes = 245 * 1024;
      _fileBytes = Uint8List(0); // Virtual sample
      _selectedFile = XFile.fromData(
        Uint8List(0),
        name: 'sample_wholesale_invoice.pdf',
        path: 'sample_wholesale_invoice.pdf',
      );
    });
  }

  Future<void> _processAndExtract() async {
    if (_selectedFile == null) return;

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
      _processingStep = 'Uploading document to secure storage...';
      _processingProgress = 0.25;
    });

    try {
      final currentBranch = BranchService().currentBranch;

      // 1. Storage & AI OCR Extraction
      await Future.delayed(const Duration(milliseconds: 300));
      setState(() {
        _processingStep = 'Extracting invoice details with Gemini AI Vision...';
        _processingProgress = 0.50;
      });

      final extractionResult = await _ocrService.uploadAndExtract(
        file: _selectedFile!,
        originalFileName: _fileName,
        branch: currentBranch,
      );

      final extractedData =
          extractionResult['extraction'] as Map<String, dynamic>;

      // 2. Fetch inventory and suppliers for matching
      setState(() {
        _processingStep = 'Matching suppliers and catalog items...';
        _processingProgress = 0.75;
      });

      final suppliers = await _repository.getSuppliers();
      final inventory = await _repository.getInventory(branch: currentBranch);

      // Match Supplier
      final extractedSupplier =
          extractedData['supplier'] as Map<String, dynamic>? ?? {};
      final supplierBusinessOrName =
          (extractedSupplier['business_name']?.toString().trim().isNotEmpty ??
              false)
          ? extractedSupplier['business_name']?.toString()
          : extractedSupplier['name']?.toString();
      final supplierMatch = _matchingService.matchSupplier(
        gstin: extractedSupplier['gstin']?.toString(),
        name: supplierBusinessOrName,
        existingSuppliers: suppliers,
      );

      // Match Line Items
      final rawItems = (extractedData['items'] as List? ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      final matchedItems = _matchingService.matchItems(
        extractedItems: rawItems,
        inventoryItems: inventory,
      );

      // 3. Duplicate Invoice Detection
      setState(() {
        _processingStep = 'Checking duplicate invoice records...';
        _processingProgress = 0.90;
      });

      final extractedInvoice =
          extractedData['invoice'] as Map<String, dynamic>? ?? {};
      final invoiceNo = extractedInvoice['invoice_number']?.toString();
      final supplierId = supplierMatch['supplier']?['id']?.toString();

      final duplicateRecord = await _ocrService.checkDuplicateInvoice(
        supplierId: supplierId,
        invoiceNo: invoiceNo,
        branch: currentBranch,
      );

      setState(() {
        _processingStep = 'Ready for verification!';
        _processingProgress = 1.0;
      });

      await Future.delayed(const Duration(milliseconds: 250));

      if (!mounted) return;

      // Route to Purchase Verification Screen with extracted payload
      context.push(
        '/purchase/bill-verify',
        extra: {
          'fileBytes': _fileBytes,
          'fileName': _fileName ?? _selectedFile!.name,
          'mimeType':
              extractionResult['mimeType']?.toString() ??
              (_isPdf ? 'application/pdf' : 'image/jpeg'),
          'publicUrl': extractionResult['publicUrl'],
          'extractionRecordId': extractionResult['extractionRecordId'],
          'extractedData': extractedData,
          'supplierMatch': supplierMatch,
          'matchedItems': matchedItems,
          'duplicateRecord': duplicateRecord,
          'branch': currentBranch,
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _errorMessage = 'Extraction error: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  void _clearSelectedFile() {
    setState(() {
      _selectedFile = null;
      _fileBytes = null;
      _fileName = null;
      _fileSizeBytes = 0;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLedgerHeaderColor,
      body: Column(
        children: [
          const LedgerHeaderBar(
            title: 'Purchase Bill Upload (OCR)',
            icon: Icons.document_scanner_rounded,
          ),
          LedgerRoundedBody(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderBanner(),
                      const SizedBox(height: 24),
                      if (_errorMessage != null) _buildErrorBanner(),
                      if (_isProcessing) ...[
                        _buildProcessingCard(),
                        const SizedBox(height: 24),
                      ],
                      if (_selectedFile == null)
                        _buildUploadDropzone()
                      else
                        _buildSelectedFileCard(),
                      const SizedBox(height: 24),
                      _buildHowItWorksCard(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBanner() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.document_scanner_outlined,
              color: AppTheme.primary,
              size: 30,
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Automated Supplier Bill Processing',
                  style: GoogleFonts.outfit(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Upload supplier invoices in PDF or image format. Google Gemini AI Vision automatically extracts supplier data, items, quantities, and rates for your one-click verification.',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AppTheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Processing Notice',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.red.shade900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _errorMessage!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Colors.red.shade800,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _errorMessage = null),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadDropzone() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outlineVariant, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.secondaryContainer.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.cloud_upload_outlined,
              size: 48,
              color: AppTheme.secondary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Upload Supplier Purchase Bill',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppTheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Supported Formats: PDF, JPG, JPEG, PNG (Max 15MB)',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              ElevatedButton.icon(
                onPressed: _pickFileWithPicker,
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('Browse Files'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _pickImageWithCamera,
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: const Text('Capture Photo'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: _loadSampleInvoice,
            icon: const Icon(
              Icons.auto_awesome,
              size: 16,
              color: AppTheme.secondary,
            ),
            label: Text(
              'Or test with a sample Wholesale Clothing invoice',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedFileCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _isPdf
                      ? Colors.red.shade50
                      : AppTheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _isPdf ? Icons.picture_as_pdf : Icons.image,
                  color: _isPdf ? Colors.red.shade700 : AppTheme.primary,
                  size: 32,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fileName ?? 'Selected Document',
                      style: GoogleFonts.outfit(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Size: ${_formatFileSize(_fileSizeBytes)} • Status: Ready to Extract',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove & Choose Different File',
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: _isProcessing ? null : _clearSelectedFile,
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Preview container if image or PDF
          SizedBox(
            height: 220,
            child: DocumentPreviewViewer(
              fileBytes: _fileBytes,
              fileName: _fileName ?? 'Document',
              mimeType: _isPdf ? 'application/pdf' : 'image/jpeg',
            ),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 420;
              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _processAndExtract,
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: Text(
                        'Extract Bill Details with AI',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _isProcessing ? null : _clearSelectedFile,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isProcessing ? null : _clearSelectedFile,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 14),
                  ElevatedButton.icon(
                    onPressed: _isProcessing ? null : _processAndExtract,
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: Text(
                      'Extract Bill Details with AI',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProcessingCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.05),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  _processingStep,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              Text(
                '${(_processingProgress * 100).toInt()}%',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _processingProgress,
              minHeight: 8,
              backgroundColor: AppTheme.surfaceContainerLow,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppTheme.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHowItWorksCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How Automated Bill Processing Works',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          _buildStepRow(
            number: '1',
            title: 'Gemini Vision Extraction',
            description:
                'Advanced AI identifies invoice number, supplier GSTIN/name, line items, quantities, and rates.',
          ),
          const SizedBox(height: 12),
          _buildStepRow(
            number: '2',
            title: 'Intelligent Inventory Matching',
            description:
                'Items are automatically mapped via SKU, exact name, or fuzzy matching with confidence scores.',
          ),
          const SizedBox(height: 12),
          _buildStepRow(
            number: '3',
            title: 'Duplicate Check & User Verification',
            description:
                'System alerts if the bill was already entered. You review, edit, or quick-create products.',
          ),
          const SizedBox(height: 12),
          _buildStepRow(
            number: '4',
            title: 'Explicit Confirmation Updates Stock',
            description:
                'Stock is only credited to inventory upon your final confirmation, maintaining an exact audit trail.',
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow({
    required String number,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppTheme.primary.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
