import 'dart:async';

import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_multi_search_dropdown.dart';
import 'package:animal_record/core/widgets/feedback/confirm_dialog.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_indicator.dart';
import 'package:animal_record/core/widgets/inputs/app_time_picker.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/core/widgets/layout/base_modal_card.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/pages/agenda_event_form.dart';
import 'package:animal_record/features/home/presentation/widgets/agenda_content.dart';
import 'package:animal_record/features/home/presentation/widgets/navigation_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _TransferRepository extends Mock implements AnimalTransferRepository {}

void main() {
  Future<void> openAgenda(
    WidgetTester tester,
    _AgendaTestRepository repository, {
    TransferNotificationsCubit? notifications,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? activeSection;
    final app = MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: Column(
            children: [
              NavigationMenu(
                activeSection: activeSection,
                onSectionChanged: (section) {
                  setState(() => activeSection = section);
                },
              ),
              if (activeSection == homeAgendaSection)
                Expanded(
                  child: AgendaContent(
                    initialDate: DateTime(2023, 2, 16),
                    repository: repository,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      notifications == null
          ? app
          : BlocProvider.value(value: notifications, child: app),
    );
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
  }

  testWidgets('pulling down refreshes the visible range in an empty Agenda', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    await openAgenda(tester, repository);
    final visibleRange = repository.ranges.single;

    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 400));
    await tester.pumpAndSettle();

    expect(repository.ranges, [visibleRange, visibleRange]);
  });

  testWidgets('refreshes an open Agenda when a transfer is confirmed', (
    tester,
  ) async {
    final transfers = _TransferRepository();
    const pending = NotificationItem(
      id: 'pending',
      transferId: 'transfer',
      type: NotificationItem.transferReceived,
      title: '',
      text: '',
    );
    const accepted = NotificationItem(
      id: 'accepted',
      transferId: 'transfer',
      type: 'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED',
      title: '',
      text: '',
    );
    var items = [pending];
    when(
      () => transfers.listNotifications(),
    ).thenAnswer((_) async => TransferPage(items, null));
    when(() => transfers.unreadNotificationCount()).thenAnswer((_) async => 1);
    final notifications = TransferNotificationsCubit(transfers);
    addTearDown(notifications.close);

    final repository = _AgendaTestRepository();
    await openAgenda(tester, repository, notifications: notifications);
    final visibleRange = repository.ranges.single;

    await notifications.refresh();
    await tester.pumpAndSettle();
    expect(repository.ranges, [visibleRange]);

    for (final type in [
      'ANIMAL_TRANSFER_RECIPIENT_REJECTED',
      'ANIMAL_TRANSFER_CANCELLED',
    ]) {
      items = [
        NotificationItem(
          id: type,
          transferId: 'transfer',
          type: type,
          title: '',
          text: '',
        ),
        ...items,
      ];
      await notifications.refresh();
      await tester.pumpAndSettle();
      expect(repository.ranges, [visibleRange]);
    }

    items = [accepted, ...items];
    await notifications.refresh();
    await tester.pumpAndSettle();
    await notifications.refresh();
    await tester.pumpAndSettle();
    expect(repository.ranges, [visibleRange, visibleRange]);
  });

  testWidgets('shows the recipient copy with notes and reminders', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    await openAgenda(tester, repository);
    await tester.tap(find.byTooltip('Expandir calendario'));
    await tester.pumpAndSettle();
    final visibleRange = repository.ranges.last;
    final requestCount = repository.ranges.length;
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Traspaso')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.ranges, hasLength(requestCount));

    final start = DateTime.utc(2023, 2, 16);
    final end = DateTime.utc(2023, 2, 17);
    const animals = [(id: 'animal-1', name: 'Luna', code: 'AR00001')];
    repository.detailAnimals = animals;
    repository.events['recipient-copy'] = AgendaEvent(
      id: 'recipient-copy',
      version: 1,
      animals: animals,
      viewStart: start,
      viewEnd: end,
      draft: AgendaEventDraft(
        name: 'Control veterinario',
        notes: 'Llevar el historial clínico.',
        allDay: true,
        start: start,
        end: end,
        timeZone: agendaDefaultZone,
        animalIds: const ['animal-1'],
        reminderEnabled: true,
        daysBefore: const [7, 1],
      ),
    );

    navigator.pop();
    await tester.pumpAndSettle();
    expect(repository.ranges.skip(requestCount), [visibleRange]);

    final copy = find.text('Control veterinario');
    expect(copy, findsOneWidget);
    await tester.tap(find.byTooltip('Contraer calendario'));
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(repository.opened, ['recipient-copy']);
    expect(find.textContaining('Luna'), findsOneWidget);
    expect(find.text('Llevar el historial clínico.'), findsOneWidget);
    expect(find.text('Una semana antes · Un día antes'), findsOneWidget);
  });

  testWidgets('hides notes and shows reminder when the copy has no values', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    await repository.create(
      AgendaEventDraft(
        name: 'Cita vacunación',
        notes: '',
        allDay: true,
        start: DateTime.utc(2023, 2, 16),
        end: DateTime.utc(2023, 2, 17),
        timeZone: agendaDefaultZone,
        animalIds: const [],
        reminderEnabled: false,
        daysBefore: const [],
      ),
      'recipient-copy',
    );
    await openAgenda(tester, repository);
    await tester.tap(find.text('Cita vacunación'));
    await tester.pumpAndSettle();

    expect(find.text('Notas'), findsNothing);
    expect(find.text('Sin notas'), findsNothing);
    expect(find.text('Recordatorio'), findsOneWidget);
    expect(find.text('Desactivado'), findsOneWidget);

    await tester.tapAt(const Offset(5, 100));
    await tester.pumpAndSettle();
    expect(find.byType(BaseModalCard), findsNothing);
    expect(find.text('Cita vacunación'), findsOneWidget);
  });

  testWidgets('lists the entire displayed month in the compact calendar', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    for (final date in [
      DateTime.utc(2023, 2, 1),
      DateTime.utc(2023, 2, 28),
      DateTime.utc(2023, 3, 1),
    ]) {
      final title = 'Cita ${date.day}/${date.month}';
      await repository.create(
        AgendaEventDraft(
          name: title,
          notes: '',
          allDay: true,
          start: date,
          end: DateTime.utc(date.year, date.month, date.day + 1),
          timeZone: agendaDefaultZone,
          animalIds: const [],
          reminderEnabled: false,
          daysBefore: const [],
        ),
        title,
      );
    }
    await openAgenda(tester, repository);
    expect(find.text('Cita 1/2'), findsOneWidget);
    expect(find.text('Cita 28/2'), findsOneWidget);
    expect(find.text('Cita 1/3'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Febrero 17, 2023'));
    await tester.pumpAndSettle();
    expect(find.text('Cita 1/2'), findsOneWidget);
    expect(find.text('Cita 28/2'), findsOneWidget);
    expect(repository.ranges, hasLength(1));
  });

  testWidgets('focuses events without changing the calendar mode', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    for (var day = 1; day <= 22; day++) {
      await repository.create(
        AgendaEventDraft(
          name: 'Cita del día $day',
          notes: '',
          allDay: true,
          start: DateTime.utc(2023, 2, day),
          end: DateTime.utc(2023, 2, day + 1),
          timeZone: agendaDefaultZone,
          animalIds: const [],
          reminderEnabled: false,
          daysBefore: const [],
        ),
        'event-$day',
      );
    }
    await openAgenda(tester, repository);

    final day = find.bySemanticsLabel(RegExp('Febrero 17, 2023, con eventos'));
    final event = find.text('Cita del día 17');
    for (final expanded in [false, true]) {
      if (expanded) {
        await tester.tap(find.byTooltip('Expandir calendario'));
        await tester.pumpAndSettle();
      }
      await Scrollable.ensureVisible(tester.element(day), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(event.hitTestable(), findsOneWidget);

      final toggle = find.byTooltip(
        expanded ? 'Contraer calendario' : 'Expandir calendario',
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(toggle.hitTestable(), findsOneWidget);
    }
  });

  testWidgets('expands Agenda in place and finds a date by month and year', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    await openAgenda(tester, repository);
    expect(repository.ranges.single, (
      from: DateTime.utc(2023, 2),
      to: DateTime.utc(2023, 3),
    ));

    expect(find.text('Febrero 2023'), findsOneWidget);
    expect(find.bySemanticsLabel('Febrero 12, 2023'), findsOneWidget);
    expect(find.bySemanticsLabel('Febrero 18, 2023'), findsOneWidget);

    final expand = find.byTooltip('Expandir calendario');
    final expandCenter = tester.getCenter(expand);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Febrero 23, 2023'), findsOneWidget);
    expect(repository.ranges, hasLength(1));

    final pendingList = Completer<void>();
    repository.listReady = pendingList.future;
    await tester.drag(find.text('Febrero 2023'), const Offset(-150, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 230));
    await tester.pump();
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AgendaContent),
        matching: find.byType(ModalBarrier),
      ),
      findsNothing,
    );
    pendingList.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AppLoadingIndicator), findsNothing);
    expect(find.text('Marzo 2023'), findsOneWidget);
    expect(find.byTooltip('Mes siguiente'), findsNothing);
    expect(repository.ranges.last, (
      from: DateTime.utc(2023, 3),
      to: DateTime.utc(2023, 4),
    ));
    await tester.drag(find.text('Marzo 2023'), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(find.text('Febrero 2023'), findsOneWidget);
    await tester.drag(find.text('Febrero 2023'), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Febrero 16, 2023'), findsOneWidget);

    final addButton = find.byTooltip('Añadir evento');
    final agendaBounds = tester.getRect(find.byType(AgendaContent));
    final buttonBounds = tester.getRect(addButton);
    expect(agendaBounds.right - buttonBounds.right, AppSpacing.l);
    expect(agendaBounds.bottom - buttonBounds.bottom, AppSpacing.l);
    expect(buttonBounds.size, const Size.square(AppSpacing.iconSizeMedium));
    expect(
      find.descendant(of: addButton, matching: find.byIcon(Icons.add)),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Expandir calendario'));
    await tester.pumpAndSettle();
    final collapse = find.byTooltip('Contraer calendario');
    expect(tester.getCenter(collapse), expandCenter);
    expect(
      tester.getCenter(collapse).dx,
      tester.getCenter(find.byTooltip('Mes siguiente')).dx,
    );
    expect(repository.ranges.last, (
      from: DateTime.utc(2023, 2),
      to: DateTime.utc(2023, 3),
    ));
    expect(
      find.descendant(
        of: find.byType(AgendaContent),
        matching: find.bySemanticsLabel('Enero 29, 2023'),
      ),
      findsOneWidget,
    );
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.getRect(addButton), buttonBounds);

    await tester.tap(find.byTooltip('Contraer calendario'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Enero 29, 2023'), findsNothing);
    expect(find.text('Febrero 2023'), findsOneWidget);
    await tester.tap(find.byTooltip('Expandir calendario'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Marzo 2023'), findsOneWidget);
    expect(find.byTooltip('Contraer calendario'), findsOneWidget);
    expect(repository.ranges.last, (
      from: DateTime.utc(2023, 3),
      to: DateTime.utc(2023, 4),
    ));
    await tester.drag(find.byType(PageView), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Febrero 2023'), findsOneWidget);

    await tester.tap(find.byTooltip('Mes anterior'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enero 2023'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Año siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('2024'), findsOneWidget);

    await tester.tap(find.text('Febrero'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Febrero 29, 2024'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Contraer calendario'), findsOneWidget);
    expect(find.text('Febrero 2024'), findsOneWidget);
    expect(find.bySemanticsLabel('Marzo 2, 2024'), findsOneWidget);
  });

  testWidgets('shows multiple events in a day and opens the current detail', (
    tester,
  ) async {
    final repository = _AgendaTestRepository();
    const notes = 'Primera línea\nSegunda línea\nTercera línea\nCuarta línea';
    await openAgenda(tester, repository);
    await tester.tap(find.byTooltip('Añadir evento'));
    await tester.pumpAndSettle();
    expect(find.byType(ModalPageLayout), findsOneWidget);
    expect(find.text('Nuevo evento'), findsOneWidget);
    expect(find.text('Desde'), findsOneWidget);
    expect(find.text('Hasta'), findsOneWidget);
    expect(
      tester.widget<CustomButton>(find.byType(CustomButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextFormField).first, 'Control');
    await tester.enterText(find.byType(TextFormField).last, notes);
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('Control'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Febrero 16, 2023, con eventos'),
      findsOneWidget,
    );
    repository.detailAnimals = [
      (id: 'animal-1', name: 'Thor', code: 'AR00011'),
    ];
    final pendingDetail = Completer<void>();
    repository.detailReady = pendingDetail.future;
    final eventCard = find.text('Control');
    final eventPosition = tester.getTopLeft(eventCard);
    await tester.tap(eventCard);
    await tester.pump();
    final loader = find.byType(AppLoadingIndicator);
    expect(loader, findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.getTopLeft(eventCard), eventPosition);
    final barrier = tester.widget<ModalBarrier>(
      find.byWidgetPredicate(
        (widget) => widget is ModalBarrier && widget.color != null,
      ),
    );
    pendingDetail.complete();
    await tester.pumpAndSettle();
    expect(find.byType(BaseModalCard), findsOneWidget);
    final detailRoute = ModalRoute.of(
      tester.element(find.byType(BaseModalCard)),
    );
    expect(detailRoute?.barrierColor, barrier.color);
    expect(loader, findsNothing);
    expect(find.text('Animal'), findsOneWidget);
    final animal = tester.widget<Text>(find.text('Thor · AR00011'));
    expect(animal.style?.fontSize, AppTypography.body4.fontSize);
    expect(animal.style?.decoration, isNot(TextDecoration.underline));
    expect(find.byIcon(Icons.arrow_forward), findsNothing);
    final notesLabel = tester.widget<Text>(find.text('Notas'));
    expect(notesLabel.style?.fontSize, AppTypography.body6.fontSize);
    expect(notesLabel.style?.color, AppColors.greyBordes);
    final notesText = find.text(notes);
    expect(tester.widget<Text>(notesText).maxLines, 3);
    await tester.tap(find.text('Ver más'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(notesText).maxLines, isNull);
    expect(find.text('Ver más'), findsNothing);
    await tester.ensureVisible(find.text('Ver menos'));
    await tester.tap(find.text('Ver menos'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(notesText).maxLines, 3);
    expect(find.text('Ver más'), findsOneWidget);
    await tester.tap(find.byKey(const Key('base-modal-close')));
    await tester.pumpAndSettle();
    await repository.create(
      AgendaEventDraft(
        name: 'Control de otro día',
        notes: '',
        allDay: false,
        start: DateTime.utc(2023, 2, 17, 12),
        end: DateTime.utc(2023, 2, 17, 13),
        timeZone: agendaDefaultZone,
        animalIds: const [],
        reminderEnabled: false,
        daysBefore: const [],
      ),
      'other-day',
    );
    await tester.tap(find.byTooltip('Añadir evento'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Cirugía');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Control'), findsOneWidget);
    expect(find.text('Cirugía'), findsOneWidget);
    expect(find.text('9:00 - 10:00 a.m.'), findsNWidgets(2));
    expect(find.text('Control de otro día'), findsOneWidget);
    repository.detailAnimals = [
      ...repository.detailAnimals,
      (id: 'animal-2', name: 'Luna', code: null),
    ];
    await tester.tap(find.bySemanticsLabel('Febrero 17, 2023, con eventos'));
    await tester.pumpAndSettle();
    expect(find.byType(BaseModalCard), findsNothing);
    expect(find.text('Control de otro día'), findsOneWidget);
    expect(find.text('Control'), findsOneWidget);
    expect(find.text('Cirugía'), findsOneWidget);
    expect(repository.opened, ['1']);

    final previousDay = find.bySemanticsLabel('Febrero 16, 2023, con eventos');
    await Scrollable.ensureVisible(tester.element(previousDay), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(previousDay);
    await tester.pumpAndSettle();
    final popup = find.byType(BaseModalCard);
    expect(popup, findsNothing);
    expect(find.text('Cirugía'), findsOneWidget);
    expect(find.text('Control de otro día'), findsOneWidget);
    expect(repository.opened, ['1']);

    await tester.tap(find.text('Control'));
    await tester.pumpAndSettle();
    expect(repository.opened, ['1', '1']);
    expect(find.text('Animales'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Luna')).dy,
      tester.getBottomLeft(find.text('Thor · AR00011')).dy,
    );
    expect(find.text('Compartido con'), findsNothing);
    expect(find.byTooltip('Editar'), findsOneWidget);
    expect(find.byTooltip('Eliminar'), findsOneWidget);
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editar evento'), findsOneWidget);
    final save = find.widgetWithText(CustomButton, 'Guardar');
    expect(tester.widget<CustomButton>(save).onPressed, isNull);
    final name = find.byType(TextFormField).first;
    await tester.enterText(name, 'Cambio temporal');
    await tester.pump();
    expect(tester.widget<CustomButton>(save).onPressed, isNotNull);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Perderá los datos diligenciados al momento.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'No'));
    await tester.pumpAndSettle();
    expect(find.text('Cambio temporal'), findsOneWidget);

    await tester.enterText(name, 'Control');
    await tester.pump();
    expect(tester.widget<CustomButton>(save).onPressed, isNull);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmDialog), findsNothing);
    expect(popup, findsOneWidget);

    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Notas editadas');
    await tester.pump();
    expect(tester.widget<CustomButton>(save).onPressed, isNotNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sí'));
    await tester.pumpAndSettle();
    expect(popup, findsOneWidget);
    expect(repository.events['1']?.draft.notes, notes);

    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Control editado');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: popup, matching: find.text('Control editado')),
      findsOneWidget,
    );
    expect(repository.events['1']?.version, 2);

    final deleteAction = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Eliminar',
    );
    final editButton = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Editar',
    );
    final editBounds = tester.getRect(editButton);
    final deleteBounds = tester.getRect(deleteAction);
    final pendingDelete = Completer<void>();
    repository.deleteReady = pendingDelete.future;
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar evento?'), findsOneWidget);
    expect(
      find.text(
        '¿Seguro quieres eliminar el evento?\nEsta acción no se puede deshacer.',
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(ConfirmDialog),
        matching: find.widgetWithText(ElevatedButton, 'Eliminar'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final deleteLoader = find.byType(AppLoadingIndicator);
    expect(tester.getCenter(deleteLoader), const Offset(195, 350));
    expect(tester.getRect(editButton), editBounds);
    expect(tester.getRect(deleteAction), deleteBounds);
    for (final action in [editButton, deleteAction]) {
      final button = tester.widget<IconButton>(action);
      expect(button.onPressed, isNull);
      expect(
        button.style?.backgroundColor?.resolve({WidgetState.disabled}),
        AppColors.greyIconosBackground,
      );
    }
    await tester.tapAt(const Offset(5, 100));
    await tester.pump();
    expect(popup, findsOneWidget);
    expect(deleteLoader, findsOneWidget);
    pendingDelete.complete();
    await tester.pumpAndSettle();
    expect(deleteLoader, findsNothing);
    expect(repository.events.containsKey('1'), isFalse);
    expect(find.text('Control editado'), findsNothing);
    expect(find.text('Cirugía'), findsOneWidget);
  });

  testWidgets('validates the date range and saves optional event settings', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(380, 650);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AgendaEvent? created;
    final repository = _AgendaTestRepository();
    const animal = AnimalEntity(
      id: 'animal-1',
      name: 'Luna',
      species: 'DOG',
      breed: 'Criollo',
      sex: 'FEMALE',
      reproductiveStatus: 'INTACT',
      hasChip: false,
      isAssociationMember: false,
      temperament: [],
      diagnosis: [],
      ownerId: 'owner-1',
    );
    const otherAnimal = AnimalEntity(
      id: 'animal-2',
      name: 'Thor',
      species: 'DOG',
      breed: 'Criollo',
      sex: 'MALE',
      reproductiveStatus: 'INTACT',
      hasChip: false,
      isAssociationMember: false,
      temperament: [],
      diagnosis: [],
      ownerId: 'owner-1',
    );
    final day = DateTime(2023, 2, 16);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('Abrir'),
              onPressed: () async {
                created = await Navigator.of(context).push<AgendaEvent>(
                  MaterialPageRoute(
                    builder: (_) => AgendaEventForm(
                      day: day,
                      animals: const [animal, otherAnimal],
                      repository: repository,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Consulta');
    await tester.pumpAndSettle();

    await tester.tap(find.text('10:00 a.m.'));
    await tester.pumpAndSettle();
    expect(find.byType(AppTimePicker), findsOneWidget);
    final close = find.byTooltip('Cerrar selector de hora');
    final accept = find.widgetWithText(TextButton, 'Aceptar');
    expect(find.widgetWithText(TextButton, 'Cancelar'), findsNothing);
    final title = find.text('Selecciona una hora');
    expect(tester.getCenter(close).dx, greaterThan(tester.getCenter(title).dx));
    expect(tester.getCenter(close).dy, tester.getCenter(title).dy);
    final keyboard = find.byTooltip('Escribir la hora');
    expect(
      tester.getCenter(keyboard).dx,
      lessThan(tester.getCenter(accept).dx),
    );
    expect(tester.getCenter(keyboard).dy, tester.getCenter(accept).dy);
    final acceptStyle = tester.widget<TextButton>(accept).style!;
    expect(
      acceptStyle.textStyle?.resolve({})?.fontSize,
      AppTypography.body3.fontSize,
    );
    expect(acceptStyle.backgroundColor?.resolve({}), isNull);
    expect(acceptStyle.foregroundColor?.resolve({}), AppColors.primaryFrances);
    expect(
      acceptStyle.overlayColor?.resolve({WidgetState.pressed}),
      AppColors.primaryAzulClaro.withAlpha(26),
    );
    final am = find.text('a.m.');
    final pm = find.text('p.m.');
    expect(am, findsOneWidget);
    expect(pm, findsOneWidget);
    expect(tester.getCenter(am).dx, tester.getCenter(pm).dx);
    expect(tester.getCenter(am).dy, lessThan(tester.getCenter(pm).dy));
    expect(
      tester.getTopLeft(am).dx,
      greaterThan(tester.getTopLeft(find.text('00')).dx),
    );
    final periodOffset = tester.getCenter(pm) - tester.getCenter(am);
    await tester.drag(am, periodOffset);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(AppTimePicker), findsNothing);
    expect(find.text('10:00 a.m.'), findsOneWidget);

    await tester.tap(find.text('10:00 a.m.'));
    await tester.pumpAndSettle();
    await tester.drag(am, periodOffset);
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.text('10:00 p.m.'), findsOneWidget);

    await tester.tap(find.text('10:00 p.m.'));
    await tester.pumpAndSettle();
    await tester.tap(am);
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.pump();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.text('8:15 a.m.'), findsOneWidget);
    expect(
      find.text('El fin del evento debe ser posterior al inicio.'),
      findsOneWidget,
    );
    expect(
      tester.widget<CustomButton>(find.byType(CustomButton)).onPressed,
      isNull,
    );

    await tester.tap(find.text('Todo el día'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.access_time), findsNothing);
    await tester.ensureVisible(find.text('Asociar animal'));
    await tester.tap(find.text('Asociar animal'));
    await tester.pumpAndSettle();
    final animals = find.byType(AppMultiSearchDropdown<String>);
    final animalInput = find.descendant(
      of: animals,
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(animalInput);
    await tester.tap(animalInput);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Luna'));
    await tester.tap(find.text('Luna'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(animalInput);
    await tester.tap(animalInput);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Thor'));
    await tester.tap(find.text('Thor'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Recordatorio'));
    await tester.tap(find.text('Recordatorio'));
    await tester.pumpAndSettle();
    final reminderInput = find.descendant(
      of: find.byType(AppMultiSearchDropdown<int>),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(reminderInput);
    await tester.tap(reminderInput);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Una semana antes'));
    await tester.tap(find.text('Una semana antes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(created?.draft.name, 'Consulta');
    expect(created?.draft.allDay, isTrue);
    expect(created?.draft.start, DateTime.utc(2023, 2, 16));
    expect(created?.draft.end, DateTime.utc(2023, 2, 17));
    expect(created?.draft.animalIds, [animal.id, otherAnimal.id]);
    expect(created?.draft.daysBefore, [7]);
  });
}

class _AgendaTestRepository implements AgendaRepository {
  final ranges = <AgendaRange>[];
  final opened = <String>[];
  final events = <String, AgendaEvent>{};
  List<AgendaAnimal> detailAnimals = [];
  Future<void>? detailReady;
  Future<void>? listReady;
  Future<void>? deleteReady;

  @override
  Future<List<AgendaEvent>> list(AgendaRange range) async {
    ranges.add(range);
    await listReady;
    return events.values.toList();
  }

  @override
  Future<AgendaEvent> get(String id) async {
    opened.add(id);
    await detailReady;
    final saved = events[id]!;
    return AgendaEvent(
      id: id,
      version: saved.version,
      draft: saved.draft,
      animals: detailAnimals,
      viewStart: saved.viewStart,
      viewEnd: saved.viewEnd,
    );
  }

  AgendaEvent _store(String id, int version, AgendaEventDraft draft) =>
      events[id] = AgendaEvent(
        id: id,
        version: version,
        draft: draft,
        animals: const [],
        viewStart: draft.start,
        viewEnd: draft.end,
      );

  @override
  Future<AgendaEvent> create(
    AgendaEventDraft draft,
    String idempotencyKey,
  ) async => _store('${events.length + 1}', 1, draft);

  @override
  Future<AgendaEvent> update(
    String id,
    int version,
    AgendaEventDraft draft,
  ) async => _store(id, version + 1, draft);

  @override
  Future<void> delete(String id, int version) async {
    await deleteReady;
    events.remove(id);
  }
}
