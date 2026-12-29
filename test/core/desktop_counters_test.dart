import 'package:fl_clash/core/desktop/generated/stats.pb.dart';
import 'package:fl_clash/core/desktop/xray_stats_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('paired snapshot handles order, omitted zero and string int64', () {
    const prefix = 'inbound>>>portal-inlet>>>traffic>>>';
    final rows = [
      {'name': '${prefix}downlink'},
      {'name': '${prefix}uplink', 'value': '4294967297'},
    ];
    (int, int)? decode() => XrayStatsChannel.decodeCounters(
      QueryStatsResponse()..mergeFromProto3Json({'stat': rows}),
    );
    expect(decode(), (4294967297, 0));
    rows.removeLast();
    expect(decode(), isNull);
  });
}
