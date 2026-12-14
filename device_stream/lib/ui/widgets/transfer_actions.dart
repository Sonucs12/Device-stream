import 'package:flutter/material.dart';

import 'busy_button.dart';

/// Two evenly sized actions per row on normal phones, one on narrow screens.
class TransferActionGrid extends StatelessWidget {
  const TransferActionGrid({super.key, required this.children, this.minColumnWidth = 116});

  final List<Widget> children;
  final double minColumnWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const gap = 8.0;
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns = children.length > 1 && constraints.maxWidth >= (2 * minColumnWidth * scale + gap) ? 2 : 1;
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final child in children)
                SizedBox(width: width, child: child),
            ],
          );
        },
      );
}

/// Neutral label, teal outline icon and subtle border in both themes.
class TransferOutlineButton extends StatelessWidget {
  const TransferOutlineButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final BusyAction? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return BusyButton(
      kind: ButtonKind.outlined,
      label: label,
      icon: icon,
      iconColor: colors.primary,
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.onSurface,
        side: BorderSide(color: colors.outlineVariant),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }
}
