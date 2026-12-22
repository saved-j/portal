import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/core/profile_restore.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_working.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  testWidgets(
    'restore shows identity and connection time, requires a tap, and reports invalid config',
    (tester) async {
      final root = scratchTempDir('subscription_restore_dialog_');
      addTearDown(() => trashDir(root));
      final profile = Profile.normal(
        label: 'subscription',
        url: 'https://example.invalid/sub',
      );
      late String path;
      const candidate = 'proxies: []'; // Valid YAML, unreadable by Xray.
      final digest = sha256.convert(utf8.encode(candidate)).toString();
      await tester.runAsync(() async {
        await useAppPaths(root);
        path = (await profile.file).path;
        await File(path).writeAsString('proxies: []');
        await File('$path.xray.txt').writeAsString(candidate);
        await recordLiveConfigWorking(
          path,
          'simple:xray:legacy',
          'xray',
          expectedSha256: digest,
          connectedAt: DateTime(2026, 11, 11, 12, 30),
        );
        await snapshotProfileRollback(
          profile,
          path,
          nextFiles: (
            main: Uint8List.fromList(utf8.encode('proxies: []')),
            xray: null,
            endpoints: null,
          ),
          configKey: 'simple:xray:legacy',
          configMember: 'xray',
        );
        await File('$path.xray.txt').writeAsString('current config');
        expect(
          await readConfigRestoreTarget(path, 'simple:xray:legacy', 'xray'),
          isNotNull,
        );
      });
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: TestApp(
              locale: const Locale('en'),
              withStatusManager: true,
              child: Scaffold(
                body: SubscriptionFormatsLights(
                  profile: profile,
                  readHealth: (_) async => (
                    mihomo: const FormatHealth(1, null),
                    xray: const FormatHealth(0, FormatProblem.invalid),
                    wireguard: const FormatHealth(0, FormatProblem.missing),
                    amnezia: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      final restore = find.byKey(const Key('format-restore-xray'));
      // Let the real filesystem read finish outside the widget test's fake clock.
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
        if (restore.evaluate().isNotEmpty &&
            tester.widget<IconButton>(restore).onPressed != null) {
          break;
        }
      }
      expect(restore, findsOneWidget);
      expect(tester.widget<IconButton>(restore).onPressed, isNotNull);
      await tester.tap(restore);
      await tester.pumpAndSettle();
      expect(
        find.text('Restore the previous working subscription?'),
        findsOneWidget,
      );
      expect(find.textContaining(digest.substring(0, 12)), findsOneWidget);
      expect(find.textContaining('Connected successfully:'), findsOneWidget);
      expect(find.textContaining('2026'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        expect(await File('$path.xray.txt').readAsString(), 'current config');
        expect(await hasProfileRestoreIntent(path), isFalse);
      });
      await tester.runAsync(() async {
        await tester.tap(restore);
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Restore'));
        for (var i = 0; i < 100; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          await tester.pump(const Duration(milliseconds: 20));
          if (find
              .text('The previous working subscription could not be restored.')
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
      });
      expect(
        find.text('The previous working subscription could not be restored.'),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        expect(await File('$path.xray.txt').readAsString(), 'current config');
        expect(await hasProfileRestoreIntent(path), isFalse);
      });
      expect(container.read(profilesProvider).single, profile);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
