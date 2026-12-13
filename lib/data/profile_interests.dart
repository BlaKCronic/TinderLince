const profileInterestOptions = [
  'Lectura',
  'Música',
  'Cine y series',
  'Videojuegos',
  'Deportes',
  'Gimnasio',
  'Cocina',
  'Fotografía',
  'Viajar',
  'Senderismo',
  'Baile',
  'Arte y dibujo',
  'Tecnología',
  'Mascotas',
  'Café',
  'Voluntariado',
  'Naturaleza',
  'Juegos de mesa',
  'Aprender idiomas',
  'Escritura',
  'Moda',
  'Jardinería',
];

const maxProfileInterests = 8;

String normalizeProfileInterest(String interest) =>
    interest.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

List<String> profileInterestsFrom(
  Map<String, dynamic> profile, {
  Map<String, String> legacyInterestNames = const {},
}) {
  final interests = <String>[];
  final seen = <String>{};

  for (final field in ['intereses', 'pasatiempos']) {
    final values = profile[field];
    if (values is! List) continue;

    for (final rawValue in values.whereType<String>()) {
      final value =
          (field == 'intereses'
                  ? legacyInterestNames[rawValue] ?? rawValue
                  : rawValue)
              .trim()
              .replaceAll(RegExp(r'\s+'), ' ');
      final normalized = normalizeProfileInterest(value);
      if (normalized.isNotEmpty && seen.add(normalized)) {
        interests.add(value);
      }
    }
  }

  return interests;
}
