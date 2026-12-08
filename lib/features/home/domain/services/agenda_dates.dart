import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

class AgendaDates {
  static final bool _initialized = _initialize();

  static bool _initialize() {
    zones.initializeTimeZones();
    return true;
  }

  static tz.Location _location(String name) {
    if (_initialized) return tz.getLocation(name);
    throw StateError('Agenda time zones could not be loaded.');
  }

  static DateTime wallTime(DateTime instant, String zone) {
    final time = tz.TZDateTime.from(instant, _location(zone));
    return DateTime.utc(
      time.year,
      time.month,
      time.day,
      time.hour,
      time.minute,
      time.second,
      time.millisecond,
      time.microsecond,
    );
  }

  static DateTime instant(DateTime wall, String zone) => tz.TZDateTime(
    _location(zone),
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
    wall.millisecond,
    wall.microsecond,
  ).toUtc();

  static DateTime day(DateTime date, [int offset = 0]) =>
      DateTime.utc(date.year, date.month, date.day + offset);

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String clockTime(DateTime date, {bool showPeriod = true}) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    if (!showPeriod) return '$hour:$minute';
    if (date.hour == 12 && date.minute == 0) return '$hour:$minute m.';
    return '$hour:$minute ${date.hour < 12 ? 'a.m.' : 'p.m.'}';
  }

  static String clockRange(DateTime start, DateTime end) {
    final samePeriod =
        start.hour ~/ 12 == end.hour ~/ 12 &&
        (end.hour != 12 || end.minute != 0);
    return '${clockTime(start, showPeriod: !samePeriod)} - ${clockTime(end)}';
  }
}
