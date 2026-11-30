import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The engine's own URLTEST runs without the portal asking, and `core/delay_watch.go` reports
/// every new record it finds in mihomo's history as a `delay` event. Those reports reached the
/// row's number but never its trail: the trail was written only by `testDelayWithEngine`, so the
/// first automatic result showed through the fallback and the first manual test replaced it
/// instead of shifting it left. These tests pin the trail the owner actually sees.
void main() {
  const testUrl = 'https://www.gstatic.com/generate_204';
  late ProviderContainer container;
  late EngineDelayNotifier trail;
  late String activeScope;
  var reportNumber = 0;

  setUp(() {
    container = ProviderContainer();
    reportNumber = 0;
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    trail = container.read(engineDelayProvider.notifier);
    activeScope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(null);
  });

  /// What `CoreManager.onDelay` does with an event: it hands it to the sink the trail reads.
  /// This is the same event the core sends when it finds a new record in mihomo's history.
  void coreReports(
    int? value, {
    String name = 'Эстония',
    String? recordId,
    int? profileId,
    String? historyScope,
  }) {
    container
        .read(portalDelayReportsProvider.notifier)
        .report(
          Delay(
            name: name,
            url: testUrl,
            value: value,
            recordId: recordId ?? 'record-${++reportNumber}',
            profileId: profileId ?? container.read(currentProfileIdProvider),
            historyScope: historyScope ?? activeScope,
          ),
        );
  }

  test('the first automatic result is queued as the first history slot', () {
    coreReports(214);
    expect(trail.historyOf('Эстония'), [214]);
  });

  test('a manual measurement shifts the automatic result left instead of '
      'replacing it', () {
    coreReports(214);
    trail.record('Эстония', 198);
    expect(trail.historyOf('Эстония'), [198, 214]);
  });

  test('the first report before trail creation becomes one real slot', () {
    final early = ProviderContainer();
    addTearDown(early.dispose);
    early
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final scope = early
        .read(portalDelayReportsProvider.notifier)
        .activate(null);
    early
        .read(portalDelayReportsProvider.notifier)
        .report(
          Delay(name: 'node', url: testUrl, value: 214, historyScope: scope),
        );
    expect(early.read(engineDelayProvider.notifier).historyOf('node'), [214]);
  });

  test('same value after a completed manual echo is a new measurement', () {
    trail.record('Эстония', 214, recordId: 'manual-1');
    coreReports(214, recordId: 'manual-1');
    coreReports(214);
    expect(trail.historyOf('Эстония'), [214, 214]);
  });

  test('the core repeating the number the app just wrote is not a second '
      'measurement', () {
    coreReports(214);
    trail.record('Эстония', 198, recordId: 'manual-198');
    // The same record read back by delay_watch once the test has finished.
    coreReports(198, recordId: 'manual-198');
    expect(trail.historyOf('Эстония'), [198, 214]);
  });

  test('a later automatic result is a new slot, not a replacement', () {
    coreReports(214);
    trail.record('Эстония', 198);
    coreReports(180);
    expect(trail.historyOf('Эстония'), [180, 198, 214]);
  });

  test('three slots, newest first, and the oldest falls off', () {
    coreReports(214);
    coreReports(198);
    coreReports(180);
    coreReports(170);
    expect(trail.historyOf('Эстония'), [170, 180, 198]);
  });

  test('a failed automatic check is a cross, not a fast server', () {
    // mihomo answers -1 for a timeout; a list ranking it as milliseconds is the old defect.
    coreReports(-1);
    expect(trail.historyOf('Эстония'), [null]);
  });

  test('an engine report that arrives before the app writes the same number '
      'is not written twice', () {
    // The two reports of one press race: the core's own record can reach the app first.
    coreReports(198, recordId: 'manual-198');
    trail.record('Эстония', 198, recordId: 'manual-198');
    expect(trail.historyOf('Эстония'), [198]);
  });

  test(
    'the engine measuring the same number again is a second measurement',
    () {
      coreReports(214);
      coreReports(214);
      expect(trail.historyOf('Эстония'), [214, 214]);
    },
  );

  test('an engine report never lands in the child core\'s trail', () {
    coreReports(214);
    expect(container.read(tcpDelayProvider), isEmpty);
  });

  test('a profile change forgets the numbers the core had reported', () {
    container.read(currentProfileIdProvider.notifier).value = 1;
    activeScope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(1);
    coreReports(214);
    container.read(currentProfileIdProvider.notifier).value = 2;
    activeScope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(2);
    expect(trail.historyOf('Эстония'), isEmpty);
    // The next core report of the same number is a measurement of the new profile.
    coreReports(214);
    expect(trail.historyOf('Эстония'), [214]);
  });

  test('a delayed report from the previous profile is rejected', () {
    container.read(currentProfileIdProvider.notifier).value = 1;
    trail.resetForProfile();
    final oldScope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(1);
    coreReports(214, profileId: 1, historyScope: oldScope);
    expect(trail.historyOf('Эстония'), [214]);

    container.read(currentProfileIdProvider.notifier).value = 2;
    trail.resetForProfile();
    final newScope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(2);
    coreReports(198, profileId: 1, historyScope: oldScope);
    expect(trail.historyOf('Эстония'), isEmpty);
    coreReports(180, profileId: 2, historyScope: newScope);
    expect(trail.historyOf('Эстония'), [180]);
  });

  test('a delayed report from the previous core apply is rejected', () {
    final reports = container.read(portalDelayReportsProvider.notifier);
    final oldScope = reports.activate(null);
    coreReports(214, historyScope: oldScope);
    final newScope = reports.activate(null);
    // The retained measurement re-seeds; a stale-scope re-emission is dropped.
    expect(trail.historyOf('Эстония'), [214]);
    coreReports(198, historyScope: oldScope);
    expect(trail.historyOf('Эстония'), [214]);
    coreReports(180, historyScope: newScope);
    expect(trail.historyOf('Эстония'), [180, 214]);
  });

  test(
    'mode switches clear the engine trail and ignore simple-mode events',
    () {
      coreReports(214);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      expect(trail.historyOf('Эстония'), isEmpty);
      coreReports(198);
      expect(trail.historyOf('Эстония'), isEmpty);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      activeScope = container
          .read(portalDelayReportsProvider.notifier)
          .activate(null);
      coreReports(180);
      expect(trail.historyOf('Эстония'), [180]);
    },
  );

  test('an event without an applied scope is rejected', () {
    container.read(portalDelayReportsProvider.notifier).clear();
    container
        .read(portalDelayReportsProvider.notifier)
        .report(const Delay(name: 'Эстония', url: testUrl, value: 214));
    expect(trail.historyOf('Эстония'), isEmpty);
  });

  // A fresh container in rules mode with an active scope, so reports can be fed before the
  // engine trail exists and the bootstrap path is what is under test.
  ({ProviderContainer container, String scope}) freshBeforeTrail() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final scope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(null);
    return (container: container, scope: scope);
  }

  void reportOn(
    ProviderContainer container,
    String scope, {
    required int value,
    required String recordId,
    String name = 'node',
  }) {
    container.read(portalDelayReportsProvider.notifier).report(
      Delay(
        name: name,
        url: testUrl,
        value: value,
        recordId: recordId,
        historyScope: scope,
      ),
    );
  }

  test('three automatic readings before the trail exists replay newest first',
      () {
    final early = freshBeforeTrail();
    reportOn(early.container, early.scope, value: 214, recordId: 'r-214');
    reportOn(early.container, early.scope, value: 198, recordId: 'r-198');
    reportOn(early.container, early.scope, value: 180, recordId: 'r-180');
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [180, 198, 214],
    );
  });

  test('four automatic readings before the trail exists keep the newest three',
      () {
    final early = freshBeforeTrail();
    reportOn(early.container, early.scope, value: 214, recordId: 'r-214');
    reportOn(early.container, early.scope, value: 198, recordId: 'r-198');
    reportOn(early.container, early.scope, value: 180, recordId: 'r-180');
    reportOn(early.container, early.scope, value: 170, recordId: 'r-170');
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [170, 180, 198],
    );
  });

  test(
    'the same number with two records before the trail exists is two '
    'measurements',
    () {
      final early = freshBeforeTrail();
      reportOn(early.container, early.scope, value: 214, recordId: 'r-a');
      reportOn(early.container, early.scope, value: 214, recordId: 'r-b');
      expect(
        early.container.read(engineDelayProvider.notifier).historyOf('node'),
        [214, 214],
      );
    },
  );

  test('the same record reported twice before the trail exists is one slot', () {
    final early = freshBeforeTrail();
    reportOn(early.container, early.scope, value: 214, recordId: 'manual-1');
    reportOn(early.container, early.scope, value: 214, recordId: 'manual-1');
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [214],
    );
  });

  test('a new apply keeps reports the trail has already received', () {
    final early = freshBeforeTrail();
    final reports = early.container.read(portalDelayReportsProvider.notifier);
    reportOn(early.container, early.scope, value: 214, recordId: 'r-a');
    final newScope = reports.activate(null);
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [214],
    );
    reportOn(early.container, newScope, value: 180, recordId: 'r-b');
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [180, 214],
    );
  });

  test('a stale-scope report before the trail exists is not replayed', () {
    final early = freshBeforeTrail();
    final reports = early.container.read(portalDelayReportsProvider.notifier);
    reportOn(early.container, early.scope, value: 214, recordId: 'r-a');
    final newScope = reports.activate(null);
    reportOn(early.container, early.scope, value: 198, recordId: 'r-b');
    // r-b is rejected (stale scope); r-a is retained and replayed.
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [214],
    );
    reportOn(early.container, newScope, value: 180, recordId: 'r-c');
    expect(
      early.container.read(engineDelayProvider.notifier).historyOf('node'),
      [180, 214],
    );
  });

  test(
    'a report is in the history when its own notification builds the trail',
    () {
      // The production consumer, EngineDelayNotifier, can be created by this very
      // notification: its build reads the history snapshot and only then registers its
      // listener. If the report is not in the snapshot yet, the new listener misses the
      // notification that created it and the first automatic number is lost.
      final early = freshBeforeTrail();
      final container = early.container;
      var builtFromNotification = 0;
      container.listen(portalDelayReportsProvider, (previous, next) {
        if (next.isEmpty) return;
        builtFromNotification++;
        container.read(engineDelayProvider.notifier);
      });
      reportOn(container, early.scope, value: 214, recordId: 'r-214');
      expect(builtFromNotification, 1);
      expect(
        container.read(engineDelayProvider.notifier).historyOf('node'),
        [214],
      );
    },
  );

  test('a re-apply reset re-seeds the trail from retained history', () {
    activeScope = container
        .read(portalDelayReportsProvider.notifier)
        .activate(null);
    coreReports(214, recordId: 'r-a');
    expect(trail.historyOf('Эстония'), [214]);

    // A new apply advances the epoch and empties the trail, but the engine's
    // watcher does not re-emit records its cursor already consumed. The trail
    // must recover the retained measurement instead of staying empty until a
    // manual bolt produces a fresh record.
    container.read(portalDelayReportsProvider.notifier).activate(null);
    expect(trail.historyOf('Эстония'), [214]);
  });
}
