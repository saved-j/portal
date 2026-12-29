import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/common/tray.dart';
import 'package:test/test.dart';

void main() {
  group('AppTray.getTrayIcon', () {
    final windows = AppTray.forPlatform(isMacOS: false, isWindows: true);
    final macOS = AppTray.forPlatform(isMacOS: true, isWindows: false);
    final linux = AppTray.forPlatform(isMacOS: false, isWindows: false);

    test('windows loads ico files from the windows directory', () {
      expect(
        windows.getTrayIcon(isStart: false, tunEnable: false, safeMode: false),
        'assets/images/tray/windows/status_1.ico',
      );
      expect(
        windows.getTrayIcon(isStart: true, tunEnable: false, safeMode: false),
        'assets/images/tray/windows/status_4.ico',
      );
      expect(
        windows.getTrayIcon(isStart: true, tunEnable: true, safeMode: false),
        'assets/images/tray/windows/status_4.ico',
      );
    });

    test(
      'windows switches outline and filled icons for both taskbar shades',
      () {
        for (final darkTheme in [true, false]) {
          final shade = darkTheme ? '' : '_light';
          for (final (isStart, safeMode, status) in [
            (false, false, 1),
            (true, false, 4),
            (true, true, 1),
          ]) {
            expect(
              windows.getTrayIcon(
                isStart: isStart,
                tunEnable: false,
                safeMode: safeMode,
                darkTheme: darkTheme,
              ),
              'assets/images/tray/windows/status_$status$shade.ico',
            );
          }
        }
      },
    );

    test('linux loads png files from the unix directory', () {
      expect(
        linux.getTrayIcon(isStart: false, tunEnable: false, safeMode: false),
        'assets/images/tray/unix/status_1.png',
      );
      expect(
        linux.getTrayIcon(isStart: true, tunEnable: false, safeMode: false),
        'assets/images/tray/unix/status_2.png',
      );
      expect(
        linux.getTrayIcon(isStart: true, tunEnable: true, safeMode: false),
        'assets/images/tray/unix/status_3.png',
      );
    });

    test('macOS template icon shows the off letter until the core starts', () {
      for (final (isStart, tunEnable, status) in [
        (false, false, 1),
        (true, false, 4),
        (true, true, 4),
      ]) {
        expect(
          macOS.getTrayIcon(
            isStart: isStart,
            tunEnable: tunEnable,
            safeMode: false,
          ),
          'assets/images/tray/macos/status_$status.png',
        );
      }
    });

    test('macOS shows the color icons once monochrome is off', () {
      for (final (isStart, tunEnable, safeMode, status) in [
        (false, false, false, 1),
        (true, false, false, 2),
        (true, true, false, 3),
        (true, true, true, 4),
      ]) {
        expect(
          macOS.getTrayIcon(
            isStart: isStart,
            tunEnable: tunEnable,
            safeMode: safeMode,
            monochrome: false,
          ),
          'assets/images/tray/unix/status_$status.png',
        );
      }
    });

    test('safe mode shows its own icon whatever the core is doing', () {
      for (final (isStart, tunEnable) in [
        (false, false),
        (true, false),
        (true, true),
      ]) {
        // Two-state platforms (Windows, macOS monochrome) draw safe mode with the
        // same "off" letter; only the four-state path keeps a distinct safe icon.
        expect(
          windows.getTrayIcon(
            isStart: isStart,
            tunEnable: tunEnable,
            safeMode: true,
          ),
          'assets/images/tray/windows/status_1.ico',
        );
        expect(
          linux.getTrayIcon(
            isStart: isStart,
            tunEnable: tunEnable,
            safeMode: true,
          ),
          'assets/images/tray/unix/status_4.png',
        );
        expect(
          macOS.getTrayIcon(
            isStart: isStart,
            tunEnable: tunEnable,
            safeMode: true,
          ),
          'assets/images/tray/macos/status_1.png',
        );
      }
    });

    test('Windows taskbar theme follows SystemUsesLightTheme', () {
      expect(system.isWindowsTaskbarDark(readSystemUsesLightTheme: () => 0), isTrue);
      expect(system.isWindowsTaskbarDark(readSystemUsesLightTheme: () => null), isTrue);
      expect(system.isWindowsTaskbarDark(readSystemUsesLightTheme: () => 1), isFalse);
      expect(
        system.isWindowsTaskbarDark(
          readSystemUsesLightTheme: () => throw StateError('registry unavailable'),
        ),
        isTrue,
      );
    });
  });
}
