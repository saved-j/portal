import 'dart:convert';

import 'package:fl_clash/core/wireguard_import.dart';
import 'package:fl_clash/core/subscription_formats.dart';
import 'package:test/test.dart';

void main() {
  final privateKey = base64Encode(List<int>.filled(32, 1));
  final publicKey = base64Encode(List<int>.filled(32, 2));
  final sharedKey = base64Encode(List<int>.filled(32, 3));

  String conf(String extras) =>
      '''
[Interface]
PrivateKey = $privateKey
Address = 10.9.0.2/32, fd00::2/128
DNS = 10.9.0.1, 2001:db8::53
MTU = 1280
ListenPort = 51821
$extras
[Peer]
PublicKey = $publicKey
PresharedKey = $sharedKey
Endpoint = [2001:db8::1]:51820
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
''';

  test('standard WireGuard fields survive in the core proxy and profile', () {
    final proxy = parseWireGuardConf(conf(''), name: 'Synthetic');
    expect(proxy, containsPair('type', 'wireguard'));
    expect(proxy, containsPair('private-key', privateKey));
    expect(proxy, containsPair('public-key', publicKey));
    expect(proxy, containsPair('pre-shared-key', sharedKey));
    expect(proxy, containsPair('server', '2001:db8::1'));
    expect(proxy, containsPair('port', 51820));
    expect(proxy, containsPair('ip', '10.9.0.2/32'));
    expect(proxy, containsPair('ipv6', 'fd00::2/128'));
    expect(proxy, containsPair('dns', ['10.9.0.1', '2001:db8::53']));
    expect(proxy, containsPair('mtu', 1280));
    expect(proxy, containsPair('allowed-ips', ['0.0.0.0/0', '::/0']));
    expect(proxy, containsPair('persistent-keepalive', 25));
    final document =
        jsonDecode(wireGuardProfileYaml(conf(''), name: 'Synthetic')) as Map;
    expect((document['proxies'] as List).single, proxy);
    expect(document['rules'], ['MATCH,GLOBAL']);
    final reserved =
        jsonDecode(wireGuardProfileYaml(conf(''), name: 'GLOBAL')) as Map;
    expect((reserved['proxies'] as List).single['name'], 'WireGuard');
  });

  test('AmneziaWG legacy and 3.1 settings are mapped without dropping fields', () {
    final legacy = parseWireGuardConf(
      conf(
        'JC=3\nJmin=20\nJmax=50\nS1=10\nS2=20\nH1=111\nH2=222\nH3=333\nH4=444\nI1=<b 0x01>\nVersion=1.5',
      ),
    );
    final legacyOptions = legacy['amnezia-wg-option'] as Map;
    expect(legacyOptions['version'], 1);
    expect(legacyOptions['jc'], 3);
    expect(legacyOptions['i1'], '<b 0x01>');
    final v2 = parseWireGuardConf(conf('Version=2\nH1=100-200\nS3=30\nS4=40'));
    final v2Options = v2['amnezia-wg-option'] as Map;
    expect(v2Options['version'], 2);
    expect(v2Options['h1'], '100-200');
    expect(v2Options['s4'], 40);
    final v3 = parseWireGuardConf(
      conf(
        'Version=3.1\nHeaderProtectionKey=$publicKey\nContentPaddingAddition=1\nRandomTrailers=true\nDisableCookies=1',
      ),
    );
    final options = v3['amnezia-wg-option'] as Map;
    expect(options['version'], 3);
    expect(options['header-protection-key'], publicKey);
    expect(options['random-trailers'], true);
    expect(options['disable-cookies'], true);
  });

  test('incomplete and unsupported configurations fail closed', () {
    expect(
      () => parseWireGuardConf(conf('').replaceAll('PublicKey', 'OtherKey')),
      throwsFormatException,
    );
    expect(
      () => parseWireGuardConf(conf('PostUp = command')),
      throwsFormatException,
    );
    expect(() => parseWireGuardConf(conf('Version=4')), throwsFormatException);
    expect(
      () => parseWireGuardConf(conf('').replaceAll('51820', '0')),
      throwsFormatException,
    );
    expect(
      () => parseWireGuardConf(conf('Version=3\nJ1=legacy')),
      throwsFormatException,
    );
  });

  test('remote INI is converted only when its WireGuard shape is complete', () {
    final standard = wireGuardSubscriptionYaml(conf(''), name: 'Remote');
    expect((jsonDecode(standard!) as Map)['proxies'], hasLength(1));
    final amnezia = wireGuardSubscriptionYaml(conf('Version=3.1\nJC=3'));
    expect(
      ((jsonDecode(amnezia!) as Map)['proxies'] as List).single,
      containsPair('amnezia-wg-option', isNotNull),
    );
    expect(wireGuardSubscriptionYaml(''), isNull);
    expect(wireGuardSubscriptionYaml('[Interface] is a heading'), isNull);
    expect(
      () => wireGuardSubscriptionYaml('[Interface]\nPrivateKey = $privateKey'),
      throwsFormatException,
    );
    expect(
      () => wireGuardSubscriptionYaml(
        conf('').replaceAll('PublicKey', 'OtherKey'),
      ),
      throwsFormatException,
    );
  });

  test('Xray format detection only advertises runnable link lists', () {
    expect(detectFormat('vless://id@synthetic.example:443#Node'), SubscriptionFormat.xray);
    for (final scheme in ['vmess', 'trojan', 'ss', 'ssr', 'anytls', 'hysteria2', 'tuic']) {
      expect(detectFormat('$scheme://synthetic'), isNull);
    }
    expect(
      detectFormat('vless://id@synthetic.example:443#Node\nvmess://other'),
      isNull,
    );
  });
}
