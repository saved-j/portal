import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/subscription_lights.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

Profile _subscription(int id) => Profile.normal(
  label: 'Subscription $id',
  url: 'https://example.invalid/subscription/$id',
).copyWith(id: id, lastUpdateDate: DateTime.utc(2026, 1, 1));

Future<ProviderContainer> _pumpCard(
  WidgetTester tester, {
  required Profile profile,
  required SubscriptionHealthReader readHealth,
  double width = 411,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        child: Scaffold(
          body: ProfileItem(
            profile: profile,
            groupValue: null,
            onChanged: (_) {},
            readHealth: readHealth,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('a WireGuard-only subscription is a Simple mode choice', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      profile: _subscription(10),
      readHealth: (_) async => (
        mihomo: const FormatHealth(0, FormatProblem.missing),
        xray: const FormatHealth(0, FormatProblem.missing),
        wireguard: const FormatHealth(3, null),
        amnezia: false,
      ),
    );

    expect(find.text('Simple mode'), findsOneWidget);
    expect(find.text('WireGuard'), findsOneWidget);
    expect(find.byKey(const Key('format-option-wireguard')), findsOneWidget);
    // The Network slot must not be offered from a WireGuard document.
    expect(find.text('Mihomo'), findsNothing);
    expect(find.byKey(const Key('format-option-mihomo')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an AmneziaWG subscription names its actual format', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      profile: _subscription(11),
      readHealth: (_) async => (
        mihomo: const FormatHealth(0, FormatProblem.missing),
        xray: const FormatHealth(0, FormatProblem.missing),
        wireguard: const FormatHealth(3, null),
        amnezia: true,
      ),
    );

    expect(find.text('AmneziaWG'), findsOneWidget);
    expect(find.text('WireGuard'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a format whose start failed stays visible but disabled', (
    tester,
  ) async {
    final profile = _subscription(12);
    formatLaunchLedger.note(
      profile.id,
      profile.lastUpdateDate,
      FormatKind.mihomo,
      LaunchVerdict.failed,
    );
    await _pumpCard(
      tester,
      profile: profile,
      readHealth: (_) async => (
        mihomo: const FormatHealth(4, null),
        xray: const FormatHealth(3, null),
        wireguard: const FormatHealth(0, FormatProblem.missing),
        amnezia: false,
      ),
    );

    // The failed format still appears (it is structurally present), but its
    // checkbox refuses a fresh assignment instead of reading as a healthy slot.
    expect(find.byKey(const Key('format-option-mihomo')), findsOneWidget);
    final checkbox = tester.widget<Checkbox>(
      find.descendant(
        of: find.byKey(const Key('format-select-mihomo')),
        matching: find.byType(Checkbox),
      ),
    );
    expect(checkbox.value, isFalse);
    expect(checkbox.onChanged, isNull);

    // The Xray side is untouched by the Mihomo failure.
    final xray = tester.widget<Checkbox>(
      find.descendant(
        of: find.byKey(const Key('format-select-xray')),
        matching: find.byType(Checkbox),
      ),
    );
    expect(xray.onChanged, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the details dialog reports the failed start truthfully', (
    tester,
  ) async {
    final profile = _subscription(13);
    formatLaunchLedger.note(
      profile.id,
      profile.lastUpdateDate,
      FormatKind.mihomo,
      LaunchVerdict.failed,
    );
    await _pumpCard(
      tester,
      profile: profile,
      readHealth: (_) async => (
        mihomo: const FormatHealth(4, null),
        xray: const FormatHealth(0, FormatProblem.missing),
        wireguard: const FormatHealth(0, FormatProblem.missing),
        amnezia: false,
      ),
    );

    await tester.tap(find.byKey(const Key('format-info-mihomo')));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Mihomo'), findsWidgets);
    expect(find.text('Servers in the saved file: 4'), findsOneWidget);
    expect(
      find.text('The core could not start with this version. Check the log.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
