import 'dart:async';

import 'pdf_title_stub.dart'
    if (dart.library.js_interop) 'pdf_title_web.dart' as impl;

/// Manages temporary document-title overrides for web PDF print/save flows.
///
/// On Chrome/Chromium, `iframe.contentWindow.print()` for a PDF blob returns
/// immediately while Print Preview opens asynchronously. Restoring the page
/// title in a synchronous `finally` block reverts it to `'Smart Counter'`
/// before Print Preview reads it for "Save as PDF". Instead, the title stays
/// overridden until Print Preview closes (user interaction, focus return after
/// blur, `afterprint`, or fallback timeout).
class PdfTitleController {
  PdfTitleController({
    required String Function() getTitle,
    required void Function(String title) setTitle,
    void Function()? attachListeners,
    void Function()? detachListeners,
    Duration fallbackDelay = const Duration(seconds: 90),
    Duration focusRestoreDelay = const Duration(milliseconds: 800),
    Duration afterPrintDelay = const Duration(milliseconds: 500),
    Duration minInteractionDelay = const Duration(milliseconds: 400),
  })  : _getTitle = getTitle,
        _setTitle = setTitle,
        _attachListeners = attachListeners,
        _detachListeners = detachListeners,
        _fallbackDelay = fallbackDelay,
        _focusRestoreDelay = focusRestoreDelay,
        _afterPrintDelay = afterPrintDelay,
        _minInteractionDelay = minInteractionDelay;

  final String Function() _getTitle;
  final void Function(String title) _setTitle;
  final void Function()? _attachListeners;
  final void Function()? _detachListeners;
  final Duration _fallbackDelay;
  final Duration _focusRestoreDelay;
  final Duration _afterPrintDelay;
  final Duration _minInteractionDelay;

  String? _originalTitle;
  int _activeSessionId = 0;
  Timer? _fallbackTimer;
  Timer? _delayedRestoreTimer;
  bool _sawBlur = false;
  Stopwatch? _sinceActionFinished;

  Future<T> run<T>(
    String title,
    Future<T> Function() action, {
    bool deferRestore = true,
  }) async {
    final sessionId = ++_activeSessionId;
    _cancelPendingRestore();

    final current = _getTitle();
    if (_originalTitle == null && current.isNotEmpty) {
      _originalTitle = current;
    }
    if (title.isNotEmpty) {
      _setTitle(title);
    }

    try {
      final result = await action();
      if (sessionId == _activeSessionId) {
        if (deferRestore) {
          _scheduleDeferredRestore(sessionId);
        } else {
          restoreIfActive(sessionId);
        }
      }
      return result;
    } catch (_) {
      restoreIfActive(sessionId);
      rethrow;
    }
  }

  void _cancelPendingRestore() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _delayedRestoreTimer?.cancel();
    _delayedRestoreTimer = null;
    _detachListeners?.call();
    _sawBlur = false;
    _sinceActionFinished = null;
  }

  void _scheduleDeferredRestore(int sessionId) {
    _cancelPendingRestore();
    _sinceActionFinished = Stopwatch()..start();
    _attachListeners?.call();
    _fallbackTimer = Timer(_fallbackDelay, () => restoreIfActive(sessionId));
  }

  void notifyBlur() {
    _sawBlur = true;
    _delayedRestoreTimer?.cancel();
    _delayedRestoreTimer = null;
  }

  void notifyFocus() {
    final elapsed = _sinceActionFinished?.elapsed ?? Duration.zero;
    if (!_sawBlur && elapsed < const Duration(milliseconds: 1500)) return;
    _scheduleDelayedRestore(_focusRestoreDelay);
  }

  void notifyAfterPrint() {
    final elapsed = _sinceActionFinished?.elapsed ?? Duration.zero;
    if (elapsed < const Duration(milliseconds: 800)) return;
    _scheduleDelayedRestore(_afterPrintDelay);
  }

  void notifyUserInteraction() {
    final elapsed = _sinceActionFinished?.elapsed ?? Duration.zero;
    if (elapsed < _minInteractionDelay) return;
    restoreIfActive(_activeSessionId);
  }

  void _scheduleDelayedRestore(Duration delay) {
    final sessionId = _activeSessionId;
    _delayedRestoreTimer?.cancel();
    _delayedRestoreTimer = Timer(delay, () => restoreIfActive(sessionId));
  }

  void restoreIfActive(int sessionId) {
    if (sessionId != _activeSessionId) return;
    _cancelPendingRestore();
    final previous = _originalTitle;
    _originalTitle = null;
    if (previous != null && previous.isNotEmpty) {
      _setTitle(previous);
    }
  }
}

/// Temporarily sets the browser document title during web PDF print/save
/// so "Save as PDF" defaults to `<title>.pdf` instead of the app shell title.
Future<T> withPdfDocumentTitle<T>(
  String title,
  Future<T> Function() action,
) {
  return impl.runWithPdfDocumentTitle(title, action);
}
