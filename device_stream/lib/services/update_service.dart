import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'android_bridge.dart';
import 'app_support_directory.dart';
import 'windows_update.dart';

/// Set by the GitHub build. 0 means a local build, which never updates.
const appBuild = int.fromEnvironment('BUILD');

const _latest =
    'https://api.github.com/repos/Sonucs12/Device-stream/releases/latest';

class UpdateInfo {
  const UpdateInfo(this.build, this.url, this.size, this.digest, {this.isWindowsPatch = false, this.isVelopack = false});

  final int build;
  final Uri url;

  /// Download size in bytes.
  final int size;

  /// "sha256:..." as published by GitHub, when available.
  final String? digest;
  final bool isWindowsPatch;
  final bool isVelopack;
}

/// Each processor type has its own APK, so nothing unneeded is downloaded.
String get _assetName {
  if (!Platform.isAndroid) return 'MyStream-Windows.zip';
  return Abi.current() == Abi.androidArm
      ? 'MyStream-armv7.apk'
      : 'MyStream.apk';
}

/// A small HTTPS probe of the update provider. A local hotspot or Wi-Fi
/// connection alone does not prove internet access. No release data is fetched.
Future<bool> canReachUpdateServer() async {
  const deadline = Duration(seconds: 8);
  final client = HttpClient()..connectionTimeout = deadline;
  try {
    return await (() async {
      final request = await client.headUrl(Uri.https('github.com', '/'));
      request.followRedirects = false;
      final response = await request.close();
      await response.drain<void>();
      // Even an HTTP error means the HTTPS endpoint was reachable.
      return true;
    })().timeout(deadline);
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// Returns the newer release, or null when this one is current.
Future<UpdateInfo?> findUpdate({bool allowWindowsPatch = true}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    final request = await client.getUrl(Uri.parse(_latest));
    request.headers.set(HttpHeaders.userAgentHeader, 'MyStream');
    final response = await request.close().timeout(const Duration(minutes: 2));
    final body = await response.transform(utf8.decoder).join()
        .timeout(const Duration(minutes: 4));
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub replied ${response.statusCode}.');
    }
    final release = jsonDecode(body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String;
    final build = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
    if (build <= appBuild) return null;
    final assets = {
      for (final item in release['assets'] as List<dynamic>)
        (item as Map<String, dynamic>)['name'] as String: item,
    };
    UpdateInfo? asset(String name, {bool patch = false}) {
      final item = assets[name] as Map<String, dynamic>?;
      if (item == null) return null;
      final url = Uri.parse(item['browser_download_url'] as String);
      if (url.scheme != 'https' || url.host != 'github.com') return null;
      return UpdateInfo(build, url, item['size'] as int? ?? 0,
          item['digest'] as String?, isWindowsPatch: patch);
    }
    // Older releases retain the original filenames. New releases publish both.
    final full = asset(_assetName) ?? asset(_assetName.replaceFirst('MyStream', 'DeviceStream'));
    if (Platform.isWindows && allowWindowsPatch && full != null) {
      final manifest = asset('DeviceStream-Windows-manifest.json');
      final patch = asset('DeviceStream-Windows-from-$appBuild.zip', patch: true);
      if (manifest != null && patch != null && patch.digest != null &&
          patch.size > 0 && patch.size < full.size) {
        try {
          final request = await client.getUrl(manifest.url);
          final response = await request.close().timeout(const Duration(seconds: 15));
          if (response.statusCode == HttpStatus.ok) {
            final bytes = await response.expand((chunk) => chunk).toList()
                .timeout(const Duration(seconds: 15));
            if (bytes.length <= 1024 * 1024 &&
                (manifest.digest == null ||
                    manifest.digest == 'sha256:${sha256.convert(bytes)}')) {
              final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
              if (await canApplyWindowsPatch(data,
                  Directory(File(Platform.resolvedExecutable).parent.path),
                  currentBuild: appBuild, targetBuild: build,
                  patchName: p.basename(patch.url.path))) return patch;
            }
          }
        } catch (_) {
          // A missing or incompatible patch never prevents a full update.
        }
      }
    }
    return full;
  } finally {
    client.close(force: true);
  }
}

Future<File> _updateFile(UpdateInfo update) async {
  final directory = Platform.isAndroid
      ? (await getExternalStorageDirectory())!
      : await Directory(p.join((await appSupportDirectory()).path,
          'updates', 'build-${update.build}')).create(recursive: true);
  final name = Platform.isWindows
      ? p.basename(update.url.path)
      : _assetName;
  return File(p.join(directory.path, name));
}

/// Reuse a previous session's file only if the published checksum matches.
Future<File?> cachedUpdate(UpdateInfo update) async {
  if (update.digest == null) return null;
  final file = await _updateFile(update);
  try {
    if (await file.exists() &&
        (update.size <= 0 || await file.length() == update.size) &&
        await _matches(file, update.digest!)) return file;
    // Import an already downloaded archive from the older Windows temp cache.
    if (Platform.isWindows) {
      final legacy = File(p.join((await getTemporaryDirectory()).path, p.basename(update.url.path)));
      if (await legacy.exists() &&
          (update.size <= 0 || await legacy.length() == update.size) &&
          await _matches(legacy, update.digest!)) {
        await legacy.copy(file.path);
        if (await _matches(file, update.digest!)) return file;
      }
    }
  } on FileSystemException {
    // A missing or unreadable cache is not a completed download.
  }
  return null;
}

/// Fetches the update, or reuses a verified file.
Future<File> downloadUpdate(
  UpdateInfo update,
  void Function(double progress) onProgress,
) async {
  final cached = await cachedUpdate(update);
  if (cached != null) return cached;
  final file = await _updateFile(update);
  final result = Platform.isAndroid
      ? await _downloadBySystem(update, onProgress)
      : await _downloadDirectly(update, onProgress, file);
  final expected = update.digest;
  if ((update.size > 0 && await result.length() != update.size) ||
      (expected != null && !await _matches(result, expected))) {
    await result.delete();
    throw const HttpException('The download is damaged. Try again.');
  }
  return result;
}

Future<bool> _matches(File file, String digest) async =>
    digest == 'sha256:${await sha256.bind(file.openRead()).first}';

/// Android's own download manager: as fast as a browser, it survives network
/// drops and shows its progress in the notifications.
Future<File> _downloadBySystem(
  UpdateInfo update,
  void Function(double progress) onProgress,
) async {
  final id = await AndroidBridge.startUpdateDownload(
    '${update.url}',
    _assetName,
  );
  if (id == null) throw const HttpException('Could not start the download.');
  var waited = 0;
  while (true) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final now = await AndroidBridge.updateDownload(id);
    switch (now?['state']) {
      case 'done':
        return File(now!['path']! as String);
      case 'running':
        waited = 0;
      case 'paused':
        // Two minutes without a usable network is enough.
        if (++waited < 480) break;
        await AndroidBridge.cancelUpdateDownload(id);
        throw const HttpException('No network for the download.');
      default:
        throw const HttpException('Download failed.');
    }
    final total = now?['total'] as int? ?? 0;
    if (total > 0) onProgress((now!['received']! as int) / total);
  }
}

Future<File> _downloadDirectly(
  UpdateInfo update,
  void Function(double progress) onProgress,
  File file,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  IOSink? sink;
  try {
    final request = await client.getUrl(update.url);
    request.headers.set(HttpHeaders.userAgentHeader, 'MyStream');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Download failed (${response.statusCode}).');
    }
    var received = 0;
    var shown = 0.0;
    sink = file.openWrite();
    await sink.addStream(
      response.timeout(const Duration(seconds: 30)).map((chunk) {
        received += chunk.length;
        final progress = response.contentLength > 0
            ? received / response.contentLength
            : 0.0;
        if (progress - shown >= 0.01) {
          shown = progress;
          onProgress(progress);
        }
        return chunk;
      }),
    );
  } finally {
    await sink?.close();
    client.close(force: true);
  }
  return file;
}

/// Stages and verifies the update before handing over to the Windows installer.
Future<void> installOnWindows(File zip, UpdateInfo update) =>
    installWindowsUpdate(zip, build: update.build, patch: update.isWindowsPatch);
