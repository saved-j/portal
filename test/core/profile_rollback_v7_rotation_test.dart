import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() => root = scratchTempDir('rollback_v7_flutter_'));
  tearDown(() => trashDir(root));

  test(
    'a runtime reader hides pending rotation and startup restores prior snapshot',
    () async {
      final profile = Profile.normal(label: 'B');
      final path = '${root.path}/${profile.id}';
      await File(path).writeAsString('B');
      final prior = Directory('$path.rollback');
      await prior.create();
      await File('${prior.path}/main').writeAsString('A');
      await File('${prior.path}/meta.json').writeAsString('{}');
      await sealRollbackSnapshot(prior.path, profile.id.toString());
      await snapshotProfileRollback(
        profile,
        path,
        nextFiles: (main: _bytes('C'), xray: null, endpoints: null),
      );
      expect(await hasProfileRollback(path), isFalse);
      expect(await loadProfileRollback(path), isNull);
      await recoverRollbackRotations(root.path);
      final snapshot = await loadProfileRollback(path);
      expect(utf8.decode(snapshot!.mainFile), 'A');
      expect(await File(path).readAsString(), 'B');
    },
  );

  test('a tampered member and wrong owner are rejected', () async {
    final profile = Profile.normal(label: 'B');
    final path = '${root.path}/${profile.id}';
    await File(path).writeAsString('B');
    await snapshotProfileRollback(
      profile,
      path,
      nextFiles: (main: _bytes('C'), xray: null, endpoints: null),
    );
    await File(path).writeAsString('C');
    await recoverRollbackRotations(root.path);
    final snapshot = '$path.rollback';
    expect(await hasProfileRollback(path), isTrue);
    await File('$snapshot/main').writeAsString('tampered');
    expect(await hasProfileRollback(path), isFalse);
    await expectLater(loadProfileRollback(path), throwsStateError);
  });

  test('an aliased ancestor works but a linked profiles directory is rejected',
      () async {
    final actual = Directory('${root.path}/actual/profiles');
    await actual.create(recursive: true);
    // The alias must be a real ancestor symlink: a relative target resolves
    // against the symlink's own directory and would dangle once `root` is
    // itself relative, so pin the target to an absolute path.
    await Link('${root.path}/alias').create('${root.absolute.path}/actual');
    await File('${actual.path}/123.yaml').writeAsString('original');
    final aliasRoot = '${root.path}/alias/profiles';

    expect(await rollbackRotationPending('$aliasRoot/123.yaml'), isFalse);
    await recoverRollbackRotations(aliasRoot);
    expect(await File('${actual.path}/123.yaml').readAsString(), 'original');

    final linkedRoot = Link('${root.path}/linked-profiles');
    await linkedRoot.create(actual.absolute.path);
    await expectLater(
      recoverRollbackRotations(linkedRoot.path),
      throwsA(isA<FileSystemException>()),
    );
  });
}
