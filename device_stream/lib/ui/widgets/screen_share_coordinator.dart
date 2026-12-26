import 'dart:io';
import 'package:flutter/material.dart';
import '../../models/device_kind.dart';
import '../../services/windows_alerts.dart';

import '../../controllers/remote_control_controller.dart';
import '../../controllers/screen_share_controller.dart';
import '../screens/screen_viewer_screen.dart';
import 'dialog_details.dart';
import 'messages.dart';
import 'screen_share_graphic.dart';

/// Coordinate screen consent and viewer across tabs.
class ScreenShareCoordinator extends StatefulWidget {
  const ScreenShareCoordinator({super.key, required this.controller, required this.control, required this.child, this.peerKind = DeviceKind.unknown});
  final ScreenShareController controller;
  final RemoteControlController control;
  final Widget child;
  final DeviceKind peerKind;

  @override
  State<ScreenShareCoordinator> createState() => _ScreenShareCoordinatorState();
}

class _ScreenShareCoordinatorState extends State<ScreenShareCoordinator> {
  ScreenShareController get _c => widget.controller;
  DialogRoute<bool>? _promptRoute;
  PageRoute<void>? _viewerRoute;
  DialogRoute<bool>? _controlRoute;
  RemoteControlController get _k => widget.control;

  @override
  void initState() {
    super.initState();
    _c.prompt.addListener(_onPrompt);
    _c.state.addListener(_onState);
    _c.notice.addListener(_onNotice);
    _k.prompt.addListener(_onControlPrompt);
    _k.notice.addListener(_onControlNotice);
  }

  @override
  void dispose() {
    _c.prompt.removeListener(_onPrompt);
    _c.state.removeListener(_onState);
    _c.notice.removeListener(_onNotice);
    _k.prompt.removeListener(_onControlPrompt);
    _k.notice.removeListener(_onControlNotice);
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
    WindowsAlerts.show('${prompt.peer} sent a screen sharing request. Open MyStream to review.', page: 'review');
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
        builder: (_) => ScreenViewerScreen(controller: _c, control: _k, peer: _c.peer,
          dragScrolls: Platform.isAndroid && widget.peerKind == DeviceKind.computer),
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

  void _onControlPrompt() {
    final peer = _k.prompt.value;
    final old = _controlRoute;
    if (peer == null) {
      if (old != null && old.isActive) old.navigator?.removeRoute(old);
      _controlRoute = null;
      return;
    }
    if (old != null || !mounted) return;
    final route = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ControlDialog(peer: peer),
    );
    WindowsAlerts.show('$peer requested remote control. Open MyStream to review.', page: 'review');
    _controlRoute = route;
    Navigator.of(context, rootNavigator: true).push(route).then((allow) {
      if (!identical(_controlRoute, route)) return;
      _controlRoute = null;
      _k.answer(allow ?? false);
    });
  }

  void _onControlNotice() {
    final message = _k.notice.value;
    if (message != null && mounted) showMessage(context, message);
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
              ? 'This device wants to show its screen here. You can ask to control it afterwards.'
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

class _ControlDialog extends StatelessWidget {
  const _ControlDialog({required this.peer});
  final String peer;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const DialogHeading(icon: Icons.touch_app_outlined, title: 'Allow control?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(peer, style: Theme.of(context).textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        Text(Platform.isWindows
            ? 'This device asks to use the mouse and keyboard on this PC. It can open, type and change anything on the shared display. You can stop at any time.'
            : 'This device asks to tap, swipe, press Back and Home, and type on this phone. It can open and change anything you can, except password fields. You can stop at any time.'),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Decline')),
      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Allow control')),
    ],
  );
}
