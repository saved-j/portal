import 'package:fl_clash/features/connection/tracker_info_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only an exit may supply the country hint', () {
    expect(routeExitLabel(['DIRECT', '🇫🇷 group'], ru: true), 'Напрямую');
    expect(routeExitLabel(['node', '🇫🇷 group'], ru: true), contains('неизвестна'));
    expect(routeExitLabel(['🇱🇻 node'], ru: true), contains('LV'));
    expect(routeExitLabel([], ru: false), 'Unknown route');
    // Other providers name nodes without a flag: Russian or English words.
    expect(routeExitLabel(['Germany · YouTube'], ru: true), contains('DE'));
    expect(routeExitLabel(['Германия · Ютуб'], ru: true), contains('DE'));
    expect(routeExitLabel(['🇪🇪 Эстония'], ru: true), contains('EE'));
    expect(routeExitLabel(['Node Amsterdam'], ru: false),
        contains('country unknown'));
  });
}
