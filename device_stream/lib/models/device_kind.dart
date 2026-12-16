import 'dart:io';

/// Presentation metadata only; never used to authorize a connection.
enum DeviceKind {
  phone, computer, unknown;

  static DeviceKind get local => Platform.isAndroid || Platform.isIOS
      ? phone : Platform.isWindows || Platform.isMacOS || Platform.isLinux
          ? computer : unknown;

  static DeviceKind parse(Object? value) => switch (value) {
    'phone' => phone,
    'computer' => computer,
    _ => unknown,
  };
}
