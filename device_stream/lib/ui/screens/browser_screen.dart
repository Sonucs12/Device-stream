import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/browser_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import '../remote_image.dart';
import '../widgets/empty_state.dart';
import '../widgets/entry_tile.dart';
import '../widgets/messages.dart';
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
  bool? _grid;

  @override
  void dispose() {
    _browser.dispose();
    super.dispose();
  }

  List<RemoteEntry> _files(bool Function(RemoteEntry) test) =>
      _browser.entries.where((e) => !e.isDirectory && test(e)).toList();

  void _push(Widget screen) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => screen),
      );

  void _open(RemoteEntry entry) {
    if (entry.isDirectory) {
      _browser.open(entry);
      return;
    }
    switch (entry.kind) {
      case MediaKind.other:
        _download(entry);
      case MediaKind.image:
        final images = _files((e) => e.kind == MediaKind.image);
        _push(
          ImageScreen(
            client: widget.client,
            images: images,
            initialIndex: images.indexOf(entry),
            onDownload: widget.transfers.add,
          ),
        );
      case MediaKind.video || MediaKind.audio:
        final playlist = _files((e) => e.kind == entry.kind);
        _push(
          PlayerScreen(
            client: widget.client,
            playlist: playlist,
            subtitleFiles: _files((e) => isSubtitle(e.name)),
            initialIndex: playlist.indexOf(entry),
            onDownload: widget.transfers.add,
          ),
        );
    }
  }

  Future<void> _download(RemoteEntry entry) async {
    final message = await widget.transfers.add(widget.client, entry);
    if (mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final grid = _grid ?? MediaQuery.sizeOf(context).width >= 720;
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
                onPressed: () => setState(() => _grid = !grid),
                icon: Icon(grid ? Icons.view_list : Icons.grid_view),
                tooltip: grid ? 'List view' : 'Grid view',
              ),
              IconButton(
                onPressed: _browser.refresh,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
              IconButton(
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                icon: const Icon(Icons.close),
                tooltip: 'Disconnect',
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: TextField(
                  key: ValueKey(_browser.path),
                  onChanged: _browser.search,
                  decoration: const InputDecoration(
                    hintText: 'Search this folder',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              Expanded(child: _content(grid)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(bool grid) {
    if (_browser.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _browser.error;
    if (error != null) return EmptyState(Icons.error_outline, error);
    final entries = _browser.entries;
    if (entries.isEmpty) {
      return const EmptyState(Icons.folder_off, 'Nothing here.');
    }
    Widget tile(BuildContext _, int i) {
      final entry = entries[i];
      return EntryTile(
        key: ValueKey(entry.path),
        entry: entry,
        grid: grid,
        onOpen: () => _open(entry),
        onDownload: () => _download(entry),
        thumbnail: !entry.isDirectory && entry.kind == MediaKind.image
            ? ResizeImage(remoteImage(widget.client, entry), width: 360)
            : null,
      );
    }

    if (!grid) {
      return ListView.builder(itemCount: entries.length, itemBuilder: tile);
    }
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: entries.length,
      itemBuilder: tile,
    );
  }
}
