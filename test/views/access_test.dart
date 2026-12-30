import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/access_rules.dart';
import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

Package _package(
  String name, {
  String? label,
  bool system = false,
  bool internet = true,
  int lastUpdateTime = 0,
}) {
  return Package(
    packageName: name,
    label: label ?? name.split('.').last,
    system: system,
    internet: internet,
    lastUpdateTime: lastUpdateTime,
  );
}

final _packages = [
  _package('com.example.browser', label: 'Browser'),
  _package('com.example.chat', label: 'Chat'),
  _package('com.android.settings', label: 'Settings', system: true),
  _package('com.example.offline', label: 'Offline', internet: false),
];

class _TestSystemAction extends SystemAction {
  bool installedAppsPermissionGranted = true;
  bool grantOnRequest = true;
  int requestCount = 0;
  int loadCount = 0;
  List<Package> grantedPackages = const [];

  @override
  Future<List<Package>> getPackages() async {
    loadCount++;
    if (installedAppsPermissionGranted && grantedPackages.isNotEmpty) {
      ref.read(packagesProvider.notifier).value = grantedPackages;
    }
    return ref.read(packagesProvider);
  }

  @override
  Future<bool> isInstalledAppsPermissionGranted() async =>
      installedAppsPermissionGranted;

  @override
  Future<bool> requestInstalledAppsPermission() async {
    requestCount++;
    installedAppsPermissionGranted = grantOnRequest;
    return grantOnRequest;
  }
}

