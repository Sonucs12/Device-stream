import 'package:flutter/material.dart';

/// A green or grey dot followed by a status text.
class OnlineDot extends StatelessWidget {
  const OnlineDot({super.key, required this.online, required this.label});

  final bool online;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 6,
      children: [
        Icon(
          Icons.circle,
          size: 10,
          color: online ? Colors.green : Colors.grey,
        ),
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
