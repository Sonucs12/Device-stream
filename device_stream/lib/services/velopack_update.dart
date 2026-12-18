import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import 'update_service.dart' show releaseRepo;

const _repository = 'https://github.com/$releaseRepo';
const _packageId = 'Sonucs12.DeviceStream';

bool get isVelopackInstallation {
  if (!Platform.isWindows) return false;
  final current = File(Platform.resolvedExecutable).parent;
  return File(p.join(current.path, 'sq.version')).existsSync() &&
      File(p.join(current.parent.path, 'Update.exe')).existsSync();
}

String get _libraryPath => p.join(
  File(Platform.resolvedExecutable).parent.path, 'devicestream_velopack.dll',
);
DynamicLibrary _library() => DynamicLibrary.open(_libraryPath);

/// Run lifecycle hooks before Flutter; keep update application explicit.
void initializeVelopackApp() {
  if (!Platform.isWindows) return;
  if (!isVelopackInstallation && !File(_libraryPath).existsSync()) return;
  final lib = _library();
  lib.lookupFunction<Void Function(Bool), void Function(bool)>(
    'vpkc_app_set_auto_apply_on_startup',
  )(false);
  lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
    'vpkc_app_run',
  )(nullptr);
}

int? velopackBuildNumber(String version) {
  final match = RegExp(r'^0\.1\.([1-9][0-9]*)$').firstMatch(version);
  return match == null ? null : int.tryParse(match.group(1)!);
}

typedef VelopackUpdate = ({int build, int size, bool ready});
typedef _Progress = Void Function(Pointer<Void>, Size);
typedef UpdatePackage = ({String name, int size});
typedef UpdateDownloadBytes = ({int received, int total, bool preparing});
typedef _DownloadPlan = ({UpdatePackage full, List<UpdatePackage> deltas});

/// Read only the package files selected by Velopack. In particular, a full
/// package reconstructed from delta files is not counted as network data.
class UpdatePackageMeter {
  UpdatePackageMeter(this.directory, this.full, this.deltas);
  final Directory directory;
  final UpdatePackage full;
  final List<UpdatePackage> deltas;
  bool _fullFallback = false;
  double _highestProgress = 0;
  int _deltaBytes = 0;

  int _length(UpdatePackage package) {
    int length(String name) {
      try { return File(p.join(directory.path, name)).lengthSync(); }
      on FileSystemException { return 0; }
    }
    final complete = length(package.name);
    final partial = length(p.setExtension(package.name, '.partial'));
    return (complete > partial ? complete : partial).clamp(0, package.size).toInt();
  }

  UpdateDownloadBytes sample(double progress) {
    final fullBytes = _length(full);
    if (deltas.isEmpty) {
      return (received: fullBytes, total: full.size, preparing: fullBytes >= full.size);
    }
    final total = deltas.fold<int>(0, (sum, item) => sum + item.size);
    final received = deltas.fold<int>(0, (sum, item) => sum + _length(item));
    // Velopack can switch to the full package if patching fails. Its progress
    // restarts, while normal reconstruction advances from 70 to 100.
    if (fullBytes > 0 &&
        ((received < total && _deltaBytes < total) ||
         (_highestProgress >= .7 && progress < _highestProgress))) {
      _fullFallback = true;
    }
    if (progress > _highestProgress) _highestProgress = progress;
    if (received > _deltaBytes) _deltaBytes = received;
    if (_fullFallback) {
      return (received: fullBytes, total: full.size, preparing: fullBytes >= full.size);
    }
    return (received: _deltaBytes, total: total, preparing: _deltaBytes >= total);
  }
}


// Upstream 1.2.161 C ABI.
final class _Asset extends Struct {
  external Pointer<Utf8> packageId;
  external Pointer<Utf8> version;
  external Pointer<Utf8> type;
  external Pointer<Utf8> fileName;
  external Pointer<Utf8> sha1;
  external Pointer<Utf8> sha256;
  @Uint64()
  external int size;
  external Pointer<Utf8> notesMarkdown;
  external Pointer<Utf8> notesHtml;
}

final class _Info extends Struct {
  external Pointer<_Asset> targetFullRelease;
  external Pointer<_Asset> baseRelease;
  external Pointer<Pointer<_Asset>> deltasToTarget;
  @Size()
  external int deltasToTargetCount;
  @Bool()
  external bool isDowngrade;
}

class _Api {
  _Api(this.localFeed);
  final String? localFeed;
  final lib = _library();
  late final newFileSource = lib.lookupFunction<
    Pointer<Void> Function(Pointer<Utf8>), Pointer<Void> Function(Pointer<Utf8>)
  >('vpkc_new_source_file');

