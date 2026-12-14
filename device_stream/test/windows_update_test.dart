import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:device_stream/services/windows_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('patch requires correct base build and matching unchanged files', () async {
    final target = await Directory.systemTemp.createTemp('windows_patch_test');
    addTearDown(() => target.delete(recursive: true));
    final dll = await File(p.join(target.path, 'runtime.dll')).writeAsString('runtime');
    final hash = (await sha256.bind(dll.openRead()).first).toString();
    final manifest = <String, dynamic>{
      'build': 37,
      'files': {'device_stream.exe': hash, 'runtime.dll': hash},
      'patch': {
        'base': 36,
        'asset': 'DeviceStream-Windows-from-36.zip',
        'unchanged': ['runtime.dll'],
        'removed': [],
      },
    };
    Future<bool> canApply(int current) => canApplyWindowsPatch(
      manifest, target, currentBuild: current, targetBuild: 37,
      patchName: 'DeviceStream-Windows-from-36.zip',
    );
    expect(await canApply(36), isTrue);
    expect(await canApply(35), isFalse);
    await dll.writeAsString('damaged');
    expect(await canApply(36), isFalse);
  });
}
