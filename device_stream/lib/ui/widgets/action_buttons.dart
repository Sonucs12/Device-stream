import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

/// Full width buttons on phones; centred buttons of natural width elsewhere.
class ActionButtons extends StatelessWidget {
  const ActionButtons({super.key, required this.children, this.windowsRow = false});

  /// Opt in to equal-width desktop actions, falling back to wrapping in a narrow window.
  final bool windowsRow;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (windowsRow && defaultTargetPlatform == TargetPlatform.windows && children.length == 2) {
      return LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= 360 && constraints.hasBoundedWidth) {
          return Row(spacing: 10, children: [for (final child in children) Expanded(child: child)]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: children);
      });
    }
    if (Platform.isAndroid) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: children,
      );
    }
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: children,
      ),
    );
  }
}
