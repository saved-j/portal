import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../helpers/scratch_temp.dart';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/manager/status_manager.dart';
import 'package:flutter/material.dart' as fm;
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaml/yaml.dart';

import '../helpers/app_paths.dart';
import '../helpers/setup_actions.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

/// Answers each download from [answers] in order; an exception is thrown.
class _ScriptedProfilesAction extends ProfilesAction {
  final List<Object> answers;
  final void Function()? onWait;
  Completer<void>? gate;
  int downloads = 0;
  final waits = <Duration>[];

  _ScriptedProfilesAction(this.answers, {this.onWait});

  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    await gate?.future;
    final answer = answers[downloads++];
    if (answer is Exception) {
      throw answer;
    }
    return profile.copyWith(lastUpdateDate: DateTime.now());
  }

  @override
  Future<void> retryWait(Duration delay) async {
    waits.add(delay);
    onWait?.call();
  }
}

class _ConvertibleImportAction extends ProfilesAction {
  static const xray =
      '{"outbounds":[{"tag":"Node","protocol":"vless",'
      '"settings":{"vnext":[{"address":"node.example","port":443,'
      '"users":[{"id":"00000000-0000-4000-8000-000000000001"}]}]}},'
      '{"tag":"reserve-loop","protocol":"loopback",'
      '"settings":{"inboundTag":"reserve-in"}}],'
      '"routing":{"rules":[{"type":"field","balancerTag":"primary"}],'
      '"balancers":[{"tag":"primary","selector":["Node"],'
      '"fallbackTag":"reserve-loop"}]},'
      '"burstObservatory":{"subjectSelector":["Node"],'
      '"pingConfig":{"interval":"600s"}}}';

  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    final file = await profile.file;
    await file.parent.create(recursive: true);
    await file.writeAsString(xray);
    await File('${file.path}.xray.txt').writeAsString(xray);
    return profile.copyWith(
      lastUpdateDate: DateTime.now(),
      subscriptionVariants: [
        const SubscriptionVariant(
          id: 'xray-0',
          format: SimplePortalFormat.xray,
          userAgent: 'Incy/3.9.9',
          serverCount: 1,
        ),
      ],
    );
  }
}

class _ReadyImportAction extends ProfilesAction {
  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    final file = await profile.file;
    await file.parent.create(recursive: true);
    await file.writeAsString('''proxies:
  - name: Node
    type: vless
    uuid: 00000000-0000-4000-8000-000000000001
    server: node.example
    port: 443
proxy-groups:
  - name: Main
    type: select
    proxies: [Node]
  - name: Video
    type: select
    proxies: [Main]
  - name: Banking
    type: select
    proxies: [Main]
rules:
  - DOMAIN-SUFFIX,video.example,Video
  - DOMAIN,bank.example,Banking
  - MATCH,Main
''');
    return profile.copyWith(
      lastUpdateDate: DateTime.now(),
      subscriptionVariants: [
        const SubscriptionVariant(
          id: 'xray-0',
          format: SimplePortalFormat.xray,
          userAgent: 'Incy/3.9.9',
          serverCount: 1,
        ),
      ],
    );
  }
}

class _MihomoOnlyImportAction extends _ReadyImportAction {
  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async => (await super.download(
    profile,
    isCurrent: isCurrent,
  )).copyWith(subscriptionVariants: []);
}

class _NoRulesImportAction extends _ReadyImportAction {
  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    final saved = await super.download(profile, isCurrent: isCurrent);
    final file = await saved.file;
    final yaml = await file.readAsString();
    await file.writeAsString(
      yaml.replaceFirst(
        'rules:\n  - DOMAIN-SUFFIX,video.example,Video\n'
            '  - DOMAIN,bank.example,Banking\n  - MATCH,Main\n',
        '',
      ),
    );
    return saved;
  }
}

