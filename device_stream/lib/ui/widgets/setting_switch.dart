import 'package:flutter/material.dart';

import 'settings_row_style.dart';

/// A switch beside a compact title and optional description.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final description = this.description;
    final titleStyle = settingsRowTitleStyle(context);
    final described = description != null && description.isNotEmpty;
    final alignment = described ? _titleSwitchInsets(context, title, titleStyle) : (title: 0.0, toggle: 0.0);
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        mouseCursor: onChanged == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            crossAxisAlignment: described ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            spacing: 12,
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: alignment.title),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: titleStyle,
                    ),
                    if (description != null && description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: settingsRowSubtitleStyle(context),
                      ),
                    ],
                  ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: alignment.toggle),
                child: SizedBox(
                  height: described ? kMinInteractiveDimension : null,
                  child: Transform.scale(
                    scaleY: 0.92,
                    transformHitTests: false,
                    child: Switch(value: value, onChanged: onChanged),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Align the painted track (centered inside Flutter's 48dp target) to the
/// first text line rather than aligning the top edges of their layout boxes.
/// Keep the entire touch target inside the row, including at large text sizes.
({double title, double toggle}) _titleSwitchInsets(
  BuildContext context, String title, TextStyle? style,
) {
  final painter = TextPainter(
    text: TextSpan(text: title.isEmpty ? ' ' : title,
      style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final delta = (kMinInteractiveDimension - painter.height) / 2;
  painter.dispose();
  return (title: delta > 0 ? delta : 0.0, toggle: delta < 0 ? -delta : 0.0);
}
