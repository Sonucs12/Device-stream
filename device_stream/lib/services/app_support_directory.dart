import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Windows path_provider derives its folder from executable ProductName.
/// Keep the original private data root after rebranding the Windows metadata.
Directory stableSupportDirectory(Directory directory, {required bool windows}) {
  final paths = windows ? p.Context(style: p.Style.windows) : p.context;
  if (windows && paths.basename(directory.path).toLowerCase() == 'mystream') {
    return Directory(paths.join(paths.dirname(directory.path), 'DeviceStream'));
  }
  return directory;
}

Future<Directory> appSupportDirectory() async =>
    stableSupportDirectory(await getApplicationSupportDirectory(), windows: Platform.isWindows);
