class StringFormatters {
  static int ageInYears(DateTime birth, DateTime reference) {
    final birthdayPassed =
        reference.month > birth.month ||
        (reference.month == birth.month && reference.day >= birth.day);
    return reference.year - birth.year - (birthdayPassed ? 0 : 1);
  }

  static String formatSpanishDate(DateTime date, {bool padDay = false}) {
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
    final day = date.day.toString().padLeft(padDay ? 2 : 1, '0');
    return '${months[date.month - 1]} $day, ${date.year}';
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
