import 'dart:convert';

import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SetupBase auto-ping interval on the live setupConfig path', () {
    test('serializes a selected interval onto the nested base', () {
      const base = SetupBase(
        path: '/profiles/1.yaml',
        overlay: 'mode: rule',
        autoPingInterval: 30,
      );
      expect(base.toJson(), {
        'path': '/profiles/1.yaml',
        'overlay': 'mode: rule',
        'auto-ping-interval': 30,
      });
    });

    test('omits the key when no interval is selected', () {
      const base = SetupBase(path: '/profiles/1.yaml', overlay: 'mode: rule');
      expect(base.toJson(), {
        'path': '/profiles/1.yaml',
        'overlay': 'mode: rule',
      });
    });

    test('round-trips a present interval from core JSON', () {
      final base = SetupBase.fromJson({
        'path': '/p.yaml',
        'overlay': '{}',
        'auto-ping-interval': 45,
      });
      expect(base.autoPingInterval, 45);
    });

    test('setupConfig payload carries the interval nested under base', () {
      final params = SetupParams(
        selectedMap: const {},
        testUrl: 'test',
        base: const SetupBase(
          path: '/profiles/1.yaml',
          overlay: 'mode: rule',
          autoPingInterval: 30,
        ),
      );
      final decoded = jsonDecode(jsonEncode(params.toJson()));
      expect((decoded['base'] as Map)['auto-ping-interval'], 30);
    });
  });

  group('SetupBase generated API', () {
    const base = SetupBase(
      path: '/profiles/1.yaml',
      overlay: 'mode: rule',
      autoPingInterval: 30,
    );

    test('copyWith() keeps the interval unchanged', () {
      expect(base.copyWith().autoPingInterval, 30);
      expect(base.copyWith().path, '/profiles/1.yaml');
    });

    test('copyWith(autoPingInterval:) sets a new value', () {
      expect(base.copyWith(autoPingInterval: 45).autoPingInterval, 45);
    });

    test('copyWith(autoPingInterval: null) clears the interval explicitly', () {
      expect(base.copyWith(autoPingInterval: null).autoPingInterval, isNull);
    });

    test('equality includes the interval', () {
      const same = SetupBase(
        path: '/profiles/1.yaml',
        overlay: 'mode: rule',
        autoPingInterval: 30,
      );
      const cleared = SetupBase(path: '/profiles/1.yaml', overlay: 'mode: rule');
      expect(base, same);
      expect(base == cleared, isFalse);
      expect(base.hashCode, same.hashCode);
    });

    test('when deconstructs path, overlay and the interval', () {
      final seen = base.when(
        (path, overlay, autoPingInterval) =>
            '$path|$overlay|$autoPingInterval',
      );
      expect(seen, '/profiles/1.yaml|mode: rule|30');
    });

    test('maybeWhen delivers the payload and falls back on orElse', () {
      expect(
        base.maybeWhen(
          (path, overlay, autoPingInterval) => autoPingInterval,
          orElse: () => -1,
        ),
        30,
      );
    });

    test('whenOrNull deconstructs the payload and nulls on fallback', () {
      expect(
        base.whenOrNull((path, overlay, autoPingInterval) => autoPingInterval),
        30,
      );
    });
  });
}
