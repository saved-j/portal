import 'dart:io';
import 'dart:convert';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

import 'package:fl_clash/core/xray_ping.dart';
import 'package:flutter_test/flutter_test.dart';

/// The number on a simple-portal row is a request the child carries, timed to its first byte.
/// These tests pin the two halves of that promise: a request that comes back produces a number
/// and names what it asked for, and a request that cannot come back produces a dash — never a
/// number the phone made up.
void main() {
  late HttpServer server;
  late String url;

  test(
    'alternative beautiful request carries IPv6 endpoints but no credentials',
    () {
      final request = Uri.parse(
        xrayPingUrl(PingAlgorithm.beautiful, 'https://probe.example/204', [
          {
            'tag': 'node:One',
            'settings': {
              'vnext': [
                {
                  'address': '2001:db8::1',
                  'port': 443,
                  'users': [
                    {'id': 'secret'},
                  ],
                },
              ],
            },
          },
        ]),
      );
      expect(request.host, 'beautiful');
      expect(
        jsonDecode(request.queryParameters['endpoints']!)['node:One'],
        '[2001:db8::1]:443',
      );
      expect(request.toString(), isNot(contains('secret')));
      for (final algorithm in [PingAlgorithm.normal]) {
        final native = Uri.parse(
          xrayPingUrl(algorithm, 'http://probe.example:80/path', []),
        );
        expect(native.queryParameters['url'], 'http://probe.example:80/path');
        expect(native.queryParameters.containsKey('endpoints'), isFalse);
      }
    },
  );

  test(
    'native passes the original URL through and persists as the default',
    () {
      const target = 'http://probe.example:8080/generate_204?test=1';
      expect(xrayPingUrl(PingAlgorithm.native, target, []), target);
      for (final raw in [
        {},
        {'portalPingXrayAlgorithm': 'truePing'},
        {'portalPingXrayAlgorithm': 'unknown'},
      ]) {
        expect(
          AppSettingProps.fromJson(
            Map<String, dynamic>.from(raw),
          ).portalPingXrayAlgorithm,
          PingAlgorithm.native,
        );
      }
      for (final algorithm in PingAlgorithm.values) {
        final settings = AppSettingProps(portalPingXrayAlgorithm: algorithm);
        expect(
          AppSettingProps.fromJson(
            jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
          ).portalPingXrayAlgorithm,
          algorithm,
        );
      }
    },
  );

  test('only native accepts old unlabelled observatory replies', () {
    expect(matchesXrayPingAlgorithm(null, PingAlgorithm.native), isTrue);
    expect(matchesXrayPingAlgorithm('', PingAlgorithm.native), isTrue);
    expect(matchesXrayPingAlgorithm(null, PingAlgorithm.normal), isFalse);
    expect(
      matchesXrayPingAlgorithm('beautiful', PingAlgorithm.normal),
      isFalse,
    );
    expect(matchesXrayPingAlgorithm('normal', PingAlgorithm.normal), isTrue);
  });

  test(
    'outer deadlines leave room for native fallback in every worker round',
    () {
      expect(
        xrayProbeBudget(PingAlgorithm.native, timeoutMs: 8000),
        const Duration(seconds: 12),
      );
      expect(
        xrayProbeBudget(
          PingAlgorithm.native,
          timeoutMs: 8000,
          rounds: 2,
          minimum: const Duration(seconds: 45),
        ),
        const Duration(seconds: 45),
      );
      expect(
        xrayProbeBudget(PingAlgorithm.beautiful, timeoutMs: 8000),
        greaterThan(const Duration(seconds: 24)),
      );
      expect(
        xrayProbeBudget(
          PingAlgorithm.beautiful,
          timeoutMs: 8000,
          rounds: 2,
          minimum: const Duration(seconds: 45),
        ),
        greaterThan(const Duration(seconds: 48)),
      );
    },
  );

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.statusCode = 204;
      await request.response.close();
    });
    url = 'http://127.0.0.1:${server.port}/generate_204';
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test(
    'a request that answers is a number, and the line names what it timed',
    () async {
      final probe = await probeThroughPortal(url);
      expect(probe.note, PortalDelayNote.measured);
      expect(probe.ms, isNotNull);
      expect(probe.ms, greaterThanOrEqualTo(0));
      expect(probe.describe(), contains('generate_204'));
      expect(probe.describe(), contains('ms'));
    },
  );

  test('a port nothing listens on is a dash, not a small number', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    final probe = await probeThroughPortal(
      'http://127.0.0.1:$port/generate_204',
    );
    expect(probe.ms, isNull);
    expect(probe.note, isNot(PortalDelayNote.measured));
  });

  test('nothing to request is not a measurement', () async {
    expect((await probeThroughPortal('')).note, PortalDelayNote.noUrl);
    expect((await probeThroughPortal('not a url')).note, PortalDelayNote.noUrl);
  });

  test(
    'the default note for a silent tunnel is its own reason, not a zero',
    () {
      const silent = PortalDelay(
        url: 'https://x/generate_204',
        note: PortalDelayNote.noTunnel,
      );
      expect(silent.ms, isNull);
      expect(silent.describe(), contains('no tunnel'));
    },
  );
}
