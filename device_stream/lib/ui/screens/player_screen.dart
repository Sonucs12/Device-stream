import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../client/remote_client.dart';
import '../../models/remote_entry.dart';

/// Plays audio or video straight from the host, without saving it.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.client, required this.entry});

  final RemoteClient client;
  final RemoteEntry entry;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player = Player();
  late final VideoController _video;
  late final StreamSubscription<String> _errors;

  @override
  void initState() {
    super.initState();
    _video = VideoController(_player);
    _errors = _player.stream.error.listen((message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Playback problem: $message')),
      );
    });
    _player.open(
      Media(
        widget.client.fileUri(widget.entry.path).toString(),
        httpHeaders: widget.client.headers,
      ),
    );
  }

  @override
  void dispose() {
    _errors.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.entry.name)),
      body: Video(controller: _video),
    );
  }
}