Future<void> openBarMenu(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byGlyph(AppGlyphs.more),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late _TestSystemAction systemAction;

  setUp(() {
    systemAction = _TestSystemAction();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        systemActionProvider.overrideWith(() => systemAction),
      ],
    );
    globalState.container = container;
    container.read(packagesProvider.notifier).value = _packages;
  });

  tearDown(() => container.dispose());

  void seedAccessControl(AccessControlProps props) {
    container.read(vpnSettingProvider.notifier).value = const VpnProps()
        .copyWith(accessControlProps: props);
  }

  Future<void> pumpAccessView(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(1400, 1400));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: AccessView()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 301));
  }

  Future<void> importList(WidgetTester tester, String text) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': text};
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await openBarMenu(tester);
    await tester.tap(find.text(AppLocalizations.current.clipboardImport));
    await tester.pumpAndSettle();
  }

  Future<void> teardownView(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('Simple explains the scope of proxy-only filtering', (
    tester,
  ) async {
    seedAccessControl(const AccessControlProps(enable: true));
    container.read(patchClashConfigProvider.notifier).value =
        const PatchClashConfig(mode: Mode.global, tun: Tun(enable: false));
    await pumpAccessView(tester);
    final strings = AppLocalizations.current;
    expect(find.text(strings.accessControlNetworkOnly), findsNothing);
    expect(find.text(strings.accessControlProxyOnly), findsOneWidget);
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith.tun(enable: true));
    await tester.pump();
    expect(find.text(strings.accessControlProxyOnly), findsNothing);
    await teardownView(tester);
  }, skip: !(system.isMacOS || system.isWindows));

  group('visible package list', () {
    testWidgets('hides system and offline apps by default', (tester) async {
      seedAccessControl(const AccessControlProps(enable: true));

      await pumpAccessView(tester);

      expect(find.text('Browser'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('Offline'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('shows system apps once the filter is disabled', (
      tester,
    ) async {
      seedAccessControl(
        const AccessControlProps(enable: true, isFilterSystemApp: false),
      );

      await pumpAccessView(tester);

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Offline'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('shows offline apps once the internet filter is disabled', (
      tester,
    ) async {
      seedAccessControl(
        const AccessControlProps(enable: true, isFilterNonInternetApp: false),
      );

      await pumpAccessView(tester);

      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('the settings sheet shows system apps from a toggle', (
      tester,
    ) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);
      final l10n = AppLocalizations.current;

      await openBarMenu(tester);
      await tester.tap(
        find
            .descendant(
              of: find.byType(CommonPopupMenu),
              matching: find.text(l10n.settings),
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.systemApp));
      await tester.pumpAndSettle();

      final state = container.read(accessControlStateProvider);
      expect(state.isFilterSystemApp, isFalse);
      expect(state.isFilterNonInternetApp, isTrue);

      await teardownView(tester);
    });

    testWidgets('sorts by name when the name sort is selected', (tester) async {
      seedAccessControl(
        const AccessControlProps(enable: true, sort: AccessSortType.name),
      );

      await pumpAccessView(tester);

      final labels = tester
          .widgetList<PackageListItem>(find.byType(PackageListItem))
          .map((item) => item.package.label)
          .toList();
      expect(labels, ['Browser', 'Chat']);

      await teardownView(tester);
    });
  });

  group('search', () {
    testWidgets('filters by label and by package name', (tester) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      container.read(queryProvider(QueryTag.access).notifier).value = 'chat';
      await tester.pump();
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Browser'), findsNothing);

      container.read(queryProvider(QueryTag.access).notifier).value =
          'com.example.browser';
      await tester.pump();
      expect(find.text('Browser'), findsOneWidget);
      expect(find.text('Chat'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('ignores case and needs every term to match', (tester) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      container.read(queryProvider(QueryTag.access).notifier).value = 'CHAT';
      await tester.pump();
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Browser'), findsNothing);

      container.read(queryProvider(QueryTag.access).notifier).value =
          'EXAMPLE browser';
      await tester.pump();
      expect(find.text('Browser'), findsOneWidget);
      expect(find.text('Chat'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('the app bar search field filters the list', (tester) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await tester.tap(find.byGlyph(AppGlyphs.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'nothing matches');
      await tester.pumpAndSettle();

      expect(find.text('Browser'), findsNothing);
      expect(
        find.text(AppLocalizations.current.noSearchResults),
        findsOneWidget,
      );

      await teardownView(tester);
    });
  });

  group('selection', () {
    testWidgets('tapping a package adds and removes it from the list', (
      tester,
    ) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await tester.tap(find.text('Browser'));
      await tester.pump();
      expect(container.read(accessControlStateProvider).currentList, [
        'com.example.browser',
      ]);

      await tester.tap(find.text('Browser'));
      await tester.pump();
      expect(container.read(accessControlStateProvider).currentList, isEmpty);

      await teardownView(tester);
    });

    testWidgets('the bar at the foot says access control is off and turns '
        'it on', (tester) async {
      seedAccessControl(const AccessControlProps());
      await pumpAccessView(tester);
      final l10n = AppLocalizations.current;

      expect(find.text(l10n.accessControlDisabledDesc), findsOneWidget);
      await tester.tap(find.widgetWithText(TonalButton, l10n.turnOn));
      await tester.pump();

      expect(container.read(accessControlStateProvider).enable, isTrue);
      expect(find.text(l10n.accessControlDisabledDesc), findsNothing);
      // The deny/allow selector replaces the removed hint row (owner: counters
      // moved into the buttons).
      expect(find.text('${l10n.accessControlDeny} 0'), findsOneWidget);
      expect(find.text('${l10n.accessControlAllow} 0'), findsOneWidget);

      await teardownView(tester);
    });

    testWidgets('the bar at the foot follows the mode and counts the '
        'selected apps', (tester) async {
      seedAccessControl(
        const AccessControlProps(
          enable: true,
          rejectList: ['com.example.browser'],
        ),
      );
      await pumpAccessView(tester);
      final l10n = AppLocalizations.current;

      // The deny/allow selector carries the counts (owner: counters moved
      // into the buttons, hint row removed).
      expect(find.text('${l10n.accessControlDeny} 1'), findsOneWidget);
      expect(find.text('${l10n.accessControlAllow} 0'), findsOneWidget);

      await tester.tap(find.text('Chat'));
      await tester.pump();
      expect(find.text('${l10n.accessControlDeny} 2'), findsOneWidget);

      container
          .read(accessControlStateProvider.notifier)
          .update(
            (state) => state.copyWith(mode: AccessControlMode.acceptSelected),
          );
      await tester.pump();
      expect(find.text('${l10n.accessControlAllow} 0'), findsOneWidget);
      expect(find.text('${l10n.accessControlDeny} 2'), findsOneWidget);

      await teardownView(tester);
    });

    testWidgets('the bar button selects then clears every visible app', (
      tester,
    ) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(
        [...container.read(accessControlStateProvider).currentList]..sort(),
        ['com.example.browser', 'com.example.chat'],
      );

      await openBarMenu(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('Deselect all'),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(accessControlStateProvider).currentList, isEmpty);

      await teardownView(tester);
    });

    testWidgets('the bar menu turns access control off and on', (tester) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      Future<void> tapMenuPath(List<String> labels) async {
        await openBarMenu(tester);
        for (final label in labels) {
          await tester.tap(
            find
                .descendant(
                  of: find.byType(CommonPopupMenu),
                  matching: find.text(label),
                )
                .last,
          );
          await tester.pumpAndSettle();
        }
      }

      await tapMenuPath(['Access control', 'Turn off']);
      expect(container.read(accessControlStateProvider).enable, isFalse);

      await tapMenuPath(['Access control', 'Turn on']);
      expect(container.read(accessControlStateProvider).enable, isTrue);

      await teardownView(tester);
    });

    testWidgets('smart selection tick puts the Russian preset in the list', (
      tester,
    ) async {
      system.setAndroidForTesting(true);
      addTearDown(() => system.setAndroidForTesting(null));
      container.read(packagesProvider.notifier).value = [
        ..._packages,
        _package('ru.sberbankmobile', label: 'Sber'),
        _package('com.vkontakte.android', label: 'VK'),
      ];
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await openBarMenu(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('Smart selection'),
        ).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('Russia'),
        ).last,
      );
      await tester.pumpAndSettle();

      final props = container.read(accessControlStateProvider);
      expect(props.rejectList, containsAll(['ru.sberbankmobile', 'com.vkontakte.android']));
      expect(props.rejectList, [...props.rejectList]..sort());
      expect(props.acceptList, isEmpty);

      // Ticking the same region again takes its services back out.
      await openBarMenu(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('Smart selection'),
        ).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('Russia'),
        ).last,
      );
      await tester.pumpAndSettle();
      expect(container.read(accessControlStateProvider).rejectList, isEmpty);

      await teardownView(tester);
    });

    testWidgets('smart selection toggling a region leaves the other list alone', (
      tester,
    ) async {
      container.read(packagesProvider.notifier).value = [];
      const picked = AccessControlProps(
        enable: true,
        acceptList: ['a.app'],
        rejectList: ['r.app'],
      );
      seedAccessControl(picked);
      await pumpAccessView(tester);

      await openBarMenu(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('Smart selection'),
        ).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CommonPopupMenu),
          matching: find.text('China'),
        ).last,
      );
      await tester.pumpAndSettle();

      final props = container.read(accessControlStateProvider);
      expect(props.acceptList, picked.acceptList);
      expect(props.rejectList, contains('r.app'));
      expect(props.rejectList.length, greaterThan(picked.rejectList.length));

      await teardownView(tester);
    });

    testWidgets('searching selects then clears only the matching apps', (
      tester,
    ) async {
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'chat');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(container.read(accessControlStateProvider).currentList, [
        'com.example.chat',
      ]);

      await tester.tap(find.byTooltip('Deselect all'));
      await tester.pumpAndSettle();
      expect(container.read(accessControlStateProvider).currentList, isEmpty);

      await teardownView(tester);
    });

    testWidgets('selection targets the accept list in accept mode', (
      tester,
    ) async {
      seedAccessControl(
        const AccessControlProps(
          enable: true,
          mode: AccessControlMode.acceptSelected,
        ),
      );
      await pumpAccessView(tester);

      await tester.tap(find.text('Chat'));
      await tester.pump();

      final state = container.read(accessControlStateProvider);
      expect(state.acceptList, ['com.example.chat']);
      expect(state.rejectList, isEmpty);

      await teardownView(tester);
    });
  });

  testWidgets('asks the platform for the app list on every entry', (
    tester,
  ) async {
    systemAction.grantedPackages = [
      ..._packages,
      _package('com.example.fresh', label: 'Fresh'),
    ];
    seedAccessControl(const AccessControlProps(enable: true));

    await pumpAccessView(tester);

    expect(systemAction.loadCount, 1);
    expect(find.text('Fresh'), findsOneWidget);

    await teardownView(tester);
  });

  group('installed apps permission', () {
    testWidgets('prompts for the permission when the app list is empty', (
      tester,
    ) async {
      container.read(packagesProvider.notifier).value = [];
      systemAction.installedAppsPermissionGranted = false;
      seedAccessControl(const AccessControlProps(enable: true));

      await pumpAccessView(tester);

      expect(find.text('App list permission required'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Authorize'), findsOneWidget);
      expect(find.text('No data'), findsNothing);
      await openBarMenu(tester);
      expect(find.text('Select all'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('keeps the plain empty status once the permission is held', (
      tester,
    ) async {
      container.read(packagesProvider.notifier).value = [];
      seedAccessControl(const AccessControlProps(enable: true));

      await pumpAccessView(tester);

      expect(find.text('No data'), findsOneWidget);
      expect(find.text('App list permission required'), findsNothing);

      await teardownView(tester);
    });

    testWidgets('reloads the app list once the permission is granted', (
      tester,
    ) async {
      container.read(packagesProvider.notifier).value = [];
      systemAction.installedAppsPermissionGranted = false;
      systemAction.grantedPackages = _packages;
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Authorize'));
      await tester.pumpAndSettle();

      expect(systemAction.requestCount, 1);
      expect(find.text('App list permission required'), findsNothing);
      expect(find.text('Browser'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);

      await teardownView(tester);
    });

    testWidgets('offers system settings when the permission stays denied', (
      tester,
    ) async {
      container.read(packagesProvider.notifier).value = [];
      systemAction.installedAppsPermissionGranted = false;
      systemAction.grantOnRequest = false;
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Authorize'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextButton, 'Settings'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      await teardownView(tester);
    });
  });

  group('save', () {
    testWidgets('offers no save action while nothing has changed', (
      tester,
    ) async {
      seedAccessControl(const AccessControlProps(enable: true));

      await pumpAccessView(tester);
      await openBarMenu(tester);

      expect(find.text('Save'), findsNothing);

      await teardownView(tester);
    });

    testWidgets(
      'keeps hidden packages, drops uninstalled ones and sorts what it persists',
      (tester) async {
        seedAccessControl(
          const AccessControlProps(
            enable: true,
            rejectList: ['com.android.settings', 'com.example.removed'],
          ),
        );
        await pumpAccessView(tester);

        await tester.tap(find.text('Chat'));
        await tester.pump();
        await tester.tap(find.text('Browser'));
        await tester.pump();

        await tester.tap(find.byTooltip('Save'));
        await tester.pumpAndSettle();

        final saved = container
            .read(vpnSettingProvider)
            .accessControlProps
            .rejectList;
        expect(saved, [
          'com.android.settings',
          'com.example.browser',
          'com.example.chat',
        ]);

        await teardownView(tester);
      },
    );

    testWidgets('a selected system app survives hiding system apps', (
      tester,
    ) async {
      seedAccessControl(
        const AccessControlProps(
          enable: true,
          mode: AccessControlMode.acceptSelected,
          isFilterSystemApp: false,
        ),
      );
      await pumpAccessView(tester);
      final l10n = AppLocalizations.current;

      await tester.tap(find.text('Settings'));
      await tester.pump();
      await openBarMenu(tester);
      await tester.tap(
        find
            .descendant(
              of: find.byType(CommonPopupMenu),
              matching: find.text(l10n.settings),
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.systemApp));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(AccessControlPanel))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsNothing);

      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();

      final saved = container.read(vpnSettingProvider).accessControlProps;
      expect(saved.isFilterSystemApp, isTrue);
      expect(saved.acceptList, ['com.android.settings']);

      await teardownView(tester);
    });

    testWidgets(
      'portable process imported from clipboard survives Save and reopen',
      (tester) async {
        system.setAndroidForTesting(false);
        addTearDown(() => system.setAndroidForTesting(null));
        final preset = Platform.isWindows
            ? 'WeChat.exe'
            : Platform.isMacOS
            ? 'WeChat'
            : 'wechat';
        const portable = 'PortableCase.exe';
        final apps = [preset, 'chrome.exe', portable];
        systemAction.grantedPackages = [
          _package('chrome.exe', label: 'Chrome'),
        ];
        seedAccessControl(const AccessControlProps(enable: true));
        await pumpAccessView(tester);
        await importList(tester, apps.join('\n'));
        expect(
          container.read(accessControlStateProvider).rejectList,
          unorderedEquals(apps),
        );
        await tester.tap(find.byTooltip('Save'));
        await tester.pumpAndSettle();
        final saved = container.read(vpnSettingProvider).accessControlProps;
        expect(saved.rejectList, unorderedEquals(apps));
        expect(
          buildDesktopAccessRules(saved).map((rule) => rule.rawValue),
          contains('PROCESS-NAME,$portable,DIRECT'),
        );
        await teardownView(tester);

        final json = jsonEncode(container.read(vpnSettingProvider));
        container.read(vpnSettingProvider.notifier).value = VpnProps.fromJson(
          jsonDecode(json) as Map<String, dynamic>,
        );
        await pumpAccessView(tester);
        expect(
          container.read(accessControlStateProvider).rejectList,
          unorderedEquals(apps),
        );
        expect(find.byTooltip('Save'), findsNothing);
        expect(find.text(portable), findsOneWidget);
        await tester.tap(find.text('Chrome'));
        await tester.pump();
        await tester.tap(find.byTooltip('Save'));
        await tester.pumpAndSettle();
        expect(
          container.read(vpnSettingProvider).accessControlProps.rejectList,
          unorderedEquals([preset, portable]),
        );
        await tester.tap(find.text(portable));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Save'));
        await tester.pumpAndSettle();
        expect(
          container.read(vpnSettingProvider).accessControlProps.rejectList,
          [preset],
        );
        await teardownView(tester);
      },
    );

    testWidgets('a portable process alone makes the allow list dirty', (
      tester,
    ) async {
      seedAccessControl(
        const AccessControlProps(
          enable: true,
          mode: AccessControlMode.acceptSelected,
          rejectList: ['com.example.chat'],
        ),
      );
      await pumpAccessView(tester);
      await importList(
        tester,
        ' PortableCase.exe\r\nPortableCase.exe\r\n\r\n'
        'bad,name.exe\n#comment.exe\nC:\\Portable\\App.exe\n/path/app.exe',
      );
      expect(find.byTooltip('Save'), findsOneWidget);
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      final saved = container.read(vpnSettingProvider).accessControlProps;
      expect(saved.acceptList, ['PortableCase.exe']);
      expect(saved.rejectList, ['com.example.chat']);
      expect(find.byTooltip('Save'), findsNothing);
      await teardownView(tester);
    });

    testWidgets('Android still drops a portable process on import and Save', (
      tester,
    ) async {
      system.setAndroidForTesting(true);
      addTearDown(() => system.setAndroidForTesting(null));
      seedAccessControl(const AccessControlProps(enable: true));
      await pumpAccessView(tester);
      await importList(tester, 'com.example.chat\nPortableCase.exe');
      expect(find.byKey(const Key('PortableCase.exe')), findsNothing);
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(
        container.read(vpnSettingProvider).accessControlProps,
        const AccessControlProps(
          enable: true,
          rejectList: ['com.example.chat'],
        ),
      );
      await teardownView(tester);
    });

    testWidgets(
      'keeps desktop preset exclusions not currently installed when saving',
      (tester) async {
        system.setAndroidForTesting(false);
        addTearDown(() => system.setAndroidForTesting(null));
        final presetName = Platform.isWindows
            ? 'WeChat.exe'
            : Platform.isMacOS
            ? 'WeChat'
            : 'wechat';
        systemAction.grantedPackages = [
          _package('chrome.exe', label: 'Chrome'),
        ];
        seedAccessControl(
          AccessControlProps(
            enable: true,
            rejectList: [presetName, 'UnknownRemoved.exe'],
          ),
        );
        await pumpAccessView(tester);

        await tester.tap(find.text('Chrome'));
        await tester.pump();

        await tester.tap(find.byTooltip('Save'));
        await tester.pumpAndSettle();

        final saved = container
            .read(vpnSettingProvider)
            .accessControlProps
            .rejectList;
        expect(saved, containsAll([presetName, 'chrome.exe']));
        expect(saved, isNot(contains('UnknownRemoved.exe')));

        await teardownView(tester);
      },
    );
  });
}
