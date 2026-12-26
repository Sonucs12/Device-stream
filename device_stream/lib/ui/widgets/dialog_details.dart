import 'package:flutter/material.dart';

import '../../services/windows_alerts.dart';
import 'heading_style.dart';

/// A left-aligned dialog heading matching the section card title.
class DialogHeading extends StatelessWidget {
  const DialogHeading({super.key, this.icon, required this.title, this.maxLines = 2});

  final IconData? icon;
  final String title;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Row(
        spacing: 12,
        children: [
          if (icon != null)
            Icon(icon, size: 24, color: Theme.of(context).colorScheme.primary),
          Expanded(
            child: Text(
              title,
              style: appHeadingStyle(context),
              textAlign: TextAlign.start,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
}

/// The same prominent six-digit code on both sides of a nearby pairing.
class VerificationCodePanel extends StatelessWidget {
  const VerificationCodePanel({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Text(
            'Verification code',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              code,
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontSize: 32,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared by file sharing, Watch, Receive files and Ecosystem.
class PairingVerificationDialog extends StatelessWidget {
  const PairingVerificationDialog({
    super.key,
    required this.deviceName,
    required this.code,
    this.approval = false,
    this.description,
    this.onCancel,
  });

  final String deviceName;
  final String code;
  final bool approval;
  final String? description;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => DeviceApprovalDialog(
    title: approval ? 'Allow this device?' : 'Verify connection',
    icon: Icons.verified_user_outlined,
    deviceName: deviceName,
    description: description,
    approval: approval,
    onCancel: onCancel,
    instructions: approval
        ? 'Verify that both devices display the same code.'
        : 'Ask the other device to allow access if the code matches.',
    verification: VerificationCodePanel(code: code),
  );
}

class DeviceApprovalDialog extends StatelessWidget {
  const DeviceApprovalDialog({
    super.key,
    required this.title,
    required this.icon,
    required this.deviceName,
    required this.instructions,
    this.description,
    this.verification,
    this.approval = false,
    this.onCancel,
  });

  final String title, deviceName, instructions;
  final IconData icon;
  final String? description;
  final Widget? verification;
  final bool approval;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: AlertDialog(
      scrollable: true,
      title: DialogHeading(icon: icon, title: title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(spacing: 12, children: [
            Icon(Icons.devices_outlined, size: 28,
              color: Theme.of(context).colorScheme.primary),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(deviceName, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (description != null) Text(description!),
              ],
            )),
          ]),
          Text(instructions),
          if (verification != null) verification!,
          if (!approval) Row(spacing: 8, children: [
            const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const Expanded(child: Text('Waiting for approval…')),
            if (onCancel != null) TextButton(onPressed: onCancel, child: const Text('Cancel')),
          ]),
        ],
      ),
      actions: approval ? [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Deny')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Allow')),
      ] : null,
    ),
  );
}

/// Show PIN only for new pairing; dismiss its own route.
Future<T> withPairingVerification<T>(
  BuildContext context, {
  required String deviceName,
  required String code,
  required Future<T> Function() connect,
  VoidCallback? onCancel,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  late final DialogRoute<void> route;
  route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PairingVerificationDialog(deviceName: deviceName, code: code,
      onCancel: onCancel == null ? null : () {
        onCancel();
        if (navigator.mounted && route.isActive) navigator.removeRoute(route);
      }),
  );
  navigator.push(route);
  try {
    return await connect();
  } finally {
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}

 
/// Expire the approval dialog before the sender times out.
Future<bool> approveFileOffer(BuildContext context, {
  required String deviceName,
  required String code,
  String description = 'Wants to send you files.',
}) async {
  WindowsAlerts.show('$deviceName: $description Open MyStream to review.', page: 'review');
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<bool>(
    context: context, barrierDismissible: false,
    builder: (_) => PairingVerificationDialog(
      deviceName: deviceName, code: code, approval: true,
      description: description,
    ),
  );
  try {
    return await navigator.push(route).timeout(const Duration(seconds: 38),
      onTimeout: () => false) ?? false;
  } finally {
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}
