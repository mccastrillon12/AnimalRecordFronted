import 'package:equatable/equatable.dart';

const agendaDefaultZone = 'America/Bogota';

typedef AgendaRange = ({DateTime from, DateTime to});
typedef AgendaAnimal = ({String id, String name, String? code});

class AgendaEventDraft extends Equatable {
  const AgendaEventDraft({
    required this.name,
    required this.notes,
    required this.allDay,
    required this.start,
    required this.end,
    required this.timeZone,
    required this.animalIds,
    required this.reminderEnabled,
    required this.daysBefore,
  });

  final String name;
  final String notes;
  final bool allDay;
  // Wall-clock values in timeZone. For all-day events end is exclusive.
  final DateTime start;
  final DateTime end;
  final String timeZone;
  final List<String> animalIds;
  final bool reminderEnabled;
  final List<int> daysBefore;

  @override
  List<Object?> get props => [
    name,
    notes,
    allDay,
    start,
    end,
    timeZone,
    [...animalIds]..sort(),
    reminderEnabled,
    [...daysBefore]..sort(),
  ];
}

typedef DoseSource = ({
  String type,
  String animalId,
  String? documentId,
  String? vaccinationId,
  String? recordId,
});

class AgendaEvent {
  final DoseSource? source;
  const AgendaEvent({
    required this.id,
    required this.version,
    required this.draft,
    required this.animals,
    required this.viewStart,
    required this.viewEnd,
    this.source,
  });

  final String id;
  final int version;
  final AgendaEventDraft draft;
  final List<AgendaAnimal> animals;
  final DateTime viewStart;
  final DateTime viewEnd;

  bool occursOn(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final nextDay = DateTime.utc(date.year, date.month, date.day + 1);
    return viewStart.isBefore(nextDay) && viewEnd.isAfter(day);
  }
}
