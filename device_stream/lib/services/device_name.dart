import 'dart:io';

/// Android reports "localhost" as its host name.
String deviceName() =>
    Platform.isAndroid ? 'Android phone' : Platform.localHostname;
