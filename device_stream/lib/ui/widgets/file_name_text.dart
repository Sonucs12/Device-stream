import 'package:flutter/material.dart';

/// Truncate filenames; show the full name in a tooltip.
class FileNameText extends StatelessWidget {
  const FileNameText(this.name, {super.key, this.style});

  final String name;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: name,
    child: Text(
      name,
      style: style,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
