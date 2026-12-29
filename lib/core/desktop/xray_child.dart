import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../common/path.dart';
import '../../common/print.dart';
import '../../models/clash_config.dart';
import '../../models/common.dart';
import '../xray_subscription.dart' show xrayTrafficInbound;
import 'measure_process.dart';

/// Xray owns the Simple transport. Its loopback inlet receives traffic either
/// from the system proxy directly or through the desktop access rules.
class DesktopXrayChild {
  DesktopXrayChild._();

  static Process? _process;
  static int? _port;
  static final _readyPort = ValueNotifier<int?>(null);

  /// Changes only when the inlet is ready, replaced, stopped, or its process exits.
  static ValueListenable<int?> get readyPort => _readyPort;
  static int? _apiPort;
  static String _document = '';
  static num _lastUp = 0;
  static num _lastDown = 0;
  static bool _hasBaseline = false;
  static int _incarnation = 0;
  static int get incarnation => _incarnation;
  static DateTime? _sampledAt;
  static DateTime? get sampledAt => running && _hasBaseline ? _sampledAt : null;
  static final _sampleClock = Stopwatch();

  /// The loopback port the child listens on, null while it is not running.
  static int? get port => _port;

  /// The port the child's Stats API listens on, null while it is not running.
  static int? get apiPort => _apiPort;

  static bool get running => _process != null && _port != null;

  /// The document the child was started with, so a restart can be skipped when nothing changed.
  static String get document => _document;

  /// One measurement sweep, run by the core itself.
  ///
  /// The sweep is the phone's: the same Go code that answers `XrayMeasure` inside libxray is
  /// built into this binary as the `measure` subcommand, so a desktop row and a phone row are
  /// produced by one implementation — the core dials each outbound with its own tag and says
  /// how long the request took. Nothing listens on loopback, and the tunnel's own instance is
  /// untouched, which is what lets a sweep run while the portal is up.
  ///
  /// Returns the rows as the core wrote them, or an error message.
  static Future<({bool ok, String message, String rows})> measure({
    required String config,
    required List<String> tags,
    required String url,
    int timeoutMs = 8000,
    Duration processDeadline = const Duration(seconds: 12),
  }) async {
    final generation = measureProcessGeneration;
    final binary = await _binaryPath();
    if (binary == null) {
      return (ok: false, message: 'the xray binary is missing', rows: '');
    }
    try {
      // Config bytes travel in a private pipe, never via argv, disk or Trash.
      final result = await runMeasureProcess(
        binary.path,
        ['measure', '-', url, '$timeoutMs', jsonEncode(tags)],
        input: config,
        workingDirectory: binary.parent.path,
        environment: _assetEnvironment(binary),
        deadline: processDeadline,
        generation: generation,
      );
      final out = result.stdout.trim();
      if (result.timedOut) {
        return (ok: false, message: 'measure process timed out', rows: '');
      }
      // The core may print its banner before the JSON rows.
      final jsonStart = out.indexOf('{');
      if (result.exitCode != 0 || jsonStart < 0) {
        return (
          ok: false,
          message: 'measure exited with ${result.exitCode}',
          rows: '',
        );
      }
      return (ok: true, message: '', rows: out.substring(jsonStart));
    } catch (_) {
      return (
        ok: false,
        message: 'measurement process or config write failed',
        rows: '',
      );
    }
  }

