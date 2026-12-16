import 'package:flutter/material.dart';

/// Shared by the Send and Receive cards on the Transfers page.
class TransferDeviceList extends StatelessWidget {
  const TransferDeviceList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: [
        const Text('Connected devices', style: TextStyle(fontWeight: FontWeight.w600)),
        ...children,
      ],
    ),
  );
}

class TransferDeviceRow extends StatelessWidget {
  const TransferDeviceRow({super.key, required this.name, required this.status, required this.onTap});
  final String name;
  final String status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    visualDensity: const VisualDensity(vertical: -2),
    leading: const Icon(Icons.devices_other),
    title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(status),
    trailing: const Icon(Icons.chevron_right),
    enabled: onTap != null,
    onTap: onTap,
  );
}
