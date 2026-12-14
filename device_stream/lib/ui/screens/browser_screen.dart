import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/browser_controller.dart';
import '../../controllers/connections_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import '../widgets/busy_button.dart';
import '../widgets/download_button.dart';
import '../widgets/empty_state.dart';
import '../widgets/entry_tile.dart';
import '../widgets/messages.dart';
import '../widgets/remote_thumbnail.dart';
import '../widgets/search_field.dart';
import '../widgets/smooth_scroll.dart';
import 'image_screen.dart';
import 'player_screen.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({
    super.key,
    required this.client,
    required this.transfers,
    required this.connections,
  });

  final RemoteClient client;
  final TransferController transfers;
  final ConnectionsController connections;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final _browser = BrowserController(widget.client);
  bool? _grid;
  String? _shownError;

  @override
  void initState() {
    super.initState();
    _browser.addListener(_onError);
  }

  void _onError() {
    final error = _browser.error;
    if (error != null && error != _shownError && mounted) {
      showMessage(context, error, error: true);
    }
    _shownError = error;
  }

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
        _openFile(entry);
      case MediaKind.image:
        final images = _files((e) => e.kind == MediaKind.image);
        _push(
          ImageScreen(
            client: widget.client,
            images: images,
            initialIndex: images.indexOf(entry),
            transfers: widget.transfers,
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
            transfers: widget.transfers,
            onNowPlaying: (name) =>
                widget.connections.setWatching(widget.client, name),
          ),
        );
    }
  }

  Future<void> _downloadAll() async {
    final message = await widget.transfers
        .addAll(widget.client, _files((_) => true));
    if (mounted) showMessage(context, message);
  }

  /// Documents such as PDFs open in the device's own viewer.
  Future<void> _openFile(RemoteEntry entry) async {
    final message =
        await widget.transfers.openRemote(widget.client, entry);
    if (mounted && message != null) showMessage(context, message);
  }

  void _disconnect() {
    widget.connections.disconnect(widget.client);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Keeps the list readable on wide windows, like the other pages.
  Widget _centered(Widget child) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final grid = _grid ?? MediaQuery.sizeOf(context).width >= 720;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_browser, widget.client.downloadsAllowed]),
      builder: (context, _) => PopScope(
        canPop: _browser.isRoot,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _browser.up();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_browser.title),
                Text(
                  _browser.isRoot ? 'Shared files' : '/${_browser.path}',
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            actions: [
              IconButton(
                onPressed: () => setState(() => _grid = !grid),
                icon: Icon(grid ? Icons.view_list : Icons.grid_view),
                tooltip: grid ? 'List view' : 'Grid view',
              ),
              if (widget.client.downloadsAllowed.value && _browser.entries.any((e) => !e.isDirectory))
                BusyIconButton(
                  onPressed: _downloadAll,
                  icon: Icons.download_for_offline,
                  tooltip: 'Download all',
                ),
              BusyIconButton(
                onPressed: _browser.refresh,
                icon: Icons.refresh,
                tooltip: 'Refresh',
              ),
              IconButton(
                onPressed: _disconnect,
                icon: const Icon(Icons.link_off),
                tooltip: 'Disconnect',
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: _centered(
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: SearchField(
                      key: ValueKey(_browser.path),
                      hint: 'Search this folder',
                      onChanged: _browser.search,
                    ),
                  ),
                  Expanded(child: _content(grid)),
                ],
              ),
            ),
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
        download: DownloadButton(
          transfers: widget.transfers,
          client: widget.client,
          entry: entry,
        ),
        preview: !entry.isDirectory && entry.kind == MediaKind.image
            ? (icon) => RemoteThumbnail(
                  client: widget.client,
                  entry: entry,
                  fallback: icon,
                )
            : null,
      );
    }

    // The key keeps each folder's scroll position when coming back to it.
    final position = PageStorageKey('${grid ? 'grid' : 'list'}:${_browser.path}');
    return SmoothScroll(
      builder: (context, controller) => grid
          ? GridView.builder(
              key: position,
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: entries.length,
              itemBuilder: tile,
            )
          : ListView.separated(
              key: position,
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => Card(child: tile(context, i)),
            ),
    );
  }
}
