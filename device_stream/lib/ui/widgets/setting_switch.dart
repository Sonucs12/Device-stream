import 'package:flutter/material.dart';

import 'settings_row_style.dart';
import 'listen_select.dart';

/// A switch beside a compact title and optional description.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
  });

  /// Bind to a single preference instead of rebuilding the containing card.
  static Widget listen({required String title, String? description,
    required Listenable listenable, required bool Function() select,
    required ValueChanged<bool>? onChanged}) => ListenSelect<bool>(
      listenable: listenable, select: select,
      builder: (context, value) => SettingSwitch(title: title, description: description,
        value: value, onChanged: onChanged),
    );

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final description = this.description;
    final titleStyle = settingsRowTitleStyle(context);
    final described = description != null && description.isNotEmpty;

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
                  // Optical top alignment: the visible M3 track starts about 9dp
                  // inside its 48dp target; text has its own font ascent inset.
                  padding: EdgeInsets.only(top: described ? 6 : 0),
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
              SizedBox(
                height: described ? kMinInteractiveDimension : null,
                child: Transform.scale(
                  scaleY: 0.92,
                  transformHitTests: false,
                  child: RepaintBoundary(child: Switch(value: value, onChanged: onChanged)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
