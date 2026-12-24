import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

int _nextViewId = 0;

Widget buildPlatformPdfViewer({
  required String url,
  required String fileName,
  required double zoomScale,
  required TransformationController transformationController,
  VoidCallback? onDoubleTap,
}) {
  return _WebPdfIFrame(url: url, zoomScale: zoomScale);
}

class _WebPdfIFrame extends StatefulWidget {
  final String url;
  final double zoomScale;

  const _WebPdfIFrame({required this.url, required this.zoomScale});

  @override
  State<_WebPdfIFrame> createState() => _WebPdfIFrameState();
}

class _WebPdfIFrameState extends State<_WebPdfIFrame> {
  late final String _viewType;
  web.HTMLIFrameElement? _iframe;

  @override
  void initState() {
    super.initState();
    _viewType = 'bill-pdf-viewer-${_nextViewId++}';
    final targetUrl = widget.url;
    final initialPct = '${(widget.zoomScale * 100).round()}%';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final wrapper = web.HTMLDivElement()
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.overflow = 'auto'
        ..style.backgroundColor = '#F3F4F6';

      final iframe = web.HTMLIFrameElement()
        ..src = targetUrl
        ..style.border = 'none'
        ..style.display = 'block'
        ..style.margin = '0 auto'
        ..style.width = initialPct
        ..style.height = initialPct;

      _iframe = iframe;
      wrapper.append(iframe);
      return wrapper;
    });
  }

  @override
  void didUpdateWidget(covariant _WebPdfIFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zoomScale != widget.zoomScale && _iframe != null) {
      final pct = '${(widget.zoomScale * 100).round()}%';
      _iframe!.style.width = pct;
      _iframe!.style.height = pct;
    }
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
