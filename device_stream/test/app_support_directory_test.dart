import 'dart:io';

import 'package:device_stream/services/app_support_directory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('renamed Windows product keeps its original application data root', () {
    final renamed = Directory(r'C:\Users\Student\AppData\Roaming\com.example\MyStream');
    expect(stableSupportDirectory(renamed, windows: true).path,
      r'C:\Users\Student\AppData\Roaming\com.example\DeviceStream');
    final old = Directory(r'C:\Users\Student\AppData\Roaming\com.example\DeviceStream');
    expect(stableSupportDirectory(old, windows: true), same(old));
    final android = Directory('/data/user/0/com.example.device_stream/files');
    expect(stableSupportDirectory(android, windows: false), same(android));
  });
}
