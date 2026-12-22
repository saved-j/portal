import 'package:flutter/foundation.dart' show debugPrint;
import 'dart:convert';
import 'dart:io';

import '../helpers/scratch_temp.dart';
import 'package:fl_clash/core/desktop/xray_child.dart';
import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/xray_measure.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:flutter_test/flutter_test.dart';
import '../helpers/app_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final binary = Platform.environment['PORTAL_XRAY_BIN'];
  final subscription = Platform.environment['PORTAL_REAL_SUBSCRIPTION'];
  test('real subscription auto route loads bundled geodata and produces a delay', () async {
    final home = scratchTempDir('portal-auto-live-');
    await useAppPaths(home);
    await File(binary!).copy('${home.path}/xray');
    await Process.run('chmod', ['+x', '${home.path}/xray']);
    try {
      final servers = parseXraySubscription(await File(subscription!).readAsString());
      final auto = servers.firstWhere((s) => xrayBalancerTag(s.config) != null);
      final probe = measureConfig([auto]);
      expect(probe.entries, isNotEmpty);
      final answer = await DesktopXrayChild.measure(
        config: probe.config, tags: [for (final entry in probe.entries) entry.tag],
        url: 'https://www.gstatic.com/generate_204', timeoutMs: 8000,
      );
      expect(answer.ok, isTrue, reason: answer.message);
      expect(measuredError(answer.rows), isEmpty);
      final members = bestMeasured(probe.entries, parseMeasured(answer.rows));
      expect(members[auto.name], greaterThan(0),
          reason: 'at least one configured member should answer');
      debugPrint('BALANCER_FASTEST_MEMBER delay_ms=${members[auto.name]}');
      final document = portalChildDocument(servers, selected: auto.name);
      expect(jsonDecode(document)['routing']['balancers'], isNotEmpty);
      expect(await DesktopXrayChild.start(document), isTrue);
      final response = await Process.run('curl', [
        '--noproxy', '', '--proxy', 'http://127.0.0.1:${DesktopXrayChild.port}',
        '--max-time', '12', '-sS', '-o', '/dev/null', '-w', '%{http_code}',
        'https://www.gstatic.com/generate_204',
      ]);
      expect(response.exitCode, 0, reason: '${response.stderr}');
      expect(response.stdout, '204');
      await DesktopXrayChild.readTraffic();
      expect(DesktopXrayChild.totalTraffic().down, greaterThan(0));
      debugPrint('BALANCER_ROUTE http=${response.stdout} down=${DesktopXrayChild.totalTraffic().down}');
    } finally {
      await DesktopXrayChild.stop();
      await trashDir(home);
    }
  }, skip: binary == null || subscription == null ? 'Set the real binary and subscription paths.' : false);
}
