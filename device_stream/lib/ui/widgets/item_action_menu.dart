import 'package:flutter/material.dart';

import 'app_bottom_sheet.dart';

class ItemMenuAction<T> {
  const ItemMenuAction(this.value, this.label, this.icon, {this.description});
  final T value;
  final String label;
  final IconData icon;
  final String? description;
}

/// One theme-aware, cursor-anchored desktop menu and touch bottom sheet.
/// Callers supply only metadata, allowed actions and their own callbacks.
Future<T?> showItemActionMenu<T>(
  BuildContext context, {
  required String title,
  required String subtitle,
  required IconData icon,
  Widget? leading,
  required List<ItemMenuAction<T>> actions,
  Offset? position,
}) {
  if (actions.isEmpty) return Future<T?>.value();
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  Widget header(bool large) => _ItemHeader(
    title: title, subtitle: subtitle, icon: icon, large: large, leading: leading,
  );
  if (position != null) {
    final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final point = overlay.globalToLocal(position);
    return showMenu<T>(
      context: context,
      position: RelativeRect.fromSize(Rect.fromLTWH(point.dx, point.dy, 1, 1), overlay.size),
      color: colors.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: colors.shadow.withValues(alpha: .24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      constraints: const BoxConstraints(minWidth: 248, maxWidth: 320),
      items: [
        PopupMenuItem<T>(
          enabled: false,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: header(false),
        ),
        const PopupMenuDivider(height: 10),
        for (final action in actions)
          PopupMenuItem<T>(
            value: action.value,
            height: 42,
            mouseCursor: SystemMouseCursors.click,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(spacing: 12, children: [
              Icon(action.icon, size: 20, color: colors.primary),
              Expanded(child: Text(action.label, style: theme.textTheme.bodyMedium)),
            ]),
          ),
      ],
    );
  }
  return showAppBottomSheet<T>(
    context: context, maxWidth: 480, backgroundColor: colors.surfaceContainerHigh,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        primary: true,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), child: header(true)),
            for (final action in actions)
              ListTile(
                mouseCursor: SystemMouseCursors.click,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                leading: Icon(action.icon, color: colors.primary),
                title: Text(action.label),
                subtitle: action.description == null ? null : Text(action.description!),
                onTap: () => Navigator.pop(sheetContext, action.value),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ItemHeader extends StatelessWidget {
  const _ItemHeader({required this.title, required this.subtitle, required this.icon, required this.large, this.leading});
  final String title;
  final String subtitle;
  final IconData icon;
  final bool large;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(spacing: 12, children: [
      Container(
        width: large ? 48 : 38, height: large ? 48 : 38,
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        foregroundDecoration: leading == null ? null : BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.outline.withValues(alpha: .65)),
        ),
        clipBehavior: Clip.antiAlias,
        child: leading ?? Icon(icon, size: large ? 26 : 22, color: colors.onSecondaryContainer),
      ),
      Expanded(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text(title, maxLines: large ? 2 : 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurface, fontWeight: FontWeight.w600)),
          Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      )),
    ]);
  }
}
