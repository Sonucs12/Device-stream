import 'package:flutter/material.dart';

typedef Destination = ({IconData icon, String label});

/// Desktop navigation. Narrower windows show icons only.
class SideBar extends StatelessWidget {
  const SideBar({
    super.key,
    required this.destinations,
    required this.selected,
    required this.onSelected,
    required this.expanded,
  });

  final List<Destination> destinations;
  final int selected;
  final ValueChanged<int> onSelected;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: expanded ? 220 : 76,
      child: ListView(
        padding: const EdgeInsets.all(10),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 16),
            child: Align(
              alignment:
                  expanded ? Alignment.centerLeft : Alignment.center,
              child: Image.asset('assets/logo.png', width: 40, height: 40),
            ),
          ),
          for (final (i, item) in destinations.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Tooltip(
                message: expanded ? '' : item.label,
                child: ListTile(
                  mouseCursor: SystemMouseCursors.click,
                  selected: i == selected,
                  selectedTileColor: colors.secondaryContainer,
                  selectedColor: colors.onSecondaryContainer,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  leading: Icon(item.icon),
                  title: expanded ? Text(item.label) : null,
                  onTap: () => onSelected(i),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
