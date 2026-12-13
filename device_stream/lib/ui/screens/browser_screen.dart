import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/browser_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import '../widgets/empty_state.dart';
import '../remote_image.dart';
import '../widgets/entry_tile.dart';
import 'image_screen.dart';
import 'player_screen.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({
    super.key,
    required this.client,
    required this.transfers,
  });

  final RemoteClient client;
  final TransferController transfers;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final _browser = BrowserController(widget.client);

  @override
  void dispose() {
    _browser.dispose();
    super.dispose();
  }

  void _open(RemoteEntry entry) {
    if (entry.isDirectory) {
      _browser.open(entry);
    } else if (entry.kind == MediaKind.other) {
      _download(entry);
    } else if (entry.kind == MediaKind.image) {
      final images = _browser.entries
          .where((e) => !e.isDirectory && e.kind == MediaKind.image)
          .toList();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ImageScreen(
            client: widget.client,
            images: images,
            initialIndex: images.indexOf(entry),
            onDownload: widget.transfers.add,
          ),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerScreen(client: widget.client, entry: entry),
        ),
      );
    }
  }

  Future<void> _download(RemoteEntry entry) async {
    final message = await widget.transfers.add(widget.client, entry);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _browser,
      builder: (context, _) => PopScope(
        canPop: _browser.isRoot,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _browser.up();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(_browser.title),
            actions: [
              IconButton(
                onPressed: _browser.refresh,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
            ],
          ),
          body: _body(),
        ),
      ),
    );
  }

  Widget _body() {
    if (_browser.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _browser.error;
    if (error != null) return EmptyState(Icons.error_outline, error);
    if (_browser.entries.isEmpty) {
      return const EmptyState(Icons.folder_off, 'This folder is empty.');
    }
    return ListView.builder(
      itemCount: _browser.entries.length,
      itemBuilder: (_, i) {
        final entry = _browser.entries[i];
        return EntryTile(
          key: ValueKey(entry.path),
          entry: entry,
          onOpen: () => _open(entry),
          onDownload: () => _download(entry),
          thumbnail: !entry.isDirectory && entry.kind == MediaKind.image
              ? ResizeImage(remoteImage(widget.client, entry), width: 144)
              : null,
        );
      },
    );
  }
}
