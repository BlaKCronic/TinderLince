const campusCareerOptions = <String>[
  'Sistemas',
  'Industrial',
  'Administración',
  'Gestión',
  'Bioquímica',
  'Química',
  'Mecatrónica',
  'Mecánica',
  'Electrónica',
  'Ambiental',
  'Semiconductores',
  'Biomédica',
];

String normalizeCampusCareer(String? value) {
  final normalized = (value ?? '')
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  if (normalized == 'amin' || normalized == 'admin') {
    return 'Administración';
  }

  for (final career in campusCareerOptions) {
    final normalizedCareer = career
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (normalized == normalizedCareer) return career;
  }

  return value?.trim() ?? '';
}
