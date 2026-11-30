import 'dart:io';

import 'package:fl_clash/common/trash.dart';
import 'package:fl_clash/core/profile_generation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

void main() {
  late Directory dir;
  setUp(() => dir = scratchTempDir('profile_generation_test'));
  tearDown(() => trashDir(dir));

  for (final failAfter in [1, 2]) {
    test(
      'failure after swap $failAfter restores all original members',
      () async {
        final members = <ProfileGenerationMember>[];
        for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
          final live = '${dir.path}/$name';
          final staged = '${dir.path}/$name.staged';
          await File(live).writeAsString('$name old');
          await File(staged).writeAsString('$name new');
          members.add((live: live, staged: staged));
        }
        await expectLater(
          publishProfileGeneration(
            members,
            quarantine: moveToTrash,
            afterInstall: (count) async {
              if (count == failAfter) throw StateError('injected failure');
            },
          ),
          throwsStateError,
        );
        for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
          expect(await File('${dir.path}/$name').readAsString(), '$name old');
        }
      },
    );
  }

  test('failure after second swap restores absent siblings', () async {
    final main = '${dir.path}/main';
    final xray = '${dir.path}/main.xray.txt';
    final endpoints = '${dir.path}/main.endpoints.json';
    await File(main).writeAsString('old');
    for (final path in [main, xray, endpoints]) {
      await File('$path.staged').writeAsString('new');
    }
    await expectLater(
      publishProfileGeneration(
        [
          (live: main, staged: '$main.staged'),
          (live: xray, staged: '$xray.staged'),
          (live: endpoints, staged: '$endpoints.staged'),
        ],
        quarantine: moveToTrash,
        afterInstall: (count) async {
          if (count == 2) throw StateError('injected failure');
        },
      ),
      throwsStateError,
    );
    expect(await File(main).readAsString(), 'old');
    expect(await File(xray).exists(), isFalse);
    expect(await File(endpoints).exists(), isFalse);
  });
}
