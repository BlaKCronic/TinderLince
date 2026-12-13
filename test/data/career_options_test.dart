import 'package:flutter_test/flutter_test.dart';
import 'package:tinder_lince/data/career_options.dart';

void main() {
  group('normalizeCampusCareer', () {
    test('normalizes unaccented career values to catalog labels', () {
      expect(normalizeCampusCareer('Gestion'), 'Gestión');
      expect(normalizeCampusCareer('Mecatronica'), 'Mecatrónica');
      expect(normalizeCampusCareer('Electronica'), 'Electrónica');
      expect(normalizeCampusCareer('Bioquimica'), 'Bioquímica');
    });

    test('maps the former Amin abbreviation to Administración', () {
      expect(normalizeCampusCareer('Amin'), 'Administración');
    });

    test('preserves an unknown legacy value for backward compatibility', () {
      expect(normalizeCampusCareer('Otra carrera'), 'Otra carrera');
      expect(normalizeCampusCareer(null), '');
    });
  });
}
