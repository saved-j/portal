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
import 'xray_stats_channel.dart';

/// Xray owns the Simple transport. Its loopback inlet receives traffic either
/// from the system proxy directly or through the desktop access rules.
class DesktopXrayChild {
  DesktopXrayChild._();

  static Process? _process;
  static int? _port;
  static final _readyPort = ValueNotifier<int?>(null);

  /// Changes only when the inlet is ready, replaced, stopped, or its process exits.
  static ValueListenable<int?> get readyPort => _readyPort;
  static XrayStatsChannel? _stats;
  static String _document = '';
  static int _incarnation = 0;
  static int get incarnation => _incarnation;
  static DateTime? get sampledAt => _stats?.sampledAt;

  /// The loopback port the child listens on, null while it is not running.
  static int? get port => _port;

  /// The port the child's Stats API listens on, null while it is not running.
  static int? get apiPort => _stats?.port;

  static bool get running => _process != null && _port != null;

  /// The document the child was started with, so a restart can be skipped when nothing changed.
  static String get document => _document;

  /// One measurement sweep, run by the core itself.
  ///
  /// The sweep is the phone's: the same Go code that answers `XrayMeasure` inside libxray is
  /// built into `measure-serve` and `measure`, so a desktop row and a phone row are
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
      final watch = Stopwatch()..start();
      final environment = _assetEnvironment(binary);
      final rows = await tryMeasureWorker(
        binary,
        environment: environment,
        config: config,
        tags: tags,
        url: url,
        timeoutMs: timeoutMs,
        deadline: processDeadline,
        generation: generation,
      );
      if (generation != measureProcessGeneration) {
        return (ok: false, message: 'cancelled', rows: '');
      }
      if (rows != null) return (ok: true, message: '', rows: rows);
      final remaining = processDeadline - watch.elapsed;
      if (remaining <= Duration.zero) {
        return (ok: false, message: 'measure process timed out', rows: '');
      }
      final result = await runMeasureProcess(
        binary.path,
        ['measure', '-', url, '$timeoutMs', jsonEncode(tags)],
        input: config,
        workingDirectory: binary.parent.path,
        environment: environment,
        deadline: remaining,
        generation: generation,
      );
      if (generation != measureProcessGeneration) {
        return (ok: false, message: 'cancelled', rows: '');
      }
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
    _document = document;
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
    if (!identical(_process, process)) return false;
    if (!opened) {
      commonPrint.log('desktop child: the inlet did not open on $freePort');
      await stop();
      return false;
    }
    final observer = config['burstObservatory'];
    final ping = observer is Map ? observer['pingConfig'] : null;
    final destination = ping is Map ? ping['destination'] : null;
    _stats = XrayStatsChannel(
      apiPort,
      destination: destination is String ? Uri.tryParse(destination) : null,
    );
    _readyPort.value = freePort;
    unawaited(
      process.exitCode.then((code) {
        if (!identical(_process, process)) return;
        _detach();
        commonPrint.log('desktop child: exited with code $code');
        onExit?.call();
      }),
    );
    commonPrint.log('desktop child: listening on 127.0.0.1:$freePort');
    return true;
  }

  static void _detach() {
    final stats = _stats;
    _stats = null;
    _process = null;
    _port = null;
    _document = '';
    _readyPort.value = null;
    unawaited(stats?.close());
  }

  static Future<void> stop({bool immediate = false}) async {
    final process = _process;
    _detach();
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
    final stats = _stats;
    final rows = await stats?.readObservatory();
    if (rows == null ||
        !identical(stats, _stats) ||
        generation != measureProcessGeneration) {
      return (ok: false, message: '', rows: '');
    }
    return (ok: true, message: '', rows: rows);
  }

  /// Bytes/second, or null if the child has no fresh paired snapshot.
  static Future<Traffic?> readTraffic() async {
    final stats = _stats;
    final traffic = await stats?.readTraffic();
    return identical(stats, _stats) ? traffic : null;
  }

  /// The child's total bytes since it started.
  static Traffic totalTraffic() => _stats?.total ?? const Traffic();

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
