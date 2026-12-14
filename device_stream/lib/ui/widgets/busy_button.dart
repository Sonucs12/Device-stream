import 'dart:async';

import 'package:flutter/material.dart';

/// A loading circle the size of an icon, in the colour of its surroundings.
class LoadingSpinner extends StatelessWidget {
  const LoadingSpinner({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: IconTheme.of(context).color,
        ),
      );
}

typedef BusyAction = FutureOr<void> Function();

/// Remembers that an action is still running, so that its button can show a
/// spinner and cannot be pressed twice.
mixin _RunsAction<T extends StatefulWidget> on State<T> {
  bool running = false;

  Future<void> run(BusyAction action) async {
    final result = action();
    if (result is! Future) return;
    setState(() => running = true);
    try {
      await result;
    } finally {
      if (mounted) setState(() => running = false);
    }
  }
}

enum ButtonKind { filled, tonal, outlined }

/// The app's button. It shows a spinner in place of its icon while the future
/// returned by [onPressed] is running, or while [busy] is true.
class BusyButton extends StatefulWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = ButtonKind.filled,
    this.busy = false,
    this.busyLabel,
    this.style,
    this.iconColor,
  });

  final String label;
  final BusyAction? onPressed;
  final IconData? icon;
  final ButtonKind kind;
  final bool busy;

  /// Replaces [label] while loading.
  final String? busyLabel;
  final ButtonStyle? style;
  final Color? iconColor;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> with _RunsAction {
  @override
  Widget build(BuildContext context) {
    final loading = running || widget.busy;
    final action = widget.onPressed;
    final onPressed =
        loading || action == null ? null : () => unawaited(run(action));
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (loading)
          const LoadingSpinner()
        else if (widget.icon != null)
          Icon(
            widget.icon,
            size: 18,
            color: onPressed == null ? null : widget.iconColor,
          ),
        Flexible(
          child: Text(
            loading ? widget.busyLabel ?? widget.label : widget.label,
          ),
        ),
      ],
    );
    return switch (widget.kind) {
      ButtonKind.filled =>
        FilledButton(style: widget.style, onPressed: onPressed, child: child),
      ButtonKind.tonal =>
        FilledButton.tonal(style: widget.style, onPressed: onPressed, child: child),
      ButtonKind.outlined =>
        OutlinedButton(style: widget.style, onPressed: onPressed, child: child),
    };
  }
}

/// The icon-only form of [BusyButton].
class BusyIconButton extends StatefulWidget {
  const BusyIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.size,
  });

  final IconData icon;
  final String tooltip;
  final BusyAction onPressed;
  final Color? color;
  final double? size;

  @override
  State<BusyIconButton> createState() => _BusyIconButtonState();
}

class _BusyIconButtonState extends State<BusyIconButton> with _RunsAction {
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed:
            running ? null : () => unawaited(run(widget.onPressed)),
        tooltip: widget.tooltip,
        color: widget.color,
        iconSize: widget.size,
        icon: running ? const LoadingSpinner() : Icon(widget.icon),
      );
}
