import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

import '../models/local_video.dart';
import 'app_support_directory.dart';
import 'local_watch_history.dart';

/// The videos stored on this phone, grouped by folder.
class LocalVideoLibrary extends ChangeNotifier {
  LocalVideoLibrary._();

  static final instance = LocalVideoLibrary._();
  static const _channel = MethodChannel('devicestream/local_videos');

  bool get supported => Platform.isAndroid;

  /// Null until the first check.
  bool? allowed;
  bool loading = false;
  bool blocked = false;
  String? error;
  List<LocalVideo> videos = const [];
  List<LocalFolder> folders = const [];

  DateTime? _loaded;
  final _pictures = <String, Future<File?>>{};
  final _byPath = <String, LocalVideo>{};

  LocalVideo? byPath(String path) => _byPath[path];

  Map<String, Object> _selection(LocalVideo video) => {
    'id': video.id, 'path': video.path, 'size': video.size, 'modified': video.modified,
  };

  Future<void> shareVideo(LocalVideo video) =>
      _channel.invokeMethod<void>('shareVideo', _selection(video));

  int _revision = 0;

  Future<void> deleteVideo(LocalVideo video) async {
    final deleted = await _channel.invokeMethod<bool>('deleteVideo', _selection(video));
    if (deleted != true) return; // Android permission dialog cancelled.
    await _removed([video]);
  }

  Future<void> shareVideos(List<LocalVideo> list) =>
      _channel.invokeMethod<void>('shareVideos', {'items': [for (final v in list) _selection(v)]});

  /// Deletes several videos with one Android permission dialog. Returns false if cancelled.
  Future<bool> deleteVideos(List<LocalVideo> list) async {
    final deleted = await _channel.invokeMethod<bool>(
        'deleteVideos', {'items': [for (final v in list) _selection(v)]});
    if (deleted != true) return false;
    await _removed(list);
    return true;
  }

  Future<void> _removed(List<LocalVideo> gone) async {
    final paths = {for (final v in gone) v.path};
    _revision++;
    _apply(videos.where((v) => !paths.contains(v.path)).toList());
    for (final video in gone) {
      _pictures.remove('${video.id}-${video.modified}');
      LocalWatchHistory.instance.forget(video.path);
    }
    notifyListeners();
    await _saveCache([
      for (final v in videos)
        {..._selection(v), 'name': v.name, 'duration': v.duration.inMilliseconds},
    ]);
  }

  bool _cacheLoaded = false;

  // Folders the person chose to hide.
  final _hidden = <String>{};
  bool showHidden = false;
  bool _hiddenLoaded = false;

  Future<File> _hiddenFile() async {
    final directory = await appSupportDirectory();
    return File(p.join(directory.path, 'local_hidden.json'));
  }

  Future<void> _loadHidden() async {
    if (_hiddenLoaded) return;
    _hiddenLoaded = true;
    try {
      final data = jsonDecode(await (await _hiddenFile()).readAsString())
          as Map<String, dynamic>;
      _hidden.addAll((data['hidden'] as List<dynamic>).cast<String>());
      showHidden = data['show'] as bool? ?? false;
    } catch (_) {
      // Nothing hidden yet.
    }
  }

