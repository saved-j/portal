import 'dart:convert';

import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

const _testUuid = '3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce';

Profile _subscription(int id) => Profile.normal(
  label: 'Subscription $id',
  url: 'https://example.invalid/subscription/$id',
).copyWith(id: id, lastUpdateDate: DateTime.utc(2026, 1, 1));

String _happBody() => jsonEncode([
  {
    'remarks': 'Loopback node',
    'inbounds': [
      {
        'tag': 'socks',
        'protocol': 'socks',
        'listen': '127.0.0.1',
        'port': 10808,
      },
    ],
    'outbounds': [
      {
        'tag': 'proxy',
        'protocol': 'vless',
        'settings': {
          'vnext': [
            {
              'address': 'example.org',
              'port': 443,
              'users': [
                {'id': _testUuid},
              ],
            },
          ],
        },
      },
      {
        'tag': 'direct',
        'protocol': 'freedom',
        'settings': {'domainStrategy': 'AsIs'},
      },
      {
        'tag': 'loop-to-fb',
        'protocol': 'loopback',
        'settings': {'inboundTag': 'from-loop-fb'},
      },
    ],
    'routing': {
      'rules': [
        {
          'inboundTag': ['from-loop-fb'],
          'outboundTag': 'direct',
        },
      ],
      'balancers': [
        {
          'tag': 'tier1',
          'selector': ['proxy'],
          'fallbackTag': 'loop-to-fb',
        },
      ],
    },
  },
]);

void main() {
  testWidgets('a loopback Happ Xray format keeps its checkbox selectable', (
    tester,
  ) async {
    final xray = xrayHealth(_happBody());
    expect(xray.usable, isTrue);
    expect(xray.serverCount, 1);

    await tester.binding.setSurfaceSize(const Size(411, 900));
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
              profile: _subscription(14),
              groupValue: null,
              onChanged: (_) {},
              readHealth: (_) async => (
                mihomo: const FormatHealth(0, FormatProblem.missing),
                xray: xray,
                wireguard: const FormatHealth(0, FormatProblem.missing),
                amnezia: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final checkbox = tester.widget<Checkbox>(
      find.descendant(
        of: find.byKey(const Key('format-select-xray')),
        matching: find.byType(Checkbox),
      ),
    );
    expect(checkbox.onChanged, isNotNull);

    await tester.tap(find.byKey(const Key('format-info-xray')));
    await tester.pumpAndSettle();
    expect(find.text('Servers in the saved file: 1'), findsOneWidget);
    expect(
      find.text(
        'The saved file contains an incomplete or unsupported node definition.',
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
