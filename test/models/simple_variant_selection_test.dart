import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

SubscriptionVariant _variant(
  String id,
  int count, {
  SimplePortalFormat format = SimplePortalFormat.xray,
}) => SubscriptionVariant(
  id: id,
  format: format,
  userAgent: 'ua-$id',
  serverCount: count,
);

void main() {
  test('the greatest runnable variant is the first-import default', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: [
        _variant('xray-0', 3),
        _variant('xray-1', 9),
        _variant('xray-2', 5),
      ],
    );

    expect(profile.simpleVariantFor(null)?.id, 'xray-1');
  });

  test('a chosen variant id resolves to that variant', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: [_variant('xray-0', 3), _variant('xray-1', 9)],
    );

    expect(profile.simpleVariantFor('xray-0')?.id, 'xray-0');
  });

  test('a deleted selected variant is not silently replaced', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: [_variant('xray-0', 3), _variant('xray-1', 9)],
    );

    expect(profile.simpleVariantFor('xray-deleted'), isNull);
  });

  test('a runnable variant wins over a zero-server variant', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: [_variant('xray-0', 0), _variant('xray-1', 2)],
    );

    expect(profile.simpleVariantFor(null)?.id, 'xray-1');
  });

  test('a legacy profile without variants resolves to null', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub');
    expect(profile.simpleVariantFor(null), isNull);
  });

  test('a non-xray variant is not offered as a Simple xray choice', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: [
        _variant('wg-0', 7, format: SimplePortalFormat.wireguard),
      ],
    );

    expect(profile.simpleVariantFor(null), isNull);
  });

  test('the initial default compares all supported Simple protocols', () {
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: [
        _variant('xray-0', 3),
        _variant('wireguard-0', 7, format: SimplePortalFormat.wireguard),
        _variant('amneziawg-0', 5, format: SimplePortalFormat.amneziawg),
      ],
    );
    expect(profile.bestSimpleVariant()?.id, 'wireguard-0');
    expect(
      profile
          .simpleVariantFor('wireguard-0', format: SimplePortalFormat.wireguard)
          ?.id,
      'wireguard-0',
    );
    expect(profile.simpleVariantFor('wireguard-0'), isNull);
  });
}