  Future<void> _saveHidden() async {
    try {
      final file = await _hiddenFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({'hidden': _hidden.toList(), 'show': showHidden}),
      );
    } catch (_) {
      // The choice is a convenience only.
    }
  }

  bool isHidden(LocalFolder folder) => _hidden.contains(folder.path);

  bool isFolderPathHidden(String path) => _hidden.contains(path);

  int get hiddenCount => folders.where(isHidden).length;

  /// The folders to list: hidden ones only when asked for.
  List<LocalFolder> get visibleFolders =>
      showHidden ? folders : [for (final f in folders) if (!isHidden(f)) f];

  void setHidden(LocalFolder folder, bool hide) {
    hide ? _hidden.add(folder.path) : _hidden.remove(folder.path);
    unawaited(_saveHidden());
    notifyListeners();
  }

  void toggleShowHidden() {
    showHidden = !showHidden;
    unawaited(_saveHidden());
    notifyListeners();
  }

  Future<File> _cacheFile() async {
    final directory = await appSupportDirectory();
    return File(p.join(directory.path, 'local_videos_cache.json'));
  }

  /// Shows the list from the last visit at once, while a fresh one is read.
  Future<void> loadCache() async {
    if (_cacheLoaded || videos.isNotEmpty) return;
    _cacheLoaded = true;
    try {
      final data = jsonDecode(await (await _cacheFile()).readAsString());
      final cached = [
        for (final row in data as List<dynamic>)
          LocalVideo.fromMap((row as Map).cast<Object?, Object?>()),
      ];
      if (videos.isNotEmpty) return;
      await _loadSeen();
      await _loadHidden();
      _apply(cached);
      notifyListeners();
    } catch (_) {
      // No list saved yet.
    }
  }

  void _apply(List<LocalVideo> list) {
    videos = list;
    _byPath
      ..clear()
      ..addEntries(list.map((v) => MapEntry(v.path, v)));
    folders = _group(list);
  }

  Future<void> _saveCache(List<Map<Object?, Object?>> rows) async {
    try {
      final file = await _cacheFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(rows));
    } catch (_) {
      // The saved list is a convenience only.
    }
  }

  final _seen = <String, int>{};
  bool _seenLoaded = false;

  Future<File> _seenFile() async {
    final directory = await appSupportDirectory();
    return File(p.join(directory.path, 'local_seen.json'));
  }

  Future<void> _loadSeen() async {
    if (_seenLoaded) return;
    _seenLoaded = true;
    try {
      final data = jsonDecode(await (await _seenFile()).readAsString());
      for (final entry in (data as Map<String, dynamic>).entries) {
        _seen[entry.key] = (entry.value as num).toInt();
      }
    } catch (_) {
      // Nothing opened yet.
    }
  }

  Future<void> _saveSeen() async {
    try {
      final file = await _seenFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_seen));
    } catch (_) {
      // The label is a convenience only.
    }
  }

  /// True when the folder holds a video added since it was last opened.
  bool isNew(LocalFolder folder) {
    if ((_seen[folder.path] ?? 0) >= folder.newest) return false;
    // Only videos from the last week count as new.
    final added = DateTime.fromMillisecondsSinceEpoch(folder.newest * 1000);
    return DateTime.now().difference(added) < const Duration(days: 7);
  }

  void markSeen(LocalFolder folder) {
    if (!isNew(folder)) return;
    _seen[folder.path] = folder.newest;
    unawaited(_saveSeen());
    notifyListeners();
  }

  /// A file handle for the player when it cannot open the path itself.
  Future<int?> openFd(String path) async {
    try {
      return await _channel.invokeMethod<int>('openFd', {'path': path});
    } on PlatformException {
      return null;
    }
  }

  Future<bool> _check(bool ask) async {
    final permissions = [
      Permission.videos,
      Permission.storage,
      Permission.manageExternalStorage,
    ];
    for (final permission in permissions) {
      if (await permission.isGranted) return true;
    }
    if (!ask) return false;
    if ((await Permission.videos.request()).isGranted) return true;
    // Android 12 and older use the storage permission.
    final storage = await Permission.storage.request();
    if (storage.isGranted) return true;
    blocked = storage.isPermanentlyDenied ||
        await Permission.videos.isPermanentlyDenied;
    return false;
  }

  Future<void> openSettings() => openAppSettings();

  /// Reads the video list. [ask] shows Android's permission question.
  Future<void> refresh({bool ask = false, bool force = false}) async {
    if (!supported || loading) return;
    final last = _loaded;
    if (!force && !ask && last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 10)) {
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      allowed = await _check(ask);
      if (allowed == true) {
        final revision = _revision;
        final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
          'list',
          {'force': force || ask},
        );
        await _loadSeen();
        await _loadHidden();
        if (revision != _revision) return;
        _apply([for (final row in rows ?? const []) LocalVideo.fromMap(row)]);
        unawaited(_saveCache(rows ?? const []));
        _loaded = DateTime.now();
      } else {
        // Access was taken away: do not show an old list.
        videos = const [];
        folders = const [];
        _byPath.clear();
      }
    } on PlatformException {
      error = 'Could not read the videos on this phone.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  List<LocalFolder> _group(List<LocalVideo> all) {
    final groups = <String, List<LocalVideo>>{};
    for (final video in all) {
      groups.putIfAbsent(video.folderPath, () => []).add(video);
    }
    final result = [
      for (final entry in groups.entries)
        LocalFolder(
          path: entry.key,
          videos: entry.value,
          newest: entry.value.fold(0, (a, v) => v.modified > a ? v.modified : a),
        ),
    ]..sort((a, b) {
        final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return byName != 0 ? byName : a.path.compareTo(b.path);
      });
    return result;
  }

  /// A short hint that tells two folders with one name apart.
  String hint(LocalFolder folder) {
    final same = visibleFolders.where((f) => f.name == folder.name).length;
    if (same < 2) return '';
    final parts = p.split(p.dirname(folder.path)); // ['/', 'storage', ...]
    final rest = parts.skip(1).toList();
    var where = 'Storage';
    var inside = <String>[];
    if (rest.length >= 3 && rest[0] == 'storage' && rest[1] == 'emulated') {
      where = 'Phone';
      inside = rest.skip(3).toList();
    } else if (rest.length >= 2 && rest[0] == 'storage') {
      where = 'Memory card';
      inside = rest.skip(2).toList();
    } else {
      inside = rest;
    }
    // Long locations keep the first and last folder, which tells copies apart.
    final shown = inside.length > 2
        ? [inside.first, '…', inside.last]
        : inside;
    return [where, ...shown].join(' › ');
  }

  /// A small picture of the video, made once and kept.
  Future<File?> picture(LocalVideo video) {
    final key = '${video.id}-${video.modified}';
    return _pictures[key] ??= _make(video);
  }

  Future<File?> _make(LocalVideo video) async {
    try {
      final path = await _channel.invokeMethod<String>('picture', {
        'id': video.id,
        'modified': video.modified,
        'duration': video.duration.inMilliseconds,
        'path': video.path,
      });
      return path == null ? null : File(path);
    } on PlatformException {
      return null;
    }
  }
}
