import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/safe_name.dart';

/// A free, legal film from the Internet Archive (public domain or shared by its owner).
class FreeMovie {
  const FreeMovie({required this.id, required this.title, this.year = ''});

  final String id;
  final String title;
  final String year;

  String get thumbnail => 'https://archive.org/services/img/$id';
}

/// One video file of a film.
class FreeMovieFile {
  const FreeMovieFile({required this.name, required this.size, required this.url});

  final String name;
  final int size;
  final String url;
}

const _videoTypes = ['.mp4', '.mkv', '.webm', '.ogv', '.m4v'];

/// Reads the search answer of archive.org into movies.
List<FreeMovie> parseMovies(Map<String, dynamic> json) {
  final docs = (json['response']?['docs'] as List?) ?? const [];
  return [
    for (final doc in docs)
      if (doc is Map && doc['identifier'] is String)
        FreeMovie(
          id: doc['identifier'] as String,
          title: _text(doc['title']) ?? doc['identifier'] as String,
          year: _text(doc['year']) ?? '',
        ),
  ];
}

/// Playable video files of one film, the largest (best quality) first.
List<FreeMovieFile> parseFiles(String id, Map<String, dynamic> json) {
  final files = <FreeMovieFile>[];
  for (final file in (json['files'] as List?) ?? const []) {
    if (file is! Map) continue;
    final name = file['name'];
    if (name is! String || name.contains('/')) continue;
    final lower = name.toLowerCase();
    if (!_videoTypes.any(lower.endsWith)) continue;
    final size = int.tryParse('${file['size'] ?? 0}') ?? 0;
    files.add(FreeMovieFile(
      name: name,
      size: size,
      url: 'https://archive.org/download/$id/${Uri.encodeComponent(name)}',
    ));
  }
  files.sort((a, b) => b.size.compareTo(a.size));
  return files;
}

String? _text(Object? value) {
  final text = value is List ? (value.isEmpty ? null : value.first) : value;
  final result = text?.toString().trim();
  return result == null || result.isEmpty ? null : result;
}

/// Search and download of free films from archive.org.
class FreeMovieService {
  static const _timeout = Duration(seconds: 20);

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(uri).timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) throw HttpException('Server answered ${response.statusCode}');
      final body = await response.transform(utf8.decoder).join().timeout(_timeout);
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  /// Popular feature films first. An empty [query] lists the most watched.
  Future<List<FreeMovie>> search(String query) async {
    final text = query.trim().replaceAll(RegExp(r'[^\w\s]'), ' ');
    final words = text.isEmpty ? '' : ' AND title:($text)';
    final uri = Uri.https('archive.org', '/advancedsearch.php', {
      'q': 'collection:feature_films AND mediatype:movies$words',
      'fl[]': ['identifier', 'title', 'year'],
      'sort[]': 'downloads desc',
      'rows': '40',
      'output': 'json',
    });
    return parseMovies(await _getJson(uri));
  }

  Future<List<FreeMovieFile>> files(FreeMovie movie) async =>
      parseFiles(movie.id, await _getJson(Uri.https('archive.org', '/metadata/${movie.id}')));

  /// Saves [file] into [folder]. [onProgress] gets the bytes saved and the total.
  /// Set [cancelled] to stop; the unfinished file is removed.
  Future<File> download(
    FreeMovieFile file,
    Directory folder, {
    required void Function(int done, int total) onProgress,
    required bool Function() cancelled,
  }) async {
    final target = File('${folder.path}${Platform.pathSeparator}${safeFileName(file.name)}');
    final part = File('${target.path}.part');
    final client = HttpClient()..connectionTimeout = _timeout;
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(file.url)).timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) throw HttpException('Server answered ${response.statusCode}');
      final total = response.contentLength > 0 ? response.contentLength : file.size;
      sink = part.openWrite();
      var done = 0;
      await for (final chunk in response) {
        if (cancelled()) throw const _Cancelled();
        sink.add(chunk);
        done += chunk.length;
        onProgress(done, total);
      }
      await sink.close();
      sink = null;
      return await part.rename(target.path);
    } catch (_) {
      await sink?.close();
      if (await part.exists()) await part.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// True when [error] is a user cancel and not a failure.
bool isCancelled(Object error) => error is _Cancelled;
