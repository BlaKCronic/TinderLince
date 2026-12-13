import 'package:flutter_test/flutter_test.dart';
import 'package:tinder_lince/data/profile_interests.dart';

void main() {
  group('profileInterestsFrom', () {
    test('merges current interests with legacy hobbies without duplicates', () {
      final interests = profileInterestsFrom({
        'intereses': [' Cine y series ', 'Música'],
        'pasatiempos': ['cine y SERIES', 'Lectura'],
      });

      expect(interests, ['Cine y series', 'Música', 'Lectura']);
    });

    test('resolves legacy interest ids when their catalog labels exist', () {
      final interests = profileInterestsFrom(
        {
          'intereses': ['music_id'],
          'pasatiempos': ['Música'],
        },
        legacyInterestNames: {'music_id': 'Música'},
      );

      expect(interests, ['Música']);
    });

    test('ignores malformed and blank legacy values', () {
      final interests = profileInterestsFrom({
        'intereses': ['  ', 12],
        'pasatiempos': 'Lectura',
      });

      expect(interests, isEmpty);
    });
  });
}
