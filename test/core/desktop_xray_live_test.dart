import 'dart:convert';
import 'dart:io';

import '../helpers/scratch_temp.dart';

import 'package:fl_clash/core/desktop/xray_child.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/test_profiles.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final binary = Platform.environment['PORTAL_XRAY_BIN'];

  test('desktop proxy follows a real child becoming ready and stopping', () async {
    final home = scratchTempDir('portal-xray-live-');
    await useAppPaths(home);
    await File(binary!).copy('${home.path}/xray');
    await Process.run('chmod', ['+x', '${home.path}/xray']);
    final container = ProviderContainer(overrides: [
      profilesProvider.overrideWith(TestProfiles.new),
    ]);
    globalState.container = container;
    final subscription = container.listen(proxyStateProvider, (_, _) {});
    try {
      container.read(patchClashConfigProvider.notifier).update(
        (s) => s.copyWith(mode: Mode.global),
      );
      container.read(runTimeProvider.notifier).value = 1;
      expect(subscription.read().isStart, isFalse);
      expect(await DesktopXrayChild.start(jsonEncode({
        'outbounds': [{'protocol': 'freedom', 'tag': 'direct'}],
      })), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(subscription.read().isStart, isTrue,
          reason: 'A ready child must enable the proxy without another user action.');
      expect(subscription.read().port, DesktopXrayChild.port);
      await DesktopXrayChild.stop();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(subscription.read().isStart, isFalse);
    } finally {
      await DesktopXrayChild.stop();
      subscription.close();
      container.dispose();
      await trashDir(home);
    }
  }, skip: binary == null ? 'Set PORTAL_XRAY_BIN to exercise the real child.' : false);
  test('real child traffic reaches the tray as bytes per second', () async {
    final home = scratchTempDir('portal-xray-traffic-');
    await useAppPaths(home);
    await File(binary!).copy('${home.path}/xray');
    await Process.run('chmod', ['+x', '${home.path}/xray']);
    final container = ProviderContainer(overrides: [
      profilesProvider.overrideWith(TestProfiles.new),
    ]);
    globalState.container = container;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.add(List<int>.filled(65536, 65));
      await request.response.close();
    });

    try {
      container.read(patchClashConfigProvider.notifier).update((s) => s.copyWith(mode: Mode.global));
      expect(await DesktopXrayChild.start(jsonEncode({
        'outbounds': [{'protocol': 'freedom', 'tag': 'direct'}],
      })), isTrue);
      final action = container.read(commonActionProvider.notifier);
      await action.updateTraffic();
      final watch = Stopwatch()..start();
      final previous = DesktopXrayChild.totalTraffic();
      final response = await Process.run('curl', [
        '--noproxy', '', '--proxy', 'http://127.0.0.1:${DesktopXrayChild.port}',
        '--max-time', '5', '-sS', '-o', '/dev/null', '-w', '%{http_code}',
        'http://127.0.0.1:${server.port}/payload',
      ]);
      expect(response.exitCode, 0);
      expect(response.stdout, '200');
      await Future<void>.delayed(const Duration(seconds: 2));
      await action.updateTraffic();
      final traffic = container.read(trayTitleStateProvider).traffic;
      final bytes = DesktopXrayChild.totalTraffic().down - previous.down;
      final expectedRate = bytes / (watch.elapsedMicroseconds / 1000000);
      expect(bytes, greaterThanOrEqualTo(65536));
      expect(traffic.down, closeTo(expectedRate, expectedRate * 0.15),
          reason: 'Tray speed is bytes per second, not bytes per polling interval.');
      expect(container.read(totalTrafficProvider).down, greaterThanOrEqualTo(65536));
    } finally {
      await server.close(force: true);
      await DesktopXrayChild.stop();
      container.dispose();
      await trashDir(home);
    }
  }, skip: binary == null ? 'Set PORTAL_XRAY_BIN to exercise the real child.' : false);

}
