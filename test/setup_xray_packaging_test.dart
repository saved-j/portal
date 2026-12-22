import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../setup.dart' as setup;
import 'helpers/scratch_temp.dart';

Uint8List _withPingSupport(ByteData bytes) => Uint8List.fromList([
  ...bytes.buffer.asUint8List(),
  ...'portal-xray-ping-v2'.codeUnits,
]);

/// Mach-O / ELF / PE fixtures, synthesised in memory: the guard reads the
/// executable header itself, so tests can exercise every architecture without
/// shipping binaries in the repository.
Uint8List machoThin(String arch) {
  final cputype = arch == 'arm64' ? 0x0100000c : 0x01000007; // ARM64, X86_64
  final bytes = ByteData(32);
  bytes.setUint32(0, 0xfeedfacf, Endian.little);
  bytes.setUint32(4, cputype, Endian.little);
  bytes.setUint32(8, 0, Endian.little);
  bytes.setUint32(12, 2, Endian.little); // MH_EXECUTE
  bytes.setUint32(16, 0, Endian.little);
  return _withPingSupport(bytes);
}

Uint8List machoUniversal(List<String> archs) {
  final header = 8 + archs.length * 20;
  final bytes = ByteData(header + archs.length * 8);
  bytes.setUint32(0, 0xcafebabe, Endian.big);
  bytes.setUint32(4, archs.length, Endian.big);
  for (var i = 0; i < archs.length; i++) {
    final cputype = archs[i] == 'arm64' ? 0x0100000c : 0x01000007;
    bytes.setUint32(8 + i * 20, cputype, Endian.big);
    bytes.setUint32(12 + i * 20, 0, Endian.big);
    bytes.setUint32(16 + i * 20, header + i * 8, Endian.big);
    bytes.setUint32(20 + i * 20, 8, Endian.big);
    bytes.setUint32(24 + i * 20, 2, Endian.big);
  }
  return _withPingSupport(bytes);
}

Uint8List elf(String arch) {
  final machine = arch == 'arm64' ? 183 : 62; // EM_AARCH64, EM_X86_64
  final bytes = ByteData(64);
  bytes.setUint8(0, 0x7f);
  bytes.setUint8(1, 0x45); // E
  bytes.setUint8(2, 0x4c); // L
  bytes.setUint8(3, 0x46); // F
  bytes.setUint8(4, 2); // ELFCLASS64
  bytes.setUint8(5, 1); // ELFDATA2LSB
  bytes.setUint16(18, machine, Endian.little);
  return _withPingSupport(bytes);
}

Uint8List pe(String arch) {
  final machine = arch == 'arm64' ? 0xaa64 : 0x8664; // ARM64, AMD64
  final bytes = ByteData(0x100);
  bytes.setUint8(0, 0x4d); // M
  bytes.setUint8(1, 0x5a); // Z
  bytes.setUint32(0x3c, 0x80, Endian.little);
  bytes.setUint32(0x80, 0x00004550, Endian.little); // PE\0\0
  bytes.setUint16(0x84, machine, Endian.little);
  return _withPingSupport(bytes);
}

File writeFixture(Directory dir, String name, List<int> bytes) {
  dir.createSync(recursive: true);
  return File(p.join(dir.path, name))..writeAsBytesSync(bytes);
}

