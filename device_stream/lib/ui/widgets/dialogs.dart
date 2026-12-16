import 'package:flutter/material.dart';

import 'app_text_field.dart';
import 'dialog_details.dart';

/// Returns true only if the user presses [action].
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  String cancel = 'Cancel',
  String? detail,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: DialogHeading(title: title),
      content: detail == null ? Text(message) : Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Tooltip(message: detail, child: Text(detail,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall)),
          Text(message),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// Asks for one line of text. Returns null if cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  required String initial,
}) {
  var text = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: DialogHeading(title: title),
      content: AppTextField(
        initialValue: initial,
        autofocus: true,
        onChanged: (value) => text = value,
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
