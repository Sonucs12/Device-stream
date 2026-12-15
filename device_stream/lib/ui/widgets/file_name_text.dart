import 'package:flutter/material.dart';

/// Compact filename for list rows and selection dialogs. The tooltip retains
/// the original name for mouse hover or a long press on a touch device.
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