  late final newSource = lib.lookupFunction<
    Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, Bool),
    Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, bool)
  >('vpkc_new_source_github');
  late final freeSource = lib.lookupFunction<
    Void Function(Pointer<Void>), void Function(Pointer<Void>)
  >('vpkc_free_source');
  late final newManager = lib.lookupFunction<
    Bool Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>),
    bool Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>)
  >('vpkc_new_update_manager_with_source');
  late final freeManager = lib.lookupFunction<
    Void Function(Pointer<Void>), void Function(Pointer<Void>)
  >('vpkc_free_update_manager');
  late final pending = lib.lookupFunction<
    Bool Function(Pointer<Void>, Pointer<Pointer<_Asset>>),
    bool Function(Pointer<Void>, Pointer<Pointer<_Asset>>)
  >('vpkc_update_pending_restart');
  late final check = lib.lookupFunction<
    Int8 Function(Pointer<Void>, Pointer<Pointer<_Info>>),
    int Function(Pointer<Void>, Pointer<Pointer<_Info>>)
  >('vpkc_check_for_updates');
  late final download = lib.lookupFunction<
    Bool Function(Pointer<Void>, Pointer<_Info>, Pointer<NativeFunction<_Progress>>, Pointer<Void>),
    bool Function(Pointer<Void>, Pointer<_Info>, Pointer<NativeFunction<_Progress>>, Pointer<Void>)
  >('vpkc_download_updates');
  late final apply = lib.lookupFunction<
    Bool Function(Pointer<Void>, Pointer<_Asset>, Bool, Bool, Pointer<Pointer<Utf8>>, Size),
    bool Function(Pointer<Void>, Pointer<_Asset>, bool, bool, Pointer<Pointer<Utf8>>, int)
  >('vpkc_wait_exit_then_apply_updates');
  late final freeAsset = lib.lookupFunction<
    Void Function(Pointer<_Asset>), void Function(Pointer<_Asset>)
  >('vpkc_free_asset');
  late final freeInfo = lib.lookupFunction<
    Void Function(Pointer<_Info>), void Function(Pointer<_Info>)
  >('vpkc_free_update_info');
  late final lastError = lib.lookupFunction<
    Size Function(Pointer<Utf8>, Size), int Function(Pointer<Utf8>, int)
  >('vpkc_get_last_error');

  Never fail(String operation) {
    final buffer = calloc<Uint8>(8192).cast<Utf8>();
    try {
      final size = lastError(buffer, 8192);
      final message = size > 0 && size <= 8192 ? buffer.toDartString() : '';
      throw StateError(message.isEmpty ? operation : '$operation: $message');
    } finally {
      calloc.free(buffer);
    }
  }

  T withManager<T>(T Function(Pointer<Void>) action) {
    final url = (localFeed ?? _repository).toNativeUtf8();
    final result = calloc<Pointer<Void>>();
    Pointer<Void> source = nullptr;
    try {
      source = localFeed == null ? newSource(url, nullptr, false) : newFileSource(url);
      if (source == nullptr) fail('Could not initialize update source');
      if (!newManager(source, nullptr, nullptr, result)) {
        fail('Could not initialize Windows updater');
      }
      return action(result.value);
    } finally {
      if (result.value != nullptr) freeManager(result.value);
      if (source != nullptr) freeSource(source);
      calloc.free(result);
      calloc.free(url);
    }
  }

  VelopackUpdate describe(Pointer<_Asset> asset, {required bool ready}) {
    if (asset == nullptr || asset.ref.packageId.toDartString() != _packageId) {
      throw StateError('Unexpected Windows update package.');
    }
    final build = velopackBuildNumber(asset.ref.version.toDartString());
    if (build == null) throw StateError('Unexpected Windows update version.');
    return (build: build, size: asset.ref.size, ready: ready);
  }

  UpdatePackage package(Pointer<_Asset> asset) {
    final name = p.basename(asset.ref.fileName.toDartString());
    return (name: name, size: asset.ref.size);
  }

  _DownloadPlan plan(Pointer<_Info> info) {
    final full = package(info.ref.targetFullRelease);
    final deltas = <UpdatePackage>[];
    if (info.ref.baseRelease != nullptr && info.ref.deltasToTarget != nullptr) {
      for (var i = 0; i < info.ref.deltasToTargetCount; i++) {
        final asset = info.ref.deltasToTarget[i];
        if (asset != nullptr) deltas.add(package(asset));
      }
    }
    return (full: full, deltas: deltas);
  }

  T withPending<T>(Pointer<Void> manager, T Function(Pointer<_Asset>) action) {
    final result = calloc<Pointer<_Asset>>();
    try {
      final found = pending(manager, result);
      return action(found ? result.value : nullptr);
    } finally {
      if (result.value != nullptr) freeAsset(result.value);
      calloc.free(result);
    }
  }

  T withUpdate<T>(Pointer<Void> manager, T Function(Pointer<_Info>) action) {
    final result = calloc<Pointer<_Info>>();
    try {
      final code = check(manager, result);
      if (code == -1) fail('Could not check for updates');
      if (code == 1 || code == 2) return action(nullptr);
      if (code != 0 || result.value == nullptr) {
        throw StateError('Unexpected update check response.');
      }
      return action(result.value);
    } finally {
      if (result.value != nullptr) freeInfo(result.value);
      calloc.free(result);
    }
  }
}

