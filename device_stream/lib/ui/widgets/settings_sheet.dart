import 'package:flutter/material.dart';

import 'dialog_details.dart';
import 'app_bottom_sheet.dart';

/// Shared layout for device and feature settings sheets. The drag handle
/// supplies the top inset, so the content starts without extra top padding.
Future<void> showSettingsSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  Listenable? listenable,
  Listenable? dismissListenable,
  bool Function()? shouldDismiss,
  required List<Widget> Function(BuildContext context) children,
}) => showAppBottomSheet<void>(
  context: context,
  dismissListenable: dismissListenable,
  shouldDismiss: shouldDismiss,
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      primary: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: _SettingsSheetContent(icon: icon, title: title, listenable: listenable, children: children),
    ),
  ),
);

class _SettingsSheetContent extends StatelessWidget {
  const _SettingsSheetContent({required this.icon, required this.title, this.listenable, required this.children});
  final IconData icon;
  final String title;
  final Listenable? listenable;
  final List<Widget> Function(BuildContext) children;
  @override
  Widget build(BuildContext context) {
    Widget content(BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            DialogHeading(icon: icon, title: title),
            ...children(context),
          ],
        );
    final source = listenable;
    return source == null ? content(context) :
      ListenableBuilder(listenable: source, builder: (context, _) => content(context));
  }
}
