import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/remote_entry.dart';
import '../../services/free_movie_service.dart';
import '../../services/storage_service.dart';
import '../navigation.dart';
import '../widgets/messages.dart';
import 'player_screen.dart';

/// Search free, legal films (public domain or shared by their owners) on archive.org,
/// then watch them or save them.
class FreeMoviesScreen extends StatefulWidget {
  const FreeMoviesScreen({super.key});

  @override
  State<FreeMoviesScreen> createState() => _FreeMoviesScreenState();
}

class _FreeMoviesScreenState extends State<FreeMoviesScreen> {
  final _service = FreeMovieService();
  final _query = TextEditingController();
  // Only the result area listens, so typing and loading never rebuild the whole page.
  final _state = ValueNotifier<_Results>(const _Results(loading: true));

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _query.dispose();
    _state.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    _state.value = const _Results(loading: true);
    try {
      final movies = await _service.search(_query.text);
      if (mounted) _state.value = _Results(movies: movies);
    } catch (_) {
      if (mounted) _state.value = const _Results(error: 'Could not search. Check your internet and try again.');
    }
  }

  Future<void> _choose(FreeMovie movie) async {
    final files = await showModalBottomSheet<_Choice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _FilesSheet(movie: movie, service: _service),
    );
    if (files == null || !mounted) return;
    if (files.download) {
      await _download(files.file);
    } else {
      await pushPage<void>(
        context,
        PlayerScreen(
          playlist: [RemoteEntry(name: files.file.name, path: files.file.url, isDirectory: false, size: files.file.size)],
          subtitleFiles: const [],
          initialIndex: 0,
        ),
      );
    }
  }

  Future<void> _download(FreeMovieFile file) async {
    if (!await ensureStorageAccess()) {
      if (mounted) showMessage(context, 'Storage permission is needed.', error: true);
      return;
    }
    final folder = await downloadDirectory();
    await folder.create(recursive: true);
    if (!mounted) return;
    final saved = await showDialog<File?>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DownloadDialog(service: _service, file: file, folder: folder),
    );
    if (saved != null && mounted) showMessage(context, 'Saved in ${folder.path}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Free movies')),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            hintText: 'Search free movies',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _search),
            border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
          ),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Public domain and freely shared films from the Internet Archive.'),
        ),
      ),
      Expanded(child: ValueListenableBuilder<_Results>(
        valueListenable: _state,
        builder: (context, results, _) {
          if (results.loading) return const Center(child: CircularProgressIndicator());
          if (results.error != null) return Center(child: Text(results.error!));
          if (results.movies.isEmpty) return const Center(child: Text('No movies found.'));
          return ListView.builder(
            itemCount: results.movies.length,
            itemBuilder: (context, i) {
              final movie = results.movies[i];
              return _MovieTile(key: ValueKey(movie.id), movie: movie, onTap: () => _choose(movie));
            },
          );
        },
      )),
    ]),
  );
}

class _Results {
  const _Results({this.movies = const [], this.loading = false, this.error});
  final List<FreeMovie> movies;
  final bool loading;
  final String? error;
}

/// One film row. Its own widget, so the list only builds the rows on screen.
class _MovieTile extends StatelessWidget {
  const _MovieTile({super.key, required this.movie, required this.onTap});

  final FreeMovie movie;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(
        movie.thumbnail, width: 48, height: 64, fit: BoxFit.cover,
        cacheWidth: 96,
        errorBuilder: (_, _, _) => const SizedBox(width: 48, height: 64, child: Icon(Icons.movie_outlined)),
      ),
    ),
    title: Text(movie.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: movie.year.isEmpty ? null : Text(movie.year),
    onTap: onTap,
  );
}

class _Choice {
  const _Choice(this.file, {required this.download});
  final FreeMovieFile file;
  final bool download;
}

/// The video files of one film, so the quality can be picked.
class _FilesSheet extends StatefulWidget {
  const _FilesSheet({required this.movie, required this.service});

  final FreeMovie movie;
  final FreeMovieService service;

  @override
  State<_FilesSheet> createState() => _FilesSheetState();
}

class _FilesSheetState extends State<_FilesSheet> {
  late final Future<List<FreeMovieFile>> _files = widget.service.files(widget.movie);

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(widget.movie.title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: 8),
        Flexible(child: FutureBuilder<List<FreeMovieFile>>(
          future: _files,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Padding(padding: EdgeInsets.all(24), child: Text('Could not load this movie.'));
            }
            final files = snapshot.data;
            if (files == null) {
              return const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator());
            }
            if (files.isEmpty) {
              return const Padding(padding: EdgeInsets.all(24), child: Text('No video file found.'));
            }
            return ListView.builder(
              shrinkWrap: true,
              itemCount: files.length,
              itemBuilder: (context, i) => ListTile(
                title: Text(files[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(files[i].size > 0 ? formatBytes(files[i].size) : 'Size unknown'),
                onTap: () => Navigator.pop(context, _Choice(files[i], download: false)),
                trailing: IconButton(
                  tooltip: 'Download',
                  icon: const Icon(Icons.download),
                  onPressed: () => Navigator.pop(context, _Choice(files[i], download: true)),
                ),
              ),
            );
          },
        )),
      ]),
    ),
  );
}

class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog({required this.service, required this.file, required this.folder});

  final FreeMovieService service;
  final FreeMovieFile file;
  final Directory folder;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  final _progress = ValueNotifier<(int, int)>((0, 0));
  bool _cancel = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      final file = await widget.service.download(
        widget.file, widget.folder,
        onProgress: (done, total) => _progress.value = (done, total),
        cancelled: () => _cancel,
      );
      if (mounted) Navigator.pop(context, file);
    } catch (error) {
      if (!mounted) return;
      Navigator.pop(context);
      if (!isCancelled(error)) showMessage(context, 'Download failed. Try again.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Downloading'),
    content: ValueListenableBuilder<(int, int)>(
      valueListenable: _progress,
      builder: (context, value, _) {
        final (done, total) = value;
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: total > 0 ? done / total : null),
          const SizedBox(height: 8),
          Text(formatProgress(done, total)),
        ]);
      },
    ),
    actions: [TextButton(onPressed: () => _cancel = true, child: const Text('Cancel'))],
  );
}
