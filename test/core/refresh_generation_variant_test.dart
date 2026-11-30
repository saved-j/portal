import 'dart:io';

import 'package:fl_clash/core/refresh_generation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUpAll(() async {
    root = scratchTempDir('refresh_generation_variant_test');
  });

  tearDownAll(() => trashDir(root));

  String mainPath(String name) => '${root.path}/$name';
  String variantLive(String main, String id) => '$main.simple.$id.txt';

  test('a flat variant member is installed in the same transaction', () async {
    final main = mainPath('profile-1');
    await File('$main.stage-main').writeAsString('new-main');
    await File('$main.simple.xray-1.txt.stage').writeAsString('new-variant');

    await RefreshGeneration.publish(main, [
      (live: main, staged: '$main.stage-main'),
      (
        live: variantLive(main, 'xray-1'),
        staged: '$main.simple.xray-1.txt.stage',
      ),
    ]);

    expect(await File(main).readAsString(), 'new-main');
    expect(
      await File(variantLive(main, 'xray-1')).readAsString(),
      'new-variant',
    );
  });

  test('a fault after an extra member restores every previous byte', () async {
    final main = mainPath('profile-2');
    await File(main).writeAsString('old-main');
    await File('$main.xray.txt').writeAsString('old-xray');
    await File(variantLive(main, 'xray-1')).writeAsString('old-variant');
    await File('$main.stage-main').writeAsString('new-main');
    await File('$main.xray.txt.stage').writeAsString('new-xray');
    await File('$main.simple.xray-1.txt.stage').writeAsString('new-variant');

    await expectLater(
      RefreshGeneration.publish(
        main,
        [
          (live: main, staged: '$main.stage-main'),
          (live: '$main.xray.txt', staged: '$main.xray.txt.stage'),
          (
            live: variantLive(main, 'xray-1'),
            staged: '$main.simple.xray-1.txt.stage',
          ),
        ],
        afterInstall: (count) async {
          if (count == 3) throw StateError('synthetic publication fault');
        },
      ),
      throwsStateError,
    );

    // The whole generation is back to its previous bytes: the extra variant
    // member is restored along with the fixed members, none of them lost.
    expect(await File(main).readAsString(), 'old-main');
    expect(await File('$main.xray.txt').readAsString(), 'old-xray');
    expect(
      await File(variantLive(main, 'xray-1')).readAsString(),
      'old-variant',
    );
  });

  test('the same live target is refused for any member', () async {
    final main = mainPath('profile-3');
    await File('$main.stage-main').writeAsString('x');
    await File('$main.simple.xray-1.txt.stage').writeAsString('x');

    await expectLater(
      RefreshGeneration.publish(main, [
        (live: variantLive(main, 'xray-1'), staged: '$main.stage-main'),
        (
          live: variantLive(main, 'xray-1'),
          staged: '$main.simple.xray-1.txt.stage',
        ),
      ]),
      throwsStateError,
    );
  });

  test('a variant member that traverses the directory is refused', () async {
    final main = mainPath('profile-4');
    await File('$main.stage-main').writeAsString('x');

    await expectLater(
      RefreshGeneration.publish(main, [
        (live: '$main.simple.../../evil.txt', staged: '$main.stage-main'),
      ]),
      throwsArgumentError,
    );
  });

  test('a symlink at a variant member is refused', () async {
    final main = mainPath('profile-5');
    final victim = '${root.path}/victim.txt';
    await File(victim).writeAsString('victim');
    final live = variantLive(main, 'xray-1');
    await Link(live).create(victim);
    await File('$main.simple.xray-1.txt.stage').writeAsString('x');

    await expectLater(
      RefreshGeneration.publish(main, [
        (live: live, staged: '$main.simple.xray-1.txt.stage'),
      ]),
      throwsA(isA<FileSystemException>()),
    );
  });
}
