import 'dart:io';

import 'package:path/path.dart' as p;

import '../lib/services/velopack_update.dart';

/// A tiny console executable using the same native bridge as DeviceStream.
/// Built only for CI and never included in the public Flutter package.
Future<void> main(List<String> args) async {
  initializeVelopackApp();
  if (!isVelopackInstallation) {
    throw StateError('Expected an installed smoke application.');
  }
  final current = File(Platform.resolvedExecutable).parent;
  if (args.isEmpty || args.first.startsWith('--veloapp-')) {
    // The restarted app must actually execute from the updated package.
    final marker = await File(p.join(current.path, 'version.txt')).readAsString();
    await File(p.join(current.parent.path, 'restarted.txt')).writeAsString(marker);
    return;
  }
  final source = args[1];
  switch (args[0]) {
    case 'download':
      final update = await checkVelopackUpdate(localFeed: source);
      if (update == null || update.build != 2 || update.ready) {
        throw StateError('Expected a new update to build 2.');
      }
      await downloadVelopackUpdate(2, (progress) => stdout.writeln(progress),
          localFeed: source);
      break;
    case 'apply':
      // This source is now an empty directory. No second download is possible.
      final update = await checkVelopackUpdate(localFeed: source);
      if (update == null || update.build != 2 || !update.ready) {
        throw StateError('Downloaded package was not retained across launches.');
      }
      await applyVelopackUpdate(2, localFeed: source);
      break;
    default:
      throw ArgumentError('Unknown smoke test command.');
  }
}
