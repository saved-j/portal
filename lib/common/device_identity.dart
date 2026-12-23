import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:win32_registry/win32_registry.dart';

import 'print.dart';

const hwidHeader = 'x-hwid';
const deviceOsHeader = 'x-device-os';
const deviceOsVersionHeader = 'x-ver-os';
const deviceModelHeader = 'x-device-model';

/// FlClashX v0.3.2 keeps its Android HWID in this SharedPreferences entry.
const hwidStorageKey = 'app_persistent_hwid';

const _machineGuidKey = r'SOFTWARE\Microsoft\Cryptography';
const _compactHwidLength = 16;

/// Request headers that tell a panel which device, OS and model this is.
class DeviceIdentity {
  DeviceIdentity({DeviceInfoPlugin? plugin})
    : this._(plugin: plugin, isAndroid: Platform.isAndroid);

  /// Runs the Android branch on any test host, where `Platform.isAndroid` is
  /// false.
  @visibleForTesting
  DeviceIdentity.forAndroid({
    DeviceInfoPlugin? plugin,
    Future<String?> Function()? androidId,
    Future<String?> Function()? readStoredHwid,
    Future<void> Function(String value)? writeStoredHwid,
  }) : this._(
         plugin: plugin,
         isAndroid: true,
         androidId: androidId,
         readStoredHwid: readStoredHwid,
         writeStoredHwid: writeStoredHwid,
       );

  DeviceIdentity._({
    DeviceInfoPlugin? plugin,
    required bool isAndroid,
    Future<String?> Function()? androidId,
    Future<String?> Function()? readStoredHwid,
    Future<void> Function(String value)? writeStoredHwid,
  }) : _plugin = plugin ?? DeviceInfoPlugin(),
       _isAndroid = isAndroid,
       _androidId = androidId,
       _readStoredHwid = readStoredHwid,
       _writeStoredHwid = writeStoredHwid;

  final DeviceInfoPlugin _plugin;
  final bool _isAndroid;
  final Future<String?> Function()? _androidId;
  final Future<String?> Function()? _readStoredHwid;
  final Future<void> Function(String value)? _writeStoredHwid;
  Future<Map<String, String>>? _headers;

  /// Resolved once per run. On Android the value is also stored under
  /// [hwidStorageKey], as FlClashX v0.3.2 does, so a later run reuses it even
  /// if the inputs change.
  Future<Map<String, String>> headers() => _headers ??= _resolve();

  Future<Map<String, String>> _resolve() async {
    try {
      final (id, os, version, model) = await _platformDetails();
      final hwid = id == null || id.isEmpty
          ? null
          : _isAndroid
          ? id
          : compactHwid(id);
      return {
        hwidHeader: ?hwid,
        deviceOsHeader: ?os,
        if (version != null && version.isNotEmpty)
          deviceOsVersionHeader: version,
        if (model != null && model.isNotEmpty) deviceModelHeader: model,
      };
    } catch (error) {
      commonPrint.log('device identity unavailable: $error');
      return const {};
    }
  }

  Future<(String?, String?, String?, String?)> _platformDetails() async {
    if (_isAndroid) {
      final id = await _resolveAndroidHwid();
      try {
        final info = await _plugin.androidInfo;
        return (id, 'Android', info.version.release, androidModel(info));
      } catch (error) {
        commonPrint.log(
          'device identity: Android device info unavailable '
          '(${error.runtimeType})',
        );
        return (id, null, null, null);
      }
    }
    if (Platform.isWindows) {
      final guid = _machineGuid();
      WindowsDeviceInfo? info;
      try {
        info = await _plugin.windowsInfo;
      } on RangeError {
        // An InstallDate past DateTime's range must not cost the HWID.
        info = null;
      }
      return (
        guid != null
            ? windowsHwidSource(guid)
            : info == null
            ? null
            : '${info.computerName}-${info.deviceId}-${info.productId}',
        'Windows',
        info?.displayVersion,
        info?.productName,
      );
    }
    if (Platform.isMacOS) {
      final info = await _plugin.macOsInfo;
      return (
        info.systemGUID ?? '${info.model}-${info.computerName}',
        'macOS',
        info.osRelease,
        info.model,
      );
    }
    if (Platform.isLinux) {
      final info = await _plugin.linuxInfo;
      return (
        info.machineId ?? '${info.id}-${info.name}',
        'Linux',
        info.versionId,
        info.name,
      );
    }
    return (null, null, null, null);
  }

