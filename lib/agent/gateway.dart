import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/provider_reader.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;

import 'access.dart';
import 'api.dart';
import 'runtime.dart';

// Android extracts the signed PIE alongside its native libraries. Never
// execute a copy from writable app storage, PATH or the privileged Helper.
Future<String> agentGatewayExecutable() async {
  if (system.isAndroid) {
    final directory = await App().getNativeLibraryDir();
    if (directory == null || !path.isAbsolute(directory)) {
      throw StateError('Missing native library directory');
    }
    return path.join(directory, 'libportal_agent.so');
  }
  return path.join(
    path.dirname(Platform.resolvedExecutable),
    Platform.isWindows ? 'portalctl.exe' : 'portalctl',
  );
}

Future<Process> startAgentGateway() async =>
    Process.start(await agentGatewayExecutable(), const ['gateway']);

final agentGatewayProvider = Provider<AgentGateway>((ref) {
  final gateway = AgentGateway(ref.read);
  ref.listen(appSettingProvider.select((s) => s.agentAccessEnabled), (
    _,
    enabled,
  ) {
    if (enabled) {
      unawaited(gateway.start());
    } else {
      gateway.stop();
    }
  });
  ref.onDispose(gateway.dispose);
  return gateway;
});

enum AgentPhase { off, starting, waiting, pending, approved, stopped }

/// App-owned process and grant state. Closing a route never revokes authority.
class AgentGateway extends ChangeNotifier {
  AgentGateway(this.read);
  final ProviderReader read;
  Future<Process> Function() startProcess = startAgentGateway;
  Process? _process;
  AgentApi? _api;
  bool starting = false, failed = false;
  Json? card, pending;
  bool approved = false, approving = false;
  final scopes = <String>{'observe'};
  BuildContext? _dialogContext;
  BuildContext? _hostContext;
  void Function()? _dismissApproval;
  AppLifecycleListener? _pendingRotation;
  bool _disposed = false;
  int _epoch = 0;

  AgentPhase get phase {
    if (!enabled) return AgentPhase.off;
    if (approved) return AgentPhase.approved;
    if (pending != null) return AgentPhase.pending;
    if (card != null) return AgentPhase.waiting;
    if (starting || running) return AgentPhase.starting;
    return AgentPhase.stopped;
  }

  bool get running => _process != null;
  bool get enabled => read(appSettingProvider).agentAccessEnabled;
  bool get _alive => !_disposed && enabled && _process != null;

  void attachHost(BuildContext context) => _hostContext = context;
  void detachHost(BuildContext context) {
    if (_hostContext == context) _hostContext = null;
  }

