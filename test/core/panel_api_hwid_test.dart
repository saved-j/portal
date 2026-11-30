import 'package:fl_clash/core/panel_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'panel resolver keeps device identity beside its client format',
    () async {
      Map<String, String>? seen;
      final api = PanelApi(
        subscriptionUrl: 'https://example.invalid/subscription/token',
        get: (_, headers) async {
          seen = headers;
          return null;
        },
      );
      await api.fetch(
        headers: const {
          'x-hwid': 'PortalDuo @ vivo v2454da',
          'x-device-os': 'Android',
        },
      );
      expect(seen, containsPair('x-hwid', 'PortalDuo @ vivo v2454da'));
      expect(seen, containsPair('User-Agent', 'Incy/3.9.9'));
    },
  );
}
