import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/screen_share_controller.dart';
import '../widgets/screen_frame_view.dart';

/// The other device's live screen. Leaving this page stops the session.
/// On a phone, the fullscreen button turns to landscape and hides the bars.
class ScreenViewerScreen extends StatefulWidget {
  const ScreenViewerScreen({super.key, required this.controller, required this.peer});
  final ScreenShareController controller;
  final String peer;

  @override
  State<ScreenViewerScreen> createState() => _ScreenViewerScreenState();
}

class _ScreenViewerScreenState extends State<ScreenViewerScreen> {
  // Only the buttons listen to this, so toggling never touches the frame view.
  final _full = ValueNotifier<bool>(false);
  final _phone = Platform.isAndroid;

  void _setFull(bool value) {
    if (!_phone || _full.value == value) return;
    _full.value = value;
    if (value) {
      SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _restore();
    }
  }

  void _restore() {
    // An empty list gives the orientation choice back to the system.
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    if (_full.value) _restore();
    _full.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _full,
    builder: (context, full, _) => PopScope(
      // Back first leaves fullscreen, then ends the session.
      canPop: !full,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          widget.controller.stop();
        } else {
          _setFull(false);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: full ? null : AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(widget.peer, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            _SmoothButton(controller: widget.controller),
            if (_phone) IconButton(
              tooltip: 'Fullscreen',
              icon: const Icon(Icons.fullscreen),
              onPressed: () => _setFull(true),
            ),
            IconButton(
              tooltip: 'Stop viewing',
              icon: const Icon(Icons.stop_screen_share_outlined),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
        body: Stack(children: [
          Positioned.fill(child: SafeArea(
            top: !full, bottom: !full, left: !full, right: !full,
            child: ScreenFrameView(controller: widget.controller),
          )),
          if (full) Positioned(
            top: 8, right: 8,
            child: SafeArea(child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
              _SmoothButton(controller: widget.controller, tonal: true),
              IconButton.filledTonal(
                tooltip: 'Exit fullscreen',
                icon: const Icon(Icons.fullscreen_exit),
                onPressed: () => _setFull(false),
              ),
            ])),
          ),
        ]),
      ),
    ),
  );
}

/// Switches the 2 second smoothing buffer. Only this button listens to it.
class _SmoothButton extends StatelessWidget {
  const _SmoothButton({required this.controller, this.tonal = false});
  final ScreenShareController controller;
  final bool tonal;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: controller.smooth,
    builder: (context, on, _) {
      final tooltip = on ? 'Smooth video on (2 s delay)' : 'Smooth video (2 s delay)';
      const off = Icon(Icons.slow_motion_video_outlined);
      const onIcon = Icon(Icons.slow_motion_video);
      void toggle() => controller.setSmooth(!on);
      return tonal
          ? IconButton.filledTonal(tooltip: tooltip, isSelected: on, icon: off, selectedIcon: onIcon, onPressed: toggle)
          : IconButton(tooltip: tooltip, isSelected: on, icon: off, selectedIcon: onIcon, onPressed: toggle);
    },
  );
}
