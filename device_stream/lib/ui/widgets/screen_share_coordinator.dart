import 'dart:io';
import 'package:flutter/material.dart';
import '../../models/device_kind.dart';

import '../../controllers/screen_share_controller.dart';
import '../screens/screen_viewer_screen.dart';
import 'dialog_details.dart';
import 'messages.dart';
import 'screen_share_graphic.dart';

/// Shows the permission prompt and the viewer page for screen sharing, from
/// any tab. It listens to the three small notifiers it needs, not to the page.
class ScreenShareCoordinator extends StatefulWidget {
  const ScreenShareCoordinator({super.key, required this.controller, required this.child, this.peerKind = DeviceKind.unknown});
  final ScreenShareController controller;
  final Widget child;
  final DeviceKind peerKind;

  @override
  State<ScreenShareCoordinator> createState() => _ScreenShareCoordinatorState();
}

class _ScreenShareCoordinatorState extends State<ScreenShareCoordinator> {
  ScreenShareController get _c => widget.controller;
  DialogRoute<bool>? _promptRoute;
  PageRoute<void>? _viewerRoute;

  @override
  void initState() {
    super.initState();
    _c.prompt.addListener(_onPrompt);
    _c.state.addListener(_onState);
    _c.notice.addListener(_onNotice);
  }

  @override
  void dispose() {
    _c.prompt.removeListener(_onPrompt);
    _c.state.removeListener(_onState);
    _c.notice.removeListener(_onNotice);
    super.dispose();
  }

  void _onPrompt() {
    final prompt = _c.prompt.value;
    final old = _promptRoute;
    if (prompt == null) {
      // The request ended on its own; close its dialog without answering.
      if (old != null && old.isActive) old.navigator?.removeRoute(old);
      _promptRoute = null;
      return;
    }
    if (old != null || !mounted) return;
    final route = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PromptDialog(prompt: prompt, peerKind: widget.peerKind),
    );
    _promptRoute = route;
    Navigator.of(context, rootNavigator: true).push(route).then((allow) {
      if (!identical(_promptRoute, route)) return;
      _promptRoute = null;
      _c.answer(allow ?? false);
    });
  }

  void _onState() {
    if (!mounted) return;
    final viewing = _c.state.value == ScreenShareState.viewing;
    final route = _viewerRoute;
    if (viewing && route == null) {
      final next = MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ScreenViewerScreen(controller: _c, peer: _c.peer),
      );
      _viewerRoute = next;
      Navigator.of(context).push(next).then((_) {
        if (identical(_viewerRoute, next)) _viewerRoute = null;
      });
    } else if (!viewing && route != null) {
      _viewerRoute = null;
      if (route.isActive) route.navigator?.removeRoute(route);
    }
  }

  void _onNotice() {
    final message = _c.notice.value;
    if (message != null && mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PromptDialog extends StatelessWidget {
  const _PromptDialog({required this.prompt, required this.peerKind});
  final ScreenPrompt prompt;
  final DeviceKind peerKind;

  @override
  Widget build(BuildContext context) {
    final offer = prompt.kind == ScreenPromptKind.offer;
    return AlertDialog(
      scrollable: true,
      title: DialogHeading(
        icon: Icons.screen_share_outlined,
        title: offer ? 'Show their screen?' : 'Share your screen?',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          ScreenShareGraphic(height: 88, source: DeviceKind.local, viewer: peerKind, reverse: offer),
          Text(prompt.peer, style: Theme.of(context).textTheme.titleSmall,
            maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(offer
              ? 'This device wants to show its screen here. It can only be viewed, not controlled.'
              : Platform.isWindows
                ? 'This device asks to view your primary display. Everything visible on that display may be shared. You can stop at any time.'
                : 'This device asks to see your screen. Android will ask you to confirm, and a notification stays visible while it is shared. You can stop at any time.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Decline')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Allow')),
      ],
    );
  }
}
