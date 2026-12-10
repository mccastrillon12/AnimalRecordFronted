String? formatNotificationDate(DateTime? value, {DateTime? now}) {
  if (value == null) return null;
  final local = value.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final elapsed = current.difference(local);
  final today =
      (current.year, current.month, current.day) ==
      (local.year, local.month, local.day);
  if (today && !elapsed.isNegative) {
    if (elapsed.inMinutes < 1) return 'Hoy, ahora.';
    if (elapsed.inHours == 0) {
      final minutes = elapsed.inMinutes;
      return 'Hoy, hace $minutes ${minutes == 1 ? 'minuto' : 'minutos'}.';
    }
    final hours = elapsed.inHours;
    return 'Hoy, hace $hours ${hours == 1 ? 'hora' : 'horas'}.';
  }
  return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}.';
}
