import 'dart:io';

import 'package:fl_clash/core/power_status.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

/// OS power-source facts behind the laptop battery warning. Nothing here
/// guesses a battery state: every reader comes from the OS's own answer.
void main() {
  group('macOS pmset', () {
    test('a stationary Mac has no battery and draws from AC', () {
      const output = "Now drawing from 'AC Power'\n";
      final status = parsePmsetOutput(output);
      expect(status.hasBattery, isFalse);
      expect(status.onBattery, isFalse);
      expect(status.source, PowerSource.ac);
    });

    test('a laptop plugged in reports a battery on AC', () {
      const output =
          "Now drawing from 'AC Power'\n"
          ' -InternalBattery-0 (id=1234567)\t100%; charged; 0:00 remaining present: true\n';
      final status = parsePmsetOutput(output);
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isFalse);
      expect(status.source, PowerSource.ac);
    });

    test('a laptop on battery reports discharging', () {
      const output =
          "Now drawing from 'Battery Power'\n"
          ' -InternalBattery-0 (id=1234567)\t82%; discharging; 3:12 remaining present: true\n';
      final status = parsePmsetOutput(output);
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isTrue);
      expect(status.source, PowerSource.battery);
    });

    test('empty or unreadable output is unknown, never invented', () {
      final status = parsePmsetOutput('');
      expect(status.source, PowerSource.unknown);
      expect(status.onBattery, isFalse);
    });
  });

  group('Linux sysfs', () {
    late Directory root;

    setUp(() {
      root = scratchTempDir('power_status');
    });

    tearDown(() => trashDir(root));

    void addSupply(String name, {required String type, String? status}) {
      final dir = Directory('${root.path}/$name')..createSync();
      File('${dir.path}/type').writeAsStringSync('$type\n');
      if (status != null) File('${dir.path}/status').writeAsStringSync('$status\n');
    }

    test('no battery directory means a stationary desktop', () {
      addSupply('AC', type: 'Mains');
      final status = readLinuxPowerSupply(root: root);
      expect(status.hasBattery, isFalse);
      expect(status.onBattery, isFalse);
    });

    test('discharging battery is on battery, charging is AC', () {
      addSupply('BAT0', type: 'Battery', status: 'Discharging');
      addSupply('AC', type: 'Mains');
      var status = readLinuxPowerSupply(root: root);
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isTrue);
      expect(status.source, PowerSource.battery);

      File('${root.path}/BAT0/status').writeAsStringSync('Charging\n');
      status = readLinuxPowerSupply(root: root);
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isFalse);
      expect(status.source, PowerSource.ac);
    });

    test('a missing sysfs tree is unknown', () {
      final status = readLinuxPowerSupply(
        root: Directory('${root.path}/missing'),
      );
      expect(status.source, PowerSource.unknown);
      expect(status.onBattery, isFalse);
    });
  });

  group('Windows GetSystemPowerStatus flags', () {
    test('AC offline with a battery is on battery', () {
      final status = powerStatusFromWindowsFlags(
        acLineStatus: 0,
        batteryFlag: 1,
      );
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isTrue);
    });

    test('AC online is plugged in even while charging', () {
      final status = powerStatusFromWindowsFlags(
        acLineStatus: 1,
        batteryFlag: 8,
      );
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isFalse);
      expect(status.source, PowerSource.ac);
    });

    test('no system battery bit means a stationary desktop', () {
      final status = powerStatusFromWindowsFlags(
        acLineStatus: 1,
        batteryFlag: 128,
      );
      expect(status.hasBattery, isFalse);
      expect(status.onBattery, isFalse);
    });

    test('unknown flags never invent a battery', () {
      final status = powerStatusFromWindowsFlags(
        acLineStatus: 255,
        batteryFlag: 255,
      );
      expect(status.hasBattery, isFalse);
      expect(status.onBattery, isFalse);
      expect(status.source, PowerSource.unknown);
    });
  });

  group('OS dispatch', () {
    test('macOS reads pmset output through the injected runner', () async {
      final status = await readPowerStatus(
        isMacOS: true,
        isLinux: false,
        isWindows: false,
        runProcess: (executable, arguments) async {
          expect(executable, 'pmset');
          expect(arguments, ['-g', 'batt']);
          return ProcessResult(
            1,
            0,
            "Now drawing from 'Battery Power'\n"
                ' -InternalBattery-0\t55%; discharging; 2:00 remaining present: true\n',
            '',
          );
        },
      );
      expect(status.hasBattery, isTrue);
      expect(status.onBattery, isTrue);
    });

    test('a failing pmset is unknown, not a false warning', () async {
      final status = await readPowerStatus(
        isMacOS: true,
        isLinux: false,
        isWindows: false,
        runProcess: (executable, arguments) async =>
            ProcessResult(1, 1, '', 'pmset failed'),
      );
      expect(status.source, PowerSource.unknown);
      expect(status.onBattery, isFalse);
    });

    test('the live OS answer on this host agrees with pmset', () async {
      if (!Platform.isMacOS) return;
      final raw = await Process.run('pmset', ['-g', 'batt']);
      final expected = parsePmsetOutput(raw.stdout.toString());
      final actual = await readPowerStatus();
      expect(actual, expected);
    });
  });
}
