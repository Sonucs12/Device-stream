import 'package:flutter/material.dart';

import 'dialog_details.dart';

/// Shared layout for device and feature settings sheets. The drag handle
/// supplies the top inset, so the content starts without extra top padding.
Future<void> showSettingsSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required Listenable listenable,
  required List<Widget> Function(BuildContext context) children,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 640),
  isScrollControlled: true,
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: ListenableBuilder(
        listenable: listenable,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            DialogHeading(icon: icon, title: title),
            ...children(context),
          ],
        ),
      ),
    ),
  ),
);
