import 'package:flutter/material.dart';

import 'busy_button.dart';

/// One-shot, theme-aware acknowledgement. Only the tick animates, not the
/// surrounding card or any transfer progress widgets.
class SendSuccessCard extends StatelessWidget {
  const SendSuccessCard({super.key, required this.count, required this.onMore});
  final int count;
  final BusyAction? onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
          RepaintBoundary(child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero : const Duration(milliseconds: 520),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Transform.scale(
              scale: .65 + .35 * value,
              child: Opacity(opacity: value, child: child),
            ),
            child: SizedBox.square(dimension: 88, child: Stack(
              alignment: Alignment.center,
              children: [
                Container(width: 88, height: 88, decoration: BoxDecoration(
                  shape: BoxShape.circle, color: c.primary.withValues(alpha: .08))),
                Container(width: 70, height: 70, decoration: BoxDecoration(
                  shape: BoxShape.circle, color: c.primary.withValues(alpha: .15))),
                CircleAvatar(radius: 26, backgroundColor: c.primary,
                  child: Icon(Icons.check_rounded, size: 34, color: c.onPrimary)),
              ],
            )),
          )),
          Text('$count ${count == 1 ? 'file' : 'files'} sent successfully',
            textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700)),
          BusyButton(kind: ButtonKind.outlined, label: 'Send more files',
            icon: Icons.add, onPressed: onMore),
        ]),
      ),
    );
  }
}
