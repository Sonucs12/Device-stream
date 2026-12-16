import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/random_token.dart';

/// Opt-in, foreground-only heartbeat. No device name, network identifiers,
/// clipboard data, file paths, or account information enter the payload.
class InstallationAnalytics {
  InstallationAnalytics({
    Uri? endpoint,
    Future<File> Function()? stateFile,
    Future<bool> Function(Uri, Map<String, Object>)? sender,
    DateTime Function()? clock,
    String? platform,
    int? build,
  }) : _endpoint = endpoint ?? configuredEndpoint,
       _stateFile = stateFile ?? _defaultStateFile,
       _sender = sender ?? _send,
       _clock = clock ?? DateTime.now,
       _platform = platform ?? Platform.operatingSystem,
       _build = build ?? const int.fromEnvironment('BUILD');

  static const _url = String.fromEnvironment('ANALYTICS_URL');
  static Uri? get configuredEndpoint {
    final uri = Uri.tryParse(_url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) return null;
    return uri.replace(path: '/v1/heartbeat');
  }
  static bool get configured => configuredEndpoint != null;

  final Uri? _endpoint;
  final Future<File> Function() _stateFile;
  final Future<bool> Function(Uri, Map<String, Object>) _sender;
  final DateTime Function() _clock;
  final String _platform;
  final int _build;
  bool _busy = false;
  DateTime? _lastAttempt;

  static Future<File> _defaultStateFile() async =>
      File(p.join((await getApplicationSupportDirectory()).path,
          'installation_analytics.json'));

  Future<void> report({required bool Function() allowed}) async {
    final endpoint = _endpoint;
    if (endpoint == null || endpoint.scheme != 'https' || !allowed() ||
        _busy || _build <= 0 || !const ['android', 'windows'].contains(_platform)) return;
    _busy = true;
    try {
      final now = _clock().toUtc();
      final last = _lastAttempt;
      if (last != null && now.difference(last) < const Duration(hours: 1)) return;
      final file = await _stateFile();
      Map<String, dynamic> state = {};
      if (await file.exists()) {
        // Never replace a previously registered ID merely because a read fails.
        state = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      }
      final day = now.toIso8601String().substring(0, 10);
      if (state['lastSuccessDay'] == day || !allowed()) return;
      final previousAttempt = DateTime.tryParse(state['lastAttempt'] as String? ?? '');
      if (previousAttempt != null &&
          now.difference(previousAttempt) < const Duration(hours: 1)) return;
      final id = state['id'] as String? ?? randomToken();
      if (!RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(id)) return;
      state['id'] = id;
      state['lastAttempt'] = now.toIso8601String();
      _lastAttempt = now;
      // Save before sending, so a crash or lost response cannot inflate counts.
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(state), flush: true);
      if (!allowed()) return;
      final ok = await _sender(endpoint, {
        'id': id,
        'platform': _platform,
        'build': _build,
      });
      if (ok) {
        state['lastSuccessDay'] = day;
        await file.writeAsString(jsonEncode(state), flush: true);
      }
    } catch (_) {
      // Analytics must never surface an error or delay local app use.
    } finally {
      _busy = false;
    }
  }

  static Future<bool> _send(Uri endpoint, Map<String, Object> payload) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.postUrl(endpoint).timeout(const Duration(seconds: 5));
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(payload));
      final response = await request.close().timeout(const Duration(seconds: 5));
      return response.statusCode == HttpStatus.noContent;
    } finally {
      client.close(force: true);
    }
  }
}
