import 'package:flutter/material.dart';

/// Small shared renderer for offline guide prose. Only paired **markers**
/// are interpreted; surrounding text retains the inherited Material style.
class GuideText extends StatelessWidget {
  const GuideText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final matches = RegExp(r'\*\*([^*]+)\*\*').allMatches(text);
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in matches) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      spans.add(TextSpan(text: match.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
      start = match.end;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return Text.rich(TextSpan(children: spans));
  }
}