/// Native network work must not block the UI isolate. Check the pending
/// package first, allowing an already downloaded update to install offline.
Future<VelopackUpdate?> checkVelopackUpdate({String? localFeed}) => Isolate.run(() {
  final api = _Api(localFeed);
  return api.withManager<VelopackUpdate?>((manager) {
    final cached = api.withPending(manager, (asset) =>
      asset == nullptr ? null : api.describe(asset, ready: true));
    if (cached != null) return cached;
    return api.withUpdate<VelopackUpdate?>(manager, (info) {
      if (info == nullptr) return null;
      final next = api.describe(info.ref.targetFullRelease, ready: false);
      final plan = api.plan(info);
      final size = plan.deltas.isEmpty ? plan.full.size :
          plan.deltas.fold<int>(0, (sum, item) => sum + item.size);
      return (build: next.build, size: size, ready: false);
    });
  });
});

void _download(int build, int callbackAddress, String? localFeed, SendPort plans) {
  final api = _Api(localFeed);
  api.withManager<void>((manager) {
    final cached = api.withPending(manager, (asset) =>
      asset != nullptr && api.describe(asset, ready: true).build == build);
    if (cached) return;
    api.withUpdate<void>(manager, (info) {
      if (info == nullptr ||
          api.describe(info.ref.targetFullRelease, ready: false).build != build) {
        throw StateError('The available update changed. Check for updates again.');
      }
      plans.send(api.plan(info));
      final callback = Pointer<NativeFunction<_Progress>>.fromAddress(callbackAddress);
      if (!api.download(manager, info, callback, nullptr)) {
        api.fail('Could not download Windows update');
      }
    });
  });
}

Future<void> downloadVelopackUpdate(int build, void Function(double) onProgress, {
  String? localFeed,
  void Function(UpdateDownloadBytes)? onBytes,
}) async {
  final plans = ReceivePort();
  final packages = Directory(p.join(File(Platform.resolvedExecutable).parent.parent.path, 'packages'));
  UpdatePackageMeter? meter;
  double progress = 0;
  UpdateDownloadBytes? previous;
  void sample() {
    if (meter == null || onBytes == null) return;
    final next = meter!.sample(progress);
    if (next != previous) {
      previous = next;
      onBytes(next);
    }
  }
  final subscription = plans.listen((message) {
    final plan = message as _DownloadPlan;
    meter = UpdatePackageMeter(packages, plan.full, plan.deltas);
    sample();
  });
  final timer = onBytes == null ? null : Timer.periodic(const Duration(milliseconds: 250), (_) => sample());
  void report(Pointer<Void> context, int percent) {
    progress = (percent / 100).clamp(0.0, 1.0).toDouble();
    sample();
    onProgress(progress);
  }
  final callback = NativeCallable<_Progress>.listener(report);
  final address = callback.nativeFunction.address;
  try {
    await _runDownload(build, address, localFeed, plans.sendPort);
    // Completion is reported by the SDK, not by an inferred byte count.
    onProgress(1);
  } finally {
    timer?.cancel();
    await subscription.cancel();
    plans.close();
    callback.close();
  }
}

// The worker captures only sendable arguments, not Flutter or FFI handles.
Future<void> _runDownload(int build, int address, String? localFeed, SendPort plans) =>
    Isolate.run(() => _download(build, address, localFeed, plans));

Future<void> applyVelopackUpdate(int build, {String? localFeed}) => Isolate.run(() {
  final api = _Api(localFeed);
  api.withManager<void>((manager) {
    api.withPending<void>(manager, (asset) {
      if (asset == nullptr || api.describe(asset, ready: true).build != build) {
        throw StateError('The cached update is missing. Check for updates again.');
      }
      if (!api.apply(manager, asset, false, true, nullptr, 0)) {
        api.fail('Could not start Windows updater');
      }
    });
  });
});
