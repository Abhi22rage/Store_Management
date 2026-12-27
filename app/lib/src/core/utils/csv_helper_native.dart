import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

void downloadCSV({required String content, required String filename}) async {
  try {
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$filename';
    final file = File(filePath);
    await file.writeAsString(content, flush: true);

    final xFile = XFile(filePath, mimeType: 'text/csv');
    await SharePlus.instance.share(ShareParams(files: [xFile], subject: 'Smart Counter Export'));
  } catch (e) {
    debugPrint('Native CSV download failed: $e');
    throw Exception('Failed to export CSV: $e');
  }
}

void downloadBinaryFile({
  required List<int> bytes,
  required String filename,
  required String mimeType,
}) async {
  try {
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$filename';
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);

    final xFile = XFile(filePath, mimeType: mimeType);
    await SharePlus.instance.share(ShareParams(files: [xFile], subject: filename));
  } catch (e) {
    debugPrint('Native binary download failed: $e');
    throw Exception('Failed to export file: $e');
  }
}

Future<String?> saveCSVToFile({required String content, required String filename}) async {
  try {
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$filename';
    final file = File(filePath);
    await file.writeAsString(content, flush: true);
    return filePath;
  } catch (e) {
    debugPrint('Native CSV save failed: $e');
    return null;
  }
}
