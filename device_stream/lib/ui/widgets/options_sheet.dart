import 'package:flutter/material.dart';

import 'dialog_details.dart';
import 'app_bottom_sheet.dart';

class Option<T> {
  const Option(this.value, this.label, {this.icon, this.iconColor});

  final T value;
  final String label;
  final IconData? icon;
  final Color? iconColor;
}

/// A list of choices in a bottom sheet, used by every menu. It can be swiped
/// closed; a long list scrolls first and then pulls the sheet down.
Future<T?> showOptions<T>(
  BuildContext context, {
  required String title,
  required List<Option<T>> options,
  IconData? headingIcon,
  T? selected,
}) {
  const row = 56.0;
  // Room for the drag handle and the bottom edge.
  const extra = 72.0;
  return showAppBottomSheet<T>(
    context: context,
    initialHeight: (options.length + 1) * row + extra,
    allowExpansion: false,
    maxWidth: 480,
    builder: (context) => ListView(
          primary: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: DialogHeading(icon: headingIcon, title: title),
            ),
            for (final option in options)
              ListTile(
                mouseCursor: SystemMouseCursors.click,
                leading: option.icon == null ? null : Icon(option.icon, color: option.iconColor),
                title: Text(option.label),
                trailing: option.value == selected
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, option.value),
              ),
          ],
    ),
  );
}
