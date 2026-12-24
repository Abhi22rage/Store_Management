import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'pdf_title_helper.dart';

void Function()? _activeDetach;

final PdfTitleController _controller = PdfTitleController(
  getTitle: () => web.document.title,
  setTitle: (title) => web.document.title = title,
  attachListeners: () {
    _activeDetach?.call();

    late final web.EventListener onAfterPrint;
    late final web.EventListener onBlur;
    late final web.EventListener onFocus;
    late final web.EventListener onInteraction;

    onAfterPrint = (web.Event _) {
      _controller.notifyAfterPrint();
    }.toJS;

    onBlur = (web.Event _) {
      _controller.notifyBlur();
    }.toJS;

    onFocus = (web.Event _) {
      _controller.notifyFocus();
    }.toJS;

    onInteraction = (web.Event _) {
      _controller.notifyUserInteraction();
    }.toJS;

    web.window.addEventListener('afterprint', onAfterPrint);
    web.window.addEventListener('blur', onBlur);
    web.window.addEventListener('focus', onFocus);
    web.window.addEventListener('pointerdown', onInteraction, true.toJS);
    web.window.addEventListener('keydown', onInteraction, true.toJS);

    _activeDetach = () {
      web.window.removeEventListener('afterprint', onAfterPrint);
      web.window.removeEventListener('blur', onBlur);
      web.window.removeEventListener('focus', onFocus);
      web.window.removeEventListener('pointerdown', onInteraction, true.toJS);
      web.window.removeEventListener('keydown', onInteraction, true.toJS);
    };
  },
  detachListeners: () {
    _activeDetach?.call();
    _activeDetach = null;
  },
);

Future<T> runWithPdfDocumentTitle<T>(
  String title,
  Future<T> Function() action,
) {
  return _controller.run(title, action);
}
