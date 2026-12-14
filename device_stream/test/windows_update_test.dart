import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:device_stream/services/windows_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

// Redirected output files can remain open briefly while PowerShell exits.
Future<void> cleanInstallerWorkspace(Directory work) async {
  for (var attempt = 0; ; attempt++) {
    try {
      if (await work.exists()) await work.delete(recursive: true);
      return;
    } on FileSystemException {
      if (attempt >= 30) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  test('Windows installer replaces selected files and rolls back a bad update', () async {
    final work = await Directory.systemTemp.createTemp('DeviceStream update test ');
    addTearDown(() => work.delete(recursive: true));
    final target = await Directory(p.join(work.path, 'installed app')).create();
    final stage = await Directory(p.join(work.path, 'stage')).create();
    final installed = await File(p.join(target.path, 'app.dll')).writeAsString('old');
    final staged = await File(p.join(stage.path, 'app.dll')).writeAsString('new');
    final untouched = await File(p.join(target.path, 'unchanged.dll')).writeAsString('keep');
    final script = await File(p.join(work.path, 'apply.ps1')).writeAsString(windowsApplyScript);
    final plan = File(p.join(work.path, 'plan.json'));
    final hash = (await sha256.bind(staged.openRead()).first).toString();
    Future<ProcessResult> apply(String expected) async {
      await plan.writeAsString(jsonEncode({
        'target': target.path, 'stage': stage.path,
        'changed': ['app.dll'], 'removed': <String>[],
        'hashes': {'app.dll': expected},
      }));
      return Process.run('powershell.exe', ['-NoProfile', '-NonInteractive',
        '-ExecutionPolicy', 'Bypass', '-File', script.path, plan.path, '-TestOnly']);
    }
    final good = await apply(hash);
    final log = File(p.join(work.path, 'update.log'));
    expect(good.exitCode, 0, reason: '${good.stdout}\n${good.stderr}\n${await log.exists() ? await log.readAsString() : 'No installer log'}');
    expect(await installed.readAsString(), 'new');
    expect(await untouched.readAsString(), 'keep');
    await staged.writeAsString('broken');
    final bad = await apply(hash);
    expect(bad.exitCode, 1);
    expect(await installed.readAsString(), 'new');
    expect(await untouched.readAsString(), 'keep');
  }, skip: !Platform.isWindows);

  test('detached Windows installer acknowledges startup with spaced and Unicode paths', () async {
    final work = await Directory.systemTemp.createTemp("DeviceStream user's ü update ");
    addTearDown(() => cleanInstallerWorkspace(work));
    await File(p.join(work.path, 'apply.ps1')).writeAsString(windowsApplyScript);
    await File(p.join(work.path, 'plan.json')).writeAsString(jsonEncode({
      'target': work.path, 'pid': pid,
    }));
    await launchWindowsInstaller(work, handshakeOnly: true);
    final complete = File(p.join(work.path, 'handshake-complete'));
    final deadline = Stopwatch()..start();
    while (!await complete.exists() && deadline.elapsed < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(await complete.exists(), isTrue);
  }, skip: !Platform.isWindows, timeout: const Timeout(Duration(seconds: 45)));

  test('Windows launcher reports a child startup failure without acknowledging it', () async {
    final work = await Directory.systemTemp.createTemp('DeviceStream failed startup ');
    addTearDown(() => cleanInstallerWorkspace(work));
    await File(p.join(work.path, 'apply.ps1')).writeAsString("throw 'Startup test error'");
    await File(p.join(work.path, 'plan.json')).writeAsString('{}');
    await expectLater(launchWindowsInstaller(work, handshakeOnly: true),
      throwsA(isA<FileSystemException>().having(
        (e) => e.message, 'message', contains('Startup test error'))));
    expect(await File(p.join(work.path, 'proceed')).exists(), isFalse);
  }, skip: !Platform.isWindows, timeout: const Timeout(Duration(seconds: 45)));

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
