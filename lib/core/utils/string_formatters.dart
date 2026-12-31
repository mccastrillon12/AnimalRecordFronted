class StringFormatters {
  /// Birth dates are calendar days, even when the API adds a time and offset.
  static DateTime? parseBirthDate(String? value) =>
      parseCivilDate(value?.trim().split(RegExp(r'[Tt ]')).first);

  static DateTime? parseCivilDate(String? value) {
    if (value == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    final date = DateTime.tryParse(value);
    return date != null && date.toIso8601String().substring(0, 10) == value
        ? date
        : null;
  }

  static int ageInYears(DateTime birth, DateTime reference) {
    final birthdayPassed =
        reference.month > birth.month ||
        (reference.month == birth.month && reference.day >= birth.day);
    return reference.year - birth.year - (birthdayPassed ? 0 : 1);
  }

  static String spanishMonthName(int month) {
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    return months[month - 1];
  }

  static String formatSpanishDate(DateTime date, {bool padDay = false}) {
    final day = date.day.toString().padLeft(padDay ? 2 : 1, '0');
    return '${spanishMonthName(date.month)} $day, ${date.year}';
  }

  static String formatName(String name) {
    if (name.isEmpty) return '';

    final parts = name.trim().split(RegExp(r'\s+'));
    final formattedParts = parts.map((part) {
      if (part.isEmpty) return '';
      return part[0].toUpperCase() + part.substring(1).toLowerCase();
    });

    return formattedParts.join(' ');
  }

  static String cleanMixedIdentifier(String value) {
    if (value.contains('@')) return value.trim();
    // It's a phone number, keep digits and '+'
    return value.replaceAll(RegExp(r'[^\+0-9]'), '');
  }
}
