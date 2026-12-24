import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

Widget buildPlatformPdfViewer({
  required String url,
  required String fileName,
  required double zoomScale,
  required TransformationController transformationController,
  VoidCallback? onDoubleTap,
}) {
  return _NetworkPdfPreview(
    url: url,
    fileName: fileName,
    transformationController: transformationController,
    onDoubleTap: onDoubleTap,
  );
}

class _NetworkPdfPreview extends StatefulWidget {
  final String url;
  final String fileName;
  final TransformationController transformationController;
  final VoidCallback? onDoubleTap;

  const _NetworkPdfPreview({
    required this.url,
    required this.fileName,
    required this.transformationController,
    this.onDoubleTap,
  });

  @override
  State<_NetworkPdfPreview> createState() => _NetworkPdfPreviewState();
}

class _NetworkPdfPreviewState extends State<_NetworkPdfPreview> {
  late final Future<List<Uint8List>> _pagesFuture;

  @override
  void initState() {
    super.initState();
    _pagesFuture = _loadAndRasterizePages();
  }

  Future<List<Uint8List>> _loadAndRasterizePages() async {
    final uri = Uri.parse(widget.url);
    final data = await NetworkAssetBundle(uri).load(widget.url);
    final bytes = data.buffer.asUint8List();
    if (bytes.isEmpty) {
      throw StateError('PDF file is empty');
    }

    final pages = <Uint8List>[];
    await for (final page in Printing.raster(bytes, dpi: 150)) {
      pages.add(await page.toPng());
    }
    if (pages.isEmpty) {
      throw StateError('No pages found in PDF');
    }
    return pages;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Uint8List>>(
      future: _pagesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.picture_as_pdf_outlined,
                    size: 52,
                    color: Colors.red.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Unable to render PDF preview in app',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.fileName,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final uri = Uri.tryParse(widget.url);
                      if (uri != null) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open PDF Externally'),
                  ),
                ],
              ),
            ),
          );
        }

        final pages = snapshot.data!;
        return LayoutBuilder(
          builder: (context, constraints) {
            return GestureDetector(
              onDoubleTap: widget.onDoubleTap,
              child: InteractiveViewer(
                transformationController: widget.transformationController,
                constrained: false,
                panEnabled: true,
                scaleEnabled: true,
                minScale: 0.5,
                maxScale: 4.0,
                boundaryMargin: const EdgeInsets.all(200),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    maxWidth: constraints.maxWidth,
                    minHeight: constraints.maxHeight,
                  ),
                  child: Column(
                    mainAxisAlignment: pages.length == 1
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    children: [
                      for (var i = 0; i < pages.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppTheme.outlineVariant,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.08,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.memory(
                                  pages[i],
                                  fit: BoxFit.contain,
                                ),
                              ),
                              if (pages.length > 1) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: AppTheme.outlineVariant,
                                    ),
                                  ),
                                  child: Text(
                                    'Page ${i + 1} of ${pages.length}',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

