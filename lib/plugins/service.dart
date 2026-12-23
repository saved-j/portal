import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/core/spill.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Explicit numeric identity for one shared-state snapshot. The native side
/// decides freshness by these numbers, never by matching server-name text, so a
/// delayed snapshot cannot overwrite a newer native route/ping and a genuinely
/// new selection or profile is accepted even when the server name is identical.
class SharedStateSyncIdentity {
  const SharedStateSyncIdentity({
    required this.profileId,
    required this.routeRevision,
    required this.stateRevision,
  });

  final int? profileId;
  final int routeRevision;
  final int stateRevision;
}

class SharedStateSyncTracker {
  static int _routeRevision = 0;
  static int _stateRevision = 0;
  static String? _lastRouteKey;
  static String? _lastStateKey;
  static final Map<SharedState, SharedStateSyncIdentity> _identities = {};

  static SharedStateSyncIdentity record(SharedState state, {int? profileId}) {
    final routeKey = json.encode({
      'profileId': profileId,
      'profile': state.currentProfileName,
      'server': state.currentServer,
      'pingServers': state.pingServers,
      'pingGroup': state.pingGroup,
      'nextAction': state.nextAction,
      'selectedMap': state.setupParams?.selectedMap ?? const <String, String>{},
    });
    if (_routeRevision == 0) {
      _routeRevision = DateTime.now().microsecondsSinceEpoch;
    }
    if (_lastRouteKey != null && routeKey != _lastRouteKey) {
      _routeRevision++;
    }
    _lastRouteKey = routeKey;
    final stateKey = json.encode(state.toJson());
    if (_stateRevision == 0) {
      _stateRevision = DateTime.now().microsecondsSinceEpoch;
    }
    if (_lastStateKey != null && stateKey != _lastStateKey) {
      _stateRevision++;
    }
    _lastStateKey = stateKey;
    final identity = SharedStateSyncIdentity(
      profileId: profileId,
      routeRevision: _routeRevision,
      stateRevision: _stateRevision,
    );
    _identities[state] = identity;
    while (_identities.length > 64) {
      _identities.remove(_identities.keys.first);
    }
    return identity;
  }

  static Map<String, Object?> encode(SharedState state, {int? profileId}) {
    final identity = _identities[state] ?? record(state, profileId: profileId);
    return {
      ...state.toJson(),
      'profileId': identity.profileId,
      'routeRevision': identity.routeRevision,
      'stateRevision': identity.stateRevision,
    };
  }
}

final _utf8JsonDecoder = utf8.decoder.fuse(json.decoder);

Object? _decodeUtf8Json(Uint8List data) => _utf8JsonDecoder.convert(data);

Map<String, Object?> _decodeResponseOf((Uint8List, CoreMethod) request) {
  final (data, method) = request;
  final decoded = _decodeUtf8Json(data);
  return withResultModel(method, Map<String, Object?>.from(decoded as Map));
}

Future<Map<String, Object?>> _decodeResponse(
  Uint8List data,
  CoreMethod method,
) async {
  if (data.length < 51200) {
    return _decodeResponseOf((data, method));
  }
  return compute(_decodeResponseOf, (data, method));
}

abstract mixin class ServiceListener {
  void onServiceEvent(CoreEvent event) {}

  void onServiceStopped() {}

  /// A stop from Quick Settings or automation while no service runs.
  void onServiceStopRequested() {}

  /// The shade's ping button: run the same sweep the working screen's bolt runs.
  void onPingRequested() {}

  /// A native shade ping started for [owner] (`Xray` or `Mihomo`).
  void onPingStarted(String owner) {}

  /// A native shade ping completed for [owner]; resets that core's auto-ping
  /// countdown from completion, even though the measurement ran natively.
  void onPingCompleted(String owner) {}

  /// The shade's "next server" cycled the child onto a new node; the app must record the pick.
  void onNextServerDone(String selectedName) {}
}

class Service {
  static Service? _instance;
  late MethodChannel methodChannel;
  static const _coreChannel = MethodChannel('$packageName/core');

  final ObserverList<ServiceListener> _listeners =
      ObserverList<ServiceListener>();

