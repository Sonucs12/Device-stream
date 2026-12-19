import 'package:flutter/material.dart';

import '../../controllers/remote_control_controller.dart';

/// Typing and buttons for the controlled device.
Future<void> showControlKeys(BuildContext context, RemoteControlController control) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ControlKeys(control: control),
    );

class _ControlKeys extends StatefulWidget {
  const _ControlKeys({required this.control});
  final RemoteControlController control;

  @override
  State<_ControlKeys> createState() => _ControlKeysState();
}

class _ControlKeysState extends State<_ControlKeys> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Leaving control closes the sheet with it.
    widget.control.state.addListener(_changed);
  }

  void _changed() {
    if (widget.control.state.value != RemoteControlState.controlling && mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    widget.control.state.removeListener(_changed);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    if (_text.text.isEmpty) return;
    widget.control.sendText(_text.text);
    _text.clear();
    _focus.requestFocus();
  }

  Widget _key(String name, Widget child, [String? tooltip]) => Tooltip(
    message: tooltip ?? name,
    child: OutlinedButton(onPressed: () => widget.control.sendKey(name), child: child),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(spacing: 8, children: [
          Expanded(child: _key('nav-back', const Icon(Icons.arrow_back), 'Back')),
          Expanded(child: _key('nav-home', const Icon(Icons.circle_outlined), 'Home')),
          Expanded(child: _key('nav-recents', const Icon(Icons.crop_square), 'Recents')),
        ]),
        Row(spacing: 8, children: [
          Expanded(child: TextField(
            controller: _text,
            focusNode: _focus,
            autofocus: true,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.send,
            decoration: const InputDecoration(hintText: 'Type here, then send', border: OutlineInputBorder()),
            onSubmitted: (_) => _send(),
          )),
          IconButton.filled(tooltip: 'Send text', onPressed: _send, icon: const Icon(Icons.send)),
        ]),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          _key('backspace', const Icon(Icons.backspace_outlined), 'Backspace'),
          _key('enter', const Icon(Icons.keyboard_return), 'Enter'),
          _key('tab', const Icon(Icons.keyboard_tab), 'Tab'),
          _key('escape', const Text('Esc')),
          _key('left', const Icon(Icons.arrow_left)),
          _key('up', const Icon(Icons.arrow_drop_up)),
          _key('down', const Icon(Icons.arrow_drop_down)),
          _key('right', const Icon(Icons.arrow_right)),
          _key('pageup', const Icon(Icons.keyboard_double_arrow_up), 'Page up'),
          _key('pagedown', const Icon(Icons.keyboard_double_arrow_down), 'Page down'),
        ]),
      ],
    )),
  );
}
