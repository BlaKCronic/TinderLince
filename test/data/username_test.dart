import 'package:flutter_test/flutter_test.dart';
import 'package:tinder_lince/data/username.dart';

void main() {
  group('username helpers', () {
    test('normalizes an optional @ prefix and casing', () {
      expect(normalizeUsername('  @Ana_Lince '), 'ana_lince');
    });

    test('accepts 3 to 20 letters, digits, and underscores', () {
      expect(isValidUsername('ana_01'), isTrue);
      expect(isValidUsername('ab'), isFalse);
      expect(isValidUsername('name.with.dot'), isFalse);
    });
  });
}
