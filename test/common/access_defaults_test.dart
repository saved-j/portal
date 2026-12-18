import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/migration.dart' show Migration, MigrationStore;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('access control defaults', () {
    test('a fresh install seeds the silent China preset, enabled', () async {
      final store = _FakeMigrationStore(
        configMap: null,
        version: 0,
        upgradeVersion: 0,
      );

      final config = await Migration(
        store: store,
        accessPlatform: AccessPlatform.windows,
      ).run();

      final accessControl = config.vpnProps.accessControlProps;
      expect(accessControl.enable, isTrue);
      expect(accessControl.mode, AccessControlMode.rejectSelected);
      expect(accessControl.acceptList, isEmpty);
      expect(accessControl.rejectList, contains('WeChat.exe'));
      expect(accessControl.rejectList, isNot(contains('VK.exe')));
      expect(store.savedConfig?.vpnProps.accessControlProps, accessControl);
    });

    test('an upgrade seeds an untouched access control', () async {
      final store = _FakeMigrationStore(
        configMap: _configMap(),
        version: Migration.currentVersion,
        upgradeVersion: 4,
      );

      final config = await Migration(
        store: store,
        accessPlatform: AccessPlatform.macOS,
      ).run();

      final accessControl = config.vpnProps.accessControlProps;
      expect(accessControl.enable, isTrue);
      expect(accessControl.rejectList, contains('WeChat'));
      expect(accessControl.rejectList, isNot(contains('Sber')));
      expect(store.savedConfig?.vpnProps.accessControlProps, accessControl);
    });

    test('a touched access control survives the upgrade untouched', () async {
      final configMap = _configMap();
      (configMap['vpnProps']! as Map<String, Object?>)[
          'accessControlProps'] = {
        'enable': false,
        'mode': 'rejectSelected',
        'acceptList': <String>[],
        'rejectList': ['MyApp.exe'],
      };
      final store = _FakeMigrationStore(
        configMap: configMap,
        version: Migration.currentVersion,
        upgradeVersion: 4,
      );

      final config = await Migration(
        store: store,
        accessPlatform: AccessPlatform.windows,
      ).run();

      expect(config.vpnProps.accessControlProps.enable, isFalse);
      expect(config.vpnProps.accessControlProps.rejectList, ['MyApp.exe']);
      expect(store.savedConfig, isNull);
    });

    test('an enabled-but-empty access control is still the user state', () async {
      final configMap = _configMap();
      (configMap['vpnProps']! as Map<String, Object?>)[
          'accessControlProps'] = {
        'enable': true,
        'mode': 'rejectSelected',
        'acceptList': <String>[],
        'rejectList': <String>[],
      };
      final store = _FakeMigrationStore(
        configMap: configMap,
        version: Migration.currentVersion,
        upgradeVersion: 4,
      );

      final config = await Migration(
        store: store,
        accessPlatform: AccessPlatform.android,
      ).run();

      expect(config.vpnProps.accessControlProps.enable, isTrue);
      expect(config.vpnProps.accessControlProps.rejectList, isEmpty);
      expect(store.savedConfig, isNull);
    });

    test('an already-upgraded store is not rewritten', () async {
      final store = _FakeMigrationStore(
        configMap: _configMap(),
        version: Migration.currentVersion,
        upgradeVersion: Migration.upgradeVersion,
      );

      final config = await Migration(
        store: store,
        accessPlatform: AccessPlatform.android,
      ).run();

      expect(config.vpnProps.accessControlProps.enable, isFalse);
      expect(store.savedConfig, isNull);
    });
  });
}

Map<String, Object?> _configMap() {
  return jsonDecode(
    jsonEncode(const Config(themeProps: defaultThemeProps)),
  ) as Map<String, Object?>;
}

class _FakeMigrationStore implements MigrationStore {
  final Map<String, Object?>? configMap;
  int version;
  int upgradeVersion;
  Config? savedConfig;

  _FakeMigrationStore({
    required this.configMap,
    required this.version,
    required this.upgradeVersion,
  });

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<Map<String, Object?>?> getConfigMap() async => configMap;

  @override
  Future<int> getVersion() async => version;

  @override
  Future<Map<String, Object?>?> getClashConfigMap() async => null;

  @override
  Future<void> restore(MigrationData data) async {}

  @override
  Future<bool> saveConfig(Config config) async {
    savedConfig = config;
    return true;
  }

  @override
  Future<void> clearClashConfig() async {}

  @override
  Future<void> setVersion(int version) async => this.version = version;

  @override
  Future<int> getUpgradeVersion() async => upgradeVersion;

  @override
  Future<void> setUpgradeVersion(int version) async =>
      upgradeVersion = version;

  @override
  Future<bool> hasProfiles() async => false;

  @override
  Future<bool> getLegacyImported() async => true;

  @override
  Future<void> setLegacyImported() async {}
}
