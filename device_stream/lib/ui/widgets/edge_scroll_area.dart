import 'package:flutter/material.dart';

import 'smooth_scroll.dart';

/// Align the scrollbar to the viewport, outside list padding.
class EdgeScrollArea extends StatelessWidget {
  const EdgeScrollArea({super.key, required this.builder});
  final Widget Function(BuildContext, ScrollController) builder;

  @override
  Widget build(BuildContext context) => SmoothScroll(
    builder: (context, controller) => ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      // Avoid a second safe-area inset for the scrollbar.
      child: MediaQuery.removePadding(
        context: context,
        removeLeft: true,
        removeRight: true,
        removeTop: true,
        removeBottom: true,
        child: RawScrollbar(
          controller: controller,
          thumbColor: Theme.of(context).colorScheme.outline,
          radius: const Radius.circular(4),
          thickness: 4,
          crossAxisMargin: 0,
          mainAxisMargin: 0,
          trackVisibility: false,
          scrollbarOrientation: ScrollbarOrientation.right,
          child: builder(context, controller),
        ),
      ),
    ),
  );
}
