import 'package:flutter/material.dart';

import '../../models/local_video.dart';
import '../../services/local_video_library.dart';
import '../../services/local_watch_history.dart';
import '../navigation.dart';
import '../screens/local_folder_screen.dart';
import 'heading_style.dart';
import 'local_video_thumb.dart';

/// Videos stored on this phone: the ones played lately, then every folder.
class LocalVideosCard extends StatefulWidget {
  const LocalVideosCard({super.key, this.activeTab});

  final ValueNotifier<bool>? activeTab;

  @override
  State<LocalVideosCard> createState() => _LocalVideosCardState();
}

class _LocalVideosCardState extends State<LocalVideosCard> {
  final _library = LocalVideoLibrary.instance;
  final _history = LocalWatchHistory.instance;

  @override
  void initState() {
    super.initState();
    _history.load();
    widget.activeTab?.addListener(_tabChanged);
    if (widget.activeTab?.value ?? true) _library.refresh();
  }

  @override
  void dispose() {
    widget.activeTab?.removeListener(_tabChanged);
    super.dispose();
  }

  // Reads the list again whenever the Watch page is opened.
  void _tabChanged() {
    if (widget.activeTab?.value ?? false) _library.refresh();
  }

  List<LocalVideo> _recent() {
    final result = <LocalVideo>[];
    for (final entry in _history.recent()) {
      final video = _library.byPath(entry.path);
      if (video != null) result.add(video);
      if (result.length == 20) break;
    }
    return result;
  }

  void _play(LocalVideo video) {
    final folder = _library.folders.firstWhere(
      (f) => f.path == video.folderPath,
      orElse: () => LocalFolder(
        path: video.folderPath,
        videos: [video],
        newest: video.modified,
      ),
    );
    playLocalVideos(context, folder.videos, folder.videos.indexOf(video));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListenableBuilder(
        listenable: Listenable.merge([_library, _history]),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                spacing: 8,
                children: [
                  Icon(Icons.video_library_outlined,
                      color: theme.colorScheme.primary, size: 23),
                  Expanded(
                    child: Text('Videos on this phone',
                        style: appHeadingStyle(context)),
                  ),
                  if (_library.allowed == true)
                    _library.loading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Refresh',
                            icon: const Icon(Icons.refresh),
                            onPressed: () => _library.refresh(force: true),
                          ),
                ],
              ),
            ),
            ..._body(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (_library.allowed != true) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                _library.allowed == null
                    ? 'Looking for videos…'
                    : 'Allow access to videos to play the files stored on this phone.',
                style: muted,
              ),
              if (_library.allowed == false)
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.video_file_outlined),
                  label: Text(_library.blocked ? 'Open settings' : 'Allow access'),
                  onPressed: _library.blocked
                      ? _library.openSettings
                      : () => _library.refresh(ask: true),
                ),
            ],
          ),
        ),
      ];
    }
    if (_library.error != null) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Text(_library.error!, style: muted),
        ),
      ];
    }
    if (_library.folders.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Text(
            _library.loading ? 'Looking for videos…' : 'No videos found on this phone.',
            style: muted,
          ),
        ),
      ];
    }
    final recent = _recent();
    return [
      if (recent.isNotEmpty) ...[
        _label(context, 'Recently played'),
        // The row has no card padding, so it scrolls right to the edges.
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => _RecentTile(
              video: recent[i],
              onTap: () => _play(recent[i]),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      _label(context, '${_library.folders.length} folders'),
      for (final folder in _library.folders) _folderRow(context, folder, muted),
      const SizedBox(height: 8),
    ];
  }

  Widget _folderRow(BuildContext context, LocalFolder folder, TextStyle? muted) {
    final theme = Theme.of(context);
    final hint = _library.hint(folder);
    return InkWell(
      onTap: () {
        _library.markSeen(folder);
        pushPage<void>(context, LocalFolderScreen(folder: folder));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          spacing: 14,
          children: [
            Icon(Icons.folder, color: theme.colorScheme.onSurfaceVariant),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Flexible(
                        child: Text(
                          folder.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      Text('${folder.videos.length}', style: muted),
                      if (_library.isNew(folder)) const _NewPill(),
                    ],
                  ),
                  if (hint.isNotEmpty)
                    Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        )),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );
}

/// Marks a folder that holds videos you have not opened yet.
class _NewPill extends StatelessWidget {
  const _NewPill();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          'NEW',
          style: TextStyle(
            color: colors.onPrimaryContainer,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.video, required this.onTap});

  final LocalVideo video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            LocalVideoThumb(video: video),
            Text(
              video.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
