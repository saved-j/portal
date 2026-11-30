import 'dart:convert';

import 'package:fl_clash/core/subscription_formats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('clash yaml is recognised by its proxies list', () {
    expect(
      detectFormat('proxies:\n  - name: a\n    type: vless\nproxy-groups: []\nrules: []\n'),
      SubscriptionFormat.mihomo,
    );
  });

  test('only complete VLESS link lists are recognised as the xray format', () {
    expect(
      detectFormat('vless://uuid@host:443?type=ws#node\n'),
      SubscriptionFormat.xray,
    );
    expect(
      detectFormat('vless://uuid@host:443?type=ws#node\nvmess://abc\n'),
      isNull,
    );
  });

  test('base64 share links are decoded before deciding', () {
    final inner = 'vless://uuid@host:443?type=ws#node\n';
    final encoded = base64Encode(utf8.encode(inner));
    expect(detectFormat(encoded), SubscriptionFormat.xray);
  });

  test('an error page is not a subscription, however green the light would look', () {
    expect(detectFormat('Подписка временно недоступна'), isNull);
    expect(detectFormat('<html><body>502 Bad Gateway</body></html>'), isNull);
    expect(detectFormat('{"error":"not found"}'), isNull);
    expect(detectFormat(''), isNull);
  });

  test('a port-only clash config still counts as the engine format', () {
    expect(detectFormat('port: 7890\nmode: rule\n'), SubscriptionFormat.mihomo);
  });

  // A panel may answer the mihomo name with an Xray client config. Its key set happens to
  // match the loose Clash test (a line starting with `proxies:`), and reading it as the
  // engine's format let it replace a working profile with a document the engine cannot run.
  test('an Xray client config is not read as the engine format', () {
    const config =
        '[{"inbounds":[{"port":10808,"protocol":"socks"}],'
        '"outbounds":[{"tag":"node","protocol":"vless",'
        '"settings":{"vnext":[{"address":"a.example","port":443,'
        '"users":[{"id":"u"}]}]}}],'
        '"remarks":"Эстония","meta":{"serverDescription":"Максимальная скорость"}}]';
    expect(detectFormat(config), SubscriptionFormat.xray);
  });

  test('a client config is told apart from a link list', () {
    const config =
        '[{"inbounds":[{"port":10808,"protocol":"socks"}],'
        '"outbounds":[{"tag":"node","protocol":"vless","settings":{}}]}]';
    expect(isClientConfig(config), isTrue);
    expect(isClientConfig('vless://u@a:443#x'), isFalse);
    expect(isClientConfig('proxies:\n  - name: a\n    type: socks5\n'), isFalse);
  });

  test('each format asks with its own user-agent', () {
    expect(subscriptionUserAgents[SubscriptionFormat.mihomo], contains('mihomo'));
    expect(subscriptionUserAgents[SubscriptionFormat.xray], isNot(contains('mihomo')));
  });
}