class _OwnerImportAction extends _ReadyImportAction {
  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async => (await super.download(profile, isCurrent: isCurrent)).copyWith(
    providerHeaders: const {
      'profile-title':
          'base64:cG9ydGFsLWNvbm5lY3Qg0KHRgtCw0YLRg9GBIEFjdGl2ZSAxNzcuNTUgR2lCIHwgMA==',
      'profile-web-page-url': 'https://t.me/portal_connect',
    },
  );
}

class _XrayLinksImportAction extends _ReadyImportAction {
  static const links =
      'vless://00000000-0000-4000-8000-000000000001@node.example:443#Node';

  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    final saved = await super.download(profile, isCurrent: isCurrent);
    await (await saved.file).writeAsString('''proxies:
  - name: Node
    type: vless
    uuid: 00000000-0000-4000-8000-000000000001
    server: node.example
    port: 443
proxy-groups:
  - name: PORTAL
    type: select
    proxies: [Node]
rules:
  - MATCH,PORTAL
''');
    await File('${(await saved.file).path}.xray.txt').writeAsString(links);
    return saved;
  }
}

class _MixedLinksImportAction extends _ReadyImportAction {
  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    final saved = await super.download(profile, isCurrent: isCurrent);
    await File('${(await saved.file).path}.xray.txt').writeAsString(
      'vless://00000000-0000-4000-8000-000000000001@node.example:443#Node\n'
      'trojan://secret@other.example:443#Other',
    );
    return saved;
  }
}

DioException _unreachable() => DioException.connectionError(
  requestOptions: RequestOptions(path: 'https://sub.example.com'),
  reason: 'Failed host lookup',
  error: const SocketException('Failed host lookup: sub.example.com'),
);

