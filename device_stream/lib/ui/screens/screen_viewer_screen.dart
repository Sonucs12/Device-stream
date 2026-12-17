import 'package:flutter/material.dart';

import '../../controllers/screen_share_controller.dart';
import '../widgets/screen_frame_view.dart';

/// The other device's live screen. Leaving this page stops the session.
class ScreenViewerScreen extends StatelessWidget {
  const ScreenViewerScreen({super.key, required this.controller, required this.peer});
  final ScreenShareController controller;
  final String peer;

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) { if (didPop) controller.stop(); },
    child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(peer, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Stop viewing',
            icon: const Icon(Icons.stop_screen_share_outlined),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      body: SafeArea(child: ScreenFrameView(controller: controller)),
    ),
  );
}
