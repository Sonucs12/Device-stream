import 'package:flutter/material.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
    this.compactTrailing = false,
    this.spacing = 12,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final Widget? subtitle;
  final Widget? trailing;
  /// Keeps a 48px header action target without increasing the title row height.
  final bool compactTrailing;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overlayAction = compactTrailing && trailing != null;
    final content = Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Icon(icon, color: theme.colorScheme.primary, size: 23),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (overlayAction)
                      const SizedBox(width: 32)
                    else if (trailing != null) trailing!,
                  ],
                ),
                if (subtitle != null) subtitle!,
              ],
            ),
            ...children,
          ],
        ),
    );
    return Card(
      child: overlayAction
          ? Stack(
              children: [
                content,
                // The action uses the card padding for its touch target.
                // Its 23px icon lines up with the normal header icon.
                PositionedDirectional(
                  end: 4,
                  top: 4,
                  width: 48,
                  height: 48,
                  child: trailing!,
                ),
              ],
            )
          : content,
    );
  }
}
