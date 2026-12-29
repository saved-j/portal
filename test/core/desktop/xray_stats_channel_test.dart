import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:fl_clash/core/desktop/generated/observatory.pbgrpc.dart';
import 'package:fl_clash/core/desktop/generated/stats.pbgrpc.dart';
import 'package:fl_clash/core/desktop/xray_stats_channel.dart';
import 'package:fl_clash/models/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

const _inlet = 'inbound>>>portal-inlet>>>traffic>>>';

QueryStatsResponse _snapshot(int up, int down) => QueryStatsResponse(
  stat: [
    Stat(name: '${_inlet}downlink', value: Int64(down)),
    Stat(name: '${_inlet}uplink', value: Int64(up)),
  ],
);

class _Stats extends StatsServiceBase {
  final requests = <QueryStatsRequest>[];
  FutureOr<QueryStatsResponse> Function() reply = () => _snapshot(10, 20);

  @override
  Future<QueryStatsResponse> queryStats(
    ServiceCall call,
    QueryStatsRequest request,
  ) async {
    requests.add(request);
    return reply();
  }
}

class _Observer extends ObservatoryServiceBase {
  @override
  Future<GetOutboundStatusResponse> getOutboundStatus(
    ServiceCall call,
    GetOutboundStatusRequest request,
  ) async => GetOutboundStatusResponse(
    status: ObservationResult(
      status: [
        OutboundStatus(
          outboundTag: 'A',
          alive: true,
          delay: Int64(23),
          lastTryTime: Int64(1790000000000000001),
        ),
        OutboundStatus(outboundTag: 'B', delay: Int64(1500)),
      ],
    ),
  );
}

void main() {
  late _Stats service;
  late Server server;
  late XrayStatsChannel channel;

  setUp(() async {
    service = _Stats();
    server = Server.create(services: [service, _Observer()]);
    await server.serve(address: InternetAddress.loopbackIPv4, port: 0);
    addTearDown(server.shutdown);
    channel = XrayStatsChannel(server.port!);
    addTearDown(channel.close);
  });

  test(
    'polls reuse a connection and overlapping reads take one sample',
    () async {
      final rates = await Future.wait([
        channel.readTraffic(),
        channel.readTraffic(),
      ]);
      expect(rates, [const Traffic(), const Traffic()]);
      expect(service.requests, hasLength(1));
      final connection = server.handlers.keys.single;
      service.reply = () => _snapshot(4294967297, 9000000000);
      final next = await channel.readTraffic();
      expect(next!.up, greaterThan(0));
      expect(next.down, greaterThan(0));
      expect(channel.total, const Traffic(up: 4294967297, down: 9000000000));
      expect(server.handlers.keys.single, same(connection));
      expect(service.requests, hasLength(2));
      for (final request in service.requests) {
        expect(request.pattern, _inlet);
        expect(request.reset, isFalse);
      }
    },
  );

  test('partial and failed reads preserve the last valid pair', () async {
    await channel.readTraffic();
    final stamp = channel.sampledAt;
    for (final reply in <QueryStatsResponse Function()>[
      () => _snapshot(99, 100)..stat.removeLast(),
      () => _snapshot(-1, 200),
      () => throw const GrpcError.unavailable(),
    ]) {
      service.reply = reply;
      expect(await channel.readTraffic(), isNull);
      expect(channel.sampledAt, stamp);
      expect(channel.total, const Traffic(up: 10, down: 20));
    }
    service.reply = () => _snapshot(50, 60);
    expect((await channel.readTraffic())!.down, greaterThan(0));
  });

  test(
    'a decrease in either direction resets the whole rate baseline',
    () async {
      await channel.readTraffic();
      service.reply = () => _snapshot(100, 1);
      expect(await channel.readTraffic(), const Traffic());
      expect(channel.total, const Traffic(up: 100, down: 1));
      service.reply = () => _snapshot(110, 30);
      expect((await channel.readTraffic())!.down, greaterThan(0));
    },
  );

  test(
    'a new child on the same port cannot inherit a pending sample',
    () async {
      await channel.readTraffic();
      final received = Completer<void>();
      final delayed = Completer<QueryStatsResponse>();
      service.reply = () {
        received.complete();
        return delayed.future;
      };
      final oldRead = channel.readTraffic();
      await received.future;
      final closing = channel.close();
      final replacement = XrayStatsChannel(server.port!);
      addTearDown(replacement.close);
      service.reply = () => _snapshot(200, 300);
      expect(await replacement.readTraffic(), const Traffic());
      delayed.complete(_snapshot(1000, 1000));
      expect(await oldRead, isNull);
      await closing;
      expect(await channel.readTraffic(), isNull);
      expect(channel.sampledAt, isNull);
      expect(channel.total, const Traffic());
      expect(replacement.total, const Traffic(up: 200, down: 300));
      service.reply = () => _snapshot(240, 310);
      expect((await replacement.readTraffic())!.up, greaterThan(0));
    },
  );

  test(
    'observation rows share the connection without advancing the counters',
    () async {
      expect(await channel.readObservatory(), isNull);
      final active = XrayStatsChannel(
        server.port!,
        destination: Uri.parse('portal-ping://httping'),
      );
      addTearDown(active.close);
      await active.readTraffic();
      final stamp = active.sampledAt;
      final connection = server.handlers.keys.single;
      expect(jsonDecode((await active.readObservatory())!), {
        'algorithm': 'httping',
        'rows': [
          {
            'tag': 'A',
            'alive': true,
            'delay': 23,
            'record-id': '1790000000000000001',
          },
          {'tag': 'B', 'alive': false, 'delay': -1, 'record-id': '0'},
        ],
      });
      expect(server.handlers.keys.single, same(connection));
      expect(active.sampledAt, stamp);
      expect(service.requests, hasLength(1));
    },
  );
}
