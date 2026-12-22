import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

// The filter chips offer three layouts, not five: 0 = icon only, 1 = icon +
// name (the default), 2 = name only (lib/views/dashboard/portal_controls.dart,
// PortalDisplayNotifier). The five-layout "name + server + icon" grid was a
// deferred portal redesign that never shipped; the frozen 0.7.84 baseline is
// the three-layout set with default 1. These tests pin that frozen behaviour.
void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  group('PortalDisplay provider', () {
    test('default is the icon + name layout', () {
      expect(container.read(portalDisplayProvider), 1);
    });

    test('a stored layout is what the chips read back', () {
      container
          .read(appSettingProvider.notifier)
          .update((settings) => settings.copyWith(portalDisplay: 2));
      expect(container.read(portalDisplayProvider), 2);
    });

    test('an out-of-range stored layout clamps to the last one', () {
      container
          .read(appSettingProvider.notifier)
          .update((settings) => settings.copyWith(portalDisplay: 4));
      expect(container.read(portalDisplayProvider), 2);
    });

    test('cycling writes the next layout into the settings', () {
      container.read(portalDisplayProvider.notifier).cycle();
      expect(container.read(appSettingProvider).portalDisplay, 2);
      expect(container.read(portalDisplayProvider), 2);
    });

    test('cycling wraps around the three layouts', () {
      container
          .read(appSettingProvider.notifier)
          .update((settings) => settings.copyWith(portalDisplay: 2));
      container.read(portalDisplayProvider.notifier).cycle();
      expect(container.read(portalDisplayProvider), 0);
    });
  });

  group('AppSetting layout storage', () {
    test('the chosen layout is written to and read from JSON', () {
      expect(const AppSettingProps(portalDisplay: 4).toJson()['portalDisplay'], 4);
      expect(
        AppSettingProps.fromJson(const {'portalDisplay': 4}).portalDisplay,
        4,
      );
    });

    test('a settings file without the field falls back to the default', () {
      final restored = AppSettingProps.fromJson(const {});
      expect(restored.portalDisplay, 1);
    });
  });
}
