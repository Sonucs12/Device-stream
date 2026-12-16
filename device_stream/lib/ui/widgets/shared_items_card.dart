import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/shared_item.dart';
import 'file_icon.dart';
import 'file_name_text.dart';

/// Shared visual treatment for the default selection and each device's
/// customized selection. Uses the same surface tokens in both themes.
class SharedItemsCard extends StatelessWidget {
  const SharedItemsCard({super.key, required this.label, required this.items});

  final String label;
  final List<SharedItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final folderColor = theme.brightness == Brightness.dark
        ? Colors.amber.shade300 : Colors.amber.shade800;
    return RepaintBoundary(child: Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          )),
          if (items.isEmpty)
            Text('No files selected', style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            )),
          for (final item in items)
            Row(
              spacing: 10,
              children: [
                Icon(item.isDirectory ? LucideIcons.folder : fileIcon(item.name),
                  size: 22, color: item.isDirectory ? folderColor : colors.primary),
                Expanded(child: FileNameText(item.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ))),
              ],
            ),
        ],
      ),
    ));
  }
}
