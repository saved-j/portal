part of 'portal_stage.dart';

/// Whether the operating system reports its battery-saver mode. The platform
/// channel is asked once at start and again whenever the app resumes or its
/// window regains focus — no periodic polling. Platforms without a saver
/// channel (and tests) leave it false.
final ValueNotifier<bool> portalPowerSaver = ValueNotifier(false);

/// Visible for tests that exercise the lower frame budget.
@visibleForTesting
void setPortalPowerSaver(bool value) => portalPowerSaver.value = value;

const _powerSaveChannel = MethodChannel('io.portal.xfc/power_save');
bool _powerSaverWatching = false;
bool _powerSaverReading = false;

class _PowerSaverLifecycle extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshPortalPowerSaver());
    }
  }
}

final _powerSaverLifecycle = _PowerSaverLifecycle();

Future<void> refreshPortalPowerSaver() async {
  if (_powerSaverReading) return;
  _powerSaverReading = true;
  try {
    final value = await _readPortalPowerSaver();
    if (value != null) portalPowerSaver.value = value;
  } finally {
    _powerSaverReading = false;
  }
}

Future<void> watchPortalPowerSaver() async {
  if (_powerSaverWatching || kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    return;
  }
  _powerSaverWatching = true;
  final first = await _readPortalPowerSaver();
  if (first == null) {
    // No platform saver channel: not supported here, stop watching quietly.
    _powerSaverWatching = false;
    return;
  }
  portalPowerSaver.value = first;
  WidgetsBinding.instance.addObserver(_powerSaverLifecycle);
}

Future<bool?> _readPortalPowerSaver() async {
  try {
    return await _powerSaveChannel.invokeMethod<bool>('isPowerSaveMode');
  } catch (_) {
    return null;
  }
}
