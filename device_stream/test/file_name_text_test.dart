import 'package:device_stream/ui/widgets/file_name_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('file name stays on one line and preserves the full tooltip',
      (tester) async {
    const name = 'A-very-long-video-filename-that-does-not-fit-on-one-line.mkv';
    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: platform),
        home: const Scaffold(
          body: SizedBox(width: 120, child: FileNameText(name)),
        ),
      ));
      final text = tester.widget<Text>(find.text(name));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, name);
      expect(tester.takeException(), isNull);
    }
  });
}
