import 'dart:io';

import 'android_bridge.dart';

/// The only web pages the app opens. Android keeps the same list by name.
enum ExternalLink {
  profile('https://github.com/Sonucs12'),
  repository('https://github.com/Sonucs12/Device-stream'),
  issues('https://github.com/Sonucs12/Device-stream/issues'),
  releases('https://github.com/Sonucs12/Device-stream/releases/latest'),
  tailscale('https://tailscale.com/download');

  const ExternalLink(this.url);

  final String url;
}

/// Opens [link] in the browser. Returns false if the system could not.
Future<bool> openExternal(ExternalLink link) async {
  try {
    if (Platform.isAndroid) {
      return await AndroidBridge.openProjectLink(link.name);
    }
    if (Platform.isWindows) {
      final result = await Process.run('cmd', ['/c', 'start', '', link.url]);
      return result.exitCode == 0;
    }
  } catch (_) {
    // The caller says where to go instead.
  }
  return false;
}
