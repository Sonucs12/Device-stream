import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

OverlayEntry? _current;

/// A small card that appears over the page and leaves by itself.
void showMessage(BuildContext context, String message, {bool error = false}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _current?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      error: error,
      onClose: () {
        if (_current != entry) return;
        entry.remove();
        _current = null;
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.message,
    required this.error,
    required this.onClose,
  });

  final String message;
  final bool error;
  final VoidCallback onClose;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(Duration(seconds: widget.error ? 6 : 3), widget.onClose);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final desktop = !Platform.isAndroid;
    final accent = widget.error ? colors.error : colors.primary;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Positioned(
      right: desktop ? 20 : 16,
      left: desktop ? null : 16,
      bottom: keyboard + (desktop ? 20 : 96),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 220),
        builder: (_, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 12),
            child: child,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Material(
            elevation: 8,
            color: colors.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: accent),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
              child: Row(
                mainAxisSize: desktop ? MainAxisSize.min : MainAxisSize.max,
                spacing: 12,
                children: [
                  Icon(
                    widget.error ? Icons.error : Icons.check_circle,
                    color: accent,
                  ),
                  Flexible(
                    fit: desktop ? FlexFit.loose : FlexFit.tight,
                    child: Text(widget.message),
                  ),
                  IconButton(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
