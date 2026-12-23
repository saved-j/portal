import 'package:fl_clash/core/auto_ping_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// 0.7.93 product policy, slider side: Mihomo's period list still reaches an
/// hour and every stop resolves to itself in both platform lists. The
/// platform default matrix (phone 600 s, TV/desktop 120 s) and the legacy
/// migration live in auto_ping_platform_defaults_test.dart.
void main() {
  for (final mobile in [true, false]) {
    test('Mihomo offers stops up to 3600 s with mobile=$mobile', () {
      final stops = autoPingStopsFor(mobile: mobile);
      expect(stops, contains(const Duration(seconds: 600)));
      expect(stops.last, const Duration(seconds: 3600));
      expect(
        resolveAutoPingPeriod(const Duration(seconds: 600), mobile: mobile),
        const Duration(seconds: 600),
      );
      expect(
        resolveAutoPingPeriod(const Duration(hours: 2), mobile: mobile),
        const Duration(seconds: 3600),
      );
    });
  }
}
