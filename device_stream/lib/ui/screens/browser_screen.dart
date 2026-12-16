import 'dart:io';

import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/browser_controller.dart';
import '../../controllers/connections_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import '../navigation.dart';
import '../widgets/busy_button.dart';
import '../widgets/download_button.dart';
import '../widgets/empty_state.dart';
import '../widgets/entry_tile.dart';
import '../widgets/messages.dart';
import '../widgets/remote_thumbnail.dart';
import '../widgets/remote_file_menu.dart';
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
    this.downloadOnly = false,
  });

  final RemoteClient client;
  final TransferController transfers;
  final ConnectionsController connections;
  final bool downloadOnly;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final _browser = BrowserController(widget.client);
  bool? _grid;
  String? _shownError;
  bool _selecting = false;
  final _selected = <String>{};

  void _clearSelection() {
    if (!mounted || !_selecting) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _permissionChanged() {
    if (!widget.client.downloadsAllowed.value) _clearSelection();
  }

  void _toggle(RemoteEntry entry) {
    if (entry.isDirectory || !widget.client.downloadsAllowed.value) return;
    setState(() {
      _selecting = true;
      if (!_selected.add(entry.path)) _selected.remove(entry.path);
    });
  }

  List<RemoteEntry> get _selectedFiles =>
      _files((entry) => _selected.contains(entry.path));

  Future<void> _downloadSelected() async {
    final files = _selectedFiles;
    if (files.isEmpty || !widget.client.downloadsAllowed.value) return;
    final message = await widget.transfers.addAll(widget.client, files);
    if (mounted) {
      _clearSelection();
      showMessage(context, message);
    }
  }

  @override
  void initState() {
    super.initState();
    _browser.addListener(_onError);
    widget.client.downloadsAllowed.addListener(_permissionChanged);
    widget.client.shareRevision.addListener(_clearSelection);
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
    widget.client.downloadsAllowed.removeListener(_permissionChanged);
    widget.client.shareRevision.removeListener(_clearSelection);
    _browser.dispose();
    super.dispose();
  }

  List<RemoteEntry> _files(bool Function(RemoteEntry) test) =>
      _browser.entries.where((e) => !e.isDirectory && test(e)).toList();

  void _push(Widget screen) => pushPage<void>(context, screen);

  void _open(RemoteEntry entry) {
    if (entry.isDirectory) {
      _browser.open(entry);
      return;
    }
    if (widget.downloadOnly) {
      if (widget.client.downloadsAllowed.value) {
        _toggle(entry);
      } else {
        showMessage(context, 'Downloads are disabled by the sharing device.', error: true);
      }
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
            onViewing: (name) => widget.connections.setWatching(widget.client, name),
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

  Future<void> _fileMenu(RemoteEntry entry, {Offset? position}) async {
    await showRemoteFileMenu(
      context, entry: entry, position: position,
      allowOpen: !widget.downloadOnly && widget.client.downloadsAllowed.value,
      onOpen: () => _openFile(entry),
      onSelect: () => _toggle(entry),
    );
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
    final mobile = Platform.isAndroid || MediaQuery.sizeOf(context).width < 600;
    return ListenableBuilder(
      listenable: Listenable.merge([_browser, widget.client.downloadsAllowed]),
      builder: (context, _) => PopScope(
        canPop: !_selecting && _browser.isRoot,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_selecting) {
            _clearSelection();
          } else {
            _browser.up();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            leading: _selecting ? IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Cancel selection',
              onPressed: _clearSelection,
            ) : null,
            title: _selecting
                ? Text('${_selectedFiles.length} selected')
                : _browser.isRoot
                    ? Text(_browser.title)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_browser.title),
                          Text('/${_browser.displayPath}',
                            style: theme.textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis),
                        ],
                      ),
            actions: mobile ? null : _toolbar(grid),

          ),
          body: SafeArea(
            child: Column(
                children: [
                  if (mobile)
                    _centered(Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: _toolbar(grid),
                      ),
                    )),
                  _centered(Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: SearchField(
                      key: ValueKey(_browser.path),
                      hint: 'Search this folder',
                      onChanged: (query) {
                        if (_selecting) setState(_selected.clear);
                        _browser.search(query);
                      },
                    ),
                  )),
                  Expanded(child: _content(grid)),
                ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _toolbar(bool grid) {
    return _selecting ? [
              IconButton(
                icon: const Icon(Icons.select_all),
                tooltip: 'Select all visible files',
                onPressed: () => setState(() {
                  final files = _files((_) => true);
                  final allSelected = files.isNotEmpty && files.every((e) => _selected.contains(e.path));
                  for (final file in files) {
                    if (allSelected) {
                      _selected.remove(file.path);
                    } else {
                      _selected.add(file.path);
                    }
                  }
                }),
              ),
              if (_selectedFiles.isNotEmpty && widget.client.downloadsAllowed.value)
                BusyIconButton(
                  onPressed: _downloadSelected,
                  icon: Icons.download,
                  tooltip: 'Download selected',
                ),
              const SizedBox(width: 8),
            ] : [
              IconButton(
                onPressed: () => setState(() => _grid = !grid),
                icon: Icon(grid ? Icons.view_list : Icons.grid_view),
                tooltip: grid ? 'List view' : 'Grid view',
              ),
              if (widget.client.downloadsAllowed.value && _browser.entries.any((e) => !e.isDirectory))
                IconButton(
                  icon: const Icon(Icons.checklist),
                  tooltip: 'Select files',
                  onPressed: () => setState(() => _selecting = true),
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
            ];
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
        onOpen: () {
          if (_selecting && !entry.isDirectory) {
            _toggle(entry);
          } else {
            _clearSelection();
            _open(entry);
          }
        },
        onLongPress: !entry.isDirectory && widget.client.downloadsAllowed.value
            ? () {
                if (_selecting || widget.downloadOnly) {
                  _toggle(entry);
                } else {
                  _fileMenu(entry);
                }
              } : null,
        onSecondaryTapDown: Platform.isWindows && !entry.isDirectory && widget.client.downloadsAllowed.value
            ? (details) => _fileMenu(entry, position: details.globalPosition) : null,
        selected: _selecting && _selected.contains(entry.path),
        download: _selecting ? Checkbox(
          value: _selected.contains(entry.path),
          onChanged: (_) => _toggle(entry),
        ) : DownloadButton(
          transfers: widget.transfers,
          client: widget.client,
          entry: entry,
          showProgress: widget.downloadOnly,
        ),
        preview: !widget.downloadOnly && !entry.isDirectory && entry.kind == MediaKind.image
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
      builder: (context, controller) {
        final width = MediaQuery.sizeOf(context).width;
        final inset = 16.0 + ((width - 1000) / 2).clamp(0.0, double.infinity).toDouble();
        final padding = EdgeInsets.fromLTRB(inset, 4, inset, 16);
        return grid
          ? GridView.builder(
              key: position,
              controller: controller,
              padding: padding,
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
              padding: padding,
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => Card(child: tile(context, i)),
            );
      },
    );
  }
}
