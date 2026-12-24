Future<T> runWithPdfDocumentTitle<T>(
  String title,
  Future<T> Function() action,
) =>
    action();
