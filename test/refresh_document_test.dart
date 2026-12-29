import 'dart:convert';
import 'package:fl_clash/core/refresh_content.dart';
import 'package:fl_clash/core/proxy_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validation and cache see identical nodes', () {
    for (final body in [
      'proxies: [{name: sg, server: host, port: 443}]',
      '{"proxies":[{"name":"sg","server":"host","port":443}]}',
      'proxies: [', 'proxies: []', 'proxy-providers: {}',
    ]) {
      final doc = decodeRefreshDocument(utf8.encode(body));
      expect(documentHasRefreshNodes(doc), body.contains('host'));
      expect(endpointsFromDocument(doc).keys, parseProxyEndpoints(body).keys);
    }
  });
}
