import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/forwarding_consent.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/preferences.dart';
import '../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => mockPreferences());
  for (final remember in [false, true]) {
    for (final choice in {
      'routes': 'Временные маршруты',
      'disable': 'Отключить шаринг',
      'cancel': 'Отмена',
    }.entries) {
      testWidgets('${choice.key} remember=$remember', (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        globalState.container = container;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: globalState.navigatorKey,
              locale: const Locale('ru'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                AppUiLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.delegate.supportedLocales,
              builder: (context, child) => wrapAppScopes(context, child!),
              home: const SizedBox(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final calls = <String>[];
        var probe = 0;
        Future<Map<String, dynamic>> rpc(String action, String nonce) async {
          if (action == 'probe') {
            return {
              'code': 'forwarding_consent',
              'interface': 'WAN',
              'scope': 'uplink-13',
              'nonce': 'nonce-${++probe}',
            };
          }
          if (nonce != 'nonce-$probe') throw StateError('stale challenge');
          calls.add(action);
          return {'code': 'ready'};
        }

        Future<bool> start() => WindowsTunConsent().prepare(rpc, () => true);
        final first = start();
        await tester.pumpAndSettle();
        expect(find.textContaining('WAN'), findsOneWidget);
        expect(find.textContaining('после остановки'), findsOneWidget);
        expect(find.textContaining('раздача интернета'), findsOneWidget);
        expect(find.text('Больше не спрашивать'), findsOneWidget);
        expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
        if (remember) {
          await tester.tap(find.text('Больше не спрашивать'));
          await tester.pumpAndSettle();
        }
        expect(calls, isEmpty);
        await tester.tap(find.text(choice.value));
        await tester.pumpAndSettle();
        final cancel = choice.key == 'cancel';
        expect(await first, !cancel);
        expect(calls, cancel ? isEmpty : [choice.key]);
        final again = start();
        await tester.pumpAndSettle();
        if (remember && !cancel) {
          expect(find.byType(Checkbox), findsNothing);
          expect(await again, isTrue);
          expect(calls, [choice.key, choice.key]);
        } else {
          expect(find.text('Отмена'), findsOneWidget);
          await tester.tap(find.text('Отмена'));
          await tester.pumpAndSettle();
          expect(await again, isFalse);
        }
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }
  }
}
