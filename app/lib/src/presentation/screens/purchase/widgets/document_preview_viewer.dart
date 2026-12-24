import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

/// Professional, interactive document preview viewer for uploaded invoices & purchase bills.
///
/// Supports images and PDF documents with zoom, pan, rotation, and fullscreen inspection.
class DocumentPreviewViewer extends StatefulWidget {
  final Uint8List? fileBytes;
  final String? fileUrl;
  final String fileName;
  final String mimeType;
  final VoidCallback? onExpand;

  const DocumentPreviewViewer({
    super.key,
    this.fileBytes,
    this.fileUrl,
    required this.fileName,
    required this.mimeType,
    this.onExpand,
  });

  @override
  State<DocumentPreviewViewer> createState() => _DocumentPreviewViewerState();
}

class _DocumentPreviewViewerState extends State<DocumentPreviewViewer> {
  final TransformationController _transformController = TransformationController();
  int _rotationQuarterTurns = 0;
  double _currentScale = 1.0;

  bool get _isPdf =>
      widget.mimeType.toLowerCase().contains('pdf') || widget.fileName.toLowerCase().endsWith('.pdf');

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _zoomIn() {
    setState(() {
      _currentScale = (_currentScale + 0.25).clamp(0.5, 4.0);
      _transformController.value = Matrix4.diagonal3Values(_currentScale, _currentScale, 1.0);
    });
  }

  void _zoomOut() {
    setState(() {
      _currentScale = (_currentScale - 0.25).clamp(0.5, 4.0);
      _transformController.value = Matrix4.diagonal3Values(_currentScale, _currentScale, 1.0);
    });
  }

  void _resetZoom() {
    setState(() {
      _currentScale = 1.0;
      _rotationQuarterTurns = 0;
      _transformController.value = Matrix4.identity();
    });
  }

  void _rotate() {
    setState(() {
      _rotationQuarterTurns = (_rotationQuarterTurns + 1) % 4;
    });
  }

  void _openFullScreenModal() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 850),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.outlineVariant)),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                      color: _isPdf ? Colors.red.shade700 : AppTheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.fileName,
                        style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: DocumentPreviewViewer(
                  fileBytes: widget.fileBytes,
                  fileUrl: widget.fileUrl,
                  fileName: widget.fileName,
                  mimeType: widget.mimeType,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Toolbar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: Colors.white,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _isPdf ? Colors.red.shade50 : AppTheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isPdf ? Icons.picture_as_pdf : Icons.receipt_long,
                        size: 14,
                        color: _isPdf ? Colors.red.shade700 : AppTheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isPdf ? 'PDF BILL' : 'INVOICE IMAGE',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _isPdf ? Colors.red.shade800 : AppTheme.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppTheme.onSurfaceVariant),
                  ),
                ),
                // Zoom & rotation controls apply to image previews only; PDF cards stay fixed
                if (!_isPdf) ...[
                  IconButton(
                    tooltip: 'Zoom In',
                    icon: const Icon(Icons.zoom_in, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoomIn,
                  ),
                  IconButton(
                    tooltip: 'Zoom Out',
                    icon: const Icon(Icons.zoom_out, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoomOut,
                  ),
                  IconButton(
                    tooltip: 'Rotate 90°',
                    icon: const Icon(Icons.rotate_right, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: _rotate,
                  ),
                  IconButton(
                    tooltip: 'Reset Zoom',
                    icon: const Icon(Icons.restart_alt, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: _resetZoom,
                  ),
                ],
                IconButton(
                  tooltip: 'Expand Fullscreen',
                  icon: const Icon(Icons.fullscreen, size: 20),
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onExpand ?? _openFullScreenModal,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.outlineVariant),
          // Viewer Body
          Expanded(
            child: Container(
              color: Colors.grey.shade100,
              alignment: Alignment.center,
              child: _buildDocumentContent(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentContent() {
    if (_isPdf && (widget.fileBytes == null || widget.fileBytes!.isEmpty) && (widget.fileUrl == null || widget.fileUrl!.isEmpty)) {
      return _buildPdfPlaceholder();
    }

    Widget contentWidget;

    if (widget.fileBytes != null && widget.fileBytes!.isNotEmpty) {
      if (_isPdf) {
        // PDF with bytes: show sleek PDF document card with inspect option
        contentWidget = _buildPdfDocumentCard();
      } else {
        contentWidget = Image.memory(
          widget.fileBytes!,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => _buildFallbackMessage('Unable to render image bytes'),
        );
      }
    } else if (widget.fileUrl != null && widget.fileUrl!.isNotEmpty) {
      if (_isPdf) {
        contentWidget = _buildPdfDocumentCard();
      } else {
        contentWidget = Image.network(
          widget.fileUrl!,
          fit: BoxFit.contain,
          loadingBuilder: (ctx, child, progress) {
            if (progress == null) return child;
            return const Center(child: CircularProgressIndicator());
          },
          errorBuilder: (context, error, stackTrace) => _buildFallbackMessage('Unable to load document from URL'),
        );
      }
    } else {
      contentWidget = _buildFallbackMessage('No bill document attached');
    }

    if (_isPdf) {
      return Center(child: contentWidget);
    }

    return RotatedBox(
      quarterTurns: _rotationQuarterTurns,
      child: InteractiveViewer(
        transformationController: _transformController,
        minScale: 0.5,
        maxScale: 4.0,
        child: Center(child: contentWidget),
      ),
    );
  }

  Widget _buildPdfDocumentCard() {
    return SingleChildScrollView(
      child: Container(
        width: 300,
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.picture_as_pdf, size: 36, color: Colors.red.shade700),
            ),
            const SizedBox(height: 10),
            Text(
              widget.fileName,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'PDF Source Document',
                style: GoogleFonts.inter(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfPlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.picture_as_pdf_outlined, size: 54, color: Colors.red.shade400),
        const SizedBox(height: 12),
        Text('PDF Document Attached', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('Preview rendered during extraction', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
      ],
    );
  }

  Widget _buildFallbackMessage(String message) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.broken_image_outlined, size: 48, color: AppTheme.outlineVariant),
        const SizedBox(height: 12),
        Text(message, style: GoogleFonts.inter(color: AppTheme.onSurfaceVariant, fontSize: 13)),
      ],
    );
  }
}
