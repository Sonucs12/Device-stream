import 'package:flutter/material.dart';

import 'smooth_scroll.dart';

/// The common layout of a page: a heading and a centred, scrollable column.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    this.subtitle = '',
    required this.children,
    this.maxWidth = 640,
    this.spacing = 16,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final double maxWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Expand the viewport, not the contents. A short page must not clip its
    // bouncing children at the original content height.
    return SizedBox.expand(
      child: SmoothScroll(
        builder: (context, controller) => SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: spacing,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: text.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
