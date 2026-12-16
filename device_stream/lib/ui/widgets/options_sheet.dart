import 'dart:math';

import 'package:flutter/material.dart';

import 'dialog_details.dart';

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
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (context) {
      final height = MediaQuery.sizeOf(context).height;
      final needed = ((options.length + 1) * row + extra) / height;
      final initial = min(needed, 0.6);
      return DraggableScrollableSheet(
        expand: false,
        snap: true,
        initialChildSize: initial,
        minChildSize: 0,
        maxChildSize: needed > initial ? 0.9 : initial,
        snapSizes: [initial],
        builder: (context, scroll) => ListView(
          controller: scroll,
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
    },
  );
}
