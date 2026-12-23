/// Auto-ping stops by mode and platform.
///
/// The period is the owner's, within reason. On a desk the short stops are cheap: the machine
/// sits on mains and has nothing better to do with a spare core. On a phone every stop is paid
/// for by the battery, and a sweep of the whole list every fifteen seconds is a wake-up every
/// fifteen seconds — the owner asked for fresh numbers, not for the radio to stay awake. So the
/// phone's list starts at thirty seconds, and no number that arrived from somewhere else can
/// slip below it. Thirty is still a real cost, so it is the one stop the owner has to confirm
/// before it is applied; the longer stops are left to the thumb. Simple/Xray uses a wider
/// range on both platforms because its sweeps cost more than Mihomo's native checks.
library;

/// How often a desk may ask: fifteen seconds at the shortest, an hour at the longest.
///
/// The short stops exist because a desk is plugged in; they are also the ones the battery
/// sentence under the slider warns about. The longer stops (ten minutes is the default,
/// up to an hour) match the Xray list so the network mode can follow the same policy.
const autoPingDesktopStops = <Duration>[
  Duration(seconds: 15),
  Duration(seconds: 30),
  Duration(seconds: 45),
  Duration(seconds: 60),
  Duration(seconds: 90),
  Duration(minutes: 2),
  Duration(minutes: 3),
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 60),
];

/// The phone's list: thirty seconds at the shortest, an hour at the longest.
///
/// It is a list of its own, not the desk's with a filter applied: the phone never shows a stop
/// it would refuse to run, so there is nothing to explain and nothing to override.
const autoPingMobileStops = <Duration>[
  Duration(seconds: 30),
  Duration(seconds: 60),
  Duration(seconds: 90),
  Duration(minutes: 2),
  Duration(minutes: 3),
  Duration(minutes: 4),
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 60),
];

/// Simple/Xray offers the same wider range on phones and desktops.
const autoPingSimpleStops = <Duration>[
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 2),
  Duration(minutes: 3),
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 60),
];

/// The shortest period a phone will run, whatever was stored for it.
const autoPingMobileFloor = Duration(seconds: 30);

/// The stops this mode and platform offer, shortest first.
List<Duration> autoPingStopsFor({required bool mobile, bool simple = false}) =>
    simple
    ? autoPingSimpleStops
    : (mobile ? autoPingMobileStops : autoPingDesktopStops);

/// Whether choosing [value] must be confirmed by the owner first.
///
/// Thirty-second sweeps need confirmation on phones and in Simple/Xray on either platform.
/// Mihomo's desktop checks retain their existing behavior.
bool autoPingNeedsConfirmation(
  Duration value, {
  required bool mobile,
  bool simple = false,
}) => (mobile || simple) && value == const Duration(seconds: 30);

/// [value] moved onto the nearest stop this mode and platform offer.
///
/// A stored number can be one this platform does not offer: a period chosen on the desk and
/// carried to the phone, or a stop an older build offered and this one does not. Both are the
/// same question — which period will actually be run — so both get the same answer here, and
/// every reader of the stored number asks it: the state that starts the timer, the dialog that
/// draws the thumb, and the settings written back.
///
/// The phone's floor is not a clamp on a range but the first stop of its list, which is why a
/// fifteen-second period becomes thirty seconds rather than "forty-five, rounded up".
///
/// A tie takes the longer period: the two are equally far from the stored number, and the
/// longer one is the cheaper one.
Duration resolveAutoPingPeriod(
  Duration value, {
  required bool mobile,
  bool simple = false,
}) {
  final stops = autoPingStopsFor(mobile: mobile, simple: simple);
  if (value <= stops.first) return stops.first;
  if (value >= stops.last) return stops.last;
  var best = stops.first;
  for (final stop in stops) {
    final distance = (stop - value).abs();
    final bestDistance = (best - value).abs();
    if (distance < bestDistance || (distance == bestDistance && stop > best)) {
      best = stop;
    }
  }
  return best;
}