  void attach(BuildContext context) => _dialogContext = context;
  void detach(BuildContext context) {
    if (_dialogContext == context) _dialogContext = null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void stop() {
    _epoch++;
    _pendingRotation?.dispose();
    _pendingRotation = null;
    _dismissApproval?.call();
    _dismissApproval = null;
    _api?.dispose();
    _api = null;
    final p = _process;
    _process = null;
    if (p != null) {
      unawaited(p.stdin.close().catchError((_) {}));
      p.kill();
    }
    starting = false;
    card = null;
    pending = null;
    approving = false;
    approved = false;
    scopes
      ..clear()
      ..add('observe');
    _changed();
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }

  // Freeze consent until the helper acknowledges it. A duplicate grant would
  // terminate the helper, and a late tap must never approve a different client.
  void grant(Json request) {
    if (!_alive || pending != request || approving || approved) return;
    approving = true;
    send({'grantId': request['grantId'], 'scopes': scopes.toList()});
    _changed();
  }

  void send(Json data) {
    try {
      _process?.stdin.writeln(jsonEncode(data));
    } catch (_) {
      _failed();
    }
  }

  void _failed() {
    if (!_alive && !starting) return;
    stop();
    failed = true;
    _changed();
  }

  void _bringWindowForward() {
    unawaited(windowPort?.show().catchError((_) {}) ?? Future<void>.value());
  }

  Future<void> _surfacePairing() async {
    // The operator may have minimized the open dialog to use the terminal.
    _bringWindowForward();
    final context = _hostContext;
    if (!_alive ||
        context == null ||
        !context.mounted ||
        _dialogContext?.mounted == true) {
      return;
    }
    unawaited(
      showDialog<void>(context: context, builder: (_) => const AgentAccess()),
    );
  }

  Future<bool> ask(String action, Json body) async {
    if (!_alive) return false;
    _bringWindowForward();
    final context = _hostContext ?? _dialogContext;
    if (!_alive || context == null || !context.mounted) return false;
    // Exactly one prompt at a time, including while a dialog is already open.
    if (_dismissApproval != null) return false;
    final result = showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _dismissApproval = () {
          if (dialogContext.mounted) Navigator.of(dialogContext).pop(false);
        };
        final l = AppLocalizations.of(dialogContext);
        final text = [
          switch (action) {
            'connect' => l.agentStartVpn,
            'disconnect' => l.agentStopVpn,
            'selection' => l.agentRoute,
            'mode' => l.agentMode,
            _ => action,
          },
          if (body['mode'] != null)
            switch (body['mode']) {
              'simple' => l.global,
              'network' => l.rules,
              _ => body['mode'],
            },
          if (body['scopeId'] != null) body['scopeId'],
          if (body['serverId'] != null) body['serverId'],
        ].join(' · ');
        return AlertDialog(
          title: Text(l.agentAccess),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [SelectableText(text), Text(l.agentImpact)],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l.confirm),
            ),
          ],
        );
      },
    );
    final timer = Timer(
      const Duration(seconds: 60),
      () => _dismissApproval?.call(),
    );
    try {
      return await result == true && _alive;
    } finally {
      timer.cancel();
      _dismissApproval = null;
    }
  }

  Future<void> start() async {
    if (_disposed || !enabled || starting || running) return;
    _pendingRotation?.dispose();
    _pendingRotation = null;
    final epoch = _epoch;
    starting = true;
    failed = false;
    _changed();
    Process? current;
    var cleanExit = false;
    try {
      final p = await startProcess();
      current = p;
      if (epoch != _epoch || _disposed || !enabled || !starting) {
        p.kill();
        return;
      }
      _process = p;
      starting = false;
      _changed();
      bool alive() => _alive && _process == p;
      final runtime = PortalAgent(read, alive);
      final api = AgentApi(snapshot: runtime.snapshot, approve: ask);
      _api = api;
      unawaited(p.stderr.drain<void>());
      unawaited(
        p.stdin.done.catchError((_) {
          if (_process == p) _failed();
        }),
      );
      await for (final line
          in utf8.decoder.bind(p.stdout).transform(const LineSplitter())) {
        if (!alive()) break;
        final event = jsonDecode(line) as Json;
        switch (event['event']) {
          case 'card':
            card = event['card'];
            _changed();
          case 'pending':
            card = null;
            pending = event;
            _changed();
            unawaited(_surfacePairing());
          case 'approved':
            approving = false;
            approved = true;
            _changed();
          case 'renewed':
            api.replaceSession();
          case 'revoked':
            // The helper closes stdout immediately after self-revocation.
            break;
          case 'request':
            if (!approved) throw unauthorized;
            unawaited(
              api.handle(event).then((answer) {
                if (alive()) send({'id': event['id'], ...answer});
              }),
            );
          default:
            throw const FormatException('unknown gateway event');
        }
      }
      // A failed bind also closes stdout. Never spin up processes in a
      // retry loop if another app already owns the fixed loopback port.
      cleanExit = await p.exitCode == 0;
    } catch (_) {
      // Gateway errors may contain paths or credentials; never render them.
    }
    if (epoch != _epoch) return;
    if (cleanExit && current != null && _process == current && enabled) {
      // An unpaired PIN timeout rotates to a fresh card. An approved grant
      // stays alive until the setting is turned off or this app exits.
      // Never interrupt a running gateway or revoke a grant on Home. Once an
      // unused card has expired, nobody can see its replacement until resume.
      final waitForResume =
          system.isAndroid &&
          card != null &&
          !approved &&
          pending == null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
      stop();
      if (waitForResume) {
        _pendingRotation = AppLifecycleListener(
          onResume: () => unawaited(start()),
        );
      } else {
        unawaited(start());
      }
    } else {
      _failed();
    }
  }
}

/// Keeps the process subscribed to the setting even when Settings is closed.
class AgentAccessHost extends ConsumerStatefulWidget {
  const AgentAccessHost({required this.child, this.start, super.key});
  final Widget child;
  final Future<Process> Function()? start;

  @override
  ConsumerState<AgentAccessHost> createState() => _AgentAccessHostState();
}

class _AgentAccessHostState extends ConsumerState<AgentAccessHost> {
  AgentGateway? _gateway;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gateway = ref.read(agentGatewayProvider);
      _gateway = gateway;
      if (widget.start != null) gateway.startProcess = widget.start!;
      unawaited(gateway.start());
    });
  }

  @override
  void dispose() {
    if (_gateway != null) {
      _gateway!.detachHost(context);
      _gateway!.stop();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gateway = ref.watch(agentGatewayProvider);
    gateway.attachHost(context);
    return widget.child;
  }
}
