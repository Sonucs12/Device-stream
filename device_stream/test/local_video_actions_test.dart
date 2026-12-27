import 'package:device_stream/models/local_video.dart';
import 'package:device_stream/ui/widgets/local_video_actions.dart';
import 'package:device_stream/ui/widgets/local_video_thumb.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const video = LocalVideo(id: 14, name: 'Clip.mp4', path: '/Movies/Clip.mp4',
      duration: Duration(seconds: 30), size: 1234, modified: 23);

  testWidgets('Watch menu shares the selected video and requires confirmation to delete',
      (tester) async {
    const channel = MethodChannel('devicestream/local_videos');
    final messenger = tester.binding.defaultBinaryMessenger;
    final actions = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'picture') return null;
      actions.add(call);
      return call.method == 'deleteVideo' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var plays = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 132, child: InkWell(
        onTap: () => plays++,
        child: Builder(builder: (context) => Stack(children: [
          const LocalVideoThumb(video: video),
          IconButton(
            tooltip: 'Video options',
            icon: const Icon(Icons.more_vert),
            onPressed: () => showLocalVideoActions(context, video),
          ),
        ])),
      )),
    ))));
    await tester.pumpAndSettle();

    Future<void> choose(String label) async {
      await tester.tap(find.byTooltip('Video options'));
      await tester.pumpAndSettle();
      expect(find.text('Clip.mp4'), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await choose('Share');
    expect(actions.single.method, 'shareVideo');
    expect(actions.single.arguments['path'], video.path);
    await choose('Delete');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(actions, hasLength(1));
    await choose('Delete');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(actions.last.method, 'deleteVideo');
    expect(actions.last.arguments['id'], video.id);
    expect(plays, 0);
  });
}
