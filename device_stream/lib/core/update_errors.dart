import 'dart:async';
import 'dart:io';

/// Translate native and Dart updater failures into short, actionable notices.
/// Never expose the raw native error, URL or local path to the interface.
String updateErrorMessage(Object error, {bool installing = false, bool cached = false}) {
  final detail = error.toString().toLowerCase();
  if (error is SocketException || error is TimeoutException ||
      detail.contains('11001') || detail.contains('no such host') ||
      detail.contains('failed host lookup') || detail.contains('unknown host') ||
      detail.contains('name resolution') || detail.contains('network(') ||
      detail.contains('no network') || detail.contains('network is unreachable') ||
      detail.contains('connection refused') || detail.contains('connection reset') ||
      detail.contains('timed out') || detail.contains('timeout')) {
    return 'Could not reach the update server. Check your internet and try again.';
  }
  if (detail.contains('damaged') || detail.contains('checksum') ||
      detail.contains('hash mismatch') || detail.contains('corrupt')) {
    return 'The update file could not be verified. Download it again.';
  }
  if (detail.contains('not enough space') || detail.contains('disk full') ||
      detail.contains('no space left') || detail.contains('insufficient storage')) {
    return 'Not enough storage for the update. Free some space and retry.';
  }
  if (detail.contains('available update changed') || detail.contains('cached update is missing') ||
      detail.contains('check for updates again')) {
    return 'Check for updates again, then retry.';
  }
  if (installing) {
    return cached
        ? 'Could not install the update. Your download is saved; try again.'
        : 'Could not install the update. Try again.';
  }
  return 'Could not download the update. Try again.';
}
