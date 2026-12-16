import 'package:flutter/material.dart';

import 'smooth_scroll.dart';

/// Shared edge-aligned scrollbar for a bounded list. The list supplies its
/// own inner padding; the scrollbar spans the full viewport, not that padding.
class EdgeScrollArea extends StatelessWidget {
  const EdgeScrollArea({super.key, required this.builder});
  final Widget Function(BuildContext, ScrollController) builder;

  @override
  Widget build(BuildContext context) => SmoothScroll(
    builder: (context, controller) => ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      // The dialog/card already owns the safe area. Do not let the
      // scrollbar painter inherit a second screen-edge inset.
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
