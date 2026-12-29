import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Simple-mode intro preserves the approved owner copy in Russian and English',
    () async {
      const greeting = '\u{1F64B}\u{1F3FC}\u200D\u2642\uFE0F';
      final ru = await AppLocalizations.load(const Locale('ru'));
      expect(
        ru.portalSimpleIntro,
        '$greeting Привет! Ты в Простом режиме.\n\n'
        'Здесь работает X-Ray: он поддерживает больше способов обхода блокировок. Но выбирать отдельную страну для каждого сервиса можно только в «Сети порталов».\n\n'
        '⚡\uFE0F Удержи молнию — настрой, как часто и каким способом проверять задержку.\n'
        '✨ Удержи «Авто быстрейший» — исключи серверы из автоматического выбора. Вручную они останутся доступны.\n\n'
        'Попробуй открыть оба меню.',
      );

      final en = await AppLocalizations.load(const Locale('en'));
      expect(
        en.portalSimpleIntro,
        "$greeting Hello, you've switched to Simple Mode!\n\n"
        'X-Ray supports more protocols for bypassing blocks. To choose a different country for each service, use Portal Network.\n\n'
        '⚡\uFE0F Hold the lightning button to choose how often and how to measure latency.\n'
        '✨ Hold Auto Fastest to exclude servers from automatic selection. You can still select them manually.\n\n'
        'Try opening both menus.',
      );
    },
  );

  test(
    'Simple-mode intro keeps the same unnumbered structure in all locales',
    () async {
      const greeting = '\u{1F64B}\u{1F3FC}\u200D\u2642\uFE0F';
      const lightning = '⚡\uFE0F';
      for (final locale in AppLocalizations.delegate.supportedLocales) {
        final l10n = await AppLocalizations.load(locale);
        final intro = l10n.portalSimpleIntro;
        expect(
          intro.startsWith(greeting),
          isTrue,
          reason: '$locale greeting emoji',
        );
        expect(
          intro,
          isNot(contains('0. ')),
          reason: '$locale must drop the numbered intro',
        );
        expect(
          intro,
          contains('\n$lightning '),
          reason: '$locale lightning hint',
        );
        expect(intro, contains('\n✨ '), reason: '$locale sparkles hint');
        expect(
          intro,
          isNot(contains(r'\n')),
          reason: '$locale must not contain a literal backslash-n',
        );
        final paragraphs = intro.split('\n\n');
        expect(paragraphs, hasLength(4), reason: '$locale paragraphs');
        expect(
          paragraphs[2].split('\n'),
          hasLength(2),
          reason: '$locale two hint lines',
        );
      }
    },
  );

  test(
    'step 1 explains both cores and subscription support in all locales',
    () async {
      const russian =
          'Приложение Portal даёт возможность взять ЛУЧШЕЕ от ДВУХ миров.\n\n'
          'Простой режим (X-Ray) - поддерживает более современные методы обхода блокировок.\n'
          'Сеть Порталов (Mihomo/Prizrak) - даёт возможность разделять трафик, туннелируя разные приложения через разные страны. Это называется "динамическое сплит-туннелирование".\n\n'
          'Подписка portal поддерживает оба режима. Другие подписки могут поддерживать только один.';
      for (final locale in AppLocalizations.delegate.supportedLocales) {
        final l10n = await AppLocalizations.load(locale);
        final body = tutorialSteps.first.body(l10n);
        expect(body, contains('Portal'));
        expect(body, contains('portal'));
        expect(body, contains('(X-Ray)'));
        expect(body, contains('(Mihomo/Prizrak)'));
        expect(body.split('\n\n'), hasLength(3), reason: '$locale paragraphs');
        expect(body, isNot(contains(r'\n')));
        if (locale.languageCode == 'ru') expect(body, russian);
        if (locale.languageCode == 'en') expect(body, contains('BEST of BOTH'));
      }
    },
  );

  test('stage 5 and 7 gates require the owner interactions', () {
    final gate = TutorialInteractionGate();
    expect(gate.stage5Ok, isFalse);
    gate.portalInteraction();
    expect(gate.stage5Ok, isTrue);
    expect(gate.stage5AutoAdvance, isFalse);
    for (var i = 0; i < 5; i++) {
      gate.portalInteraction();
      expect(gate.stage5AutoAdvance, isFalse);
    }
    gate.portalInteraction();
    expect(gate.stage5AutoAdvance, isTrue);
    expect(gate.stage7Ok, isFalse);
    gate.serverDelayHeld();
    expect(gate.stage7Ok, isFalse);
    gate.serverDelayHeld();
    expect(gate.stage7Ok, isTrue);
    gate.reset();
    expect(gate.stage5Ok, isFalse);
    expect(gate.stage7Ok, isFalse);
  });

  test(
    'the second displayed tour step teaches tap to activate a filter',
    () async {
      expect(tutorialSteps[1].number, 3);
      expect(tutorialSteps[1].done, TutorialEvent.chipActivated);

      final phrases = <Locale, ({String tap, String hold})>{
        const Locale('ru'): (tap: 'Нажмите', hold: 'Удерживайте'),
        const Locale('en'): (tap: 'Tap', hold: 'Hold'),
        const Locale('es'): (tap: 'Toca', hold: 'mantén'),
        const Locale('fr'): (tap: 'Touchez', hold: 'maintenez'),
        const Locale('ja'): (tap: 'タップ', hold: '長押し'),
        const Locale('ko'): (tap: '탭', hold: '길게'),
        const Locale('zh', 'CN'): (tap: '点击', hold: '长按'),
      };
      for (final entry in phrases.entries) {
        final text = await AppLocalizations.load(entry.key);
        expect(
          tutorialSteps[1].body(text),
          contains(entry.value.tap),
          reason: '${entry.key} activation',
        );
        expect(
          tutorialSteps[1].body(text),
          contains(entry.value.hold),
          reason: '${entry.key} deactivation',
        );
        expect(
          text.tutorialChipOff,
          contains(entry.value.tap),
          reason: '${entry.key} retry',
        );
      }

      final ru = await AppLocalizations.load(const Locale('ru'));
      expect(ru.tutorialBody4, isNot(contains('включили удержанием')));
      expect(tutorialVersion, greaterThan(54));
    },
  );

  test(
    'the second step teaches the same gestures on desktop and touch',
    () async {
      final ru = await AppLocalizations.load(const Locale('ru'));
      final body = tutorialSteps[1].body(ru);
      expect(body, startsWith('Эти плитки'));
      expect(
        body,
        contains('компьютер'),
        reason: 'desktop takes the same gestures',
      );
      expect(body, contains('На TV'));
      expect(body, contains('телек'));

      final desktopMarkers = <Locale, String>{
        const Locale('en'): 'computer',
        const Locale('es'): 'ordenador',
        const Locale('fr'): 'ordinateur',
        const Locale('ja'): 'パソコン',
        const Locale('ko'): '컴퓨터',
        const Locale('zh', 'CN'): '电脑',
      };
      for (final entry in desktopMarkers.entries) {
        final text = await AppLocalizations.load(entry.key);
        final stepBody = tutorialSteps[1].body(text);
        expect(stepBody, contains(entry.value), reason: '${entry.key} desktop');
        expect(stepBody, contains('TV'), reason: '${entry.key} TV');
      }
      expect(tutorialVersion, greaterThan(56));
    },
  );

  test('stage 7 bolt changes the lesson, two holds unlock its only OK', () {
    final gate = TutorialInteractionGate();
    expect(gate.stage7BoltOk, isFalse);
    expect(gate.stage7Ok, isFalse);
    gate.allServerPingRequested();
    expect(gate.stage7BoltOk, isTrue);
    expect(gate.stage7Ok, isFalse);
    gate.serverDelayHeld();
    expect(gate.stage7Ok, isFalse);
    gate.serverDelayHeld();
    expect(gate.stage7Ok, isTrue);
    gate.reset();
    expect(gate.stage7BoltOk, isFalse);
    expect(gate.stage7Ok, isFalse);
  });

  test(
    'the shade page teaches the Quick-Settings shade, not a repeat of the hold',
    () async {
      final shade = tutorialSteps.firstWhere((s) => s.number == 8);
      expect(shade.number, 8);
      expect(shade.androidOnly, isTrue);
      final en = await AppLocalizations.load(const Locale('en'));
      expect(shade.title(en), en.tutorialTitle9);
      expect(shade.body(en), en.tutorialBody9);
      expect(shade.body(en), contains('shade'));
      expect(shade.body(en), isNot(contains('Hold a row')));
    },
  );

  test('the all-server hint no longer teaches the single-row hold', () async {
    final en = await AppLocalizations.load(const Locale('en'));
    expect(en.tutorialBody7, contains('bolt'));
    expect(en.tutorialBody7, isNot(contains('Hold a row')));
    final ru = await AppLocalizations.load(const Locale('ru'));
    expect(ru.tutorialBody7, isNot(contains('Держите палец')));
  });

  test(
    'every shipped locale carries the three distinct stage-7/shade texts',
    () async {
      // bolt / hold / shade markers, one per locale, read back from the shipped runtime entries.
      final markers = <Locale, ({String bolt, String hold, String shade})>{
        const Locale('en'): (bolt: 'bolt', hold: 'Hold a row', shade: 'shade'),
        const Locale('ru'): (
          bolt: 'молнию',
          hold: 'Держите палец',
          shade: 'шторку',
        ),
        const Locale('es'): (
          bolt: 'rayo',
          hold: 'Mantén pulsada',
          shade: 'cortina',
        ),
        const Locale('fr'): (bolt: 'éclair', hold: 'Maintenez', shade: 'volet'),
        const Locale('ja'): (bolt: '稲妻', hold: '長押し', shade: 'シェード'),
        const Locale('ko'): (bolt: '번개', hold: '길게', shade: '알림창'),
        const Locale('zh', 'CN'): (bolt: '闪电', hold: '长按', shade: '通知栏'),
      };
      final shadeStep = tutorialSteps.firstWhere((s) => s.number == 8);
      expect(shadeStep.number, 8);
      for (final entry in markers.entries) {
        final l = await AppLocalizations.load(entry.key);
        final m = entry.value;
        expect(
          l.tutorialBody7,
          contains(m.bolt),
          reason: '${entry.key} bolt hint',
        );
        expect(
          l.tutorialBody7,
          isNot(contains(m.hold)),
          reason: '${entry.key} bolt hint repeats the hold',
        );
        expect(
          l.tutorialBody8,
          contains(m.hold),
          reason: '${entry.key} hold hint',
        );
        expect(
          l.tutorialBody8,
          isNot(contains(m.shade)),
          reason: '${entry.key} hold hint repeats the shade',
        );
        expect(
          shadeStep.title(l),
          l.tutorialTitle9,
          reason: '${entry.key} shade title',
        );
        expect(
          shadeStep.body(l),
          l.tutorialBody9,
          reason: '${entry.key} shade body',
        );
        expect(
          l.tutorialBody9,
          contains(m.shade),
          reason: '${entry.key} shade hint',
        );
        expect(
          l.tutorialBody9,
          isNot(contains(m.hold)),
          reason: '${entry.key} shade hint repeats the hold',
        );
      }
    },
  );

  test(
    'every locale draws the stage-3 second paragraph on a new paragraph',
    () async {
      // The runtime string used to carry a literal backslash-n: the split of the example
      // sentence never became a paragraph break. Every shipped locale must keep the words and
      // carry a real two-paragraph body.
      final locales = <Locale>[
        const Locale('en'),
        const Locale('es'),
        const Locale('fr'),
        const Locale('ja'),
        const Locale('ko'),
        const Locale('ru'),
        const Locale('zh', 'CN'),
      ];
      for (final locale in locales) {
        final l = await AppLocalizations.load(locale);
        final body = l.tutorialBody3;
        expect(
          body,
          isNot(contains(r'\n')),
          reason: '$locale must not render a literal backslash-n',
        );
        expect(
          body.split('\n\n'),
          hasLength(2),
          reason: '$locale must keep the example as its own paragraph',
        );
      }
    },
  );

  test(
    'stages 7 and 8 explain holding the bolt and measurement options in all locales',
    () async {
      final markers = <Locale, ({String hold, String delay})>{
        const Locale('en'): (
          hold: 'Holding the lightning button',
          delay: 'delay to servers',
        ),
        const Locale('ru'): (
          hold: 'Удержание кнопки молнии',
          delay: 'задержка до серверов',
        ),
        const Locale('es'): (
          hold: 'Mantener pulsado el botón del rayo',
          delay: 'latencia de los servidores',
        ),
        const Locale('fr'): (
          hold: 'Maintenir le bouton éclair',
          delay: 'latence des serveurs',
        ),
        const Locale('ja'): (hold: '稲妻ボタンを長押し', delay: '遅延の測定方法'),
        const Locale('ko'): (hold: '번개 버튼을 길게', delay: '서버 지연 측정'),
        const Locale('zh', 'CN'): (hold: '长按闪电按钮', delay: '服务器延迟测量方式'),
      };
      final stage8 = tutorialSteps.firstWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      for (final entry in markers.entries) {
        final l = await AppLocalizations.load(entry.key);
        expect(
          stage8.body(l),
          contains(entry.value.hold),
          reason: '${entry.key} long press',
        );
        expect(
          stage8.body(l),
          contains(entry.value.delay),
          reason: '${entry.key} measurement options',
        );
        expect(
          l.tutorialBody7Hold,
          contains(entry.value.delay),
          reason: '${entry.key} practice',
        );
        final firstInstruction = l.tutorialServerListHint.split('\n').first;
        expect(
          l.tutorialServerListHint.split(firstInstruction),
          hasLength(2),
          reason: '${entry.key} must not repeat the first-filter instruction',
        );
      }
    },
  );

  test(
    'the access lesson guidance is localized with accurate Allow wording',
    () async {
      final en = await AppLocalizations.load(const Locale('en'));
      expect(en.tutorialAccessHint, contains('Smart selection'));
      expect(en.tutorialAccessHint, contains('ONLY for the selected apps'));
      expect(en.tutorialAccessHint.split('\n'), hasLength(3));
      expect(en.tutorialBody10, contains('ONLY the selected apps'));
      expect(en.tutorialBody10, isNot(contains('Tick the regions')));

      final ru = await AppLocalizations.load(const Locale('ru'));
      expect(ru.tutorialAccessHint, contains('Умный выбор'));
      expect(ru.tutorialAccessHint, contains('ТОЛЬКО выбранные приложения'));
      expect(ru.tutorialAccessHint, contains('Разрешить'));
      expect(ru.tutorialAccessHint, contains('Запретить'));
      expect(ru.tutorialAccessHint.split('\n'), hasLength(3));
      expect(ru.tutorialBody10, contains('ТОЛЬКО выбранные приложения'));

      final zh = await AppLocalizations.load(const Locale('zh', 'CN'));
      expect(zh.tutorialAccessHint, contains('智能选择'));
      expect(zh.tutorialAccessHint, contains('Allow'));
      expect(zh.tutorialAccessHint, contains('Deny'));
      expect(zh.tutorialAccessHint.split('\n'), hasLength(3));
      expect(zh.tutorialBody10, contains('Allow'));
    },
  );

  test(
    'the original switch lesson explains the network in every shipped locale',
    () async {
      for (final locale in const [
        Locale('en'),
        Locale('ru'),
        Locale('zh', 'CN'),
        Locale('es'),
        Locale('fr'),
        Locale('ja'),
        Locale('ko'),
      ]) {
        final l = await AppLocalizations.load(locale);
        expect(l.tutorialBody1, isNotEmpty, reason: '$locale');
        expect(l.tutorialBody1Chips, isNotEmpty, reason: '$locale');
      }
      final ru = await AppLocalizations.load(const Locale('ru'));
      expect(ru.tutorialBody1, contains('Сеть Порталов'));
      expect(ru.tutorialBody1Chips, isNotEmpty);
    },
  );

  test(
    'stage 6 reads the phone copy on mobile and the desktop copy on desktop',
    () async {
      expect(tutorialVersion, 69);
      final step = tutorialSteps.firstWhere((s) => s.number == 6);
      expect(step.number, 6);

      final ru = await AppLocalizations.load(const Locale('ru'));

      const ruMobile =
          'Нажмите на портал, чтобы начать подключение.\n\nЕсли приложение запросит разрешение на поиск устройств рядом, оно нужно для автоматической паузы подключения при входе в выбранную сеть Wi-Fi.\n\nPortal можно использовать и на поддерживаемых роутерах. Ссылки на проект — в разделе «О программе».';
      const ruDesktop =
          'Нажмите на портал, чтобы начать подключение.\n\nPortal можно использовать и на поддерживаемых роутерах. Ссылки на проект — в разделе «О программе».';
      const enMobile =
          'Tap the portal to start connecting.\n\nIf the app asks for permission to find nearby devices, it is needed to pause the connection automatically when you join the selected Wi-Fi network.\n\nPortal also works on supported routers. Project links are in the About section.';
      const enDesktop =
          'Click the portal to start connecting.\n\nPortal also works on supported routers. Project links are in the About section.';

      final original = tutorialStage6IsMobile;
      addTearDown(() => tutorialStage6IsMobile = original);

      tutorialStage6IsMobile = () => true;
      expect(step.body(ru), ruMobile);
      tutorialStage6IsMobile = () => false;
      expect(step.body(ru), ruDesktop);

      final en = await AppLocalizations.load(const Locale('en'));
      tutorialStage6IsMobile = () => true;
      expect(step.body(en), enMobile);
      tutorialStage6IsMobile = () => false;
      expect(step.body(en), enDesktop);
    },
  );

  test(
    'all seven locales carry three mobile and two desktop paragraphs for stage 6',
    () async {
      final step = tutorialSteps.firstWhere((s) => s.number == 6);
      // Permission tokens that appear on the phone's extra paragraph and never on the desktop.
      final permissionMarkers = <Locale, String>{
        const Locale('en'): 'permission',
        const Locale('ru'): 'разрешение',
        const Locale('es'): 'permiso',
        const Locale('fr'): 'autorisation',
        const Locale('ja'): '許可',
        const Locale('ko'): '권한',
        const Locale('zh', 'CN'): '权限',
      };
      final original = tutorialStage6IsMobile;
      addTearDown(() => tutorialStage6IsMobile = original);

      for (final entry in permissionMarkers.entries) {
        final l = await AppLocalizations.load(entry.key);

        tutorialStage6IsMobile = () => true;
        final mobile = step.body(l);
        expect(
          mobile.split('\n\n'),
          hasLength(3),
          reason: '${entry.key} mobile paragraphs',
        );
        expect(mobile, contains('Wi-Fi'), reason: '${entry.key} mobile Wi-Fi');
        expect(
          mobile,
          contains(entry.value),
          reason: '${entry.key} mobile permission',
        );

        tutorialStage6IsMobile = () => false;
        final desktop = step.body(l);
        expect(
          desktop.split('\n\n'),
          hasLength(2),
          reason: '${entry.key} desktop paragraphs',
        );
        expect(
          desktop,
          isNot(contains('Wi-Fi')),
          reason: '${entry.key} desktop no Wi-Fi',
        );
        expect(
          desktop,
          isNot(contains(entry.value)),
          reason: '${entry.key} desktop no permission',
        );
      }
    },
  );

  test('stage 6 is the only step whose body depends on the platform', () async {
    final en = await AppLocalizations.load(const Locale('en'));
    final step = tutorialSteps.firstWhere((s) => s.number == 6);
    expect(step.title(en), en.tutorialTitle6);

    final original = tutorialStage6IsMobile;
    addTearDown(() => tutorialStage6IsMobile = original);

    for (final s in tutorialSteps.where((s) => s.number != 6)) {
      tutorialStage6IsMobile = () => true;
      final asMobile = s.body(en);
      tutorialStage6IsMobile = () => false;
      final asDesktop = s.body(en);
      expect(
        asMobile,
        asDesktop,
        reason: 'step ${s.number} must not split by platform',
      );
    }

    tutorialStage6IsMobile = () => true;
    final mobile = step.body(en);
    tutorialStage6IsMobile = () => false;
    final desktop = step.body(en);
    expect(mobile, isNot(desktop));
  });
}
