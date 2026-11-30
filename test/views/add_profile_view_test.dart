import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _RecordingProfilesAction extends ProfilesAction {
  final singles = <String>[];
  final ageSecretKeys = <String>[];
  final deviceHeaderChoices = <bool>[];

  @override
  Future<Profile?> addProfileFromLink(
    String link, {
    String? label,
    String ageSecretKey = '',
    bool sendDeviceHeaders = true,
  }) async {
    singles.add(link);
    ageSecretKeys.add(ageSecretKey);
    deviceHeaderChoices.add(sendDeviceHeaders);
    return null;
  }
}

ProviderContainer _containerFor(
  WidgetTester tester, {
  ProfilesAction? profilesAction,
}) {
  const size = Size(1400, 1000);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles(const [])),
      if (profilesAction != null)
        profilesActionProvider.overrideWith(() => profilesAction),
    ],
  );
  addTearDown(container.dispose);
  globalState.container = container;
  container.read(viewSizeProvider.notifier).update((_) => size);
  return container;
}

Future<void> _openMenu(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        child: Scaffold(
          body: Center(
            child: AddProfileMenu(
              builder: (open) =>
                  FilledButton(onPressed: open, child: const Text('add')),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('add'));
  await tester.pumpAndSettle();
}

Future<void> _submitLink(WidgetTester tester, String link) async {
  await tester.enterText(find.byType(TextField), link);
  await tester.pump();
  await tester.tap(find.text(currentAppLocalizations.add));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('offers the paste, file, QR, and custom entries', (tester) async {
    final container = _containerFor(tester);
    await _openMenu(tester, container);

    final l10n = currentAppLocalizations;
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip(l10n.paste), findsOne);
    expect(find.byTooltip(l10n.file), findsOne);
    expect(find.byTooltip(l10n.qrcode), findsOne);
    expect(find.text(l10n.add), findsOne);
    expect(find.text(l10n.customProfile), findsOne);
    expect(tester.takeException(), null);
  });

  testWidgets('the link field takes a proxy share link', (tester) async {
    final action = _RecordingProfilesAction();
    final container = _containerFor(tester, profilesAction: action);
    await _openMenu(tester, container);

    await _submitLink(tester, 'trojan://pass@example.com:443#HK');

    expect(action.singles, ['trojan://pass@example.com:443#HK']);
    expect(tester.takeException(), null);
  });

  testWidgets('the link field adds a subscription URL with default headers', (
    tester,
  ) async {
    final action = _RecordingProfilesAction();
    final container = _containerFor(tester, profilesAction: action);
    await _openMenu(tester, container);

    await _submitLink(tester, 'https://example.com/sub');

    expect(action.singles, ['https://example.com/sub']);
    expect(action.ageSecretKeys, ['']);
    expect(action.deviceHeaderChoices, [true]);
    expect(tester.takeException(), null);
  });

  testWidgets('the link field rejects what is neither kind of link', (
    tester,
  ) async {
    final action = _RecordingProfilesAction();
    final container = _containerFor(tester, profilesAction: action);
    await _openMenu(tester, container);

    await _submitLink(tester, 'wireguard://key@example.com:51820');

    expect(find.text(currentAppLocalizations.invalidLinkTip), findsOne);
    expect(action.singles, isEmpty);
    expect(tester.takeException(), null);
  });
}
