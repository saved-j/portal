part of 'portal_stage.dart';

const _saverKey = 'portal.space.saver.v1';
final _saver = ValueNotifier(false);
ValueListenable<bool> get portalSpaceSaver => _saver;

Future<void> setPortalSpaceSaver(bool value) async {
  await loadPortalParallax();
  _saver.value = value;
  try {
    await (await SharedPreferences.getInstance()).setBool(_saverKey, value);
  } catch (_) {
    debugPrint('Space: could not persist energy preference');
  }
}

// Hidden opt-in (revealed by five quick taps on the Theme row): lift the Space
// frame cap to the display refresh rate, up to 120 fps inclusive.
const _unlockKey = 'portal.space.unlock120.v1';
const _unlockRevealedKey = 'portal.space.unlock120.revealed.v1';
final _unlock120 = ValueNotifier(false);
final _unlockRevealed = ValueNotifier(false);
ValueListenable<bool> get portalSpaceUnlock120 => _unlock120;
ValueListenable<bool> get portalSpaceUnlock120Revealed => _unlockRevealed;

Future<void> revealPortalSpaceUnlock120() async {
  await loadPortalParallax();
  _unlockRevealed.value = true;
  try {
    await (await SharedPreferences.getInstance()).setBool(_unlockRevealedKey, true);
  } catch (_) {
    debugPrint('Space: could not persist unlock reveal');
  }
}

DateTime? _unlockTapLast;
DateTime? _unlockStreakStart;
int _unlockTaps = 0;

/// Five quick taps on the Theme row (the first opens the Theme page; the
/// rest land on it) reveal the 120 fps option. A streak forgives a pause of
/// up to two seconds between taps (the page transition) and must finish
/// within six seconds.
void noteThemeUnlockTap() {
  final now = DateTime.now();
  final last = _unlockTapLast;
  final start = _unlockStreakStart;
  _unlockTapLast = now;
  if (last == null ||
      start == null ||
      now.difference(last) > const Duration(milliseconds: 2000) ||
      now.difference(start) > const Duration(seconds: 6)) {
    _unlockStreakStart = now;
    _unlockTaps = 1;
  } else {
    _unlockTaps += 1;
  }
  if (_unlockTaps >= 5) {
    _unlockTaps = 0;
    _unlockTapLast = null;
    _unlockStreakStart = null;
    unawaited(revealPortalSpaceUnlock120());
  }
}

Future<void> setPortalSpaceUnlock120(bool value) async {
  await loadPortalParallax();
  _unlock120.value = value;
  try {
    await (await SharedPreferences.getInstance()).setBool(_unlockKey, value);
  } catch (_) {
    debugPrint('Space: could not persist 120 fps preference');
  }
}

const _pref = 'portal.space.interactive.v1';
final _enabled = ValueNotifier(false);
ValueListenable<bool> get portalParallax => _enabled;
Future<void>? _loaded;
Future<void> loadPortalParallax() => _loaded ??= _readInputSetting();
Future<void> _readInputSetting() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    _enabled.value = prefs.getBool(_pref) ?? true;
    _saver.value = prefs.getBool(_saverKey) ?? false;
    _unlock120.value = prefs.getBool(_unlockKey) ?? false;
    _unlockRevealed.value = prefs.getBool(_unlockRevealedKey) ?? false;
  } catch (_) {
    _enabled.value = true;
  }
}

Future<void> setPortalParallax(bool value) async {
  await loadPortalParallax();
  _enabled.value = value;
  try {
    await (await SharedPreferences.getInstance()).setBool(_pref, value);
  } catch (_) {
    debugPrint('Space: could not persist parallax preference');
  }
}

class _PortalInput {
  static const _events = EventChannel('io.portal.xfc/space_tilt');
  static final _stream = _events.receiveBroadcastStream();
  StreamSubscription<dynamic>? _sub;
  bool _listening = false;
  Offset _target = Offset.zero, _current = Offset.zero;
  void sync(bool enable) {
    if (enable == _listening) return;
    _listening = enable;
    if (!enable) {
      _target = Offset.zero;
      unawaited(_sub?.cancel());
      _sub = null;
      return;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _sub = _stream.listen(
        (dynamic data) {
          if (data is List &&
              data.length == 2 &&
              data[0] is num &&
              data[1] is num) {
            aim((data[0] as num).toDouble(), (data[1] as num).toDouble());
          }
        },
        onError: (Object error) {
          _target = Offset.zero;
        },
      );
    }
  }

  void aim(double x, double y) {
    if (!_listening || !x.isFinite || !y.isFinite) return;
    _target = Offset(x.clamp(-1.0, 1.0), y.clamp(-1.0, 1.0));
  }

  Offset advance(double dt) {
    _current = Offset.lerp(
      _current,
      _target,
      1 - math.exp(-dt.clamp(0.0, .1) / .18),
    )!;
    if ((_current - _target).distanceSquared < .00001) _current = _target;
    return _current;
  }

  void reset() {
    _current = _target = Offset.zero;
  }
}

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
