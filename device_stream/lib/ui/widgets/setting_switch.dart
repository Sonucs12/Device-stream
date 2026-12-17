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
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        mouseCursor: onChanged == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            // Keep the toggle at the title, regardless of description length.
            // Title-only rows remain centered within the touch target.
            crossAxisAlignment: description == null || description.isEmpty
                ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: settingsRowTitleStyle(context),
                    ),
                    if (description != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: settingsRowSubtitleStyle(context),
                      ),
                    ],
                  ],
                ),
              ),
              // Slightly shorter visual track, without reducing the tap area.
              Transform.scale(
                scaleY: 0.92,
                transformHitTests: false,
                child: Switch(value: value, onChanged: onChanged),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
