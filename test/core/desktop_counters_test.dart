import 'package:fl_clash/core/desktop/xray_child.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('paired snapshot handles order, omitted zero and string int64', () {
    const prefix = 'inbound>>>portal-inlet>>>traffic>>>';
    final rows = [
      {'name': '${prefix}downlink'},
      {'name': '${prefix}uplink', 'value': '4294967297'},
    ];
    expect(DesktopXrayChild.decodeCounters({'stat': rows}), (4294967297, 0));
    rows.removeLast();
    expect(DesktopXrayChild.decodeCounters({'stat': rows}), isNull);
  });
}
