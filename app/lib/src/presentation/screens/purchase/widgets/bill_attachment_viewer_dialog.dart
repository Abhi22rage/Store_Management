import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bill_pdf_frame_stub.dart'
    if (dart.library.js_interop) 'bill_pdf_frame_web.dart'
    as pdf_view;

bool isPdfAttachment(String url, {String? fileName}) {
  final path =
      Uri.tryParse(url)?.path.toLowerCase() ??
      url.split('?').first.toLowerCase();
  if (path.endsWith('.pdf')) return true;
  if (path.endsWith('.png') ||
      path.endsWith('.jpg') ||
      path.endsWith('.jpeg') ||
      path.endsWith('.webp')) {
    return false;
  }

  final cleanName = (fileName ?? '').trim().toLowerCase();
  return cleanName.endsWith('.pdf');
}

String attachmentDisplayName(String url, {String? fileName}) {
  final explicit = (fileName ?? '').trim();
  if (explicit.isNotEmpty) return explicit;

  final path = Uri.tryParse(url)?.path ?? url.split('?').first;
  final segs = path.split('/').where((s) => s.isNotEmpty).toList();
  if (segs.isNotEmpty) {
    return Uri.decodeComponent(segs.last);
  }
  return isPdfAttachment(url) ? 'Invoice.pdf' : 'Bill_Image';
}

/// Shows an attached PNG/JPEG image or PDF file inside an in-app modal viewer.
Future<void> showBillAttachmentViewerDialog(
  BuildContext context, {
  required String url,
  required String title,
  String? fileName,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) =>
        BillAttachmentViewerDialog(url: url, title: title, fileName: fileName),
  );
}

class BillAttachmentViewerDialog extends StatefulWidget {
  final String url;
  final String title;
  final String? fileName;

  const BillAttachmentViewerDialog({
    super.key,
    required this.url,
    required this.title,
    this.fileName,
  });

  @override
  State<BillAttachmentViewerDialog> createState() =>
      _BillAttachmentViewerDialogState();
}

class _BillAttachmentViewerDialogState
    extends State<BillAttachmentViewerDialog> {
  static const double _minScale = 0.5;
  static const double _maxScale = 4.0;
  static const double _zoomStep = 0.25;

  final TransformationController _transformController =
      TransformationController();
  double _zoomScale = 1.0;

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final nextScale = _transformController.value.getMaxScaleOnAxis().clamp(
      _minScale,
      _maxScale,
    );
    if ((nextScale - _zoomScale).abs() > 0.01 && mounted) {
      setState(() => _zoomScale = nextScale);
    }
  }

  void _setZoom(double target) {
    final clamped = target.clamp(_minScale, _maxScale);
    setState(() => _zoomScale = clamped);
    _transformController.value = clamped == 1.0
        ? Matrix4.identity()
        : Matrix4.diagonal3Values(clamped, clamped, 1.0);
  }

  void _zoomIn() => _setZoom(_zoomScale + _zoomStep);

  void _zoomOut() => _setZoom(_zoomScale - _zoomStep);

  void _resetZoom() => _setZoom(1.0);

  void _toggleDoubleTapZoom() {
    if (_zoomScale > 1.05) {
      _resetZoom();
    } else {
      _setZoom(2.5);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPdf = isPdfAttachment(widget.url, fileName: widget.fileName);
    final resolvedName = attachmentDisplayName(
      widget.url,
      fileName: widget.fileName,
    );
    final zoomPct = '${(_zoomScale * 100).round()}%';

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920, maxHeight: 760),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                border: Border(
                  bottom: BorderSide(color: AppTheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isPdf
                          ? Colors.red.shade50
                          : AppTheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isPdf
                            ? Colors.red.shade100
                            : AppTheme.outlineVariant,
                      ),
                    ),
                    child: Icon(
                      isPdf
                          ? Icons.picture_as_pdf_rounded
                          : Icons.image_outlined,
                      size: 20,
                      color: isPdf
                          ? Colors.red.shade700
                          : AppTheme.categoryBadgeText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                            color: AppTheme.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          resolvedName,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppTheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.open_in_new_rounded, size: 19),
                    tooltip: 'Open externally',
                    onPressed: () async {
                      final uri = Uri.tryParse(widget.url);
                      if (uri != null) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // Zoom Toolbar (works for both PDF and Image attachments)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: AppTheme.outlineVariant),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.zoom_out_rounded, size: 20),
                    tooltip: 'Zoom Out',
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoomScale > _minScale + 0.01 ? _zoomOut : null,
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: _resetZoom,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 58),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Text(
                        zoomPct,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.zoom_in_rounded, size: 20),
                    tooltip: 'Zoom In',
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoomScale < _maxScale - 0.01 ? _zoomIn : null,
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(Icons.restart_alt_rounded, size: 20),
                    tooltip: 'Reset Zoom',
                    visualDensity: VisualDensity.compact,
                    onPressed: (_zoomScale - 1.0).abs() > 0.01
                        ? _resetZoom
                        : null,
                  ),
                ],
              ),
            ),
            // Document / Image Body
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(18),
                ),
                child: Container(
                  color: Colors.grey.shade100,
                  width: double.infinity,
                  child: isPdf
                      ? pdf_view.buildPlatformPdfViewer(
                          url: widget.url,
                          fileName: resolvedName,
                          zoomScale: _zoomScale,
                          transformationController: _transformController,
                          onDoubleTap: _toggleDoubleTapZoom,
                        )
                      : GestureDetector(
                          onDoubleTap: _toggleDoubleTapZoom,
                          child: InteractiveViewer(
                            transformationController: _transformController,
                            panEnabled: true,
                            scaleEnabled: true,
                            minScale: _minScale,
                            maxScale: _maxScale,
                            child: Center(
                              child: Image.network(
                                widget.url,
                                fit: BoxFit.contain,
                                loadingBuilder: (context, child, progress) {
                                  if (progress == null) return child;
                                  return const Center(
                                    child: CircularProgressIndicator(),
                                  );
                                },
                                errorBuilder: (_, _, _) => Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.broken_image_outlined,
                                        size: 48,
                                        color: AppTheme.outline,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Unable to load image preview',
                                        style: GoogleFonts.inter(
                                          color: AppTheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
