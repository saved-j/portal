import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 0.7.93 product policy: both cores default to a ten-minute auto-ping period,
/// Mihomo no longer defaults to the subscription's own interval, its slider
/// reaches an hour, and a legacy saved configuration keeps every explicit
/// historical setting while only the old untouched defaults migrate.
void main() {
  test(
    'fresh defaults are 600 s in both cores and Mihomo is not as-in-subscription',
    () {
      const settings = AppSettingProps();
      expect(settings.portalPingRulesEnabled, isTrue);
      expect(settings.portalPingRulesInterval, 600);
      expect(settings.portalPingRulesAsInSubscription, isFalse);
      expect(settings.portalPingXrayEnabled, isTrue);
      expect(settings.portalPingXrayInterval, 600);
    },
  );

  for (final mobile in [true, false]) {
    test(
      'Mihomo offers 600 s by default and stops up to 3600 s with mobile=$mobile',
      () {
        final stops = autoPingStopsFor(mobile: mobile);
        expect(stops, contains(const Duration(seconds: 600)));
        expect(stops.last, const Duration(seconds: 3600));
        expect(
          resolveAutoPingPeriod(const Duration(seconds: 600), mobile: mobile),
          const Duration(seconds: 600),
        );
        expect(
          resolveAutoPingPeriod(const Duration(hours: 2), mobile: mobile),
          const Duration(seconds: 3600),
        );
      },
    );
  }

  test('legacy old defaults migrate to the new 600 s policy once', () {
    final migrated = AppSettingProps.fromJson({
      'portalPingRulesEnabled': true,
      'portalPingRulesInterval': 120,
      'portalPingRulesAsInSubscription': true,
      'portalPingXrayEnabled': true,
      'portalPingXrayInterval': 120,
    });
    expect(migrated.portalPingRulesEnabled, isTrue);
    expect(migrated.portalPingRulesInterval, 600);
    expect(migrated.portalPingRulesAsInSubscription, isFalse);
    expect(migrated.portalPingXrayEnabled, isTrue);
    expect(migrated.portalPingXrayInterval, 600);
    expect(migrated.toJson()['portalAutoPingPolicyVersion'], 1);

    // A marker written by 0.7.93 means every later stored value is explicit,
    // even when the owner chose the old 120 s number again.
    final later = AppSettingProps.fromJson({
      'portalAutoPingPolicyVersion': 1,
      'portalPingRulesInterval': 120,
      'portalPingRulesAsInSubscription': false,
      'portalPingXrayInterval': 120,
    });
    expect(later.portalPingRulesInterval, 120);
    expect(later.portalPingXrayInterval, 120);
  });

  test('legacy migration preserves every explicit historical setting', () {
    final explicitRules = AppSettingProps.fromJson({
      'portalPingRulesEnabled': true,
      'portalPingRulesInterval': 120,
      'portalPingRulesAsInSubscription': false,
      'portalPingXrayEnabled': false,
      'portalPingXrayInterval': 180,
    });
    expect(explicitRules.portalPingRulesInterval, 120);
    expect(explicitRules.portalPingRulesAsInSubscription, isFalse);
    expect(explicitRules.portalPingXrayEnabled, isFalse);
    expect(explicitRules.portalPingXrayInterval, 180);

    final explicitSubscription = AppSettingProps.fromJson({
      'portalPingRulesInterval': 300,
      'portalPingRulesAsInSubscription': true,
      'portalPingXrayInterval': 600,
    });
    expect(explicitSubscription.portalPingRulesInterval, 300);
    expect(explicitSubscription.portalPingRulesAsInSubscription, isTrue);
    expect(explicitSubscription.portalPingXrayInterval, 600);

    final offXray = AppSettingProps.fromJson({
      'portalPingRulesInterval': 120,
      'portalPingRulesAsInSubscription': true,
      'portalPingXrayEnabled': false,
      'portalPingXrayInterval': 120,
    });
    expect(offXray.portalPingXrayEnabled, isFalse);
    expect(offXray.portalPingXrayInterval, 600);
    expect(offXray.portalPingRulesInterval, 600);
  });

  test('a settings file without auto-ping keys starts at the new defaults', () {
    final fresh = AppSettingProps.fromJson(const {});
    expect(fresh.portalPingRulesInterval, 600);
    expect(fresh.portalPingRulesAsInSubscription, isFalse);
    expect(fresh.portalPingXrayInterval, 600);
  });
}