  /// Starts the child on [document], a full Xray config for every node of the subscription.
  ///
  /// The config is the engine-format document with one thing added: a socks inbound on a free
  /// loopback port. Everything else — every node, the selected one, the observatory — is what
  /// the Android child runs, so both platforms carry the same document.
  static Future<bool> start(String document, {VoidCallback? onExit}) async {
    if (running && document == _document) return true;
    await stop();
    final binary = await _binaryPath();
    if (binary == null) {
      commonPrint.log('desktop child: the xray binary is missing');
      return false;
    }
    final freePort = await freeLoopbackPort();
    final apiPort = await freeLoopbackPort();
    final config = withSocksInbound(document, freePort, apiPort);
    if (config == null) {
      commonPrint.log('desktop child: the document is not a JSON object');
      return false;
    }
    final file = File('${await appPath.homeDirPath}/xray-desktop.json');
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(config),
    );
    final process = await Process.start(
      binary.path,
      ['-c', file.path],
      workingDirectory: binary.parent.path,
      environment: _assetEnvironment(binary),
    );
    _incarnation++;
    _process = process;
    _port = freePort;
    _apiPort = apiPort;
    _document = document;
    _lastUp = 0;
    _lastDown = 0;
    _hasBaseline = false;
    // The child's own lines go to the app log: a node that cannot be reached is the child's
    // answer, and it is the only place the reason exists.
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => commonPrint.log('xray: $line'));
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => commonPrint.log('xray: $line'));
    final opened = await waitForPort(freePort);
    if (!opened) {
      commonPrint.log('desktop child: the inlet did not open on $freePort');
      await stop();
      return false;
    }
    if (!identical(_process, process)) return false;
    _readyPort.value = freePort;
    unawaited(
      process.exitCode.then((code) {
        if (!identical(_process, process)) return;
        _process = null;
        _port = null;
        _apiPort = null;
        _document = '';
        _readyPort.value = null;
        commonPrint.log('desktop child: exited with code $code');
        onExit?.call();
      }),
    );
    commonPrint.log('desktop child: listening on 127.0.0.1:$freePort');
    return true;
  }

  static Future<void> stop({bool immediate = false}) async {
    final process = _process;
    _process = null;
    _port = null;
    _apiPort = null;
    _document = '';
    _readyPort.value = null;
    if (process == null) return;
    process.kill(immediate ? ProcessSignal.sigkill : ProcessSignal.sigterm);
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
    }
  }

  static Future<({bool ok, String message, String rows})> observatory() async {
    final generation = measureProcessGeneration;
    final port = _apiPort;
    final document = _document;
    final binary = await _binaryPath();
    if (port == null || binary == null || document.isEmpty) {
      return (ok: false, message: '', rows: '');
    }
    try {
      final config = jsonDecode(document) as Map;
      final destination =
          config['burstObservatory']?['pingConfig']?['destination'];
      if (destination is! String) return (ok: false, message: '', rows: '');
      final uri = Uri.parse(destination);
      final algorithm = uri.scheme == 'portal-ping' ? uri.host : 'native';
      final result = await runMeasureProcess(
        binary.path,
        ['portal-observatory', '127.0.0.1:$port', algorithm],
        workingDirectory: binary.parent.path,
        deadline: const Duration(seconds: 3),
        generation: generation,
      );
      final start = result.stdout.indexOf('{');
      if (port != _apiPort ||
          document != _document ||
          result.exitCode != 0 ||
          start < 0) {
        return (ok: false, message: '', rows: '');
      }
      return (ok: true, message: '', rows: result.stdout.substring(start));
    } catch (_) {
      return (ok: false, message: '', rows: '');
    }
  }

  /// Reads the child's current throughput since the last read.
  ///
  /// The child counts the tunnel's bytes into a stats counter; the difference since the
  /// previous read is the per-second speed the tray and dashboard show. Returns null when the
  /// child is not running or the Stats API is unreachable.
  static Future<Traffic?> readTraffic() async {
    final incarnation = _incarnation;
    final apiPort = _apiPort;
    if (apiPort == null) return null;
    final binary = await _binaryPath();
    if (binary == null) return null;
    final counters = await _queryTraffic(binary, apiPort);
    if (incarnation != _incarnation || apiPort != _apiPort || counters == null) {
      return null;
    }
    final (uplink, downlink) = counters;
    _sampledAt = DateTime.now().toUtc();
    if (!_hasBaseline) {
      _lastUp = uplink;
      _lastDown = downlink;
      _hasBaseline = true;
      _sampleClock
        ..reset()
        ..start();
      return const Traffic();
    }
    final seconds = _sampleClock.elapsedMicroseconds / 1000000.0;
    _sampleClock
      ..reset()
      ..start();
    final up = uplink - _lastUp;
    final down = downlink - _lastDown;
    _lastUp = uplink;
    _lastDown = downlink;
    return Traffic(
      up: up > 0 && seconds > 0 ? (up / seconds).round() : 0,
      down: down > 0 && seconds > 0 ? (down / seconds).round() : 0,
    );
  }

  /// The child's total bytes since it started.
  static Traffic totalTraffic() => Traffic(up: _lastUp, down: _lastDown);

  static const _inlet = 'inbound>>>portal-inlet>>>traffic>>>';

  static (int, int)? decodeCounters(Object? response) {
    if (response is! Map) return null;
    final rows = response['stat'];
    if (rows is! List) return null;
    int? up, down;
    for (final row in rows) {
      if (row is! Map) continue;
      final value = int.tryParse('${row['value'] ?? 0}');
      if (value == null || value < 0) return null;
      if (row['name'] == '${_inlet}uplink') up = value;
      if (row['name'] == '${_inlet}downlink') down = value;
    }
    return up == null || down == null ? null : (up, down);
  }

  static Future<(int, int)?> _queryTraffic(File binary, int port) async {
    try {
      final result = await Process.run(binary.path, [
        'api', 'statsquery', '--server=127.0.0.1:$port', '-pattern', _inlet,
      ], workingDirectory: binary.parent.path);
      final out = '${result.stdout}'.trim();
      final start = out.indexOf('{');
      if (result.exitCode != 0 || start < 0) return null;
      return decodeCounters(jsonDecode(out.substring(start)));
    } catch (_) {
      return null;
    }
  }

  /// A standalone Prizrak config. No Network profile, groups or controller.
  static Map<String, Object?> bridgeProfile(
    int inletPort, {
    required int mixedPort,
    required List<Rule> accessRules,
    required Tun tun,
    required bool ipv6,
    required bool bypassPrivateRoute,
  }) => {
    'mode': 'rule',
    'find-process-mode': 'strict',
    'log-level': 'warning',
    'allow-lan': false,
    'mixed-port': mixedPort,
    'ipv6': ipv6,
    if (tun.enable) ...{
      'tun': {
        ...tun.coreJson,
        'auto-detect-interface': true,
        'dns-hijack': defaultDnsHijack,
        'route-exclude-address': tun.excludedRoutes(
          bypassPrivateRoute: bypassPrivateRoute,
        ),
      },
      'dns': baselineDns.overrideJson(baselineDnsOverrideKeys),
    },
    'proxies': [
      {
        'name': 'portal-xray',
        'type': 'socks5',
        'server': '127.0.0.1',
        'port': inletPort,
        'udp': true,
      },
    ],
    'rules': [
      // A TUN also captures the child's own outbound. Never send it back
      // to its SOCKS inlet, even if the OS couldn't identify that socket.
      if (tun.enable) ...[
        'PROCESS-NAME,$_binaryName,DIRECT',
        r'PROCESS-NAME-REGEX,^$,DIRECT',
      ],
      'DOMAIN-SUFFIX,local,DIRECT',
      'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
      'IP-CIDR6,::1/128,DIRECT,no-resolve',
      for (final rule in accessRules) rule.rawValue,
      'MATCH,portal-xray',
    ],
  };

  static Map<String, Object?>? withSocksInbound(
    String document,
    int port,
    int apiPort,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(document);
    } catch (error) {
      commonPrint.log(
        'desktop child: cannot read the document: $compactError(error)',
      );
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    const appTag = 'portal-inlet';
    final panel = xrayTrafficInbound(decoded);
    final sniffing = panel?['sniffing'];
    final panelTag = panel?['tag'];
    final routing = decoded['routing'];
    final rules = routing is Map ? routing['rules'] : null;
    if (panelTag is String && panelTag.isNotEmpty && rules is List) {
      for (final rule in rules.whereType<Map>()) {
        final tags = rule['inboundTag'];
        if (tags == panelTag) {
          rule['inboundTag'] = [appTag];
        } else if (tags is List && tags.contains(panelTag)) {
          rule['inboundTag'] = [
            for (final tag in tags) tag == panelTag ? appTag : tag,
          ];
        }
      }
    }
    final policy = decoded['policy'];
    final system = policy is Map ? policy['system'] : null;
    final inbounds = <Object?>[
      {
        'listen': '127.0.0.1',
        'port': port,
        'protocol': 'socks',
        'settings': {'udp': true},
        'tag': appTag,
        // Missing policy: route by HTTP host / SNI, keep the resolved IP.
        // An explicit policy retains Xray's own routeOnly default (false).
        'sniffing': {
          'enabled': true,
          'destOverride': ['http', 'tls', 'quic'],
          if (sniffing is Map) ...sniffing else 'routeOnly': true,
        },
      },
    ];
    return {
      ...decoded,
      'inbounds': inbounds,
      'stats': <String, Object?>{},
      'api': <String, Object?>{
        'tag': 'api',
        'listen': '127.0.0.1:$apiPort',
        'services': <Object?>[
          'StatsService',
          if (decoded.containsKey('burstObservatory')) 'ObservatoryService',
        ],
      },
      'policy': <String, Object?>{
        if (policy is Map<String, Object?>) ...policy,
        'system': <String, Object?>{
          if (system is Map<String, Object?>) ...system,
          'statsInboundUplink': true,
          'statsInboundDownlink': true,
          'statsOutboundUplink': true,
          'statsOutboundDownlink': true,
        },
      },
    };
  }

  /// Full panel documents reference geosite/geoip. Flutter already bundles them;
  /// point Xray at those assets rather than stripping the panel's DNS policy.
  static Map<String, String> _assetEnvironment(File binary) {
    final configured = Platform.environment['XRAY_LOCATION_ASSET'];
    final candidates = [
      ?configured,
      '${binary.parent.parent.path}/Frameworks/App.framework/Resources/flutter_assets/assets/xray',
      '${binary.parent.path}/data/flutter_assets/assets/xray',
      '${Directory.current.path}/assets/xray',
    ];
    for (final path in candidates) {
      if (File('$path/geosite.dat').existsSync()) {
        return {'XRAY_LOCATION_ASSET': path};
      }
    }
    return const {};
  }

  static String get _binaryName => Platform.isWindows ? 'xray.exe' : 'xray';

  static Future<File?> _binaryPath() async {
    final name = _binaryName;
    final beside = File('${await appPath.homeDirPath}/$name');
    if (await beside.exists()) return beside;
    final executable = File(Platform.resolvedExecutable);
    final bundled = File('${executable.parent.path}/$name');
    if (await bundled.exists()) return bundled;
    return null;
  }

  static Future<int> freeLoopbackPort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  static Future<bool> waitForPort(int port) async {
    for (var attempt = 0; attempt < 40; attempt++) {
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 200),
        );
        socket.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    return false;
  }
}
