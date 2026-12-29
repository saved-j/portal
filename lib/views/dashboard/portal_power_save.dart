part of 'portal_stage.dart';

/// Whether the operating system reports its battery-saver mode. The platform
/// channel answers a poll; platforms without a saver (and tests) leave it
/// false. A saver that appears later is picked up by the next poll.
final ValueNotifier<bool> portalPowerSaver = ValueNotifier(false);

/// Visible for tests that exercise the lower frame budget.
@visibleForTesting
void setPortalPowerSaver(bool value) => portalPowerSaver.value = value;

const _powerSaveChannel = MethodChannel('io.portal.xfc/power_save');
bool _powerSaverStarted = false;
Timer? _powerSaverPoll;

Future<void> watchPortalPowerSaver() async {
  if (_powerSaverStarted || kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    return;
  }
  _powerSaverStarted = true;
  final first = await _readPortalPowerSaver();
  if (first == null) {
    // No platform saver channel: not supported here, stop watching quietly.
    _powerSaverStarted = false;
    return;
  }
  portalPowerSaver.value = first;
  _powerSaverPoll ??= Timer.periodic(const Duration(seconds: 15), (_) async {
    final value = await _readPortalPowerSaver();
    if (value != null) portalPowerSaver.value = value;
  });
}

Future<bool?> _readPortalPowerSaver() async {
  try {
    return await _powerSaveChannel.invokeMethod<bool>('isPowerSaveMode');
  } catch (_) {
    return null;
  }
}
