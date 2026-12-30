import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows import matches discovery and keeps unique portable basenames', () {
    final names = parseDesktopAccessNames(
      'CHROME.EXE\r\nПрограмма 1.exe\r\nпрограмма 1.EXE\r\n'
      'unins000.exe\nUNINSTALL.EXE\nnot.exe.txt\nC:\\App.exe\n'
      'bad,name.exe\n#comment.exe\n*.exe',
      windows: true,
      packages: const [
        Package(
          packageName: 'chrome.exe',
          label: 'Chrome',
          system: false,
          internet: true,
          lastUpdateTime: 0,
        ),
      ],
    );
    expect(names, ['chrome.exe', 'Программа 1.exe']);
  });

  group('buildDesktopAccessRules', () {
    test('disabled access control builds no rules', () {
      expect(buildDesktopAccessRules(const AccessControlProps()), isEmpty);
      expect(
        buildDesktopAccessRules(
          const AccessControlProps().copyWith(
            enable: true,
            mode: AccessControlMode.rejectSelected,
          ),
        ),
        isEmpty,
      );
    });

    test('blacklist builds one DIRECT PROCESS-NAME rule per app', () {
      final rules = buildDesktopAccessRules(
        const AccessControlProps().copyWith(
          enable: true,
          mode: AccessControlMode.rejectSelected,
          rejectList: ['VK.exe', 'WeChat', 'Sber'],
        ),
      );
      expect(rules.map((rule) => rule.rawValue), [
        'PROCESS-NAME,VK.exe,DIRECT',
        'PROCESS-NAME,WeChat,DIRECT',
        'PROCESS-NAME,Sber,DIRECT',
      ]);
    });

    test('whitelist builds one negative-lookahead rule', () {
      final rules = buildDesktopAccessRules(
        const AccessControlProps().copyWith(
          enable: true,
          mode: AccessControlMode.acceptSelected,
          acceptList: ['WeChat.exe', 'Sber'],
        ),
      );
      expect(rules, hasLength(1));
      expect(
        rules.single.rawValue,
        r'PROCESS-NAME-REGEX,^(?!WeChat\.exe$|Sber$).+$,DIRECT',
      );
    });

    test('an empty whitelist matches every process (nothing routes)', () {
      final rules = buildDesktopAccessRules(
        const AccessControlProps().copyWith(
          enable: true,
          mode: AccessControlMode.acceptSelected,
        ),
      );
      expect(rules, hasLength(1));
      expect(rules.single.rawValue, 'MATCH,DIRECT');
    });

    test('a whitelist of only malformed names still routes nothing', () {
      final rules = buildDesktopAccessRules(
        const AccessControlProps().copyWith(
          enable: true,
          mode: AccessControlMode.acceptSelected,
          acceptList: ['bad,name', '#nope'],
        ),
      );
      expect(rules.single.rawValue, 'MATCH,DIRECT');
    });

    test('regex metacharacters in names are escaped', () {
      final rules = buildDesktopAccessRules(
        const AccessControlProps().copyWith(
          enable: true,
          mode: AccessControlMode.acceptSelected,
          acceptList: ['C++ (dev)', 'a.b|d'],
        ),
      );
      expect(
        rules.single.rawValue,
        r'PROCESS-NAME-REGEX,^(?!C\+\+ \(dev\)$|a\.b\|d$).+$,DIRECT',
      );
    });

    test('names that would break the rule format are dropped', () {
      final rules = buildDesktopAccessRules(
        const AccessControlProps().copyWith(
          enable: true,
          mode: AccessControlMode.rejectSelected,
          rejectList: ['bad,name', '#comment', '  good  '],
        ),
      );
      expect(rules.map((rule) => rule.rawValue), ['PROCESS-NAME,good,DIRECT']);
    });
  });
}
