import 'package:fl_clash/plugins/desktop_packages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('macOS listing', () {
    test('extracts CFBundleExecutable from an XML Info.plist', () {
      const plist = '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>com.tencent.xinWeChat</string>
  <key>CFBundleExecutable</key>
  <string>WeChat</string>
  <key>CFBundleName</key>
  <string>微信</string>
</dict>
</plist>
''';
      expect(DesktopPackages.parseMacOSExecutable(plist), 'WeChat');
    });

    test('a binary plist has no XML executable to read', () {
      expect(DesktopPackages.parseMacOSExecutable('bplist00\u0000\u0001\u0002'), isNull);
      expect(DesktopPackages.parseMacOSExecutable('<dict></dict>'), isNull);
    });
  });

  group('Windows listing', () {
    test('parses the PowerShell JSON payload', () {
      final packages = DesktopPackages.parseWindowsAppsJson(
        '[{"exe":"WeChat.exe","name":"WeChat"},'
        '{"exe":"VK.exe","name":"VK Messenger"}]',
      );
      expect(packages, hasLength(2));
      expect(packages.first.packageName, 'WeChat.exe');
      expect(packages.first.label, 'WeChat');
      expect(packages.last.packageName, 'VK.exe');
      expect(packages.last.label, 'VK Messenger');
    });

    test('a single object still parses', () {
      final packages = DesktopPackages.parseWindowsAppsJson(
        '{"exe":"Ozon.exe","name":"Ozon"}',
      );
      expect(packages.single.packageName, 'Ozon.exe');
    });
  });

  group('Linux listing', () {
    test('reads the executable from a .desktop entry', () {
      const entry = '''
[Desktop Entry]
Type=Application
Name=Telegram Desktop
Exec=/opt/telegram/Telegram -- %u
Icon=telegram
''';
      final package = DesktopPackages.parseLinuxDesktopFile(entry, '/usr/share/applications/telegram.desktop');
      expect(package?.packageName, 'Telegram');
      expect(package?.label, 'Telegram Desktop');
      expect(package?.system, isTrue);
    });

    test('skips hidden and terminal entries', () {
      expect(
        DesktopPackages.parseLinuxDesktopFile(
          'NoDisplay=true\nName=Hidden\nExec=hidden',
          '/usr/share/applications/hidden.desktop',
        ),
        isNull,
      );
      expect(
        DesktopPackages.parseLinuxDesktopFile(
          'Terminal=true\nName=Console\nExec=top',
          '/usr/share/applications/top.desktop',
        ),
        isNull,
      );
      expect(
        DesktopPackages.parseLinuxDesktopFile(
          'Name=Broken',
          '/usr/share/applications/broken.desktop',
        ),
        isNull,
      );
    });
  });
}
