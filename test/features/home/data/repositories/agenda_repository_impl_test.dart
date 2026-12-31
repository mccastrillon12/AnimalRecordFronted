import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/features/home/data/repositories/agenda_repository_impl.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

void main() {
  late Dio dio;
  late AgendaRepositoryImpl repository;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'https://calendar.example'));
    repository = AgendaRepositoryImpl(ApiClient(dio: dio, logger: Logger()));
  });
  tearDown(() => dio.close());

  test(
    'preserves dose links even without reminders and leaves manual events unlinked',
    () async {
      final sources = <Map<String, String>?>[
        {
          'type': 'VACCINATION',
          'animalId': 'a',
          'documentId': 'd',
          'vaccinationId': 'v',
        },
        {'type': 'DEWORMING', 'animalId': 'a', 'recordId': 'r'},
        null,
      ];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final source = sources.removeAt(0);
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  ..._allDay(version: 1),
                  if (source != null) 'source': source,
                  'reminder': {'enabled': false},
                },
              ),
            );
          },
        ),
      );
      final vaccine = await repository.get('id');
      expect(vaccine.source?.documentId, 'd');
      expect(vaccine.source?.vaccinationId, 'v');
      expect(vaccine.draft.reminderEnabled, isFalse);
      expect((await repository.get('id')).source?.recordId, 'r');
      expect((await repository.get('id')).source, isNull);
    },
  );
  test(
    'paginates a civil range and deduplicates overlapping events by id',
    () async {
      final queries = <Map<String, dynamic>>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            queries.add(request.queryParameters);
            final firstPage = queries.length == 1;
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'items': [
                    {
                      ..._allDay(version: firstPage ? 1 : 2),
                      'animalIds': ['animal-1', if (!firstPage) 'animal-2'],
                      'animals': [
                        {'id': 'animal-1', 'name': 'Luna'},
                      ],
                      'notes': firstPage ? '' : 'Llevar el historial clínico.',
                      'reminder': {
                        'enabled': !firstPage,
                        if (!firstPage) 'daysBefore': [7, 1],
                      },
                    },
                  ],
                  if (firstPage) 'nextCursor': 'page-2',
                },
              ),
            );
          },
        ),
      );
      final events = await repository.list((
        from: DateTime.utc(2026, 12),
        to: DateTime.utc(2027),
      ));

      expect(queries, [
        {
          'from': '2026-12-01',
          'to': '2027-01-01',
          'timeZone': agendaDefaultZone,
          'limit': 100,
        },
        {
          'from': '2026-12-01',
          'to': '2027-01-01',
          'timeZone': agendaDefaultZone,
          'limit': 100,
          'cursor': 'page-2',
        },
      ]);
      expect(events.single.version, 2);
      expect(events.single.draft.animalIds, ['animal-1', 'animal-2']);
      expect(events.single.animals.single.id, 'animal-1');
      expect(events.single.draft.notes, 'Llevar el historial clínico.');
      expect(events.single.draft.reminderEnabled, isTrue);
      expect(events.single.draft.daysBefore, [7, 1]);
      expect(events.single.occursOn(DateTime(2026, 11, 30)), isTrue);
      expect(events.single.occursOn(DateTime(2026, 12, 1)), isTrue);
      expect(events.single.occursOn(DateTime(2026, 12, 2)), isFalse);
    },
  );

  test(
    'retries a timeout with the same key and converts Bogotá time to UTC',
    () async {
      const key = '11111111-1111-4111-8111-111111111111';
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            if (requests.length == 1) {
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {
                    'id': 'event-1',
                    'version': 1,
                    ...(request.data as Map<String, dynamic>),
                  },
                ),
              );
            }
          },
        ),
      );
      final event = await repository.create(
        AgendaEventDraft(
          name: 'Consulta',
          notes: 'Llevar las fichas',
          allDay: false,
          start: DateTime.utc(2026, 12, 16, 19),
          end: DateTime.utc(2026, 12, 16, 20),
          timeZone: agendaDefaultZone,
          animalIds: const ['animal-1', 'animal-2'],
          reminderEnabled: true,
          daysBefore: const [7, 1, 0],
        ),
        key,
      );

      expect(requests.map((request) => request.method), ['POST', 'POST']);
      expect(requests.map((request) => request.headers['Idempotency-Key']), [
        key,
        key,
      ]);
      expect(requests.first.data, requests.last.data);
      expect(
        requests.first.data,
        containsPair('startsAt', '2026-12-17T00:00:00.000Z'),
      );
      expect(
        requests.first.data,
        containsPair('endsAt', '2026-12-17T01:00:00.000Z'),
      );
      expect(event.viewStart, DateTime.utc(2026, 12, 16, 19));
      expect(event.draft.notes, 'Llevar las fichas');
      expect(event.draft.reminderEnabled, isTrue);
      expect(event.draft.daysBefore, [7, 1, 0]);
    },
  );

  test(
    'sends versioned edits, an exclusive civil end and a bodyless delete',
    () async {
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: request.method == 'DELETE' ? 204 : 200,
                data: request.method == 'DELETE' ? null : _allDay(version: 5),
              ),
            );
          },
        ),
      );
      final event = await repository.update(
        'event-1',
        4,
        AgendaEventDraft(
          name: 'Consulta',
          notes: '',
          allDay: true,
          start: DateTime.utc(2026, 11, 30),
          end: DateTime.utc(2026, 12, 2),
          timeZone: agendaDefaultZone,
          animalIds: const [],
          reminderEnabled: false,
          daysBefore: const [],
        ),
      );
      await repository.delete(event.id, event.version);

      expect(requests.first.data, containsPair('version', 4));
      expect(requests.first.data, containsPair('startDate', '2026-11-30'));
      expect(requests.first.data, containsPair('endDate', '2026-12-02'));
      expect(requests.first.data, isNot(contains('startsAt')));
      expect(requests.last.queryParameters, {'version': 5});
      expect(requests.last.data, isNull);
    },
  );
}

Map<String, dynamic> _allDay({required int version}) => {
  'id': 'event-1',
  'version': version,
  'name': 'Consulta',
  'allDay': true,
  'startDate': '2026-11-30',
  'endDate': '2026-12-02',
  'timeZone': agendaDefaultZone,
  'animals': const [],
};
