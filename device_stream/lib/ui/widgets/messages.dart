import 'package:flutter/material.dart';

/// The short notice at the bottom of the screen.
void showMessage(BuildContext context, String message, {bool error = false}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: error ? TextStyle(color: colors.onError) : null,
        ),
        backgroundColor: error ? colors.error : null,
      ),
    );
}
