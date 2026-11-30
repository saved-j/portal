import 'dart:convert';
import 'dart:typed_data';

import 'package:fl_clash/core/subscription_content.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(String body) => Uint8List.fromList(utf8.encode(body));

void main() {
  group('classifySubscriptionContent', () {
    test('a blank or tiny body is empty', () {
      expect(classifySubscriptionContent(_bytes('')), SubscriptionContent.empty);
      expect(
        classifySubscriptionContent(_bytes('   \n  ')),
        SubscriptionContent.empty,
      );
      expect(
        classifySubscriptionContent(_bytes('proxies: []')),
        SubscriptionContent.empty,
      );
    });

    test('an HTML error page is empty, not a subscription', () {
      const body = '''
<!DOCTYPE html>
<html><head><title>502 Bad Gateway</title></head>
<body><h1>502</h1></body></html>
''';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.empty,
      );
    });

    test('a mihomo config with nodes is usable', () {
      const body = '''
proxies:
  - name: de-3
    type: ss
    server: de-3.example.com
    port: 443
proxy-groups:
  - name: select
    type: select
    proxies: [de-3]
''';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.usable,
      );
    });

    test('a mihomo config with only remote providers is usable', () {
      const body = '''
proxy-providers:
  back:
    type: http
    url: https://panel.example.com/provider
    path: ./providers/back.yaml
''';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.usable,
      );
    });

    test('a zero-node mihomo config is effectively empty', () {
      const body = 'proxies: [] # refreshed by the panel\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.empty,
      );
    });

    test('a share-link list is usable', () {
      const body = 'vless://uuid@host.example.com:443?type=tcp#node\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.usable,
      );
    });

    test('an xray link that decodes to no node is empty', () {
      const body = 'vless://\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.empty,
      );
    });

    test('an xray config with no outbounds is empty', () {
      const body = '{"inbounds": []}\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.empty,
      );
    });

    test('an xray client config with an outbound is usable', () {
      const body = '{"outbounds": [{"protocol": "vless", "settings": '
          '{"vnext": [{"address": "host.example.com", "port": 443, '
          '"users": [{"id": "uuid"}]}]}}]}\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.usable,
      );
    });

    test('an age-encrypted blob is unknown, not empty', () {
      const body =
          'age-encryption.org/v1\n-> X25519 AAAAA\nbinary ciphertext here\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.unknown,
      );
    });

    test('a raw WireGuard file is unknown, not empty', () {
      const body = '''
[Interface]
PrivateKey = ABC
Address = 10.0.0.2/32

[Peer]
PublicKey = DEF
Endpoint = 1.2.3.4:51820
''';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.unknown,
      );
    });

    test('unreadable non-format content is empty', () {
      const body = 'this is not a subscription at all, just some words\n';
      expect(
        classifySubscriptionContent(_bytes(body)),
        SubscriptionContent.empty,
      );
    });
  });
}
