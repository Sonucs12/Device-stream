import 'dart:async';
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

String get _windowsPowerShell {
  final root = Platform.environment['SystemRoot'] ?? Platform.environment['WINDIR'];
  if (root != null) {
    final executable = p.join(root, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
    if (File(executable).existsSync()) return executable;
  }
  return 'powershell.exe';
}

Future<ProcessResult> _powerShell(List<String> arguments) => Process.run(
  _windowsPowerShell,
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
  \$shell = New-Object -ComObject WScript.Shell
  \$shortcut = \$shell.CreateShortcut(\$link)
  \$shortcut.TargetPath = ${_quote(Platform.resolvedExecutable)}
  \$shortcut.WorkingDirectory = ${_quote(File(Platform.resolvedExecutable).parent.path)}
  \$shortcut.IconLocation = ${_quote('${Platform.resolvedExecutable},0')}
  \$shortcut.Save()
}
''']);
  } catch (_) {
    // A redirected or protected desktop must not prevent launching the app.
  }
}

/// Only an incompatible patch should trigger a full release download.
class WindowsPatchMismatch implements Exception {
  const WindowsPatchMismatch(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Start the installer through a short, observable PowerShell launcher.
/// Windows Start-Process creates an independent process with its own output
/// files. The launcher exits only after the child has loaded the plan.
Future<void> launchWindowsInstaller(Directory work, {bool handshakeOnly = false}) async {
  final launcher = File(p.join(work.path, 'launch.ps1'));
  final entry = File(p.join(work.path, 'installer-entry.ps1'));
  final ready = File(p.join(work.path, 'ready'));
  await launcher.writeAsString(windowsLauncherScript);
  await entry.writeAsString(windowsInstallerEntryScript);
  // Process.run waits for the output streams to reach EOF. A Windows child
  // can inherit a pipe handle, causing a circular wait: the installer waits
  // for proceed, while the parent waits for a pipe that stays open.
  final process = await Process.start(_windowsPowerShell, [
    '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
    '-File', launcher.path,
    if (handshakeOnly) '-HandshakeOnly',
  ], workingDirectory: work.path);
  final stdout = StringBuffer();
  final stderr = StringBuffer();
  final out = process.stdout.transform(systemEncoding.decoder).listen(stdout.write);
  final err = process.stderr.transform(systemEncoding.decoder).listen(stderr.write);
  int? exitCode;
  unawaited(process.exitCode.then((code) { exitCode = code; }));
  final launcherReady = File(p.join(work.path, 'launcher-ready'));
  final startupError = File(p.join(work.path, 'startup-error.txt'));
  try {
    final timeout = Stopwatch()..start();
    while (timeout.elapsed < const Duration(seconds: 30)) {
      if (await startupError.exists() || (exitCode != null && exitCode != 0)) break;
      if (await launcherReady.exists() && await ready.exists()) {
        // The child has loaded the plan and the launcher confirmed it is alive.
        await File(p.join(work.path, 'proceed')).writeAsString('ok', flush: true);
        return;
      }
      if (exitCode == 0 && !await launcherReady.exists()) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final diagnostics = <String>[stderr.toString().trim(), stdout.toString().trim()];
    for (final name in ['startup-error.txt', 'installer-stderr.txt', 'installer-stdout.txt', 'update.log']) {
      final file = File(p.join(work.path, name));
      try {
        if (await file.exists()) {
          final details = (await file.readAsString()).trim();
          if (details.isNotEmpty) diagnostics.add('$name: $details');
        }
      } on FileSystemException {
        // Diagnostic file may still be in use.
      }
    }
    final detail = diagnostics.where((s) => s.isNotEmpty).join('\n');
    throw FileSystemException(
      'Windows installer startup failed. ${detail.isEmpty ? 'No startup confirmation.' : detail}',
      work.path,
    );
  } finally {
    // Do not wait for pipe EOF; the independent installer may still be alive.
    unawaited(out.cancel());
    unawaited(err.cancel());
  }
}

/// The independent child reports script failures, even before the apply
/// script has initialized its own logger. All paths are resolved locally
/// from the script directory rather than interpolated into executable code.
const windowsInstallerEntryScript = r'''
param([switch]$HandshakeOnly)
$ErrorActionPreference = 'Stop'
try {
  $apply = [IO.Path]::Combine($PSScriptRoot, 'apply.ps1')
  $plan = [IO.Path]::Combine($PSScriptRoot, 'plan.json')
  & $apply -planPath $plan -HandshakeOnly:$HandshakeOnly
} catch {
  [IO.File]::WriteAllText([IO.Path]::Combine($PSScriptRoot, 'startup-error.txt'),
    ($_.ToString() + [Environment]::NewLine + $_.ScriptStackTrace))
  exit 1
}
''';

/// Run synchronously from Dart, but start the actual installer independently.
/// Redirect its output to files rather than inheriting Dart's output pipes.
const windowsLauncherScript = r'''
param([switch]$HandshakeOnly)
$ErrorActionPreference = 'Stop'
$work = $PSScriptRoot
$entry = [IO.Path]::Combine($work, 'installer-entry.ps1')
$ready = [IO.Path]::Combine($work, 'ready')
$errorFile = [IO.Path]::Combine($work, 'startup-error.txt')
try {
  $exe = [IO.Path]::Combine($PSHOME, 'powershell.exe')
  $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $entry + '"'
  if ($HandshakeOnly) { $arguments += ' -HandshakeOnly' }
  $child = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $work -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput ([IO.Path]::Combine($work, 'installer-stdout.txt')) `
    -RedirectStandardError ([IO.Path]::Combine($work, 'installer-stderr.txt'))
  $deadline = [DateTime]::UtcNow.AddSeconds(25)
  while (![IO.File]::Exists($ready)) {
    if ([IO.File]::Exists($errorFile)) { throw [IO.File]::ReadAllText($errorFile) }
    if ($child.HasExited) { throw ('Installer exited before startup confirmation: ' + $child.ExitCode) }
    if ([DateTime]::UtcNow -ge $deadline) { throw 'Installer did not confirm startup within 25 seconds.' }
    [Threading.Thread]::Sleep(100)
  }
  if ($child.HasExited) { throw ('Installer stopped after startup confirmation: ' + $child.ExitCode) }
  [IO.File]::WriteAllText([IO.Path]::Combine($work, 'launcher-ready'), 'ready')
  $child.Dispose()
  exit 0
} catch {
  [Console]::Error.WriteLine($_.ToString() + [Environment]::NewLine + $_.ScriptStackTrace)
  exit 1
}
''';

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
  var launching = false;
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
        if (patch) throw const WindowsPatchMismatch('The installed files do not match this patch. A full update is required.');
        throw const FormatException('Update files do not match the release.');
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
    await script.writeAsString(windowsApplyScript);
    launching = true;
    await launchWindowsInstaller(work);
    exit(0);
  } catch (_) {
    // Retain the workspace on a startup failure for diagnosis. A timed-out
    // installer has no proceed marker and cannot modify the installed app.
    if (!launching) {
      try { await work.delete(recursive: true); } catch (_) {}
    }
    rethrow;
  }
}

/// Backup only known application files. Never clear the installation folder.
const windowsApplyScript = r'''
param([string]$planPath, [switch]$TestOnly, [switch]$HandshakeOnly)
$ErrorActionPreference = 'Stop'
$work = [IO.Path]::GetDirectoryName($planPath)
$backup = [IO.Path]::Combine($work, 'backup')
$log = [IO.Path]::Combine($work, 'update.log')
$plan = [IO.File]::ReadAllText($planPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
$applied = @()
# Use .NET directly so verification does not depend on PowerShell module loading.
function Get-Sha256([string]$path) {
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    $stream = [System.IO.File]::OpenRead($path)
    try {
      return [System.BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '').ToLowerInvariant()
    } finally {
      $stream.Dispose()
    }
  } finally {
    $sha.Dispose()
  }
}
function Write-Log([string]$message) {
  [IO.File]::AppendAllText($log, $message + [Environment]::NewLine)
  if ($TestOnly) { Write-Host $message }
}
# Complete startup before entering the replacement/rollback phase.
if (!$TestOnly) {
  Write-Log ('Preparing installation into ' + $plan.target)
  [IO.File]::WriteAllText([IO.Path]::Combine($work, 'ready'), 'ready')
  $deadline = [DateTime]::UtcNow.AddSeconds(40)
  while (![IO.File]::Exists([IO.Path]::Combine($work, 'proceed'))) {
    if ([DateTime]::UtcNow -ge $deadline) { throw 'The app did not acknowledge installer startup.' }
    [Threading.Thread]::Sleep(125)
  }
  if ($HandshakeOnly) {
    [IO.File]::WriteAllText([IO.Path]::Combine($work, 'handshake-complete'), 'ok')
    exit 0
  }
  if ($env:LOCALAPPDATA) {
    try {
      $logDir = [IO.Path]::Combine($env:LOCALAPPDATA, 'DeviceStream')
      [void][IO.Directory]::CreateDirectory($logDir)
      $log = [IO.Path]::Combine($logDir, 'update.log')
    } catch {}
  }
}
try {
  if (!$TestOnly) {
    Write-Log ('Installing into ' + $plan.target)
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    while ($true) {
      try { $original = [Diagnostics.Process]::GetProcessById([int]$plan.pid) } catch { break }
      try { if ($original.HasExited) { break } } finally { $original.Dispose() }
      if ([DateTime]::UtcNow -ge $deadline) { throw 'The original app is still running.' }
      [Threading.Thread]::Sleep(200)
    }
  }
  # A second instance also keeps DLLs locked. Fail rather than killing it.
  $names = @($plan.changed) + @($plan.removed)
  foreach ($name in $names) {
    if ([string]::IsNullOrWhiteSpace($name)) { continue }
    $dest = Join-Path $plan.target $name
    $saved = Join-Path $backup $name
    $existed = [IO.File]::Exists($dest)
    if ($existed) {
      [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($saved))
      [IO.File]::Copy($dest, $saved, $true)
    }
    $applied += @{dest=$dest; saved=$saved; existed=$existed}
    if ($plan.changed -contains $name) {
      [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
      [IO.File]::Copy((Join-Path $plan.stage $name), $dest, $true)
    } elseif ($existed) {
      [IO.File]::Delete($dest)
    }
  }
  foreach ($entry in $plan.hashes.PSObject.Properties) {
    $actual = Get-Sha256 (Join-Path $plan.target $entry.Name)
    if ($actual -ne $entry.Value) { throw "Verification failed: $($entry.Name)" }
  }
  Write-Log 'Update verified.'
  if (!$TestOnly) {
    $updated = Start-Process -FilePath $plan.executable -WorkingDirectory $plan.target -PassThru -ErrorAction Stop
    Start-Sleep -Seconds 2
    if ($updated.HasExited) { throw 'The updated app could not stay open.' }
  }
} catch {
  Write-Log ('Installer failure: ' + $_.ToString() + ' at ' + $_.ScriptStackTrace)
  for ($i = $applied.Count - 1; $i -ge 0; $i--) {
    $item = $applied[$i]
    try {
      if ($item.existed) {
        [IO.File]::Copy($item.saved, $item.dest, $true)
      } elseif (Test-Path -LiteralPath $item.dest) {
        Remove-Item -LiteralPath $item.dest -Force
      }
    } catch { Write-Log "Rollback: $($_.Exception.Message)" }
  }
  if (!$TestOnly) {
    # Reopen the restored app, unless the original never closed.
    if (!(Get-Process -Id $plan.pid -ErrorAction SilentlyContinue)) {
      try {
        Start-Process -FilePath $plan.executable -WorkingDirectory $plan.target
      } catch { Write-Log "Restart: $($_.Exception.Message)" }
    }
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show(
      "DeviceStream could not install the update. Details: $log",
      'DeviceStream update failed')
  }
  exit 1
}
if ($TestOnly) { exit 0 }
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
