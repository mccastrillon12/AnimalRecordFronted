import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:animal_record/features/home/domain/services/home_agenda.dart';
import 'package:animal_record/features/home/presentation/widgets/agenda_calendar.dart';
import 'package:animal_record/features/home/presentation/widgets/agenda_content.dart';

import 'package:animal_record/features/home/presentation/widgets/home_agenda_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends Fake implements AgendaRepository {
  List<AgendaEvent> items = [];
  @override
  Future<List<AgendaEvent>> list(AgendaRange range) async => items;
}

AgendaEvent event(
  String id, {
  int day = 10,
  int hour = 14,
  int endDay = 10,
  int endHour = 16,
  bool allDay = false,
  List<int>? days,
  int version = 1,
}) {
  final start = DateTime.utc(2026, 12, day, allDay ? 0 : hour);
  final end = DateTime.utc(2026, 12, endDay, allDay ? 0 : endHour);
  return AgendaEvent(
    id: id,
    version: version,
    animals: const [],
    viewStart: start,
    viewEnd: end,
    draft: AgendaEventDraft(
      name: id,
      notes: '',
      allDay: allDay,
      start: start,
      end: end,
      timeZone: agendaDefaultZone,
      animalIds: const [],
      reminderEnabled: days != null,
      daysBefore: days ?? [],
    ),
  );
}

void main() {
  test('Calendar days, earliest reminder and visual fallback', () {
    for (final (days, offset) in <(List<int>?, int)>[
      (null, 1),
      ([0], 0),
      ([1], 1),
      ([7], 7),
      ([1, 8, 0], 8),
    ]) {
      final item = event('A', days: days);
      final local = AgendaDates.instant(
        item.viewStart,
        agendaDefaultZone,
      ).toLocal();
      final first = DateTime(local.year, local.month, local.day - offset);
      expect(
        HomeAgenda.visible([item], first.subtract(const Duration(seconds: 1))),
        isEmpty,
      );
      expect(HomeAgenda.visible([item], first), [item]);
      expect(item.draft.reminderEnabled, days != null);
    }
  });

  test('Final minute for timed and multi-day all-day events', () {
    for (final allDay in [true, false]) {
      final item = event('A', allDay: allDay, endDay: 13);
      final end = allDay
          ? DateTime(2026, 12, 13)
          : DateTime.utc(2026, 12, 13, 21);
      expect(HomeAgenda.visible([item], end.add(const Duration(seconds: 59))), [
        item,
      ]);
      expect(
        HomeAgenda.visible([item], end.add(const Duration(minutes: 1))),
        isEmpty,
      );
    }
  });

  test('Only newest version determines date, reminder and end', () {
    final original = event('A');
    final moved = event('A', day: 15, endDay: 15, version: 2);
    final earlier = event('A', day: 15, endDay: 15, days: [7], version: 3);
    final now = DateTime.utc(2026, 12, 10, 20);
    expect(HomeAgenda.visible([moved, original], now), isEmpty);
    expect(HomeAgenda.visible([moved, earlier, original], now), [earlier]);
    expect(
      HomeAgenda.visible([
        original,
        event('A', endHour: 14, version: 2, hour: 12),
      ], now),
      isEmpty,
    );
  });

  testWidgets(
    'Separate ordered cards, selection, expiry and deletion on resume',
    (tester) async {
      final repo = _Repository();
      final first = event('First', hour: 11);
      repo.items = [event('Second', endHour: 17), first, first];
      var now = DateTime.utc(2026, 12, 10, 21);
      DateTime? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeAgendaCards(
              repository: repo,
              now: () => now,
              onSelect: (date) => selected = date,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recordatorio'), findsNWidgets(2));
      expect(find.text('Día'), findsNWidgets(2));
      expect(find.text('10'), findsNWidgets(2));
      expect(find.text('11:00 a.m.'), findsOneWidget);
      expect(find.text('2:00 p.m.'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('First')).dy,
        lessThan(tester.getTopLeft(find.text('Second')).dy),
      );
      await tester.tap(find.text('Second'));
      expect(selected, DateTime.utc(2026, 12, 10));
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
      repo.items = [];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Recordatorio'), findsNothing);
    },
  );

  testWidgets('Appears at local midnight without reopening', (tester) async {
    final repo = _Repository()
      ..items = [event('All day', allDay: true, endDay: 11)];
    var now = DateTime(2026, 12, 8, 23, 59);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeAgendaCards(
            repository: repo,
            now: () => now,
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('All day'), findsNothing);
    now = DateTime(2026, 12, 9);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('All day'), findsOneWidget);
    expect(find.text('Todo el día'), findsOneWidget);
  });
  testWidgets(
    'Opening a future card selects its date and shows the whole day',
    (tester) async {
      final repo = _Repository()
        ..items = [
          event('Upcoming', allDay: true, endDay: 11, days: [7]),
          event('Same day', allDay: true, endDay: 11, days: [0]),
        ];
      DateTime? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => selected == null
                  ? HomeAgendaCards(
                      repository: repo,
                      now: () => DateTime(2026, 12, 4),
                      onSelect: (day) => update(() => selected = day),
                    )
                  : AgendaContent(repository: repo, initialDate: selected),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Same day'), findsNothing);
      await tester.tap(find.text('Upcoming'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AgendaCalendar>(find.byType(AgendaCalendar)).selectedDay,
        DateTime.utc(2026, 12, 10),
      );
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('Same day'), findsOneWidget);
    },
  );
}
