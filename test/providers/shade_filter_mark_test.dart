import 'package:fl_clash/providers/state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shadeFilterMark', () {
    test('keeps the leading flag of a filter name', () {
      expect(shadeFilterMark('🇩🇪 Germany'), '🇩🇪');
      expect(shadeFilterMark('🇷🇺 впн-мейн'), '🇷🇺');
    });

    test('returns no mark, never a first letter, for a flagless filter', () {
      expect(shadeFilterMark('впн-мейн'), '');
      expect(shadeFilterMark('Auto'), '');
      expect(shadeFilterMark('V'), '');
      expect(shadeFilterMark(''), '');
    });
  });

  group('shadeShowsFilterIcon', () {
    test('a flagless selected filter shows the generic icon and no letter', () {
      final mark = shadeFilterMark('впн-мейн');
      expect(mark, isEmpty, reason: 'no first letter "V" in the shade');
      expect(
        shadeShowsFilterIcon(
          isGlobal: false,
          activeGroup: 'впн-мейн',
          mark: mark,
        ),
        isTrue,
        reason: 'the generic filter icon replaces the letter',
      );
    });

    test('a flagged filter keeps its flag and shows no generic icon', () {
      final mark = shadeFilterMark('🇩🇪 Germany');
      expect(mark, '🇩🇪');
      expect(
        shadeShowsFilterIcon(
          isGlobal: false,
          activeGroup: '🇩🇪 Germany',
          mark: mark,
        ),
        isFalse,
      );
    });

    test('the simple portal and a missing filter show no icon', () {
      expect(
        shadeShowsFilterIcon(isGlobal: true, activeGroup: 'впн-мейн', mark: ''),
        isFalse,
      );
      expect(
        shadeShowsFilterIcon(isGlobal: false, activeGroup: '', mark: ''),
        isFalse,
      );
    });
  });
}
