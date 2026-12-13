String formatNumber(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final groups = <String>[];
  for (var end = digits.length; end > 0; end -= 3) {
    final start = end - 3 < 0 ? 0 : end - 3;
    groups.insert(0, digits.substring(start, end));
  }
  final joined = groups.join('.');
  return negative ? '-$joined' : joined;
}

String formatKm(int value) => '${formatNumber(value)} km';

/// Parses an odometer value with optional thousands separators, e.g. 35.820.
int? parseKilometerInput(String value) {
  final input = value.trim();
  if (RegExp(r'^\d+$').hasMatch(input)) return int.tryParse(input);
  if (!RegExp(r'^\d{1,3}(?:[., ]\d{3})+$').hasMatch(input)) return null;
  return int.tryParse(input.replaceAll(RegExp(r'[., ]'), ''));
}

/// Formats decimal quantities for Indonesian UI without changing stored data.
String formatIndonesianDecimal(String value) => value.replaceAllMapped(
  RegExp(r'(?<=\d)\.(?=\d{1,2}\s*(?:L|liter)\b)', caseSensitive: false),
  (_) => ',',
);

String? requiredNumber(String? value, String message) {
  final number = int.tryParse(value?.trim() ?? '');
  if (number == null || number < 0) return message;
  return null;
}