DioException _status(int statusCode) => DioException.badResponse(
  statusCode: statusCode,
  requestOptions: RequestOptions(path: 'https://sub.example.com'),
  response: Response(
    requestOptions: RequestOptions(path: 'https://sub.example.com'),
    statusCode: statusCode,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory home;
  late _MockCoreHandlerInterface core;
  late ProviderContainer container;

  setUpAll(() async {
    await AppLocalizations.load(const Locale('en'));
    home = scratchTempDir('profiles_action');
    await useAppPaths(home);
  });

  tearDownAll(() => trashDir(home));

  setUp(() {
    core = _MockCoreHandlerInterface();
    when(() => core.validateConfig(any())).thenAnswer((_) async => '');
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
  });

  void decodesTo(String link, List<Map<String, dynamic>> proxies) {
    when(
      () => core.decodeShareLinks([link]),
    ).thenAnswer((_) async => [proxies]);
  }

  Future<void> pumpHost(WidgetTester tester) async {
    const size = Size(1200, 1000);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container.read(viewSizeProvider.notifier).value = size;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(withStatusManager: true, child: SizedBox()),
      ),
    );
  }

  Future<List<Map>> savedProxies(Profile profile) async {
    final config = loadYaml(await (await profile.file).readAsString()) as Map;
    return [for (final proxy in config['proxies'] as List) proxy as Map];
  }

  testWidgets(
    'pairing import never asks for an encryption key or opens a dialog',
    (tester) async {
      final action = _ScriptedProfilesAction([
        const AgeSecretKeyRequiredException(),
      ]);
      container.dispose();
      container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          profilesActionProvider.overrideWith(() => action),
        ],
      );
      globalState.container = container;
      await pumpHost(tester);
      final result = await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(
            'https://example.com/encrypted',
            navigateToProfiles: false,
            interactive: false,
          );
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(action.downloads, 1);
      expect(container.read(profilesProvider), isEmpty);
      expect(find.byType(CommonDialog), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    },
  );

  testWidgets('rejects an existing subscription URL before downloading', (
    tester,
  ) async {
    const url = 'https://sub.example.com/feed?variant=one';
    final action = _ScriptedProfilesAction([]);
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(
          () => TestProfiles([Profile.normal(url: url, label: 'First')]),
        ),
        profilesActionProvider.overrideWith(() => action),
      ],
    );
    globalState.container = container;
    await pumpHost(tester);

    final result = await container
        .read(profilesActionProvider.notifier)
        .addProfileFromLink(
          ' HTTPS://SUB.EXAMPLE.COM/feed?variant=one#fragment ',
          label: 'Second',
        );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(action.downloads, 0);
    expect(container.read(profilesProvider), hasLength(1));
    expect(find.textContaining('already exists'), findsWidgets);
    expect(find.textContaining('variant=one'), findsNothing);
  });

  testWidgets('GUI submit leaves the form visible until import completes', (
    tester,
  ) async {
    final action = _ScriptedProfilesAction([Object()])
      ..gate = Completer<void>();
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(() => action),
      ],
    );
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          withStatusManager: true,
          child: Scaffold(body: AddProfileForm()),
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextField).first,
      'https://sub.example.com/gui',
    );
    await tester.tap(find.text('Add').last);
    await tester.pump();
    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(find.byType(AddProfileForm), findsOneWidget);
    action.gate!.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(action.downloads, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('simultaneous imports reserve one URL until the first is saved', (
    tester,
  ) async {
    const url = 'https://sub.example.com/race';
    final action = _ScriptedProfilesAction([Object(), Object()])
      ..gate = Completer<void>();
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(() => action),
      ],
    );
    globalState.container = container;
    await pumpHost(tester);
    await tester.runAsync(() async {
      final first = container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(url);
      final second = container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink('$url#different-fragment');
      action.gate!.complete();
      await Future.wait([first, second]);
    });
    expect(action.downloads, 1);
    expect(container.read(profilesProvider), hasLength(1));
  });

  test('batch import deduplicates URLs before parallel downloads', () async {
    const url = 'https://sub.example.com/feed?token=redacted';
    final action = _ScriptedProfilesAction([Object(), Object()]);
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(() => action),
      ],
    );
    globalState.container = container;
    await container.read(profilesActionProvider.notifier).addProfilesFromLinks([
      url,
      '$url#fragment',
    ]);
    expect(container.read(profilesProvider), hasLength(1));
    expect(action.downloads, 1);
  });

  testWidgets('clean Mihomo subscription imports silently with all rules', (
    tester,
  ) async {
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(_MihomoOnlyImportAction.new),
      ],
    );
    globalState.container = container;
    await pumpHost(tester);
    late Future<Profile?> pending;
    await tester.runAsync(() async {
      pending = container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink('https://sub.example.com/mihomo');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Video'), findsNothing);
    final profile = await tester.runAsync(
      () => pending.timeout(const Duration(seconds: 2)),
    );
    expect(profile, isNotNull);
    expect(profile!.importedServiceGroups, isNull);
    expect(
      container.read(portalProfileSlotsProvider).networkProfileId,
      profile.id,
    );
  });

  testWidgets(
    'subscription without network rules imports silently into Simple',
    (tester) async {
      container.dispose();
      container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          profilesActionProvider.overrideWith(_NoRulesImportAction.new),
        ],
      );
      globalState.container = container;
      await pumpHost(tester);
      late Future<Profile?> pending;
      await tester.runAsync(() async {
        pending = container
            .read(profilesActionProvider.notifier)
            .addProfileFromLink('https://sub.example.com/no-rules');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Mihomo'), findsNothing);
      expect(find.text('Xray / WireGuard'), findsNothing);
      final profile = await tester.runAsync(
        () => pending.timeout(const Duration(seconds: 2)),
      );
      expect(profile, isNotNull);
      expect(profile!.importedServiceGroups, isNull);
      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.networkProfileId, isNull);
      expect(slots.simpleProfileId, profile.id);
    },
  );

  testWidgets('owner dual-format subscription imports without confirmation', (
    tester,
  ) async {
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(_OwnerImportAction.new),
      ],
    );
    globalState.container = container;
    await pumpHost(tester);
    late Future<Profile?> pending;
    await tester.runAsync(() async {
      pending = container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink('https://sub.example.com/owner');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Video'), findsNothing);
    final profile = await tester.runAsync(
      () => pending.timeout(const Duration(seconds: 2)),
    );
    expect(profile, isNotNull);
    expect(profile!.importedServiceGroups, isNull);
    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.networkProfileId, profile.id);
    expect(slots.simpleProfileId, profile.id);
  });

  testWidgets('plain Xray link list imports into Simple without confirmation', (
    tester,
  ) async {
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(_XrayLinksImportAction.new),
      ],
    );
    globalState.container = container;
    await pumpHost(tester);
    late Future<Profile?> pending;
    await tester.runAsync(() async {
      pending = container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink('https://sub.example.com/xray-links');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Mihomo'), findsNothing);
    final profile = await tester.runAsync(
      () => pending.timeout(const Duration(seconds: 2)),
    );
    expect(profile, isNotNull);
    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.networkProfileId, isNull);
    expect(slots.simpleProfileId, profile!.id);
  });

  testWidgets('Xray-only client document imports silently without conversion', (
    tester,
  ) async {
    final core = _MockCoreHandlerInterface();
    when(
      () => core.decodeShareLinks([_ConvertibleImportAction.xray]),
    ).thenAnswer(
      (_) async => [
        [
          {
            'name': 'Node',
            'type': 'vless',
            'server': 'node.example',
            'port': 443,
            'uuid': '00000000-0000-4000-8000-000000000001',
          },
        ],
      ],
    );
    when(() => core.validateConfig(any())).thenAnswer((_) async => '');
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        profilesActionProvider.overrideWith(_ConvertibleImportAction.new),
      ],
    );
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: globalState.navigatorKey,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            fm.DefaultMaterialLocalizations.delegate,
            fm.DefaultWidgetsLocalizations.delegate,
          ],
          home: const StatusManager(child: Scaffold(body: SizedBox())),
        ),
      ),
    );
    late Future<Profile?> pending;
    await tester.runAsync(() async {
      pending = container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink('https://sub.example.com/xray-only');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Portal network'), findsNothing);
    final profile = await tester.runAsync(
      () => pending.timeout(const Duration(seconds: 2)),
    );
    expect(profile, isNotNull);
    expect(profile!.convertXrayToNetwork, isFalse);
    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.networkProfileId, isNull);
    expect(slots.simpleProfileId, profile.id);
    await tester.runAsync(() async {
      expect(
        await (await profile.file).readAsString(),
        _ConvertibleImportAction.xray,
      );
      expect(await profile.readXrayFormat(), _ConvertibleImportAction.xray);
    });
  });

  testWidgets(
    'third-party dual-format subscription silently fills both slots',
    (tester) async {
      container.dispose();
      container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          profilesActionProvider.overrideWith(_MixedLinksImportAction.new),
        ],
      );
      globalState.container = container;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: globalState.navigatorKey,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              fm.DefaultMaterialLocalizations.delegate,
              fm.DefaultWidgetsLocalizations.delegate,
            ],
            home: const StatusManager(child: Scaffold(body: SizedBox())),
          ),
        ),
      );
      late Future<Profile?> pending;
      await tester.runAsync(() async {
        pending = container
            .read(profilesActionProvider.notifier)
            .addProfileFromLink('https://sub.example.com/mixed');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Mihomo'), findsNothing);
      expect(find.text('Xray / WireGuard'), findsNothing);
      final profile = await tester.runAsync(
        () => pending.timeout(const Duration(seconds: 2)),
      );
      expect(profile, isNotNull);
      expect(profile!.importedServiceGroups, isNull);
      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.networkProfileId, profile.id);
      expect(slots.simpleProfileId, profile.id);
      await tester.runAsync(() async {
        final network = await (await profile.file).readAsString();
        expect(network, contains('DOMAIN-SUFFIX,video.example,Video'));
        expect(network, contains('DOMAIN,bank.example,Banking'));
        expect(await profile.readXrayFormat(), contains('other.example'));
      });
    },
  );

  group('addProfileFromLink with a share link', () {
    test('saves a file profile named after the proxy it holds', () async {
      const link = 'vless://id@hk.example.com:443#HK';
      decodesTo(link, [
        {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
      ]);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link);

      final profile = container.read(profilesProvider).single;
      expect(profile.type, ProfileType.file);
      expect(profile.url, isEmpty);
      expect(profile.label, 'HK');
      expect(await savedProxies(profile), [
        {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
      ]);
      verify(() => core.validateConfig(any())).called(1);
    });

    test('names an unnamed proxy after its server', () async {
      const link = 'ss://YWVzLTEyOC1nY206cGFzcw@ss.example.com:8388';
      decodesTo(link, [
        {'name': '', 'type': 'ss', 'server': 'ss.example.com'},
      ]);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link, label: 'Mine');

      final profile = container.read(profilesProvider).single;
      expect(profile.label, 'Mine');
      expect((await savedProxies(profile)).single['name'], 'ss.example.com');
    });

    test('moves a proxy off a name mihomo reserves', () async {
      const link = 'trojan://pass@t.example.com:443#DIRECT';
      decodesTo(link, [
        {'name': 'DIRECT', 'type': 'trojan', 'server': 't.example.com'},
      ]);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link);

      final profile = container.read(profilesProvider).single;
      expect((await savedProxies(profile)).single['name'], 'DIRECT-01');
    });

    testWidgets('reports a link no proxy can be read from and adds nothing', (
      tester,
    ) async {
      const link = 'vmess://not-base64';
      decodesTo(link, const []);
      await pumpHost(tester);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text(currentAppLocalizations.shareLinksInvalid), findsOne);
      expect(container.read(profilesProvider), isEmpty);
      verifyNever(() => core.validateConfig(any()));
    });

    testWidgets('leaves an editor that vetoes its pop open', (tester) async {
      const link = 'vless://id@hk.example.com:443#HK';
      decodesTo(link, [
        {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
      ]);
      await pumpHost(tester);
      final navigator = globalState.navigatorKey.currentState!;
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const PopScope(canPop: false, child: Text('unsaved editor')),
          ),
        ),
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Text('plain page')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(
        () => container
            .read(profilesActionProvider.notifier)
            .addProfileFromLink(link),
      );
      await tester.pumpAndSettle();

      expect(find.text('plain page'), findsNothing);
      expect(find.text('unsaved editor'), findsOne);
      expect(container.read(profilesProvider), hasLength(1));
      expect(container.read(currentPageLabelProvider), PageLabel.profiles);
    });
  });

  group('addProfilesFromLinks with share links', () {
    const links = [
      'vless://id@hk.example.com:443#HK',
      'trojan://pass@hk2.example.com:443#HK',
      'ss://YWVzLTEyOC1nY206cGFzcw@ss.example.com:8388',
    ];

    test('makes one profile of all their proxies', () async {
      when(() => core.decodeShareLinks(links)).thenAnswer(
        (_) async => [
          [
            {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
          ],
          [
            {'name': 'HK', 'type': 'trojan', 'server': 'hk2.example.com'},
          ],
          [
            {'name': '', 'type': 'ss', 'server': 'ss.example.com'},
          ],
        ],
      );

      await container
          .read(profilesActionProvider.notifier)
          .addProfilesFromLinks(links);

      final profile = container.read(profilesProvider).single;
      expect(profile.type, ProfileType.file);
      expect(
        profile.label,
        currentAppLocalizations.proxiesProfileLabel('HK', 3),
      );
      expect(
        [for (final proxy in await savedProxies(profile)) proxy['name']],
        ['HK', 'HK-01', 'ss.example.com'],
      );
      verify(() => core.decodeShareLinks(links)).called(1);
    });

    testWidgets('names an unreadable node by index without leaking its credentials', (
      tester,
    ) async {
      when(() => core.decodeShareLinks(links)).thenAnswer(
        (_) async => [
          [
            {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
          ],
          const [],
          [
            {'name': '', 'type': 'ss', 'server': 'ss.example.com'},
          ],
        ],
      );
      await pumpHost(tester);

      await container
          .read(profilesActionProvider.notifier)
          .addProfilesFromLinks(links);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      final l10n = currentAppLocalizations;
      expect(
        find.text(
          l10n.failedItem(l10n.link, l10n.shareLinkUnreadable('#2')),
        ),
        findsOne,
      );
      expect(container.read(profilesProvider), isEmpty);
      verifyNever(() => core.validateConfig(any()));
    });
  });

  test('background refresh tries the selected pin before others', () async {
    globalState.packageInfo = PackageInfo(
      appName: 'Portal',
      packageName: 'io.portal.xfc',
      version: '1.0',
      buildNumber: '1',
    );
    const primary = 'Happ/2.9.1';
    const chosen = 'v2rayNG/1.8.5';
    const yaml =
        'proxies:\n  - {name: A, type: ss, server: a.example, port: 443}\n';
    final agents = <String>[];
    Future<Response<Uint8List>> fetch(
      String url, {
      Duration timeout = downloadTimeoutDuration,
      Map<String, String> headers = const {},
    }) async {
      final agent = headers['User-Agent'];
      if (agent != null) agents.add(agent);
      return Response(
        requestOptions: RequestOptions(path: url),
        statusCode: 200,
        data: utf8.encode(switch (agent) {
          primary => _XrayLinksImportAction.links,
          chosen => _XrayLinksImportAction.links.replaceFirst('node.', 'alt.'),
          _ => yaml,
        }),
      );
    }

    final saved = await Profile.normal(
      url: 'https://sub.example.com/order',
      sendDeviceHeaders: false,
    ).update(validate: (_, _) async => '', fetch: fetch);
    final due = saved.copyWith(lastUpdateDate: DateTime(2020));
    container.read(profilesProvider.notifier).put(due);
    container
        .read(portalProfileSlotsProvider.notifier)
        .selectSimple(due.id, SimplePortalFormat.xray, variantId: 'xray-1');
    final action = container.read(profilesActionProvider.notifier)
      ..fetch = fetch;
    when(
      () => core.fetchSubscription(
        any(),
        userAgent: any(named: 'userAgent'),
        headers: any(named: 'headers'),
        onHeaders: any(named: 'onHeaders'),
      ),
    ).thenAnswer((_) async => null);
    agents.clear();
    expect(await action.autoUpdateProfiles(), {due.id});
    expect(agents, [chosen, primary]);

    when(
      () => core.fetchSubscription(
        any(),
        userAgent: chosen,
        headers: any(named: 'headers'),
        onHeaders: any(named: 'onHeaders'),
      ),
    ).thenThrow(
      const CoreMethodException(code: 'core_error', message: 'http 429'),
    );
    agents.clear();
    expect(await action.autoUpdateProfiles(), {due.id});
    expect(
      agents,
      isEmpty,
      reason: 'no HTTP fallback or further probes after 429',
    );
    expect(
      container.read(profilesProvider).single.subscriptionVariants,
      saved.subscriptionVariants,
    );
  });

  group('refresh after start', () {
    Profile subscription({Duration age = const Duration(days: 2)}) =>
        Profile.normal(
          label: 'Sub',
          url: 'https://sub.example.com',
        ).copyWith(lastUpdateDate: DateTime.now().subtract(age));

    (_ScriptedProfilesAction, ApplyRecordingSetupAction) host(
      Profile profile,
      List<Object> answers, {
      void Function()? onWait,
    }) {
      final setupAction = ApplyRecordingSetupAction();
      container = ProviderContainer(
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          profilesActionProvider.overrideWith(
            () => _ScriptedProfilesAction(answers, onWait: onWait),
          ),
          setupActionProvider.overrideWith(() => setupAction),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      return (
        container.read(profilesActionProvider.notifier)
            as _ScriptedProfilesAction,
        setupAction,
      );
    }

    test('retries a transient failure with backoff, then applies', () async {
      final profile = subscription();
      final (action, setupAction) = host(profile, [
        _unreachable(),
        _unreachable(),
        'ok',
      ]);

      final refreshed = await action.autoUpdateProfiles();

      expect(refreshed, {profile.id});
      expect(action.downloads, 3);
      expect(action.waits, ProfilesAction.updateRetryDelays.take(2));
      expect(setupAction.applyCount, 1);
      expect(
        container.read(profilesProvider).single.lastUpdateDate,
        isNot(profile.lastUpdateDate),
      );
    });

    test('gives up once the retries are spent', () async {
      final profile = subscription();
      final (action, setupAction) = host(profile, [
        for (var i = 0; i <= ProfilesAction.updateRetryDelays.length; i++)
          _unreachable(),
      ]);

      final refreshed = await action.autoUpdateProfiles();

      expect(refreshed, isEmpty);
      expect(action.downloads, ProfilesAction.updateRetryDelays.length + 1);
      expect(action.waits, ProfilesAction.updateRetryDelays);
      expect(setupAction.applyCount, 0);
    });

    test('does not retry a failure the next attempt would repeat', () async {
      for (final failure in [
        const MessageException('bad config'),
        _status(404),
      ]) {
        final (action, _) = host(subscription(), [failure, 'ok']);

        expect(await action.autoUpdateProfiles(), isEmpty);
        expect(action.downloads, 1, reason: '$failure');
        expect(action.waits, isEmpty, reason: '$failure');
      }
    });

    test('retries a server that is busy for the moment', () async {
      final profile = subscription();
      final (action, _) = host(profile, [_status(503), 'ok']);

      expect(await action.autoUpdateProfiles(), {profile.id});
      expect(action.downloads, 2);
    });

    test('a profile deleted during the backoff is left alone', () async {
      final profile = subscription();
      final (action, _) = host(
        profile,
        [_unreachable(), 'ok'],
        onWait: () => container.read(profilesProvider.notifier).del(profile.id),
      );

      expect(await action.autoUpdateProfiles(), isEmpty);
      expect(action.downloads, 1);
    });

    test('a profile updated by hand during the backoff is fresh', () async {
      final profile = subscription();
      final (action, _) = host(
        profile,
        [_unreachable(), 'ok'],
        onWait: () => container
            .read(profilesProvider.notifier)
            .put(profile.copyWith(lastUpdateDate: DateTime.now())),
      );

      final refreshed = await action.autoUpdateProfiles();
      await action.refreshCurrentProfileAfterStart(refreshed: refreshed);

      expect(refreshed, {profile.id});
      expect(action.downloads, 1);
    });

    test('the current profile is not fetched twice at start', () async {
      final (action, _) = host(subscription(), ['ok', 'ok']);

      final refreshed = await action.autoUpdateProfiles();
      await action.refreshCurrentProfileAfterStart(refreshed: refreshed);

      expect(action.downloads, 1);
    });

    test('a current profile that was not due is read again at start', () async {
      final (action, _) = host(subscription(age: const Duration(hours: 1)), [
        'ok',
      ]);

      final refreshed = await action.autoUpdateProfiles();
      await action.refreshCurrentProfileAfterStart(refreshed: refreshed);

      expect(refreshed, isEmpty);
      expect(action.downloads, 1);
    });

    test('an interval past what a date holds is never due', () async {
      final profile = subscription().copyWith(
        autoUpdateDuration: const Duration(hours: 2400000000),
      );
      final (action, _) = host(profile, ['ok', 'ok']);

      final refreshed = await action.autoUpdateProfiles();
      await action.refreshCurrentProfileAfterStart(refreshed: refreshed);

      expect(refreshed, isEmpty);
      expect(action.downloads, 1);
    });

    test('a pass already under way is joined, not run again', () async {
      final profile = subscription();
      final (action, _) = host(profile, ['ok', 'ok']);
      final gate = action.gate = Completer<void>();

      final first = action.autoUpdateProfiles();
      final second = action.autoUpdateProfiles();
      gate.complete();

      expect(await first, {profile.id});
      expect(await second, {profile.id});
      expect(action.downloads, 1);
      expect(await action.autoUpdateProfiles(), isEmpty);
    });
  });
}
