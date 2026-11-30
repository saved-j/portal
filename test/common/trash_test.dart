import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/trash.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    tempDir = scratchTempDir('trash_test');
  });

  tearDownAll(() => trashDir(tempDir));

  test('moves a file out of its path', () async {
    final file = File('${tempDir.path}/x.txt');
    await file.safeWriteAsString('data');

    expect(await moveToTrash(file.path), isTrue);
    expect(file.existsSync(), isFalse);
  });

  test('moves a directory out of its path', () async {
    final dir = Directory('${tempDir.path}/sub');
    await dir.create(recursive: true);
    await File('${dir.path}/f.txt').safeWriteAsString('data');

    expect(await moveToTrash(dir.path), isTrue);
    expect(dir.existsSync(), isFalse);
  });

  test('a missing path is already gone', () async {
    expect(await moveToTrash('${tempDir.path}/nonexistent'), isTrue);
  });

  test('retains the path when the trash command fails', () async {
    final file = File('${tempDir.path}/keep.txt');
    await file.safeWriteAsString('keep me');
    final original = trashProcess;
    trashProcess = (executable, arguments) async =>
        ProcessResult(0, 1, '', 'trash unavailable');
    addTearDown(() => trashProcess = original);

    expect(await moveToTrash(file.path), isFalse);
    expect(file.existsSync(), isTrue);
    expect(await file.readAsString(), 'keep me');
  });
}
