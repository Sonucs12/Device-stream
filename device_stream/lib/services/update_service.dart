import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'android_bridge.dart';

/// Set by the GitHub build. 0 means a local build, which never updates.
const appBuild = int.fromEnvironment('BUILD');

const _latest =
    'https://api.github.com/repos/Sonucs12/Device-stream/releases/latest';

class UpdateInfo {
  const UpdateInfo(this.build, this.url, this.size, this.digest);

  final int build;
  final Uri url;

  /// Download size in bytes.
  final int size;

  /// "sha256:..." as published by GitHub, when available.
  final String? digest;
}

/// Each processor type has its own APK, so nothing unneeded is downloaded.
String get _assetName {
  if (!Platform.isAndroid) return 'DeviceStream-Windows.zip';
  return Abi.current() == Abi.androidArm
      ? 'DeviceStream-armv7.apk'
      : 'DeviceStream.apk';
}

/// Returns the newer release, or null when this one is current.
Future<UpdateInfo?> findUpdate() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(Uri.parse(_latest));
    request.headers.set(HttpHeaders.userAgentHeader, 'DeviceStream');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub replied ${response.statusCode}.');
    }
    final release = jsonDecode(body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String;
    final build = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
    if (build <= appBuild) return null;
    for (final item in release['assets'] as List<dynamic>) {
      final asset = item as Map<String, dynamic>;
      if (asset['name'] != _assetName) continue;
      final url = Uri.parse(asset['browser_download_url'] as String);
      if (url.scheme != 'https' || url.host != 'github.com') continue;
      return UpdateInfo(
        build,
        url,
        asset['size'] as int? ?? 0,
        asset['digest'] as String?,
      );
    }
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<File> _updateFile() async {
  final directory = Platform.isAndroid
      ? (await getExternalStorageDirectory())!
      : await getTemporaryDirectory();
  return File(p.join(directory.path, _assetName));
}

/// Reuse a previous session's file only if the published checksum matches.
Future<File?> cachedUpdate(UpdateInfo update) async {
  if (update.digest == null) return null;
  final file = await _updateFile();
  try {
    if (await file.exists() &&
        (update.size <= 0 || await file.length() == update.size) &&
        await _matches(file, update.digest!)) return file;
  } on FileSystemException {
    // A missing or unreadable cache is not a completed download.
  }
  return null;
}

/// Fetches the update, or reuses a verified file.
Future<File> downloadUpdate(
  UpdateInfo update,
  void Function(double progress) onProgress, {
  required bool mobileData,
}) async {
  final cached = await cachedUpdate(update);
  if (cached != null) return cached;
  final file = await _updateFile();
  final result = Platform.isAndroid
      ? await _downloadBySystem(update, onProgress, mobileData)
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
  bool mobileData,
) async {
  final id = await AndroidBridge.startUpdateDownload(
    '${update.url}',
    _assetName,
    mobileData: mobileData,
  );
  if (id == null) throw const HttpException('Could not start the download.');
  var waited = 0;
  while (true) {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final now = await AndroidBridge.updateDownload(id);
    switch (now?['state']) {
      case 'done':
        return File(now!['path']! as String);
      case 'running':
        waited = 0;
      case 'paused':
        // Two minutes without a usable network is enough.
        if (++waited < 240) break;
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
    request.headers.set(HttpHeaders.userAgentHeader, 'DeviceStream');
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

/// Replaces the files of this app after it closes, then opens it again.
Future<void> installOnWindows(File zip) async {
  final target = File(Platform.resolvedExecutable).parent.path;
  // Fails early if the folder is protected, such as Program Files.
  final probe = File(p.join(target, '.update-test'));
  await probe.writeAsString('');
  await probe.delete();

  String quoted(String text) => "'${text.replaceAll("'", "''")}'";
  final script = File(p.join(zip.parent.path, 'devicestream_update.ps1'));
  await script.writeAsString('''
\$ErrorActionPreference = 'Stop'
Wait-Process -Id $pid -ErrorAction SilentlyContinue
try {
  Expand-Archive -LiteralPath ${quoted(zip.path)} -DestinationPath ${quoted(target)} -Force
} finally {
  Start-Process -FilePath ${quoted(Platform.resolvedExecutable)}
}
''');
  await Process.start(
    'powershell.exe',
    [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-File',
      script.path,
    ],
    mode: ProcessStartMode.detached,
  );
  exit(0);
}
