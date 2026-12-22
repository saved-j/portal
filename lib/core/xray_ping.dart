/// Alternative Xray probes and the existing running-tunnel probe.
library;

import 'dart:async';
import 'dart:convert';

import '../enum/enum.dart';
import 'dart:io';

/// Why a row has a number, or does not.
enum PortalDelayNote {
  /// The first response byte came back through the child: this is the tunnel's own latency.
  measured,

  /// No child is carrying traffic, so there is no tunnel to measure through.
  noTunnel,

  /// Nothing to request: no URL, or a URL without a host.
  noUrl,

  /// No byte came back within the deadline.
  timeout,

  /// The connection was refused, the route was unreachable, or the request raised.
  failed,
}

/// One measurement through the running portal, and what it timed.
class PortalDelay {
  const PortalDelay({required this.url, required this.note, this.ms});

  final String url;
  final PortalDelayNote note;
  final int? ms;

  bool get answered => note == PortalDelayNote.measured && ms != null;

  /// The last path segment, which is what a log line names: `generate_204`.
  String get target {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final segments = uri.pathSegments;
    if (segments.isEmpty || segments.last.isEmpty) return uri.host;
    return segments.last;
  }

  /// `generate_204 214 ms`, or the reason there is no number.
  String describe() => switch (note) {
    PortalDelayNote.measured => '$target $ms ms',
    PortalDelayNote.noTunnel => 'no tunnel is carrying traffic, no number',
    PortalDelayNote.noUrl => 'no test url to request',
    PortalDelayNote.timeout => '$target timed out, no number',
    PortalDelayNote.failed => '$target failed, no number',
  };
}

/// Times a request the running child carries, from the first byte of the connection attempt.
///
/// The clock starts before the connection: the round trip that matters includes the tunnel's
/// own hand-over, so a number started after `connect` would flatter the node. The request is a
/// `GET` with `Connection: close` and only the first byte is read — a 204 has no body, and
/// reading it would add throughput to a latency figure.
///
/// [url] is the app's own test URL (`appSettingProvider.testUrl`), the same one the engine's
/// URLTEST uses, so a number from the portal and a number from the engine are comparable.
Future<PortalDelay> probeThroughPortal(
  String url, {
  Duration timeout = const Duration(seconds: 6),
}) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return PortalDelay(url: url, note: PortalDelayNote.noUrl);
  }
  final port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
  final path = uri.path.isEmpty ? '/' : uri.path;
  final request =
      'GET $path HTTP/1.1\r\n'
      'Host: ${uri.host}\r\n'
      'User-Agent: portal-delay\r\n'
      'Accept: */*\r\n'
      'Connection: close\r\n\r\n';
  final watch = Stopwatch()..start();
  Socket? socket;
  try {
    // The name, never a stored address: the tunnel's own DNS answers it and the node carries
    // the connection, which is the whole point of measuring this way.
    socket = uri.scheme == 'https'
        ? await SecureSocket.connect(uri.host, port, timeout: timeout)
        : await Socket.connect(uri.host, port, timeout: timeout);
    socket.write(request);
    await socket.flush();
    final first = await socket.first.timeout(timeout);
    watch.stop();
    if (first.isEmpty) {
      return PortalDelay(url: url, note: PortalDelayNote.failed);
    }
    return PortalDelay(
      url: url,
      note: PortalDelayNote.measured,
      ms: watch.elapsedMilliseconds,
    );
  } on TimeoutException {
    return PortalDelay(url: url, note: PortalDelayNote.timeout);
  } on SocketException {
    return PortalDelay(url: url, note: PortalDelayNote.failed);
  } catch (_) {
    return PortalDelay(url: url, note: PortalDelayNote.failed);
  } finally {
    watch.stop();
    socket?.destroy();
  }
}

/// A versioned alternative probe request carried by the existing measurement/observatory
/// URL field. Old cores reject its scheme instead of silently returning HTTP RTT.
String xrayPingUrl(
  PingAlgorithm algorithm,
  String testUrl,
  List<dynamic> outbounds, {
  Map<String, String> probeTags = const {},
}) {
  if (algorithm == PingAlgorithm.native) return testUrl;
  final endpoints = <String, String>{};
  for (final outbound in outbounds) {
    if (outbound is! Map) continue;
    final settings = outbound['settings'];
    if (settings is! Map) continue;
    final servers = settings['vnext'] ?? settings['servers'];
    final endpoint = servers is List && servers.isNotEmpty
        ? servers.first
        : settings;
    if (endpoint is! Map) continue;
    final host = endpoint['address'];
    final port = int.tryParse('${endpoint['port'] ?? ''}');
    if (host is! String ||
        host.isEmpty ||
        port == null ||
        port < 1 ||
        port > 65535) {
      continue;
    }
    endpoints['${outbound['tag']}'] =
        '${host.contains(':') ? '[$host]' : host}:$port';
  }
  return Uri(
    scheme: 'portal-ping',
    host: algorithm.name,
    queryParameters: {
      'url': testUrl,
      if (probeTags.isNotEmpty) 'tags': jsonEncode(probeTags),
      if (algorithm == PingAlgorithm.beautiful)
        'endpoints': jsonEncode(endpoints),
    },
  ).toString();
}

/// Old core answers without an algorithm are native. Never adopt a stale alternative
/// sample after the owner changes the method.
bool matchesXrayPingAlgorithm(Object? reported, PingAlgorithm expected) =>
    expected == PingAlgorithm.native
    ? reported == null || reported == '' || reported == 'native'
    : reported == expected.name;

/// Every fallback gets its own timeout. The outer process/channel deadline must
/// leave room for all attempts, including multiple rounds of a bounded worker pool.
Duration xrayProbeBudget(
  PingAlgorithm algorithm, {
  required int timeoutMs,
  int rounds = 1,
  Duration minimum = const Duration(seconds: 12),
}) {
  final attempts = switch (algorithm) {
    PingAlgorithm.beautiful => 3,
    PingAlgorithm.normal => 2,
    PingAlgorithm.native => 1,
  };
  final budget = Duration(milliseconds: timeoutMs * attempts * rounds + 4000);
  return budget > minimum ? budget : minimum;
}
