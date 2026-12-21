import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccessPlatform', () {
    test('maps flags to the platform', () {
      expect(
        accessPlatformFromFlags(
          isAndroid: true,
          isWindows: false,
          isMacOS: false,
        ),
        AccessPlatform.android,
      );
      expect(
        accessPlatformFromFlags(
          isAndroid: false,
          isWindows: true,
          isMacOS: false,
        ),
        AccessPlatform.windows,
      );
      expect(
        accessPlatformFromFlags(
          isAndroid: false,
          isWindows: false,
          isMacOS: true,
        ),
        AccessPlatform.macOS,
      );
      expect(
        accessPlatformFromFlags(
          isAndroid: false,
          isWindows: false,
          isMacOS: false,
        ),
        AccessPlatform.linux,
      );
    });
  });

  group('access preset', () {
    test('android holds Chinese package names and the Russian set', () {
      final names = presetExcludedNames(AccessPlatform.android);
      expect(names, contains('com.tencent.mm'));
      expect(names, contains('com.eg.android.AlipayGphone'));
      expect(names, contains('ru.sberbankmobile'));
      expect(names, contains('ru.tbank.online'));
      expect(names, contains('ru.ozon.app.android'));
      expect(names, contains('ru.gosuslugi.auto'));
    });

    test('windows holds executable names', () {
      final names = presetExcludedNames(AccessPlatform.windows);
      expect(names, contains('WeChat.exe'));
      expect(names, contains('QQ.exe'));
      expect(names, contains('VK.exe'));
      expect(names, contains('Ozon.exe'));
    });

    test('macOS holds process names', () {
      final names = presetExcludedNames(AccessPlatform.macOS);
      expect(names, contains('WeChat'));
      expect(names, contains('QQ'));
      expect(names, contains('VK'));
      expect(names, contains('Sber'));
    });

    test('linux carries the same China and Russia client presets', () {
      expect(chinaPresetNames(AccessPlatform.linux), isNotEmpty);
      expect(russiaPresetNames(AccessPlatform.linux), isNotEmpty);
    });

    test('the regions split China and Russia', () {
      final windowsChina = chinaPresetNames(AccessPlatform.windows);
      final windowsRussia = russiaPresetNames(AccessPlatform.windows);
      expect(windowsChina, contains('WeChat.exe'));
      expect(windowsChina, isNot(contains('VK.exe')));
      expect(windowsRussia, contains('VK.exe'));
      expect(windowsRussia, isNot(contains('WeChat.exe')));
      expect(
        russiaPresetNames(AccessPlatform.android),
        contains('ru.sberbankmobile'),
      );
      expect(
        chinaPresetNames(AccessPlatform.android),
        contains('com.tencent.mm'),
      );
      expect(
        russiaPresetNames(AccessPlatform.android),
        isNot(contains('com.tencent.mm')),
      );
    });

    test('every name survives rule building (no commas, no markers)', () {
      for (final platform in AccessPlatform.values) {
        for (final name in presetExcludedNames(platform)) {
          expect(name.trim(), name);
          expect(name, isNotEmpty);
          expect(name, isNot(contains(',')));
          expect(name, isNot(contains('#')));
        }
      }
    });

    test('isPresetBypass folds case on desktops only', () {
      expect(
        isPresetBypass(AccessPlatform.windows, 'wechat.exe'),
        isTrue,
      );
      expect(isPresetBypass(AccessPlatform.macOS, 'ozon'), isTrue);
      expect(
        isPresetBypass(AccessPlatform.android, 'COM.TENCENT.MM'),
        isFalse,
      );
      expect(isPresetBypass(AccessPlatform.android, 'com.tencent.mm'), isTrue);
      expect(isPresetBypass(AccessPlatform.windows, 'unknown.exe'), isFalse);
      expect(isPresetBypass(AccessPlatform.linux, 'anything'), isFalse);
    });
  });

  group('seeded access control', () {
    test('is enabled with the silent China preset only', () {
      final props = seededAccessControlProps(AccessPlatform.windows);
      expect(props.enable, isTrue);
      expect(props.mode, AccessControlMode.rejectSelected);
      expect(props.acceptList, isEmpty);
      expect(props.rejectList, contains('WeChat.exe'));
      expect(props.rejectList, isNot(contains('VK.exe')));
      expect(
        props.rejectList,
        props.rejectList.toList()..sort(),
      );
    });

    test('every platform seeds the China preset', () {
      for (final platform in AccessPlatform.values) {
        expect(
          seededAccessControlProps(platform).rejectList,
          isNotEmpty,
          reason: '$platform has a China preset',
        );
      }
    });

    test('the accepted Russian offer merges and enables', () {
      final props = withRussiaPresetAccepted(
        const AccessControlProps().copyWith(rejectList: ['WeChat.exe']),
        AccessPlatform.windows,
      );
      expect(props.enable, isTrue);
      expect(props.mode, AccessControlMode.rejectSelected);
      expect(props.rejectList, contains('VK.exe'));
      expect(props.rejectList, contains('WeChat.exe'));
      expect(props.rejectList, props.rejectList.toList()..sort());
    });

    test('the accepted offer keeps a custom pick', () {
      final props = withRussiaPresetAccepted(
        const AccessControlProps().copyWith(rejectList: ['MyApp.exe']),
        AccessPlatform.macOS,
      );
      expect(props.rejectList, contains('MyApp.exe'));
      expect(props.rejectList, contains('Sber'));
    });

    test('leaves nothing of the user touched state to seed over', () {
      expect(accessControlUntouched(const AccessControlProps()), isTrue);
      expect(
        accessControlUntouched(
          const AccessControlProps().copyWith(enable: true),
        ),
        isFalse,
      );
      expect(
        accessControlUntouched(
          const AccessControlProps().copyWith(rejectList: ['VK.exe']),
        ),
        isFalse,
      );
      expect(
        accessControlUntouched(
          const AccessControlProps().copyWith(acceptList: ['WeChat.exe']),
        ),
        isFalse,
      );
    });
  });
}
