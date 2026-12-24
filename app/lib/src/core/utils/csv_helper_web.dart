import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

void _triggerBrowserDownload(web.Blob blob, String filename) {
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = filename
    ..style.display = 'none';

  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();

  // Delay revoking so browsers finish starting the download stream reliably.
  unawaited(
    Future<void>.delayed(
      const Duration(seconds: 2),
      () => web.URL.revokeObjectURL(url),
    ),
  );
}

void downloadCSV({required String content, required String filename}) {
  // Include UTF-8 BOM so Excel preserves currency symbols (₹) cleanly.
  final bytes = Uint8List.fromList(utf8.encode('\uFEFF$content')).toJS;
  final blob = web.Blob(
    [bytes].toJS,
    web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
  );
  _triggerBrowserDownload(blob, filename);
}

void downloadBinaryFile({
  required List<int> bytes,
  required String filename,
  required String mimeType,
}) {
  final jsBytes = Uint8List.fromList(bytes).toJS;
  final blob = web.Blob(
    [jsBytes].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  _triggerBrowserDownload(blob, filename);
}
