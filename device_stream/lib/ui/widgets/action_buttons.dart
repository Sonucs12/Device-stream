import 'dart:io';

import 'package:flutter/material.dart';

/// Full width buttons on phones; buttons of their natural width elsewhere.
class ActionButtons extends StatelessWidget {
  const ActionButtons({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: children,
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(spacing: 10, runSpacing: 10, children: children),
    );
  }
}
