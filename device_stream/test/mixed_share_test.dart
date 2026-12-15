import 'dart:io';
import 'package:device_stream/host/path_guard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('mixed selection lists directories and files, with bounded access', () async {
    final root = await Directory.systemTemp.createTemp('mixed-share');
    addTearDown(() => root.delete(recursive: true));
    final folder = await Directory(p.join(root.path, 'notes')).create();
    final nested = await File(p.join(folder.path, 'unit.txt')).writeAsString('notes');
    final file = await File(p.join(root.path, 'image.png')).writeAsString('image');
    await File(p.join(root.path, 'private.txt')).writeAsString('private');
    final guard = await PathGuard.files([folder.path, file.path, file.path]);
    final entries = await guard.children('');
    expect(entries!.keys, unorderedEquals(['notes', 'image.png']));
    expect(entries['notes'], isA<Directory>());
    expect(await guard.resolve('notes/unit.txt'), await nested.resolveSymbolicLinks());
    expect(await guard.resolve('notes/../private.txt'), isNull);
    expect(await guard.resolve('private.txt'), isNull);
  });
}
