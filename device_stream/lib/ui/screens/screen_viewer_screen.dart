import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/remote_control_controller.dart';
import '../../controllers/screen_share_controller.dart';
import '../widgets/screen_frame_view.dart';
import '../widgets/control_keys_sheet.dart';
import '../widgets/remote_control_button.dart';
import '../widgets/screen_quality_button.dart';

/// Live remote screen; leaving stops the session.
/// Phone fullscreen uses landscape and hides system bars.
class ScreenViewerScreen extends StatefulWidget {
  const ScreenViewerScreen({super.key, required this.controller, required this.control, required this.peer, this.dragScrolls = false});
  final ScreenShareController controller;
  final RemoteControlController control;
  final String peer;

  /// The shown device is a PC and this one has a touch screen.
  final bool dragScrolls;

  @override
  State<ScreenViewerScreen> createState() => _ScreenViewerScreenState();
}

class _ScreenViewerScreenState extends State<ScreenViewerScreen> {
  final _full = ValueNotifier<bool>(false);
  final _controls = ValueNotifier<bool>(true);
  final _phone = Platform.isAndroid;
  final _focus = FocusNode(debugLabel: 'remote control keys');

  static final _special = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.backspace: 'backspace', LogicalKeyboardKey.delete: 'delete',
    LogicalKeyboardKey.enter: 'enter', LogicalKeyboardKey.numpadEnter: 'enter',
    LogicalKeyboardKey.tab: 'tab', LogicalKeyboardKey.escape: 'escape',
    LogicalKeyboardKey.arrowLeft: 'left', LogicalKeyboardKey.arrowRight: 'right',
    LogicalKeyboardKey.arrowUp: 'up', LogicalKeyboardKey.arrowDown: 'down',
    LogicalKeyboardKey.pageUp: 'pageup', LogicalKeyboardKey.pageDown: 'pagedown',
    LogicalKeyboardKey.home: 'line-start', LogicalKeyboardKey.end: 'line-end',
  };

  /// A physical keyboard types on the controlled device while controlling.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (!widget.control.controlling || event is KeyUpEvent) return KeyEventResult.ignored;
    final name = _special[event.logicalKey];
    if (name != null) {
      widget.control.sendKey(name);
      return KeyEventResult.handled;
    }
    final keyboard = HardwareKeyboard.instance;
    final text = event.character;
    if (text == null || text.isEmpty || text.codeUnitAt(0) < 0x20 ||
        keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    widget.control.sendText(text);
    return KeyEventResult.handled;
  }
  // While controlling, touches go to the other device instead of zooming.
  late final Widget _frame = ValueListenableBuilder<RemoteControlState>(
    valueListenable: widget.control.state,
    builder: (context, state, _) {
      final on = state == RemoteControlState.controlling;
      return Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          key: const ValueKey('screen-viewer-tap-area'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _focus.requestFocus(),
          onTap: on ? null : () => _controls.value = !_controls.value,
          child: InteractiveViewer(
            minScale: 1, maxScale: 4,
            panEnabled: !on, scaleEnabled: !on,
            child: ScreenFrameView(controller: widget.controller,
              onInput: on ? widget.control.send : null,
              onScroll: on ? widget.control.sendScroll : null,
              dragScrolls: widget.dragScrolls),
          ),
        ),
      );
    },
  );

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
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    if (_full.value) _restore();
    _focus.dispose();
    _full.dispose();
    _controls.dispose();
    super.dispose();
  }

  Widget _toolbar(bool full) {
    if (full) {
      return Align(alignment: Alignment.topRight,
        child: Padding(padding: const EdgeInsets.all(8),
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            RemoteControlButton(control: widget.control, tonal: true),
            _KeyboardButton(control: widget.control, tonal: true),
            ScreenQualityButton(controller: widget.controller, tonal: true, dismissOnStop: true),
            IconButton.filledTonal(
              tooltip: 'Exit fullscreen', icon: const Icon(Icons.fullscreen_exit),
              onPressed: () => _setFull(false),
            ),
          ]),
        ),
      );
    }
    return Material(
      color: Colors.black.withValues(alpha: .78),
      child: Row(children: [
        BackButton(color: Colors.white, onPressed: () => Navigator.of(context).maybePop()),
        Expanded(child: Text(widget.peer, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white))),
        IconTheme(
          data: const IconThemeData(color: Colors.white),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            RemoteControlButton(control: widget.control),
            _KeyboardButton(control: widget.control),
            ScreenQualityButton(controller: widget.controller, dismissOnStop: true),
            if (_phone) IconButton(tooltip: 'Fullscreen',
              icon: const Icon(Icons.fullscreen), onPressed: () => _setFull(true)),
            IconButton(tooltip: 'Stop viewing',
              icon: const Icon(Icons.stop_screen_share_outlined),
              onPressed: () => Navigator.of(context).maybePop()),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _full,
    child: _frame,
    builder: (context, full, frame) => PopScope(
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
        body: Stack(children: [
          Positioned.fill(child: SafeArea(
            top: !full, bottom: !full, left: !full, right: !full,
            child: frame!,
          )),
          Positioned(top: 0, left: 0, right: 0,
            child: SafeArea(bottom: false, child: ValueListenableBuilder<bool>(
              valueListenable: _controls,
              child: RepaintBoundary(child: _toolbar(full)),
              builder: (context, visible, toolbar) => IgnorePointer(
                ignoring: !visible,
                child: ExcludeSemantics(excluding: !visible,
                  child: AnimatedOpacity(
                    opacity: visible ? 1 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero : const Duration(milliseconds: 150),
                    child: toolbar,
                  ),
                ),
              ),
            )),
          ),
        ]),
      ),
    ),
  );
}

/// Opens typing and phone buttons; shown only while controlling.
class _KeyboardButton extends StatelessWidget {
  const _KeyboardButton({required this.control, this.tonal = false});
  final RemoteControlController control;
  final bool tonal;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<RemoteControlState>(
    valueListenable: control.state,
    builder: (context, state, _) {
      if (state != RemoteControlState.controlling) return const SizedBox.shrink();
      const icon = Icon(Icons.keyboard_outlined);
      void open() => showControlKeys(context, control);
      return tonal
          ? IconButton.filledTonal(tooltip: 'Keyboard and buttons', icon: icon, onPressed: open)
          : IconButton(tooltip: 'Keyboard and buttons', icon: icon, onPressed: open);
    },
  );
}
