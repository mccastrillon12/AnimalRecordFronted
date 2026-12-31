import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:dio/dio.dart';

class AgendaRepositoryImpl implements AgendaRepository {
  const AgendaRepositoryImpl(this._api);

  final ApiClient _api;
  static const _path = '/calendar/events';

  static String _eventPath(String id) => '$_path/${Uri.encodeComponent(id)}';

  @override
  Future<List<AgendaEvent>> list(AgendaRange range) async {
    final events = <String, AgendaEvent>{};
    final seenCursors = <String>{};
    String? cursor;
    do {
      final response = await _api.get<Map<String, dynamic>>(
        _path,
        queryParameters: {
          'from': AgendaDates.dateKey(range.from),
          'to': AgendaDates.dateKey(range.to),
          'timeZone': agendaDefaultZone,
          'limit': 100,
          if (cursor != null) 'cursor': cursor,
        },
      );
      final page = response.data!;
      for (final item in page['items'] as List) {
        final event = _parse(item as Map<String, dynamic>);
        final previous = events[event.id];
        if (previous == null || event.version >= previous.version) {
          events[event.id] = event;
        }
      }
      cursor = page['nextCursor'] as String?;
      if (cursor != null && !seenCursors.add(cursor)) {
        throw const FormatException('Repeated calendar cursor');
      }
    } while (cursor != null && cursor.isNotEmpty);
    return events.values.toList();
  }

  @override
  Future<AgendaEvent> get(String id) async =>
      _parse((await _api.get<Map<String, dynamic>>(_eventPath(id))).data!);

  @override
  Future<AgendaEvent> create(
    AgendaEventDraft draft,
    String idempotencyKey,
  ) async {
    final body = _body(draft);
    Future<Response<Map<String, dynamic>>> send() => _api.post(
      _path,
      data: body,
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    Response<Map<String, dynamic>> response;
    try {
      response = await send();
    } on ApiException catch (error) {
      if (!error.isTimeout) rethrow;
      response = await send();
    }
    return _parse(response.data!);
  }

  @override
  Future<AgendaEvent> update(
    String id,
    int version,
    AgendaEventDraft draft,
  ) async {
    final response = await _api.put<Map<String, dynamic>>(
      _eventPath(id),
      data: {..._body(draft), 'version': version},
    );
    return _parse(response.data!);
  }

  @override
  Future<void> delete(String id, int version) async {
    await _api.delete<void>(
      _eventPath(id),
      queryParameters: {'version': version},
    );
  }

  Map<String, dynamic> _body(AgendaEventDraft draft) => {
    'name': draft.name,
    'notes': draft.notes,
    'allDay': draft.allDay,
    'timeZone': draft.timeZone,
    'animalIds': draft.animalIds,
    'reminder': {
      'enabled': draft.reminderEnabled,
      'daysBefore': draft.daysBefore,
    },
    if (draft.allDay) ...{
      'startDate': AgendaDates.dateKey(draft.start),
      'endDate': AgendaDates.dateKey(draft.end),
    } else ...{
      'startsAt': AgendaDates.instant(
        draft.start,
        draft.timeZone,
      ).toIso8601String(),
      'endsAt': AgendaDates.instant(
        draft.end,
        draft.timeZone,
      ).toIso8601String(),
    },
  };

  AgendaEvent _parse(Map<String, dynamic> json) {
    final allDay = json['allDay'] as bool;
    final zone = json['timeZone'] as String? ?? agendaDefaultZone;
    final start = DateTime.parse(
      json[allDay ? 'startDate' : 'startsAt'] as String,
    );
    final end = DateTime.parse(json[allDay ? 'endDate' : 'endsAt'] as String);
    final animals = [
      for (final animal in (json['animals'] as List? ?? const []))
        (
          id: animal['id'] as String,
          name: animal['name'] as String,
          code: animal['code'] as String?,
        ),
    ];
    final reminder = json['reminder'] as Map?;
    final source = json['source'] as Map?;
    return AgendaEvent(
      source: source == null
          ? null
          : (
              type: source['type'] as String,
              animalId: source['animalId'] as String,
              vaccinationId: source['vaccinationId'] as String?,
              documentId: source['documentId'] as String?,
              recordId: source['recordId'] as String?,
            ),
      id: json['id'] as String,
      version: json['version'] as int,
      animals: animals,
      viewStart: allDay
          ? AgendaDates.day(start)
          : AgendaDates.wallTime(start, agendaDefaultZone),
      viewEnd: allDay
          ? AgendaDates.day(end)
          : AgendaDates.wallTime(end, agendaDefaultZone),
      draft: AgendaEventDraft(
        name: json['name'] as String,
        notes: json['notes'] as String? ?? '',
        allDay: allDay,
        start: allDay
            ? AgendaDates.day(start)
            : AgendaDates.wallTime(start, zone),
        end: allDay ? AgendaDates.day(end) : AgendaDates.wallTime(end, zone),
        timeZone: zone,
        animalIds:
            (json['animalIds'] as List?)?.cast<String>() ??
            [for (final animal in animals) animal.id],
        reminderEnabled: reminder?['enabled'] == true,
        daysBefore: (reminder?['daysBefore'] as List? ?? const []).cast<int>(),
      ),
    );
  }
}
