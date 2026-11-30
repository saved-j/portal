import 'dart:io';
import 'dart:convert';

import 'package:fl_clash/core/profile_generation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

void main() {
  late Directory dir;
  setUp(() => dir = scratchTempDir('profile_platform_test'));
  tearDown(() => trashDir(dir));

  for (final host in [
    ProfileHostPlatform.windows,
    ProfileHostPlatform.android,
  ]) {
    test('$host restores each interrupted swap', () async {
      final adapter = ProfileGenerationAdapter(
        host: host,
        securePrivatePath: (path, directory) async {},
      );
      for (final failure in [0, 1, 2, 3]) {
        final owner = 'owner$failure';
        final members = <ProfileGenerationMember>[];
        for (final name in [
          owner,
          '$owner.xray.txt',
          '$owner.endpoints.json',
        ]) {
          final live = '${dir.path}/$name';
          await File(live).writeAsString('old $name');
          final staged = '$live.staged';
          await File(staged).writeAsString('new $name');
          members.add((live: live, staged: staged));
        }
        await expectLater(
          publishProfileGeneration(
            members,
            adapter: adapter,
            quarantine: (path) async => true,
            afterInstall: (count) async {
              if (count == failure) throw StateError('injected');
            },
          ),
          throwsStateError,
        );
        await recoverProfileGenerations(dir.path, adapter: adapter);
        for (final member in members) {
          expect(
            await File(member.live).readAsString(),
            'old ${File(member.live).uri.pathSegments.last}',
          );
        }
      }
    });

    test('$host fails closed before publishing when privacy fails', () async {
      final live = '${dir.path}/owner';
      await File(live).writeAsString('old');
      await File('$live.staged').writeAsString('new');
      final adapter = ProfileGenerationAdapter(
        host: host,
        securePrivatePath: (path, directory) async =>
            throw FileSystemException('privacy failed', path),
      );
      await expectLater(
        publishProfileGeneration(
          [(live: live, staged: '$live.staged')],
          adapter: adapter,
          quarantine: (path) async => true,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await File(live).readAsString(), 'old');
    });

    test(
      '$host rejects traversal in a pending journal before mutation',
      () async {
        final adapter = ProfileGenerationAdapter(
          host: host,
          securePrivatePath: (path, directory) async {},
        );
        final live = File('${dir.path}/owner');
        await live.writeAsString('accepted');
        final pending = Directory('${dir.path}/owner.generation.pending');
        await pending.create();
        await File('${pending.path}/manifest.json').writeAsString(
          jsonEncode({
            'version': 1,
            'members': [
              {'live': '../outside', 'present': false, 'digest': 'absent'},
            ],
          }),
        );
        await expectLater(
          recoverProfileGenerations(dir.path, adapter: adapter),
          throwsStateError,
        );
        expect(await live.readAsString(), 'accepted');
      },
    );
  }
}
