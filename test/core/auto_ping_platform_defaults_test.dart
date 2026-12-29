import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 0.7.93 product policy: the fresh/default auto-ping period is per platform —
/// 600 s on an Android phone, 120 s on Android TV and on every desktop. Every
/// explicit persisted interval survives, in both cores.
void main() {
  void setPlatform({required bool android, required bool tv}) {
    system.setAndroidForTesting(android);
    system.setTVForTesting(tv);
  }

  tearDown(() {
    system.setAndroidForTesting(null);
    system.setTVForTesting(false);
  });

  const matrix = <({String name, bool android, bool tv, int seconds})>[
    (name: 'Android phone', android: true, tv: false, seconds: 600),
    (name: 'Android TV', android: true, tv: true, seconds: 120),
    (name: 'desktop Windows/macOS/Linux', android: false, tv: false, seconds: 120),
  ];

  for (final row in matrix) {
    test('${row.name} default is ${row.seconds} s in both cores', () {
      setPlatform(android: row.android, tv: row.tv);
      expect(
        autoPingDefaultSeconds(mobile: row.android, tv: row.tv),
        row.seconds,
      );
      final fresh = AppSettingProps.fromJson(const {});
      expect(fresh.portalPingRulesEnabled, isTrue);
      expect(fresh.portalPingRulesInterval, row.seconds);
      expect(fresh.portalPingRulesAsInSubscription, isFalse);
      expect(fresh.portalPingXrayEnabled, isTrue);
      expect(fresh.portalXrayAutoSelectEnabled, isFalse);
      expect(fresh.toJson()['portalXrayAutoSelectEnabled'], isFalse);
      expect(fresh.portalPingXrayInterval, row.seconds);
      expect(fresh.toJson()['portalAutoPingPolicyVersion'], 2);
    });

    test('${row.name} migrates untouched pre-0.7.93 defaults once', () {
      setPlatform(android: row.android, tv: row.tv);
      final migrated = AppSettingProps.fromJson({
        'portalPingRulesEnabled': true,
        'portalPingRulesInterval': 120,
        'portalPingRulesAsInSubscription': true,
        'portalPingXrayEnabled': true,
        'portalPingXrayInterval': 120,
      });
      expect(migrated.portalPingRulesEnabled, isTrue);
      expect(migrated.portalPingRulesInterval, row.seconds);
      expect(migrated.portalPingRulesAsInSubscription, isFalse);
      expect(migrated.portalPingXrayEnabled, isTrue);
      expect(migrated.portalPingXrayInterval, row.seconds);
      expect(migrated.toJson()['portalAutoPingPolicyVersion'], 2);
    });

    test('${row.name} starts a config without settings at the platform default', () {
      setPlatform(android: row.android, tv: row.tv);
      final config = Config.fromJson(const {});
      expect(config.appSettingProps.portalPingRulesInterval, row.seconds);
      expect(config.appSettingProps.portalPingXrayInterval, row.seconds);
      expect(
        config.appSettingProps.portalPingRulesAsInSubscription,
        isFalse,
      );
    });

    test('${row.name} keeps every explicit persisted interval', () {
      setPlatform(android: row.android, tv: row.tv);
      // Other explicit numbers are the owner's choice and stay.
      final explicitRules = AppSettingProps.fromJson({
        'portalPingRulesEnabled': true,
        'portalPingRulesInterval': 300,
        'portalPingRulesAsInSubscription': false,
        'portalPingXrayEnabled': false,
        'portalPingXrayInterval': 180,
      });
      expect(explicitRules.portalPingRulesInterval, 300);
      expect(explicitRules.portalPingRulesAsInSubscription, isFalse);
      expect(explicitRules.portalPingXrayEnabled, isFalse);
      expect(explicitRules.portalPingXrayInterval, 180);

      // Subscription timing with a non-default stored number is a choice too.
      final explicitSubscription = AppSettingProps.fromJson({
        'portalPingRulesInterval': 300,
        'portalPingRulesAsInSubscription': true,
        'portalPingXrayInterval': 900,
      });
      expect(explicitSubscription.portalPingRulesInterval, 300);
      expect(explicitSubscription.portalPingRulesAsInSubscription, isTrue);
      expect(explicitSubscription.portalPingXrayInterval, 900);

      // A file already carrying the current policy marker is never migrated
      // again, even when the owner picks 120 s afterwards.
      final marked = AppSettingProps.fromJson({
        'portalAutoPingPolicyVersion': 2,
        'portalPingRulesInterval': 120,
        'portalPingRulesAsInSubscription': false,
        'portalPingXrayInterval': 120,
      });
      expect(marked.portalPingRulesInterval, 120);
      expect(marked.portalPingXrayInterval, 120);
    });

    test('${row.name} moves 30 s and 2 min stops to the platform default once', () {
      setPlatform(android: row.android, tv: row.tv);
      for (final short in const [30, 120]) {
        final migrated = AppSettingProps.fromJson({
          'portalAutoPingPolicyVersion': 1,
          'portalPingRulesInterval': short,
          'portalPingRulesAsInSubscription': false,
          'portalPingXrayInterval': short,
        });
        expect(migrated.portalPingRulesInterval, row.seconds,
            reason: 'rules $short s -> ${row.seconds} s');
        expect(migrated.portalPingXrayInterval, row.seconds,
            reason: 'xray $short s -> ${row.seconds} s');
        expect(migrated.portalAutoPingPolicyVersion, 2);
      }
    });
  }

  test('legacy combined AUTO retains ping but disables automatic selection', () {
    final settings = AppSettingProps.fromJson({
      'portalPingXrayEnabled': true,
      'portalAutoPingPolicyVersion': 1,
    });
    expect(settings.portalPingXrayEnabled, isTrue);
    expect(settings.portalXrayAutoSelectEnabled, isFalse);
    final encoded = Map<String, Object?>.from(settings.toJson())
      ..['filters'] = <Object>[];
    expect(
      AppSettingProps.fromJson(encoded).portalXrayAutoSelectEnabled,
      isFalse,
    );
  });

  test('explicit automatic selection survives JSON round-trip', () {
    final settings = AppSettingProps.fromJson(const {}).copyWith(
      portalPingXrayEnabled: true,
      portalXrayAutoSelectEnabled: true,
    );
    final encoded = Map<String, Object?>.from(settings.toJson())
      ..['filters'] = <Object>[];
    expect(
      AppSettingProps.fromJson(encoded).portalXrayAutoSelectEnabled,
      isTrue,
    );
  });
}
