import 'package:flutter/material.dart';

import '../../models/local_video.dart';
import '../../services/local_video_library.dart';
import 'dialogs.dart';
import 'messages.dart';
import 'options_sheet.dart';

enum _Action { share, delete }

/// Share or delete one video from its options sheet.
Future<void> showLocalVideoActions(BuildContext context, LocalVideo video) async {
  final action = await showOptions<_Action>(
    context,
    title: video.name,
    options: [
      const Option(_Action.share, 'Share', icon: Icons.share_outlined),
      Option(_Action.delete, 'Delete', icon: Icons.delete_outline,
          iconColor: Theme.of(context).colorScheme.error),
    ],
  );
  if (!context.mounted || action == null) return;
  final deleting = action == _Action.delete;
  if (deleting && !await confirmDialog(context,
      title: 'Delete video?', detail: video.name,
      message: 'Permanently delete this video from this phone?',
      action: 'Delete')) return;
  try {
    final library = LocalVideoLibrary.instance;
    if (deleting) {
      await library.deleteVideo(video);
    } else {
      await library.shareVideo(video);
    }
  } catch (_) {
    if (context.mounted) {
      showMessage(context, deleting ? 'Could not delete this video.' :
          'Could not share this video.', error: true);
    }
  }
}

/// Shares the selected videos together. Returns true when the share sheet opened.
Future<bool> shareLocalVideos(BuildContext context, List<LocalVideo> videos) async {
  try {
    await LocalVideoLibrary.instance.shareVideos(videos);
    return true;
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not share these videos.', error: true);
    return false;
  }
}

/// Confirms, then deletes the selected videos. Returns true when they were deleted.
Future<bool> deleteLocalVideos(BuildContext context, List<LocalVideo> videos) async {
  final count = videos.length;
  if (!await confirmDialog(context,
      title: count == 1 ? 'Delete video?' : 'Delete $count videos?',
      detail: count == 1 ? videos.first.name : '$count selected videos',
      message: count == 1 ? 'Permanently delete this video from this phone?'
          : 'Permanently delete these videos from this phone?',
      action: 'Delete')) return false;
  try {
    return await LocalVideoLibrary.instance.deleteVideos(videos);
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not delete these videos.', error: true);
    return false;
  }
}