  /// FlClashX v0.3.2 Android identity, kept byte-for-byte: the persisted HWID
  /// wins, otherwise the raw `ANDROID_ID` is used and saved.
  Future<String?> _resolveAndroidHwid() => androidHwid(
    androidId: _androidId ?? _getAndroidId,
    fallback: () async {
      try {
        return androidFallbackId(await _plugin.androidInfo);
      } catch (error) {
        commonPrint.log(
          'device identity: Android fallback id unavailable '
          '(${error.runtimeType})',
        );
        return null;
      }
    },
    readStored: _readStoredHwid ?? _readPersistedHwid,
    writeStored: _writeStoredHwid ?? _writePersistedHwid,
  );

  Future<String?> _getAndroidId() async {
    try {
      final id = await (app?.getAndroidId() ?? Future<String?>.value());
      return id == null || id.isEmpty ? null : id;
    } catch (error) {
      commonPrint.log(
        'device identity: Failed to get Android ID (${error.runtimeType})',
      );
      return null;
    }
  }

  String? _machineGuid() {
    try {
      final key = LOCAL_MACHINE.open(_machineGuidKey);
      try {
        return switch (key.getValue('MachineGuid')) {
          StringValue(:final value) => value,
          _ => null,
        };
      } finally {
        key.close();
      }
    } catch (_) {
      return null;
    }
  }
}

/// FlClashX v0.3.2 `_getOrCreatePersistentHwid` for Android: reuse the stored
/// value when present; otherwise the raw Android ID is sent unmodified and
/// saved. Never hashes the Android value and never invents another scheme.
///
/// When `ANDROID_ID` is absent upstream falls back to the raw
/// `${brand}-${device}-${hardware}-${id}`. That string can contain dots (the
/// build id) and can fail a panel's `^[a-zA-Z0-9=-]{10,64}$` check; it is
/// kept as upstream sends it and is not guaranteed to be accepted.
@visibleForTesting
Future<String?> androidHwid({
  required Future<String?> Function() androidId,
  required Future<String?> Function() fallback,
  Future<String?> Function() readStored = _readPersistedHwid,
  Future<void> Function(String value) writeStored = _writePersistedHwid,
}) async {
  try {
    final stored = await readStored();
    if (stored != null && stored.isNotEmpty) {
      return stored;
    }
  } catch (error) {
    commonPrint.log(
      'device identity: HWID store unavailable (${error.runtimeType})',
    );
    return null;
  }
  String? deviceId;
  try {
    deviceId = await androidId();
  } catch (error) {
    commonPrint.log(
      'device identity: Failed to get Android ID (${error.runtimeType})',
    );
  }
  if (deviceId == null || deviceId.isEmpty) {
    try {
      deviceId = await fallback();
    } catch (error) {
      commonPrint.log(
        'device identity: Android fallback id unavailable '
        '(${error.runtimeType})',
      );
    }
  }
  if (deviceId == null || deviceId.isEmpty) {
    commonPrint.log('device identity: Android device id is null or empty');
    return null;
  }
  try {
    await writeStored(deviceId);
  } catch (error) {
    commonPrint.log(
      'device identity: HWID store unavailable (${error.runtimeType})',
    );
    return null;
  }
  return deviceId;
}

/// FlClashX v0.3.2 Android fallback when `ANDROID_ID` is missing or empty:
/// the raw `${brand}-${device}-${hardware}-${id}`.
@visibleForTesting
String androidFallbackId(AndroidDeviceInfo info) =>
    '${info.brand}-${info.device}-${info.hardware}-${info.id}';

/// FlClashX v0.3.2 `x-device-model` on Android: manufacturer, space, model.
@visibleForTesting
String androidModel(AndroidDeviceInfo info) =>
    '${info.manufacturer} ${info.model}';

Future<String?> _readPersistedHwid() async {
  final preferences = await SharedPreferences.getInstance();
  return preferences.getString(hwidStorageKey);
}

Future<void> _writePersistedHwid(String value) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString(hwidStorageKey, value);
}

/// The first 16 hex digits of the SHA-256 of [id], upper-cased: the panel
/// sees a short opaque token, never the machine id itself.
@visibleForTesting
String compactHwid(String id) => sha256
    .convert(utf8.encode(id))
    .toString()
    .substring(0, _compactHwidLength)
    .toUpperCase();

/// FlClashX 0.4 hashed win32_registry 2's `toString()`; panels know devices by it.
@visibleForTesting
String windowsHwidSource(String machineGuid) =>
    'StringValue(MachineGuid, $machineGuid)';

DeviceIdentity deviceIdentity = DeviceIdentity();
