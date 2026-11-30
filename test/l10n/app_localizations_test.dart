import 'package:fl_clash/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('load resolves accessors for every supported locale', () async {
    for (final locale in AppLocalizations.delegate.supportedLocales) {
      final appLocalizations = await AppLocalizations.load(locale);

      expect(AppLocalizations.current, same(appLocalizations));
      expect(appLocalizations.dashboard, isNotEmpty);
      expect(appLocalizations.proxies, isNotEmpty);
      expect(appLocalizations.settings, isNotEmpty);
      expect(appLocalizations.secondsCount(30), contains('30'));
      expect(appLocalizations.geoUpdated('geoip'), contains('geoip'));
    }
  });

  test('the thirty-second warning is present in every supported locale', () async {
    for (final locale in AppLocalizations.delegate.supportedLocales) {
      final appLocalizations = await AppLocalizations.load(locale);
      expect(appLocalizations.autoPingThirtyConfirm, isNotEmpty);
      expect(appLocalizations.autoPingThirtyConfirm, contains('30'));
      expect(appLocalizations.autoPingThirtyAccept, isNotEmpty);
      expect(appLocalizations.autoPingThirtyCancel, isNotEmpty);
    }
  });

  test('the Russian thirty-second warning uses the owner\'s words', () async {
    final ru = await AppLocalizations.load(const Locale('ru'));
    expect(
      ru.autoPingThirtyConfirm,
      'Энергопотребление может сильно увеличиться, вы уверены что хотите '
      'тестировать все сервера каждые 30 секунд?',
    );
    expect(ru.autoPingThirtyAccept, 'Я ПОНЯЛ');
    expect(ru.autoPingThirtyCancel, 'НЕ НАДО');
  });

  test('Network subscription hint is actionable in Russian and English', () async {
    final ru = await AppLocalizations.load(const Locale('ru'));
    expect(ru.networkSubscriptionNeeded, contains('сплит-туннелей'));
    expect(ru.networkSubscriptionNeeded, contains('у нас'));
    final en = await AppLocalizations.load(const Locale('en'));
    expect(en.networkSubscriptionNeeded, contains('Split tunnelling'));
  });

  test('delegate recognizes only supported locales', () {
    expect(AppLocalizations.delegate.isSupported(const Locale('en')), isTrue);
    expect(AppLocalizations.delegate.isSupported(const Locale('de')), isFalse);
    expect(
      AppLocalizations.delegate.shouldReload(AppLocalizations.delegate),
      isFalse,
    );
  });
}
