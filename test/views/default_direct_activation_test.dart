import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/views.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  for (final name in ['RU filter', 'Video filter', 'Custom filter']) {
    testWidgets('list power activates saved DIRECT for $name despite old core pick',
        (tester) async {
      final profile = Profile.normal().copyWith(
        currentGroupName: name,
        selectedMap: {name: 'DIRECT'},
      );
      final group = Group(
        name: name,
        type: GroupType.Selector,
        hidden: false,
        now: 'Server A',
        all: const [
          Proxy(name: 'Auto pool', type: 'URLTest'),
          Proxy(name: 'Server A', type: 'ss'),
          Proxy(name: 'DIRECT', type: 'Direct'),
        ],
      );
      final container = ProviderContainer(overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        currentGroupsStateProvider.overrideWithValue(GroupsState(value: [group])),
        groupsProvider.overrideWithValue([group]),
      ]);
      globalState.container = container;
      try {
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: const TestApp(locale: Locale('en'), child: ProxiesView()),
        ));
        container.read(proxiesStyleSettingProvider.notifier).update(
              (state) => state.copyWith(type: ProxiesType.list),
            );
        await tester.pumpAndSettle();
        expect(container.read(selectedProxyNameProvider(name)), 'DIRECT');
        await tester.tap(find.byTooltip('Back into the portal'));
        await tester.pump();
        expect(container.read(currentProfileProvider)?.selectedMap[name], 'Auto pool');

        // Reproduce opening the tutorial after an earlier on/off interaction:
        // its mode simulation resets bypass state, not the saved DIRECT choice.
        await tester.tap(find.byIcon(Icons.power_settings_new));
        await tester.pump();
        expect(container.read(currentProfileProvider)?.selectedMap[name], 'DIRECT');
        container.read(patchClashConfigProvider.notifier).update(
              (state) => state.copyWith(mode: Mode.global),
            );
        await tester.pump();
        container.read(patchClashConfigProvider.notifier).update(
              (state) => state.copyWith(mode: Mode.rule),
            );
        await tester.pump();
        await tester.tap(find.byIcon(Icons.power_settings_new));
        await tester.pump();
        expect(container.read(currentProfileProvider)?.selectedMap[name], 'Auto pool',
            reason: 'A prior pending pick cannot turn the next enable into disable');
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      }
    });
  }
}
