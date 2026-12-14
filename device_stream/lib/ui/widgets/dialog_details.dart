import 'package:flutter/material.dart';

/// A left-aligned dialog heading matching the section card title.
class DialogHeading extends StatelessWidget {
  const DialogHeading({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
        spacing: 12,
        children: [
          Icon(icon, size: 24, color: Theme.of(context).colorScheme.primary),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
              textAlign: TextAlign.start,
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
