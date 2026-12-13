import 'dart:io';

import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../models/remote_entry.dart';
import '../../services/thumbnail_cache.dart';

/// The small picture of a remote image, with [fallback] while it loads.
class RemoteThumbnail extends StatefulWidget {
  const RemoteThumbnail({
    super.key,
    required this.client,
    required this.entry,
    required this.fallback,
  });

  final RemoteClient client;
  final RemoteEntry entry;
  final Widget fallback;

  @override
  State<RemoteThumbnail> createState() => _RemoteThumbnailState();
}

class _RemoteThumbnailState extends State<RemoteThumbnail> {
  File? _file;

  @override
  void initState() {
    super.initState();
    _file = ThumbnailCache.instance.ready(widget.client, widget.entry);
    if (_file == null) _load();
  }

  Future<void> _load() async {
    final file =
        await ThumbnailCache.instance.load(widget.client, widget.entry);
    if (mounted && file != null) setState(() => _file = file);
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null) return widget.fallback;
    return Image.file(
      file,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.fallback,
    );
  }
}
