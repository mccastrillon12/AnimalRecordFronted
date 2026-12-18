import '../entities/agenda_event.dart';
import 'agenda_dates.dart';

abstract final class HomeAgenda {
  // Include midnight endings and allow for different device and calendar dates.
  static AgendaRange range(DateTime now) {
    final today = AgendaDates.wallTime(now, agendaDefaultZone);
    return (from: AgendaDates.day(today, -2), to: AgendaDates.day(today, 12));
  }

  static List<AgendaEvent> visible(Iterable<AgendaEvent> events, DateTime now) {
    final latest = <String, AgendaEvent>{};
    for (final event in events) {
      if ((latest[event.id]?.version ?? -1) <= event.version) {
        latest[event.id] = event;
      }
    }
    return latest.values.where((event) {
      final draft = event.draft;
      final days = draft.reminderEnabled && draft.daysBefore.isNotEmpty
          ? draft.daysBefore.reduce((a, b) => a > b ? a : b)
          : 1;
      final start = draft.allDay
          ? draft.start
          : AgendaDates.instant(event.viewStart, agendaDefaultZone).toLocal();
      final first = DateTime(start.year, start.month, start.day - days);
      final end = draft.allDay
          ? DateTime(draft.end.year, draft.end.month, draft.end.day)
          : AgendaDates.instant(event.viewEnd, agendaDefaultZone);
      final until = end
          .subtract(
            Duration(
              seconds: end.second,
              milliseconds: end.millisecond,
              microseconds: end.microsecond,
            ),
          )
          .add(const Duration(minutes: 1));
      return !now.isBefore(first) && now.isBefore(until);
    }).toList()..sort((a, b) {
      final order = a.viewStart.compareTo(b.viewStart);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  }
}
