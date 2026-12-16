import 'package:flutter/material.dart';

import 'busy_button.dart';

/// Two evenly sized actions per row on normal phones, one on narrow screens.
class TransferActionGrid extends StatelessWidget {
  const TransferActionGrid({super.key, required this.children, this.minColumnWidth = 116, this.maxColumns = 2, this.centerIncompleteRow = false});

  final List<Widget> children;
  final double minColumnWidth;
  final int maxColumns;
  final bool centerIncompleteRow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const gap = 8.0;
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          var columns = 1;
          for (var count = 2; count <= maxColumns && count <= children.length; count++) {
            if (constraints.maxWidth >= count * minColumnWidth * scale + (count - 1) * gap) {
              columns = count;
            }
          }
          // Four file-type buttons form either one row or a balanced 2×2 grid.
          if (maxColumns == 4 && children.length == 4 && columns == 3) columns = 2;
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            alignment: centerIncompleteRow ? WrapAlignment.center : WrapAlignment.start,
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
