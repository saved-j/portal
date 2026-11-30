import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/subscription_refresh_failures.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

void main() {
  late Directory root;
  var caseNo = 0;

  setUpAll(() async {
    root = scratchTempDir('subscription_refresh_failures_store_test');
  });

  tearDownAll(() => trashDir(root));

  Directory home() {
    final dir = Directory('${root.path}/case_${caseNo++}');
    dir.createSync(recursive: true);
    return dir;
  }

  File live(String dir) =>
      File('$dir/subscription_refresh_failures.json');

  test('a second write replaces the existing live file', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));

    await store.write({1});
    expect(await store.read(), {1});

    await store.write({1, 2});
    expect(await store.read(), {1, 2});
  });

  test('replacing a live file retires it, never deletes it', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));

    await store.write({1});
    await store.write({1, 2});

    // The prior live file was retired, not removed: a retained candidate still
    // holds the old ids (this is what makes a second write Windows-safe, where
    // rename refuses to overwrite an existing destination).
    final retained = Directory(dir)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('.retained.'))
        .toList();
    expect(retained, hasLength(1));
    final decoded = jsonDecode(retained.first.readAsStringSync()) as Map;
    expect(decoded['failed'], [1]);
  });

  test('a crash between retire and promote recovers from retained', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));

    await store.write({7});
    // Simulate the crash window: live was retired (now missing), the staged
    // promote never happened. The retained candidate is the only truth left.
    await live(dir).rename('$dir/subscription_refresh_failures.json.retained.999-000000');

    expect(await store.read(), {7});
  });

  test('a corrupt live file falls back to the retained candidate', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));

    await store.write({5});
    await store.write({5, 6}); // live={5,6}, retained={5}
    await live(dir).writeAsString('{not json');

    expect(await store.read(), {5});
  });

  test('a corrupt newest retained file falls back to an older valid one', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));
    await store.write({5});
    await store.write({5, 6});
    await store.write({5, 6, 7});

    final retained = Directory(dir)
        .listSync()
        .whereType<File>()
        .where((file) => file.path.contains('.retained.'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(retained, hasLength(2));
    await retained.last.writeAsString('{not json');
    await live(dir).writeAsString('{not json');

    expect(await store.read(), {5});
  });

  test('a fresh app directory without a marker starts with no failures', () async {
    final missing = Directory('${root.path}/missing_${caseNo++}');
    expect(missing.existsSync(), isFalse);
    final store = SubscriptionRefreshFailuresStore(Future.value(missing.path));
    expect(await store.read(), isNull);
  });

  test('a failed write throws and leaves the previous marker intact', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));

    await store.write({1});
    store.writeFailure = () async => throw StateError('disk full');

    await expectLater(store.write({1, 2}), throwsA(isA<StateError>()));
    expect(await store.read(), {1});
  });

  test('concurrent writes serialize and never interleave', () async {
    final dir = home().path;
    final store = SubscriptionRefreshFailuresStore(Future.value(dir));

    await Future.wait([
      store.write({1}),
      store.write({2}),
      store.write({1, 2, 3}),
    ]);

    expect(await store.read(), {1, 2, 3});
  });
}