void main() {
  group('Xray packaging guard', () {
    late Directory root;
    late Directory bundle;

    setUp(() {
      root = scratchTempDir('portal-xray-guard-');
      bundle = Directory(p.join(root.path, 'bundle', 'Contents', 'MacOS'));
    });

    tearDown(() => trashDir(root));

    test('an old core with the right architecture cannot ship', () {
      final source = writeFixture(
        root,
        'xray',
        machoThin('arm64').take(32).toList(),
      );
      expect(
        () => setup.stageXrayCore(
          platform: 'macos',
          arch: 'arm64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: {'PORTAL_XRAY_BIN': source.path},
        ),
        throwsA(
          isA<setup.XrayPackagingException>().having(
            (error) => error.toString(),
            'reason',
            contains('HTTPing/fallback'),
          ),
        ),
      );
      expect(File(p.join(bundle.path, 'xray')).existsSync(), isFalse);
    });

    test(
      'reads the architecture of Mach-O, universal, ELF and PE binaries',
      () {
        expect(setup.executableArchitecturesOf(machoThin('arm64')), {'arm64'});
        expect(setup.executableArchitecturesOf(machoThin('x64')), {'x64'});
        expect(
          setup.executableArchitecturesOf(machoUniversal(['x64', 'arm64'])),
          {'x64', 'arm64'},
        );
        expect(setup.executableArchitecturesOf(elf('x64')), {'x64'});
        expect(setup.executableArchitecturesOf(elf('arm64')), {'arm64'});
        expect(setup.executableArchitecturesOf(pe('x64')), {'x64'});
        expect(setup.executableArchitecturesOf(pe('arm64')), {'arm64'});
        expect(setup.executableArchitecturesOf(Uint8List(0)), isEmpty);
      },
    );

    test('a same-architecture binary for another OS is rejected', () {
      final source = writeFixture(root, 'linux-xray', elf('x64'));
      expect(
        () => setup.stageXrayCore(
          platform: 'macos',
          arch: 'amd64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: {'PORTAL_XRAY_BIN': source.path},
        ),
        throwsA(isA<setup.XrayPackagingException>()),
      );
      expect(File(p.join(bundle.path, 'xray')).existsSync(), isFalse);
    });

    test('macOS ARM stages the ARM core into the bundle', () {
      writeFixture(
        Directory(p.join(root.path, 'tool', 'cores')),
        'xray-darwin-arm64',
        machoThin('arm64'),
      );

      setup.stageXrayCore(
        platform: 'macos',
        arch: 'arm64',
        directory: bundle.path,
        name: 'xray',
        rootDir: root.path,
        environment: const {},
        executable: true,
      );

      final staged = File(p.join(bundle.path, 'xray'));
      expect(staged.existsSync(), isTrue);
      expect(staged.readAsBytesSync(), machoThin('arm64'));
    });

    test('macOS Intel stages the Intel core, not the ARM default', () {
      final cores = Directory(p.join(root.path, 'tool', 'cores'));
      writeFixture(cores, 'xray-darwin-arm64', machoThin('arm64'));
      writeFixture(cores, 'xray-darwin-amd64', machoThin('x64'));

      setup.stageXrayCore(
        platform: 'macos',
        arch: 'amd64',
        directory: bundle.path,
        name: 'xray',
        rootDir: root.path,
        environment: const {},
      );

      expect(
        File(p.join(bundle.path, 'xray')).readAsBytesSync(),
        machoThin('x64'),
      );
    });

    test('an ARM binary cannot be staged for an Intel target', () {
      writeFixture(
        Directory(p.join(root.path, 'tool', 'cores')),
        'xray-darwin-arm64',
        machoThin('arm64'),
      );

      expect(
        () => setup.stageXrayCore(
          platform: 'macos',
          arch: 'amd64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: const {},
        ),
        throwsA(
          isA<setup.XrayPackagingException>().having(
            (error) => error.message,
            'message',
            allOf(contains('xray'), contains('x64')),
          ),
        ),
      );
      expect(File(p.join(bundle.path, 'xray')).existsSync(), isFalse);
    });

    test(
      'a missing explicit PORTAL_XRAY_BIN fails instead of falling back',
      () {
        writeFixture(
          Directory(p.join(root.path, 'tool', 'cores')),
          'xray-darwin-arm64',
          machoThin('arm64'),
        );
        final missing = p.join(root.path, 'nowhere', 'xray');

        expect(
          () => setup.stageXrayCore(
            platform: 'macos',
            arch: 'arm64',
            directory: bundle.path,
            name: 'xray',
            rootDir: root.path,
            environment: {'PORTAL_XRAY_BIN': missing},
          ),
          throwsA(
            isA<setup.XrayPackagingException>().having(
              (error) => error.message,
              'message',
              contains(missing),
            ),
          ),
        );
        expect(File(p.join(bundle.path, 'xray')).existsSync(), isFalse);
      },
    );

    test('an explicit binary of the wrong architecture fails', () {
      final source = writeFixture(
        Directory(p.join(root.path, 'custom')),
        'xray',
        machoThin('arm64'),
      );

      expect(
        () => setup.stageXrayCore(
          platform: 'macos',
          arch: 'amd64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: {'PORTAL_XRAY_BIN': source.path},
        ),
        throwsA(isA<setup.XrayPackagingException>()),
      );
      expect(File(p.join(bundle.path, 'xray')).existsSync(), isFalse);
    });

    test('a missing binary fails packaging', () {
      expect(
        () => setup.stageXrayCore(
          platform: 'linux',
          arch: 'amd64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: const {},
        ),
        throwsA(
          isA<setup.XrayPackagingException>().having(
            (error) => error.message,
            'message',
            contains('PORTAL_XRAY_BIN'),
          ),
        ),
      );
    });

    test('a universal binary satisfies either macOS target', () {
      final universal = machoUniversal(['x64', 'arm64']);
      for (final arch in ['arm64', 'amd64']) {
        final buildRoot = Directory(p.join(root.path, 'universal-$arch'));
        final cores = Directory(p.join(buildRoot.path, 'tool', 'cores'));
        writeFixture(cores, 'xray', universal);
        final target = Directory(p.join(root.path, 'bundle-$arch'))
          ..createSync();
        setup.stageXrayCore(
          platform: 'macos',
          arch: arch,
          directory: target.path,
          name: 'xray',
          rootDir: buildRoot.path,
          environment: const {},
        );
        expect(File(p.join(target.path, 'xray')).existsSync(), isTrue);
      }
    });

    test(
      'PORTAL_XRAY_TARGET must agree with the build target and the file',
      () {
        final source = writeFixture(
          Directory(p.join(root.path, 'custom')),
          'xray',
          machoThin('arm64'),
        );

        expect(
          () => setup.stageXrayCore(
            platform: 'macos',
            arch: 'arm64',
            directory: bundle.path,
            name: 'xray',
            rootDir: root.path,
            environment: {
              'PORTAL_XRAY_BIN': source.path,
              'PORTAL_XRAY_TARGET': 'amd64',
            },
          ),
          throwsA(isA<setup.XrayPackagingException>()),
        );

        setup.stageXrayCore(
          platform: 'macos',
          arch: 'arm64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: {
            'PORTAL_XRAY_BIN': source.path,
            'PORTAL_XRAY_TARGET': 'arm64',
          },
        );
        expect(File(p.join(bundle.path, 'xray')).existsSync(), isTrue);
      },
    );

    test('a binary of unknown format fails instead of being trusted', () {
      final source = writeFixture(
        Directory(p.join(root.path, 'custom')),
        'xray',
        List<int>.filled(64, 0x2f),
      );

      expect(
        () => setup.stageXrayCore(
          platform: 'macos',
          arch: 'arm64',
          directory: bundle.path,
          name: 'xray',
          rootDir: root.path,
          environment: {'PORTAL_XRAY_BIN': source.path},
        ),
        throwsA(isA<setup.XrayPackagingException>()),
      );
    });

    test('Windows and Linux pick architecture-specific defaults', () {
      final winRoot = Directory(p.join(root.path, 'win'));
      writeFixture(
        Directory(p.join(winRoot.path, 'tool', 'cores')),
        'xray-windows-arm64.exe',
        pe('arm64'),
      );
      final winBundle = Directory(p.join(root.path, 'winbundle'))..createSync();
      setup.stageXrayCore(
        platform: 'windows',
        arch: 'arm64',
        directory: winBundle.path,
        name: 'xray.exe',
        rootDir: winRoot.path,
        environment: const {},
      );
      expect(File(p.join(winBundle.path, 'xray.exe')).existsSync(), isTrue);

      final linuxRoot = Directory(p.join(root.path, 'linux'));
      final linuxCores = Directory(p.join(linuxRoot.path, 'tool', 'cores'));
      writeFixture(linuxCores, 'xray-linux-amd64', elf('x64'));
      writeFixture(linuxCores, 'xray-linux-arm64', elf('arm64'));
      final linuxBundle = Directory(p.join(root.path, 'linuxbundle'))
        ..createSync();
      setup.stageXrayCore(
        platform: 'linux',
        arch: 'amd64',
        directory: linuxBundle.path,
        name: 'xray',
        rootDir: linuxRoot.path,
        environment: const {},
      );
      expect(
        File(p.join(linuxBundle.path, 'xray')).readAsBytesSync(),
        elf('x64'),
      );
    });
  });
}
