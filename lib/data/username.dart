String normalizeUsername(String value) {
  return value.trim().replaceFirst(RegExp(r'^@'), '').toLowerCase();
}

bool isValidUsername(String value) {
  return RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(normalizeUsername(value));
}
