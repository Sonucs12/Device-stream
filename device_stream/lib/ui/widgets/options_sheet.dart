import 'package:flutter/material.dart';

class Option<T> {
  const Option(this.value, this.label, {this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// A scrollable list of choices, used by every menu in the player.
Future<T?> showOptions<T>(
  BuildContext context, {
  required String title,
  required List<Option<T>> options,
  T? selected,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final option in options)
                ListTile(
                  leading: option.icon == null ? null : Icon(option.icon),
                  title: Text(option.label),
                  trailing: option.value == selected
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, option.value),
                ),
            ],
          ),
        ),
      ),
    );
