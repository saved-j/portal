/// OS power-source facts for the auto-ping battery warning.
///
/// Nothing here invents a battery state: every reader is the operating
/// system's own answer, and a failed or unrecognised read stays [PowerSource.unknown]
/// (never treated as "on battery").
library;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Where the machine is drawing power from, as reported by the OS.
enum PowerSource { ac, battery, unknown }

/// Whether this machine has a battery and where it draws power from now.
class PowerStatus {
  const PowerStatus({required this.hasBattery, required this.source});

  /// The OS could not answer (or there is no supported reader).
  const PowerStatus.unknown()
    : hasBattery = false,
      source = PowerSource.unknown;

  /// A battery is present (a laptop — desktop hardware does not report one).
  final bool hasBattery;

  /// Current power source.
  final PowerSource source;

  /// Currently running from the battery (not plugged in).
  bool get onBattery => source == PowerSource.battery;

  @override
  bool operator ==(Object other) =>
      other is PowerStatus &&
      other.hasBattery == hasBattery &&
      other.source == source;

  @override
  int get hashCode => Object.hash(hasBattery, source);

  @override
  String toString() =>
      'PowerStatus(hasBattery: $hasBattery, source: ${source.name})';
}

/// macOS `pmset -g batt` output.
///
/// A stationary Mac prints only "Now drawing from 'AC Power'" with no
/// battery line. A laptop prints the battery line (with a `%`) and the
/// "Now drawing from 'Battery Power' | 'AC Power'" header.
PowerStatus parsePmsetOutput(String output) {
  final lines = output
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return const PowerStatus.unknown();
  final header = lines.first;
  final batteryLines = lines.skip(1).where((line) => line.contains('%')).toList();
  final hasBattery = batteryLines.isNotEmpty;
  if (!hasBattery) {
    return header.contains('AC Power')
        ? const PowerStatus(hasBattery: false, source: PowerSource.ac)
        : const PowerStatus.unknown();
  }
  if (header.contains('Battery Power')) {
    return const PowerStatus(hasBattery: true, source: PowerSource.battery);
  }
  if (header.contains('AC Power')) {
    return const PowerStatus(hasBattery: true, source: PowerSource.ac);
  }
  // Header unrecognised: the battery line itself says whether it discharges.
  final discharging = batteryLines.any((line) => line.contains('discharging'));
  return PowerStatus(
    hasBattery: true,
    source: discharging ? PowerSource.battery : PowerSource.ac,
  );
}

String _readTrimmed(File file) {
  try {
    return file.existsSync() ? file.readAsStringSync().trim() : '';
  } on FileSystemException {
    return '';
  }
}

/// Linux `/sys/class/power_supply` (no external dependency, no UPower).
///
/// Every `type == Battery` entry is a battery; `status == Discharging` means
/// the machine runs from it. No battery entry means a stationary machine.
PowerStatus readLinuxPowerSupply({Directory? root}) {
  final directory = root ?? Directory('/sys/class/power_supply');
  try {
    if (!directory.existsSync()) return const PowerStatus.unknown();
    var hasBattery = false;
    var discharging = false;
    for (final entity in directory.listSync(followLinks: false)) {
      if (entity is! Directory) continue;
      final type = _readTrimmed(File('${entity.path}/type')).toLowerCase();
      if (type != 'battery') continue;
      hasBattery = true;
      final status = _readTrimmed(
        File('${entity.path}/status'),
      ).toLowerCase();
      if (status == 'discharging') discharging = true;
    }
    if (!hasBattery) {
      return const PowerStatus(hasBattery: false, source: PowerSource.ac);
    }
    return PowerStatus(
      hasBattery: true,
      source: discharging ? PowerSource.battery : PowerSource.ac,
    );
  } on FileSystemException {
    return const PowerStatus.unknown();
  } on OSError {
    return const PowerStatus.unknown();
  }
}

/// Windows `SYSTEM_POWER_STATUS` flags from `GetSystemPowerStatus`.
///
/// `ACLineStatus`: 0 = offline (battery), 1 = online (AC), 255 = unknown.
/// `BatteryFlag`: 128 = no system battery, 255 = unknown.
PowerStatus powerStatusFromWindowsFlags({
  required int acLineStatus,
  required int batteryFlag,
}) {
  if (acLineStatus == 255 || batteryFlag == 255) {
    return const PowerStatus.unknown();
  }
  final hasBattery = (batteryFlag & 128) == 0;
  if (!hasBattery) {
    return acLineStatus == 1
        ? const PowerStatus(hasBattery: false, source: PowerSource.ac)
        : const PowerStatus(hasBattery: false, source: PowerSource.unknown);
  }
  return PowerStatus(
    hasBattery: true,
    source: acLineStatus == 0 ? PowerSource.battery : PowerSource.ac,
  );
}

/// Windows `kernel32.GetSystemPowerStatus`, read through dart:ffi.
///
/// The 12-byte SYSTEM_POWER_STATUS layout starts with ACLineStatus (BYTE 0)
/// and BatteryFlag (BYTE 1), which are the only two fields we read.
PowerStatus readWindowsPowerStatus() {
  try {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final getSystemPowerStatus = kernel32.lookupFunction<
      Int32 Function(Pointer<Uint8>),
      int Function(Pointer<Uint8>)
    >('GetSystemPowerStatus');
    final buffer = calloc<Uint8>(12);
    try {
      if (getSystemPowerStatus(buffer) == 0) {
        return const PowerStatus.unknown();
      }
      return powerStatusFromWindowsFlags(
        acLineStatus: buffer[0],
        batteryFlag: buffer[1],
      );
    } finally {
      calloc.free(buffer);
    }
  } catch (_) {
    return const PowerStatus.unknown();
  }
}

/// Reads this machine's power state from its own OS.
///
/// The parameters exist for tests: a desktop Mac can only exercise the pmset
/// path live, the Linux sysfs and Windows FFI readers are proven through
/// fixtures/flags here and still need their own real host for full proof.
Future<PowerStatus> readPowerStatus({
  bool? isMacOS,
  bool? isLinux,
  bool? isWindows,
  Future<ProcessResult> Function(String, List<String>)? runProcess,
}) async {
  final mac = isMacOS ?? Platform.isMacOS;
  final linux = isLinux ?? Platform.isLinux;
  final windows = isWindows ?? Platform.isWindows;
  try {
    if (mac) {
      final result = await (runProcess ?? Process.run)('pmset', [
        '-g',
        'batt',
      ]);
      if (result.exitCode != 0) return const PowerStatus.unknown();
      return parsePmsetOutput(result.stdout.toString());
    }
    if (linux) return readLinuxPowerSupply();
    if (windows) return readWindowsPowerStatus();
  } catch (_) {
    return const PowerStatus.unknown();
  }
  return const PowerStatus.unknown();
}
