import 'package:flutter/material.dart';

import 'smooth_scroll.dart';

/// The common layout of a page: a heading and a centred, scrollable column.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    required this.children,
    this.maxWidth = 640,
    this.spacing = categoryGap,
  });

  static const double headerGap = 16;
  /// Separate different categories; use PageCardGroup for related cards.
  static const double categoryGap = 16;
  static const double cardGap = 6;

  final String title;
  final List<Widget> children;
  final double maxWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final platform = Theme.of(context).platform;
    final mobile = platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    // Expand the viewport, not the contents. A short page must not clip its
    // bouncing children at the original content height.
    return SizedBox.expand(
      child: SmoothScroll(
        builder: (context, controller) => SingleChildScrollView(
          controller: controller,
          padding: EdgeInsets.symmetric(horizontal: mobile ? 12 : 16, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: text.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: headerGap),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: spacing,
                      children: children,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A semantic group of related cards. PageBody separates this group from
/// other categories, while its own cards remain visually connected.
class PageCardGroup extends StatelessWidget {
  const PageCardGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PageBody.cardGap,
    children: children,
  );
}