  int _commandRevision = 0;
  bool _startRequested = false;
  bool _vpnDemandedBySystem = false;

  /// Always-on runs a VPN even while the saved setting runs a proxy only.
  bool get vpnDemandedBySystem => _vpnDemandedBySystem;

  factory Service() {
    _instance ??= Service._internal();
    return _instance!;
  }

  Service._internal() {
    methodChannel = const MethodChannel('$packageName/service');
    methodChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'event':
          final methodCall = CoreMethodCall.fromJson(
            Map<String, Object?>.from(
              _decodeUtf8Json(call.arguments as Uint8List) as Map,
            ),
          );
          for (final event in coreEventsFromData(methodCall.arguments)) {
            _dispatch(
              'Core event ${event.type.name}',
              (listener) => listener.onServiceEvent(event),
            );
          }
          break;
        case 'stopped':
          // A report stamped before the newest command no longer describes it.
          if (call.arguments != _commandRevision || !_startRequested) {
            break;
          }
          _startRequested = false;
          _dispatch('stop report', (listener) => listener.onServiceStopped());
          break;
        case 'stopRequested':
          if (call.arguments != _commandRevision) {
            break;
          }
          _dispatch(
            'stop request',
            (listener) => listener.onServiceStopRequested(),
          );
          break;
        case 'vpnDemanded':
          _vpnDemandedBySystem = call.arguments == true;
          break;
        case 'pingRequested':
          _dispatch('ping request', (listener) => listener.onPingRequested());
          break;
        case 'pingStarted':
          _dispatch(
            'ping started',
            (listener) =>
                listener.onPingStarted(call.arguments as String? ?? ''),
          );
          break;
        case 'pingCompleted':
          _dispatch(
            'ping completed',
            (listener) =>
                listener.onPingCompleted(call.arguments as String? ?? ''),
          );
          break;
        case 'nextServerDone':
          _dispatch(
            'next server done',
            (listener) => listener.onNextServerDone(call.arguments as String? ?? ''),
          );
          break;
        default:
          throw MissingPluginException();
      }
    });
  }

  Future<CoreMethodResponse?> invokeMethod(CoreMethodCall call) async {
    final data = await _coreChannel.invokeMethod<Uint8List>(
      'invokeMethod',
      json.encode(call),
    );
    if (data == null) {
      return null;
    }
    return resolveSpilledResponse(
      CoreMethodResponse.fromJson(await _decodeResponse(data, call.method)),
      method: call.method,
    );
  }

  void _dispatch(String label, void Function(ServiceListener) deliver) {
    for (final listener in List.of(_listeners)) {
      try {
        deliver(listener);
      } catch (error) {
        commonPrint.log(
          'Unable to dispatch Android $label: $error',
          logLevel: LogLevel.error,
        );
      }
    }
  }

  Future<bool> start() async {
    _startRequested = true;
    return await methodChannel.invokeMethod<bool>(
          'start',
          ++_commandRevision,
        ) ??
        false;
  }

  Future<bool> stop() async {
    _startRequested = false;
    return await methodChannel.invokeMethod<bool>('stop', ++_commandRevision) ??
        false;
  }

  Future<bool> restart() async {
    _startRequested = true;
    return await methodChannel.invokeMethod<bool>(
          'restart',
          ++_commandRevision,
        ) ??
        false;
  }

  Future<String> init() async {
    return await methodChannel.invokeMethod<String>('init') ?? '';
  }

  Future<String> syncState(SharedState state) async {
    return await methodChannel.invokeMethod<String>(
          'syncState',
          json.encode(SharedStateSyncTracker.encode(state)),
        ) ??
        '';
  }

  Future<bool> shutdown() async {
    return await methodChannel.invokeMethod<bool>('shutdown') ?? true;
  }

  Future<DateTime?> getRunTime() async {
    final ms = await methodChannel.invokeMethod<int>('getRunTime') ?? 0;
    if (ms == 0) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  bool get hasListeners {
    return _listeners.isNotEmpty;
  }

  void addListener(ServiceListener listener) {
    _listeners.add(listener);
  }

  void removeListener(ServiceListener listener) {
    _listeners.remove(listener);
  }
}

Service? get service => system.isAndroid ? Service() : null;
