import 'dart:io';

import 'package:flutter/material.dart';

/// Full width buttons on phones; centred buttons of natural width elsewhere.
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
