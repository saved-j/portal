import 'dart:convert';

import 'package:grpc/grpc.dart';

import '../../models/common.dart';
import 'generated/observatory.pbgrpc.dart';
import 'generated/stats.pbgrpc.dart';

/// One loopback channel and one rate baseline per running Xray process.
/// The port alone is not an identity: the OS may reuse it on restart.
class XrayStatsChannel {
  XrayStatsChannel(this.port, {Uri? destination}) : _destination = destination;

  final int port;
  final Uri? _destination;
  late final _channel = ClientChannel(
    '127.0.0.1',
    port: port,
    options: const ChannelOptions(
      credentials: ChannelCredentials.insecure(),
      connectTimeout: Duration(seconds: 2),
    ),
  );
  static final _options = CallOptions(timeout: const Duration(seconds: 2));
  late final _stats = StatsServiceClient(_channel, options: _options);
  late final _observer = ObservatoryServiceClient(_channel, options: _options);
  static const _inlet = 'inbound>>>portal-inlet>>>traffic>>>';

  final _clock = Stopwatch();
  Traffic _total = const Traffic();
  Traffic get total => _total;
  DateTime? _sampledAt;
  DateTime? get sampledAt => _sampledAt;
  bool _closed = false;
  Future<Traffic?>? _pending;

  Future<Traffic?> readTraffic() =>
      _pending ??= _readTraffic().whenComplete(() => _pending = null);

  Future<Traffic?> _readTraffic() async {
    if (_closed) return null;
    final QueryStatsResponse reply;
    try {
      reply = await _stats.queryStats(QueryStatsRequest(pattern: _inlet));
    } on GrpcError {
      // A missed read must not advance the baseline or the sample clock.
      return null;
    }
    if (_closed) return null;
    final counters = decodeCounters(reply);
    if (counters == null) return null;
    final (up, down) = counters;
    final previous = _total;
    final seconds = _clock.elapsedMicroseconds / Duration.microsecondsPerSecond;
    _total = Traffic(up: up, down: down);
    _sampledAt = DateTime.now().toUtc();
    _clock
      ..reset()
      ..start();
    if (seconds <= 0 || up < previous.up || down < previous.down) {
      return const Traffic();
    }
    return Traffic(
      up: ((up - previous.up) / seconds).round(),
      down: ((down - previous.down) / seconds).round(),
    );
  }

  static (int, int)? decodeCounters(QueryStatsResponse reply) {
    int? up, down;
    for (final row in reply.stat) {
      final value = row.value.toInt();
      if (value < 0) return null;
      if (row.name == '${_inlet}uplink') up = value;
      if (row.name == '${_inlet}downlink') down = value;
    }
    return up == null || down == null ? null : (up, down);
  }

  /// Read existing observations only. Manual measurement is a separate process.
  Future<String?> readObservatory() async {
    final destination = _destination;
    if (_closed || destination == null) return null;
    final GetOutboundStatusResponse reply;
    try {
      reply = await _observer.getOutboundStatus(GetOutboundStatusRequest());
    } on GrpcError {
      return null;
    }
    if (_closed || !reply.hasStatus()) return null;
    return jsonEncode({
      'algorithm': destination.scheme == 'portal-ping'
          ? destination.host
          : 'native',
      'rows': [
        for (final row in reply.status.status)
          {
            'tag': row.outboundTag,
            'delay': row.alive ? row.delay.toInt() : -1,
            'alive': row.alive,
            'record-id': row.lastTryTime.toString(),
          },
      ],
    });
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _clock.stop();
    _sampledAt = null;
    _total = const Traffic();
    await _channel.terminate();
  }
}
