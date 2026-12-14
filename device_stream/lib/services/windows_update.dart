import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const windowsManifestName = 'device_stream_manifest.json';

bool _safePath(String name) =>
    name.isNotEmpty &&
    !name.contains('\\') &&
    !name.contains(':') &&
    !name.startsWith('/') &&
    name.split('/').every((part) => part.isNotEmpty && part != '.' && part != '..');

/// Check the unchanged files on disk, rather than trusting the version alone.
Future<bool> canApplyWindowsPatch(
  Map<String, dynamic> manifest,
  Directory target, {
  required int currentBuild,
  required int targetBuild,
  required String patchName,
}) async {
  try {
    final patch = manifest['patch'] as Map<String, dynamic>;
    final files = manifest['files'] as Map<String, dynamic>;
    if (manifest['build'] != targetBuild ||
        patch['base'] != currentBuild || patch['asset'] != patchName ||
        !files.containsKey('device_stream.exe')) return false;
    for (final entry in files.entries) {
      if (!_safePath(entry.key) ||
          entry.value is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(entry.value as String)) return false;
    }
    for (final name in patch['unchanged'] as List<dynamic>) {
      if (name is! String || !files.containsKey(name)) return false;
      final file = File(p.join(target.path, name));
      if (!await file.exists() ||
          (await sha256.bind(file.openRead()).first).toString() != files[name]) {
        return false;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}

String _quote(String value) => "'${value.replaceAll("'", "''")}'";

Future<ProcessResult> _powerShell(List<String> arguments) => Process.run(
  'powershell.exe',
  ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', ...arguments],
);

/// The shortcut points to the real executable, not a temporary update folder.
Future<void> ensureWindowsDesktopShortcut() async {
  if (!Platform.isWindows) return;
  try {
    await _powerShell(['-WindowStyle', 'Hidden', '-Command', '''
\$ErrorActionPreference = 'Stop'
\$desktop = [Environment]::GetFolderPath('DesktopDirectory')
if (\$desktop -and (Test-Path -LiteralPath \$desktop)) {
  \$link = Join-Path \$desktop 'DeviceStream.lnk'
  if (!(Test-Path -LiteralPath \$link)) {
    \$shell = New-Object -ComObject WScript.Shell
    \$shortcut = \$shell.CreateShortcut(\$link)
    \$shortcut.TargetPath = ${_quote(Platform.resolvedExecutable)}
    \$shortcut.WorkingDirectory = ${_quote(File(Platform.resolvedExecutable).parent.path)}
    \$shortcut.IconLocation = ${_quote('${Platform.resolvedExecutable},0')}
    \$shortcut.Save()
  }
}
''']);
  } catch (_) {
    // A redirected or protected desktop must not prevent launching the app.
  }
}

/// Prepare while the existing app is running. Only the replacement step
/// needs the executable and DLLs to be unlocked.
Future<void> installWindowsUpdate(File zip, {required int build, required bool patch}) async {
  if (!Platform.isWindows) throw UnsupportedError('Windows update only');
  final executable = Platform.resolvedExecutable;
  final target = Directory(File(executable).parent.path);
  // A unique workspace avoids stale scripts or old extracted files.
  final work = await Directory.systemTemp.createTemp('devicestream-update-');
  final stage = Directory(p.join(work.path, 'stage'));
  final probe = File(p.join(target.path, '.update-test-$pid'));
  try {
    await probe.writeAsString('');
    await probe.delete();
    final result = await _powerShell(['-WindowStyle', 'Hidden', '-Command',
      "\$ErrorActionPreference = 'Stop'; Expand-Archive -LiteralPath ${_quote(zip.path)} -DestinationPath ${_quote(stage.path)} -Force"]);
    if (result.exitCode != 0) throw const FileSystemException('Could not extract the update.');
    final manifestFile = File(p.join(stage.path, windowsManifestName));
    if (!await manifestFile.exists()) {
      throw const FormatException('The update manifest is missing. Download the complete release.');
    }
    final manifest = jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    final files = manifest['files'] as Map<String, dynamic>;
    if (manifest['build'] != build || !files.containsKey('device_stream.exe')) {
      throw const FormatException('The downloaded build does not match the update.');
    }
    for (final entry in files.entries) {
      if (!_safePath(entry.key)) throw const FormatException('Invalid update file path.');
      final staged = File(p.join(stage.path, entry.key));
      final source = await staged.exists() ? staged : File(p.join(target.path, entry.key));
      if ((!patch && source.path != staged.path) ||
          !await source.exists() ||
          (await sha256.bind(source.openRead()).first).toString() != entry.value) {
        throw const FormatException('Update files do not match. Check for updates again or extract the full ZIP.');
      }
    }
    final removed = <String>[];
    if (patch) {
      for (final name in (manifest['patch'] as Map<String, dynamic>)['removed'] as List<dynamic>) {
        if (name is! String || !_safePath(name) || files.containsKey(name)) {
          throw const FormatException('Invalid removed file.');
        }
        removed.add(name);
      }
    }
    final changed = <String>[];
    for (final name in files.keys) {
      if (await File(p.join(stage.path, name)).exists()) changed.add(name);
    }
    changed.add(windowsManifestName);
    final plan = File(p.join(work.path, 'plan.json'));
    await plan.writeAsString(jsonEncode({
      'target': target.path, 'stage': stage.path, 'executable': executable,
      'pid': pid, 'changed': changed, 'removed': removed, 'hashes': files,
    }));
    final script = File(p.join(work.path, 'apply.ps1'));
    await script.writeAsString(_applyScript);
    await Process.start('powershell.exe', [
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
      '-File', script.path, plan.path,
    ], mode: ProcessStartMode.detached);
    exit(0);
  } catch (_) {
    try { await work.delete(recursive: true); } catch (_) {}
    rethrow;
  }
}

/// Backup only known application files. Never clear the installation folder.
const _applyScript = r'''
param([string]$planPath)
$ErrorActionPreference = 'Stop'
$plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json
$work = Split-Path -Parent $planPath
$backup = Join-Path $work 'backup'
$log = Join-Path $work 'update.log'
$applied = New-Object System.Collections.Generic.List[object]
function Write-Log([string]$message) {
  Add-Content -LiteralPath $log -Value $message
}
try {
  $running = Get-Process -Id $plan.pid -ErrorAction SilentlyContinue
  if ($running) { $running | Wait-Process -Timeout 30 }
  # A second instance also keeps DLLs locked. Fail rather than killing it.
  foreach ($name in @($plan.changed) + @($plan.removed)) {
    $dest = Join-Path $plan.target $name
    $saved = Join-Path $backup $name
    $existed = Test-Path -LiteralPath $dest -PathType Leaf
    if ($existed) {
      New-Item -ItemType Directory -Path (Split-Path -Parent $saved) -Force | Out-Null
      Copy-Item -LiteralPath $dest -Destination $saved -Force
    }
    $applied.Add(@{dest=$dest; saved=$saved; existed=$existed})
    if ($plan.changed -contains $name) {
      New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
      Copy-Item -LiteralPath (Join-Path $plan.stage $name) -Destination $dest -Force
    } elseif ($existed) {
      Remove-Item -LiteralPath $dest -Force
    }
  }
  foreach ($entry in $plan.hashes.PSObject.Properties) {
    $actual = (Get-FileHash -LiteralPath (Join-Path $plan.target $entry.Name) -Algorithm SHA256).Hash
    if ($actual -ne $entry.Value) { throw "Verification failed: $($entry.Name)" }
  }
  Write-Log 'Update verified.'
  Start-Process -FilePath $plan.executable -WorkingDirectory $plan.target -ErrorAction Stop
} catch {
  Write-Log $_.Exception.Message
  for ($i = $applied.Count - 1; $i -ge 0; $i--) {
    $item = $applied[$i]
    try {
      if ($item.existed) {
        Copy-Item -LiteralPath $item.saved -Destination $item.dest -Force
      } elseif (Test-Path -LiteralPath $item.dest) {
        Remove-Item -LiteralPath $item.dest -Force
      }
    } catch { Write-Log "Rollback: $($_.Exception.Message)" }
  }
  Add-Type -AssemblyName System.Windows.Forms
  [void][System.Windows.Forms.MessageBox]::Show(
    "DeviceStream could not install the update. Close any other DeviceStream windows and try again. Details: $log",
    'DeviceStream update failed')
  exit 1
}
try {
  # Refresh the shortcut only after a verified installation.
  $desktop = [Environment]::GetFolderPath('DesktopDirectory')
  if ($desktop -and (Test-Path -LiteralPath $desktop)) {
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut((Join-Path $desktop 'DeviceStream.lnk'))
    $shortcut.TargetPath = $plan.executable
    $shortcut.WorkingDirectory = $plan.target
    $shortcut.IconLocation = "$($plan.executable),0"
    $shortcut.Save()
  }
} catch { Write-Log "Shortcut: $($_.Exception.Message)" }
try { Remove-Item -LiteralPath $work -Recurse -Force } catch {}
''';
