import 'dart:async';

import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/notifications/domain/push_notifications.dart';
import 'package:animal_record/core/widgets/display/app_user_avatar.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/data/services/incoming_transfer_cache.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/pages/animal_genealogy_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_notifications_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_requests_screen.dart';
import 'package:animal_record/features/home/presentation/utils/notification_date_label.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_push_coordinator.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_notification_row.dart';
import 'package:animal_record/features/home/presentation/widgets/notification_bell.dart';
import 'package:animal_record/core/widgets/feedback/custom_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AnimalTransferRepository {}

class _AuthBloc extends Mock implements AuthBloc {}

class _Push extends Mock implements PushNotifications {}

class _GenealogyRepository extends Mock implements AnimalGenealogyRepository {
  _GenealogyRepository() {
    when(
      () => familyBranches(any(), periodId: any(named: 'periodId')),
    ).thenAnswer((_) async => []);
  }

  @override
  GenealogyTreeReader beginTreeRead({GenealogyReadError? onError}) =>
      (animalId, {periodId, registeredOnly = false}) =>
          tree(animalId, periodId: periodId);
}

class _GetAnimal extends Mock implements GetAnimalByIdUseCase {}

void main() {
  testWidgets(
    'moves a confirmed unread notice to Nuevas and asks before deleting',
    (tester) async {
      final auth = _AuthBloc();
      when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
      when(
        () => auth.stream,
      ).thenAnswer((_) => const Stream<AuthState>.empty());
      final repository = _Repository();
      final notice = NotificationItem(
        id: 'read-notice',
        transferId: '',
        title: 'Aviso de prueba',
        text: '',
        readAt: DateTime.utc(2026),
      );
      var items = [notice];
      var count = 0;
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => TransferPage(items, null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => count);
      when(() => repository.markNotificationUnread(notice.id)).thenAnswer((
        _,
      ) async {
        count = 1;
        return notice.withReadAt(null);
      });
      when(() => repository.markNotificationRead(notice.id)).thenAnswer((
        _,
      ) async {
        count = 0;
        return notice.readAt!;
      });
      when(() => repository.deleteNotification(notice.id)).thenAnswer((
        _,
      ) async {
        items = [];
      });
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(
            home: AnimalTransferNotificationsScreen(repository: repository),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final options = find.bySemanticsLabel('Opciones de notificación');
      Future<void> select(String action) async {
        final anchor = tester.getCenter(options);
        await tester.tap(options);
        await tester.pumpAndSettle();
        final menuItem = find.widgetWithText(PopupMenuItem<String>, action);
        expect(tester.getTopRight(menuItem).dx, closeTo(anchor.dx, 1));
        expect(tester.getTopLeft(menuItem).dy, greaterThan(anchor.dy));
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      await select('Marcar no leída');
      expect(find.text('Nuevas (1)'), findsOneWidget);
      expect(find.text('Notificaciones previas'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CircleAvatar &&
              widget.backgroundColor == AppColors.secondaryCoral,
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Marcar como leída'));
      await tester.pumpAndSettle();

      await select('Eliminar');
      expect(
        find.text('¿Está seguro de que desea eliminar esta notificación?'),
        findsOneWidget,
      );
      verifyNever(() => repository.deleteNotification(notice.id));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Notificaciones previas'), findsOneWidget);

      await select('Eliminar');
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      verify(() => repository.deleteNotification(notice.id)).called(1);
      expect(find.text('Notificaciones previas'), findsNothing);
    },
  );
  test('formato compartido de la hora del aviso', () {
    final now = DateTime(2026, 12, 10, 18);
    expect(
      formatNotificationDate(DateTime(2026, 12, 10, 9), now: now),
      'Hoy, hace 9 horas.',
    );
    expect(
      formatNotificationDate(DateTime(2026, 12, 10, 17, 59), now: now),
      'Hoy, hace 1 minuto.',
    );
    expect(
      formatNotificationDate(DateTime(2026, 12, 9, 18), now: now),
      '09/12/2026.',
    );
    expect(formatNotificationDate(null, now: now), isNull);
  });

  testWidgets('ordena por fecha incluso al abrir un aviso antiguo o paginar', (
    tester,
  ) async {
    final auth = _AuthBloc();
    final repository = _Repository();
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    when(() => repository.unreadNotificationCount()).thenAnswer((_) async => 0);
    NotificationItem notice(String id, DateTime? date) => NotificationItem(
      id: id,
      transferId: '',
      title: id,
      text: 'Vínculo eliminado.',
      type: NotificationItem.genealogyLinkRemoved,
      createdAt: date,
    );
    final focused = notice('push', DateTime(2020, 12, 7));
    final newer = notice('reciente', DateTime(2020, 12, 8));
    final newest = notice('más reciente', DateTime(2020, 12, 9));
    final undated = notice('sin fecha', null);
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => TransferPage([undated, newer], 'next'));
    when(
      () => repository.listNotifications(cursor: 'next'),
    ).thenAnswer((_) async => TransferPage([newest], null));

    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          home: AnimalTransferNotificationsScreen(
            repository: repository,
            initialNotification: focused,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Iterable<String> rowIds() => tester
        .widgetList<GenealogyNotificationRow>(
          find.byType(GenealogyNotificationRow),
        )
        .map((row) => row.item.id);
    expect(rowIds(), ['reciente', 'push', 'sin fecha']);
    expect(find.text('Genealogía - 08/12/2020.'), findsOneWidget);

    await tester.tap(find.text('Cargar más'));
    await tester.pumpAndSettle();
    expect(rowIds(), ['más reciente', 'reciente', 'push', 'sin fecha']);
  });

  testWidgets('renders the agenda reminder and opens Agenda with its event ID', (
    tester,
  ) async {
    final auth = _AuthBloc();
    final repository = _Repository();
    const item = NotificationItem(
      id: 'calendar-notice',
      transferId: '',
      calendarEventId: '11111111-1111-4111-8111-111111111111',
      title: 'Recordatorio de Agenda',
      text:
          'Recuerde que tiene un evento programado Consulta de Thor el 16/12/2026 a las 7:00 p.m.',
      type: NotificationItem.calendarReminderType,
    );
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => const TransferPage([item], null));
    when(() => repository.unreadNotificationCount()).thenAnswer((_) async => 1);
    when(
      () => repository.markNotificationRead(item.id),
    ).thenAnswer((_) async => DateTime(2026));

    Object? arguments;
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          home: AnimalTransferNotificationsScreen(repository: repository),
          routes: {
            AppRoutes.home: (context) {
              arguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('Agenda abierta'));
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final message = find.text(item.text, findRichText: true);
    expect(message, findsOneWidget);
    expect(find.text('Agenda'), findsOneWidget);
    expect(find.byIcon(Icons.event_note), findsOneWidget);
    expect(find.byTooltip('Marcar como leída'), findsOneWidget);

    await tester.tap(message);
    await tester.pumpAndSettle();
    expect(find.text('Agenda abierta'), findsOneWidget);
    expect(arguments, {
      homeInitialSectionArgument: homeAgendaSection,
      homeAgendaEventArgument: item.calendarEventId,
    });
    verify(() => repository.markNotificationRead(item.id)).called(1);
  });

  testWidgets('opens Agenda from the initial calendar push', (tester) async {
    final auth = _AuthBloc();
    final repository = _Repository();
    final push = _Push();
    const notificationId = '11111111-1111-4111-8111-111111111111';
    const eventId = '22222222-2222-4222-8222-222222222222';
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    when(
      () => push.received,
    ).thenAnswer((_) => const Stream<ForegroundPush>.empty());
    when(
      () => push.opened,
    ).thenAnswer((_) => const Stream<Map<String, dynamic>>.empty());
    when(() => push.syncInstallation(any())).thenAnswer((_) async {});
    when(() => push.takeInitialMessage()).thenAnswer(
      (_) async => {
        'type': NotificationItem.calendarReminderType,
        'schemaVersion': '1',
        'notificationId': notificationId,
        'calendarEventId': eventId,
      },
    );
    when(
      () => repository.markNotificationRead(notificationId),
    ).thenAnswer((_) async => DateTime(2026));

    Object? arguments;
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          home: TransferPushCoordinator(
            repository: repository,
            push: push,
            child: const Scaffold(body: Text('Inicio')),
          ),
          routes: {
            AppRoutes.home: (context) {
              arguments = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('Agenda abierta'));
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Agenda abierta'), findsOneWidget);
    expect(arguments, {
      homeInitialSectionArgument: homeAgendaSection,
      homeAgendaEventArgument: eventId,
    });
    verify(() => repository.markNotificationRead(notificationId)).called(1);
  });

  for (final (type, initial, status, wrongTransfer) in [
    ('ANIMAL_TRANSFER_ACCEPTED', true, null, false),
    ('ANIMAL_TRANSFER_ACCEPTED', false, null, false),
    ('ANIMAL_TRANSFER_MIXED_RESULT', true, null, false),
    ('ANIMAL_TRANSFER_REJECTED', false, null, false),
    ('ANIMAL_TRANSFER_ACCEPTED', true, 403, false),
    ('ANIMAL_TRANSFER_REJECTED', true, 404, false),
    ('ANIMAL_TRANSFER_ACCEPTED', true, null, true),
  ]) {
    testWidgets(
      'opens the transfer inbox from $type ($initial, $status, $wrongTransfer)',
      (tester) async {
        final auth = _AuthBloc();
        final repository = _Repository();
        final push = _Push();
        final opened = StreamController<Map<String, dynamic>>();
        addTearDown(opened.close);
        const noticeId = '11111111-1111-4111-8111-111111111111';
        const transferId = '22222222-2222-4222-8222-222222222222';
        final payload = {
          'schemaVersion': '1',
          'type': type,
          'notificationId': noticeId,
          'transferId': transferId,
        };
        final notice = NotificationItem(
          id: noticeId,
          transferId: wrongTransfer ? 'other-transfer' : transferId,
          title: 'Transferencia completada',
          text: 'Resultado recibido',
          type: type,
        );
        when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
        when(() => auth.stream).thenAnswer((_) => const Stream.empty());
        when(() => push.received).thenAnswer((_) => const Stream.empty());
        when(() => push.opened).thenAnswer((_) => opened.stream);
        when(() => push.syncInstallation(any())).thenAnswer((_) async {});
        when(
          () => push.takeInitialMessage(),
        ).thenAnswer((_) async => initial ? payload : null);
        when(() => repository.getNotification(noticeId)).thenAnswer((_) async {
          if (status != null) {
            throw ApiException(
              message: 'Aviso no disponible',
              statusCode: status,
            );
          }
          return notice;
        });
        when(
          () => repository.listNotifications(),
        ).thenAnswer((_) async => const TransferPage([], null));
        when(
          () => repository.unreadNotificationCount(),
        ).thenAnswer((_) async => 0);
        when(
          () => repository.markNotificationRead(noticeId),
        ).thenAnswer((_) async => DateTime.utc(2026));
        await tester.pumpWidget(
          BlocProvider<AuthBloc>.value(
            value: auth,
            child: MaterialApp(
              home: TransferPushCoordinator(
                push: push,
                repository: repository,
                child: const Scaffold(body: Text('Inicio')),
              ),
            ),
          ),
        );
        if (!initial) opened.add(payload);
        await tester.pumpAndSettle();

        expect(find.byType(AnimalTransferNotificationsScreen), findsOneWidget);
        expect(find.byType(AnimalTransferDetailScreen), findsNothing);
        verify(() => repository.getNotification(noticeId)).called(1);
        verifyNever(() => repository.getDetail(any()));
        if (status == null && !wrongTransfer) {
          expect(
            find.textContaining('Resultado recibido', findRichText: true),
            findsOneWidget,
          );
          verifyNever(() => repository.markNotificationRead(noticeId));
          await tester.tap(
            find.textContaining('Resultado recibido', findRichText: true),
          );
          await tester.pumpAndSettle();
          verify(() => repository.markNotificationRead(noticeId)).called(1);
          verifyNever(() => repository.getDetail(any()));
          expect(
            find.byType(AnimalTransferNotificationsScreen),
            findsOneWidget,
          );
        } else {
          expect(
            find.textContaining('Resultado recibido', findRichText: true),
            findsNothing,
          );
          verifyNever(() => repository.markNotificationRead(any()));
        }
      },
    );
  }

  for (final type in [
    NotificationItem.genealogyLinkAdded,
    NotificationItem.genealogyLinkRemoved,
    NotificationItem.genealogyAccepted,
    'ANIMAL_GENEALOGY_REJECTED',
    NotificationItem.genealogyResponseAccepted,
    NotificationItem.genealogyResponseRejected,
  ]) {
    Future<void> checkNavigation(
      WidgetTester tester, {
      bool fromPush = false,
    }) async {
      const animalId = '44444444-4444-4444-8444-444444444444';
      final senderResult = NotificationItem.genealogySenderResults.contains(
        type,
      );
      const requestId = '33333333-3333-4333-8333-333333333333';
      const noticeId = '11111111-1111-4111-8111-111111111111';
      final auth = _AuthBloc();
      final repository = _Repository();
      final loadAnimal = _GetAnimal();
      final genealogy = _GenealogyRepository();
      when(
        () => genealogy.tree(animalId, periodId: any(named: 'periodId')),
      ).thenAnswer((_) async => []);
      di.sl.registerSingleton<AnimalGenealogyRepository>(genealogy);
      addTearDown(() => di.sl.unregister<AnimalGenealogyRepository>());
      di.sl.registerSingleton<GetAnimalByIdUseCase>(loadAnimal);
      addTearDown(() => di.sl.unregister<GetAnimalByIdUseCase>());
      final result =
          type != NotificationItem.genealogyLinkRemoved &&
          type != NotificationItem.genealogyLinkAdded;
      final alreadyRead = type.endsWith('REJECTED');
      if (result) {
        when(() => genealogy.request(requestId)).thenAnswer(
          (_) async => GenealogyRequest(
            id: requestId,
            sourceAnimalId: animalId,
            sourceName: 'Thor',
            targetAnimalId: 'other',
            targetName: 'Otro',
            relationship: GenealogyRelationship.partner,
            status: alreadyRead ? 'REJECTED' : 'ACCEPTED',
            incoming: !senderResult,
          ),
        );
      }
      final item = NotificationItem(
        id: noticeId,
        transferId: '',
        animalId: result ? 'other' : animalId,
        genealogyRequestId: result ? requestId : null,
        readAt: alreadyRead ? DateTime(2026) : null,
        title: '',
        text: '',
        genealogyRemovalActorName: 'María Ruiz',
        genealogyAdditionActorName: 'María Ruiz',
        genealogyAdditionFamilyBranchId: 'family',
        type: type,
      );
      when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
      when(
        () => auth.stream,
      ).thenAnswer((_) => const Stream<AuthState>.empty());
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => TransferPage([item], null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => 1);
      when(
        () => repository.markNotificationRead(item.id),
      ).thenAnswer((_) async => DateTime(2026));
      when(() => loadAnimal(animalId)).thenAnswer(
        (_) async => const Right(
          AnimalEntity(
            id: animalId,
            name: 'Thor',
            species: 'CAT',
            breed: '',
            sex: '',
            reproductiveStatus: '',
            hasChip: false,
            isAssociationMember: false,
            temperament: [],
            diagnosis: [],
            ownerId: '',
          ),
        ),
      );
      final push = _Push();
      final opened = StreamController<Map<String, dynamic>>.broadcast();
      addTearDown(opened.close);
      final payload = {
        'schemaVersion': '1',
        'type': type,
        'notificationId': noticeId,
        if (result) 'genealogyRequestId': requestId else 'animalId': animalId,
      };
      if (fromPush) {
        when(
          () => repository.getNotification(noticeId),
        ).thenAnswer((_) async => item);
        when(() => push.received).thenAnswer((_) => const Stream.empty());
        when(() => push.opened).thenAnswer((_) => opened.stream);
        when(() => push.syncInstallation(any())).thenAnswer((_) async {});
        when(
          () => push.takeInitialMessage(),
        ).thenAnswer((_) async => alreadyRead ? null : payload);
      }
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(
            home: fromPush
                ? TransferPushCoordinator(
                    push: push,
                    repository: repository,
                    child: const Scaffold(),
                  )
                : AnimalTransferNotificationsScreen(repository: repository),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (fromPush &&
          (alreadyRead || type == NotificationItem.genealogyLinkAdded)) {
        opened.add(payload);
        await tester.pumpAndSettle();
        verify(() => repository.getNotification(noticeId)).called(1);
      }
      if (!fromPush) {
        final message = result
            ? find.byType(GenealogyNotificationRow)
            : find.textContaining(
                type == NotificationItem.genealogyLinkAdded
                    ? 'María Ruiz agregó'
                    : 'María Ruiz eliminó',
                findRichText: true,
              );
        expect(message, findsOneWidget);
        expect(find.text('Confirmar'), findsNothing);
        await tester.tap(message);
      }
      await tester.pumpAndSettle();
      expect(
        find.byType(AnimalGenealogyScreen),
        !senderResult && type != NotificationItem.genealogyLinkAdded
            ? findsNothing
            : findsOneWidget,
      );
      if (alreadyRead) {
        verifyNever(() => repository.markNotificationRead(item.id));
      } else {
        verify(() => repository.markNotificationRead(item.id)).called(1);
      }
      if (senderResult) {
        verify(() => genealogy.tree(animalId, periodId: null)).called(1);
      }
    }

    testWidgets(
      'genealogy link notice navigation ($type)',
      (tester) => checkNavigation(tester),
    );
    if (NotificationItem.genealogySenderResults.contains(type) ||
        type == NotificationItem.genealogyLinkAdded) {
      testWidgets(
        'push abre genealogía del emisor ($type)',
        (tester) => checkNavigation(tester, fromPush: true),
      );
    }
  }

  testWidgets('muestra carga y reutiliza el aviso de genealogía al reabrir', (
    tester,
  ) async {
    final auth = _AuthBloc();
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    final repository = _Repository();
    final genealogy = _GenealogyRepository();
    di.sl.registerSingleton<AnimalGenealogyRepository>(genealogy);
    addTearDown(() => di.sl.unregister<AnimalGenealogyRepository>());
    final cubit = TransferNotificationsCubit(repository);
    addTearDown(cubit.close);
    final page = Completer<TransferPage<NotificationItem>>();
    final detail = Completer<GenealogyRequest>();
    final secondDetail = Completer<GenealogyRequest>();
    when(() => repository.listNotifications()).thenAnswer((_) => page.future);
    when(() => repository.unreadNotificationCount()).thenAnswer((_) async => 0);
    when(() => genealogy.request('request')).thenAnswer((_) => detail.future);
    when(
      () => genealogy.request('second'),
    ).thenAnswer((_) => secondDetail.future);

    final screen = BlocProvider<AuthBloc>.value(
      value: auth,
      child: MaterialApp(
        home: AnimalTransferNotificationsScreen(
          repository: repository,
          notifications: cubit,
        ),
      ),
    );
    await tester.pumpWidget(screen);
    final loading = find.byType(CircularProgressIndicator);
    expect(loading, findsOneWidget);
    final loadingCenter = tester.getCenter(loading);
    page.complete(
      const TransferPage([
        NotificationItem(
          id: 'notice',
          transferId: '',
          genealogyRequestId: 'request',
          title: '',
          text: '',
          type: NotificationItem.genealogyAccepted,
        ),
        NotificationItem(
          id: 'second-notice',
          transferId: '',
          genealogyRequestId: 'second',
          title: '',
          text: '',
          type: NotificationItem.genealogyAccepted,
        ),
      ], null),
    );
    await tester.pump();
    expect(loading, findsOneWidget);
    expect(tester.getCenter(loading), loadingCenter);
    expect(find.text('Parentesco confirmado'), findsNothing);

    detail.complete(
      GenealogyRequest(
        id: 'request',
        sourceName: 'Thor',
        targetName: 'Berlín',
        targetAnimalId: 'berlin',
        responderName: 'María Ruiz',
        relationship: GenealogyRelationship.child,
        status: 'ACCEPTED',
        incoming: false,
      ),
    );
    final message = find.textContaining(
      'María Ruiz aceptó',
      findRichText: true,
    );
    await tester.pump();
    expect(loading, findsOneWidget);
    expect(message, findsNothing);
    secondDetail.complete(
      GenealogyRequest(
        id: 'second',
        sourceName: 'Thor',
        targetName: 'Berlín',
        targetAnimalId: 'berlin',
        responderName: 'Camila',
        relationship: GenealogyRelationship.child,
        status: 'ACCEPTED',
        incoming: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(message, findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(screen);
    expect(message, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    verify(() => repository.listNotifications()).called(2);
    verify(() => genealogy.request('request')).called(1);
    verify(() => genealogy.request('second')).called(1);
  });

  for (final (accept, fromPush, partial) in [
    (true, false, false),
    (false, false, false),
    (true, true, false),
    (false, true, false),
    (true, false, true),
    (true, true, true),
  ]) {
    testWidgets(
      '${partial
          ? 'mantiene pendiente la aprobación parcial'
          : accept
          ? 'confirma y abre'
          : 'rechaza sin abrir'} desde ${fromPush ? 'el push' : 'la bandeja'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(380, 670);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final auth = _AuthBloc();
        when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
        when(
          () => auth.stream,
        ).thenAnswer((_) => const Stream<AuthState>.empty());
        final repository = _Repository();
        final genealogy = _GenealogyRepository();
        final loadAnimal = _GetAnimal();
        di.sl.registerSingleton<AnimalGenealogyRepository>(genealogy);
        di.sl.registerSingleton<GetAnimalByIdUseCase>(loadAnimal);
        addTearDown(() async {
          await di.sl.unregister<AnimalGenealogyRepository>();
          await di.sl.unregister<GetAnimalByIdUseCase>();
        });
        const requestId = '22222222-2222-4222-8222-222222222222';
        const item = NotificationItem(
          id: '11111111-1111-4111-8111-111111111111',
          transferId: '',
          genealogyRequestId: requestId,
          animalId: 'thor',
          title: 'Solicitud de parentesco',
          text: 'Otro tutor: Lorena Villa.',
          type: NotificationItem.genealogyReceived,
        );
        DateTime? readAt;
        String status = 'PENDING';
        var acted = false;
        when(() => repository.listNotifications()).thenAnswer(
          (_) async => TransferPage([
            if (!fromPush) (readAt == null ? item : item.withReadAt(readAt!)),
          ], null),
        );
        when(
          () => repository.unreadNotificationCount(),
        ).thenAnswer((_) async => readAt == null ? 1 : 0);
        when(
          () => repository.markNotificationRead(item.id),
        ).thenAnswer((_) async => readAt = DateTime.now());
        GenealogyRequest request() => GenealogyRequest(
          id: requestId,
          sourceName: 'Luna',
          sourceCode: 'AR-C002',
          targetName: 'Thor',
          targetCode: 'AR-F010',
          targetAnimalId: 'thor',
          senderName: 'Lorena Villa',
          relationship: GenealogyRelationship.sibling,
          status: status,
          incoming: true,
          approvals: partial
              ? (
                  requiredCount: 2,
                  accepted: acted ? 1 : 0,
                  canDecide: !acted,
                  viewerDecision: acted ? 'ACCEPT' : null,
                )
              : null,
        );
        when(
          () => genealogy.request(requestId),
        ).thenAnswer((_) async => request());
        when(() => genealogy.decide(requestId, accept: accept)).thenAnswer((
          _,
        ) async {
          acted = true;
          status = partial
              ? 'PENDING'
              : accept
              ? 'ACCEPTED'
              : 'REJECTED';
          return request();
        });
        when(() => loadAnimal('thor')).thenAnswer(
          (_) async => const Right(
            AnimalEntity(
              id: 'thor',
              name: 'Thor',
              code: 'AR-F010',
              species: 'CAT',
              breed: '',
              sex: '',
              reproductiveStatus: '',
              hasChip: false,
              isAssociationMember: false,
              temperament: [],
              diagnosis: [],
              ownerId: '',
            ),
          ),
        );
        when(() => genealogy.tree('thor')).thenAnswer((_) async => []);
        final push = _Push();
        final notificationData = {
          'schemaVersion': '1',
          'type': item.type,
          'notificationId': item.id,
          'genealogyRequestId': requestId,
        };
        final opened = fromPush && accept && !partial
            ? StreamController<Map<String, dynamic>>()
            : null;
        if (opened != null) addTearDown(opened.close);
        if (fromPush) {
          when(
            () => repository.getNotification(item.id),
          ).thenAnswer((_) async => item);
          when(() => push.opened).thenAnswer(
            (_) => opened?.stream ?? const Stream<Map<String, dynamic>>.empty(),
          );
          when(
            () => push.received,
          ).thenAnswer((_) => const Stream<ForegroundPush>.empty());
          when(() => push.syncInstallation(any())).thenAnswer((_) async {});
          when(
            () => push.takeInitialMessage(),
          ).thenAnswer((_) async => opened == null ? notificationData : null);
        }

        await tester.pumpWidget(
          BlocProvider<AuthBloc>.value(
            value: auth,
            child: MaterialApp(
              home: fromPush
                  ? TransferPushCoordinator(
                      repository: repository,
                      push: push,
                      child: const Scaffold(body: Text('Inicio')),
                    )
                  : AnimalTransferNotificationsScreen(repository: repository),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (opened != null) {
          opened.add(notificationData);
          await tester.pumpAndSettle();
        }
        expect(
          tester.widget<AppUserAvatar>(find.byType(AppUserAvatar)).name,
          'Lorena Villa',
        );
        if (fromPush) {
          verify(() => repository.getNotification(item.id)).called(1);
        }
        expect(find.byType(AnimalTransferNotificationsScreen), findsOneWidget);
        expect(find.text('Notificaciones'), findsOneWidget);
        expect(
          find.textContaining('Lorena Villa', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Otro tutor', findRichText: true),
          findsNothing,
        );
        final noticeText = find.textContaining(
          'Lorena Villa quiere vincular a Luna y Thor como hermanos.',
          findRichText: true,
        );
        await tester.tap(noticeText);
        await tester.pumpAndSettle();
        expect(find.byType(AnimalTransferNotificationsScreen), findsOneWidget);
        verifyNever(() => loadAnimal(any()));
        expect(find.text('Confirmar'), findsOneWidget);
        expect(find.text('Rechazar'), findsOneWidget);
        await tester.tap(find.text(accept ? 'Confirmar' : 'Rechazar'));
        await tester.pumpAndSettle();
        verify(() => genealogy.decide(requestId, accept: accept)).called(1);
        verify(() => repository.markNotificationRead(item.id)).called(1);
        if (partial) {
          expect(
            find.textContaining(
              'quiere vincular a Luna y Thor como hermanos',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(find.text('Pendiente de la otra aprobación'), findsOneWidget);
          expect(find.text('Confirmar'), findsNothing);
          expect(find.text('Rechazar'), findsNothing);
          verifyNever(() => loadAnimal(any()));
        } else if (accept) {
          expect(
            tester
                .widget<AnimalGenealogyScreen>(
                  find.byType(AnimalGenealogyScreen),
                )
                .animal
                .id,
            'thor',
          );
          await tester.tap(find.bySemanticsLabel('Cerrar'));
          await tester.pumpAndSettle();
          expect(
            find.textContaining(
              'Luna y Thor ahora son hermanos.',
              findRichText: true,
            ),
            findsOneWidget,
          );
        } else {
          final rejected = find.textContaining(
            'Rechazaste la solicitud de parentesco para vincular a Luna y Thor como hermanos.',
            findRichText: true,
          );
          expect(rejected, findsOneWidget);
          expect(find.text('Confirmar'), findsNothing);
          await tester.tap(rejected);
          await tester.pumpAndSettle();
          expect(
            find.byType(AnimalTransferNotificationsScreen),
            findsOneWidget,
          );
          verifyNever(() => loadAnimal(any()));
        }
      },
    );
  }

  for (final (accepted, viewerAccepted) in [
    (true, true),
    (false, false),
    (false, true),
  ]) {
    testWidgets(
      'une el aviso recibido y su resultado ($accepted, $viewerAccepted)',
      (tester) async {
        final auth = _AuthBloc();
        final repository = _Repository();
        final genealogy = _GenealogyRepository();
        di.sl.registerSingleton<AnimalGenealogyRepository>(genealogy);
        addTearDown(() => di.sl.unregister<AnimalGenealogyRepository>());
        when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
        when(
          () => auth.stream,
        ).thenAnswer((_) => const Stream<AuthState>.empty());

        final resultType = accepted
            ? NotificationItem.genealogyResponseAccepted
            : NotificationItem.genealogyResponseRejected;
        NotificationItem notice(String id, String requestId, String type) =>
            NotificationItem(
              id: id,
              transferId: '',
              title: '',
              text: '',
              type: type,
              genealogyRequestId: requestId,
            );
        final readAt = DateTime.utc(2026, 12, 10);
        final received = notice(
          'received',
          'request',
          NotificationItem.genealogyReceived,
        );
        final result = notice('result', 'request', resultType);
        final other = notice(
          'other',
          'another-request',
          resultType,
        ).withReadAt(readAt);
        when(() => repository.listNotifications()).thenAnswer(
          (_) async => TransferPage([received, other, result], null),
        );
        var unread = 2;
        when(
          () => repository.unreadNotificationCount(),
        ).thenAnswer((_) async => unread);
        for (final item in [received, result]) {
          when(() => repository.markNotificationRead(item.id)).thenAnswer((
            _,
          ) async {
            unread--;
            return readAt;
          });
        }
        for (final id in ['request', 'another-request']) {
          when(() => genealogy.request(id)).thenAnswer(
            (_) async => GenealogyRequest(
              id: id,
              sourceName: 'Papá',
              targetName: 'Negro',
              targetAnimalId: 'negro',
              relationship: GenealogyRelationship.child,
              status: accepted ? 'ACCEPTED' : 'REJECTED',
              incoming: true,
              approvals: (
                requiredCount: 2,
                accepted: accepted ? 2 : (viewerAccepted ? 1 : 0),
                canDecide: false,
                viewerDecision: viewerAccepted ? 'ACCEPT' : 'REJECT',
              ),
            ),
          );
        }

        await tester.pumpWidget(
          BlocProvider<AuthBloc>.value(
            value: auth,
            child: MaterialApp(
              home: AnimalTransferNotificationsScreen(repository: repository),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rows = tester.widgetList<GenealogyNotificationRow>(
          find.byType(GenealogyNotificationRow),
        );
        expect(rows.map((row) => row.item.id), ['result', 'other']);
        expect(rows.first.item.type, resultType);
        expect(
          find.textContaining(
            viewerAccepted ? 'Aceptaste' : 'Rechazaste',
            findRichText: true,
          ),
          findsNWidgets(2),
        );
        expect(
          find.text('Solicitud rechazada'),
          !accepted && viewerAccepted ? findsNWidgets(2) : findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('result')));
        await tester.pumpAndSettle();
        verify(() => repository.markNotificationRead(received.id)).called(1);
        verify(() => repository.markNotificationRead(result.id)).called(1);
        verifyNever(() => repository.markNotificationRead(other.id));
        expect(find.text('Nuevas (0)'), findsOneWidget);
      },
    );
  }

  testWidgets('el detalle vigente determina si el vínculo ya se estableció', (
    tester,
  ) async {
    for (final status in ['PENDING', 'ACCEPTED']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GenealogyNotificationRow(
              item: const NotificationItem(
                id: 'notice',
                transferId: '',
                genealogyRequestId: 'request',
                type: NotificationItem.genealogyAccepted,
                title: 'Vínculo de hermanos establecido',
                text: 'Luna y Thor ahora son hermanos.',
                genealogySibling: (sourceName: 'Luna', targetName: 'Thor'),
              ),
              request: GenealogyRequest(
                id: 'request',
                sourceName: 'Luna',
                targetName: 'Thor',
                targetAnimalId: 'thor',
                relationship: GenealogyRelationship.sibling,
                status: status,
                incoming: false,
              ),
              code: '',
              species: '',
              showActions: false,
            ),
          ),
        ),
      );
      final accepted = status == 'ACCEPTED';
      expect(
        find.textContaining(
          'Vínculo de hermanos establecido\nLuna y Thor ahora son hermanos.',
          findRichText: true,
        ),
        accepted ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('Solicitud pendiente', findRichText: true),
        accepted ? findsNothing : findsOneWidget,
      );
    }
  });

  for (final (relationship, message) in [
    (
      GenealogyRelationship.partner,
      'Lorena Villa indicó un vínculo de pareja entre Thor y Berlín.',
    ),
    (
      GenealogyRelationship.child,
      'Lorena Villa quiere vincular a Berlín como cría de Thor.',
    ),
    (
      GenealogyRelationship.parent,
      'Lorena Villa quiere vincular a Berlín como progenitor de Thor.',
    ),
  ]) {
    testWidgets('muestra la solicitud recibida de ${relationship.name}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GenealogyNotificationRow(
              item: const NotificationItem(
                id: 'notice',
                transferId: '',
                title: '',
                text: '',
                type: NotificationItem.genealogyReceived,
              ),
              request: GenealogyRequest(
                id: 'request',
                sourceName: 'Thor',
                targetName: 'Berlín',
                targetAnimalId: 'berlin',
                senderName: 'Lorena Villa',
                relationship: relationship,
                status: 'PENDING',
                incoming: true,
              ),
              code: '',
              species: '',
              showActions: true,
            ),
          ),
        ),
      );
      expect(find.text(message, findRichText: true), findsOneWidget);
      expect(find.text('Rechazar'), findsOneWidget);
      expect(find.text('Confirmar'), findsOneWidget);
    });
  }

  for (final accept in [true, false]) {
    testWidgets(
      'muestra al emisor si el otro tutor ${accept ? 'aceptó' : 'rechazó'}',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: GenealogyNotificationRow(
                item: NotificationItem(
                  id: 'notice',
                  transferId: '',
                  title: '',
                  text: '',
                  type: accept
                      ? NotificationItem.genealogyAccepted
                      : 'ANIMAL_GENEALOGY_RESPONSE_REJECTED',
                ),
                request: GenealogyRequest(
                  id: 'request',
                  sourceName: 'Thor',
                  targetName: 'Berlín',
                  targetAnimalId: 'berlin',
                  senderName: 'Lorena Villa',
                  responderName: accept ? 'María Ruiz' : null,
                  relationship: GenealogyRelationship.child,
                  status: accept ? 'ACCEPTED' : 'REJECTED',
                  incoming: false,
                ),
                code: '',
                species: '',
                showActions: false,
              ),
            ),
          ),
        );
        expect(
          find.text(
            '${accept ? 'María Ruiz aceptó' : 'El otro tutor rechazó'} la solicitud de parentesco para vincular a Berlín como cría de Thor.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(find.text('Rechazar'), findsNothing);
        expect(find.text('Confirmar'), findsNothing);
      },
    );
  }

  testWidgets('centra el estado vacío con el estilo de Mis animales', (
    tester,
  ) async {
    final auth = _AuthBloc();
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    final repository = _Repository();
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => const TransferPage<NotificationItem>([], null));
    when(() => repository.unreadNotificationCount()).thenAnswer((_) async => 0);

    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          home: AnimalTransferNotificationsScreen(repository: repository),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final message = find.text('No tienes notificaciones todavía.');
    final viewport = find.byType(CustomScrollView);
    expect(tester.getCenter(message), tester.getCenter(viewport));
    expect(
      tester.widget<Text>(message).style,
      AppTypography.body4.copyWith(color: AppColors.greyTextos),
    );
  });

  testWidgets('aviso vencido del emisor muestra el animal y feedback de error', (
    tester,
  ) async {
    final auth = _AuthBloc();
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    final repository = _Repository();
    const item = NotificationItem(
      id: 'expired',
      transferId: 'transfer',
      title: 'Solicitud vencida',
      text: '',
      type: 'ANIMAL_TRANSFER_EXPIRED',
    );
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => TransferPage([item], null));
    var unread = 1;
    when(
      () => repository.unreadNotificationCount(),
    ).thenAnswer((_) async => unread);
    when(() => repository.markNotificationRead(item.id)).thenAnswer((_) async {
      unread = 0;
      return DateTime.now();
    });
    when(() => repository.getDetail(item.transferId)).thenAnswer(
      (_) async => const TransferDetail(
        TransferRequest(
          id: 'transfer',
          status: 'EXPIRED',
          version: 1,
          recipientName: 'Tutor',
          animalCount: 1,
        ),
        TransferPage([
          TransferItem(
            id: 'item',
            animalId: 'animal',
            animalName: 'Luna',
            animalCode: 'AR-1',
            status: 'EXPIRED',
          ),
        ], null),
      ),
    );
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          home: AnimalTransferNotificationsScreen(repository: repository),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<NotificationBell>(find.byType(NotificationBell)).unread,
      1,
    );
    await tester.tap(find.textContaining(item.title, findRichText: true));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'El tiempo de respuesta de la transferencia ha expirado. El animal Luna/AR-1 no pudo ser enviado y permanece en tu cuenta.',
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<CustomSnackBar>(find.byType(CustomSnackBar)).isError,
      isTrue,
    );
    expect(find.byType(AnimalTransferDetailScreen), findsNothing);
    expect(
      tester.widget<NotificationBell>(find.byType(NotificationBell)).unread,
      0,
    );
    verify(() => repository.markNotificationRead(item.id)).called(1);
    await tester.pump(const Duration(seconds: 5));
  });

  for (final type in [
    'ANIMAL_TRANSFER_PENDING',
    'ANIMAL_TRANSFER_ACCEPTED',
    'ANIMAL_TRANSFER_REJECTED',
    'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED',
    'ANIMAL_TRANSFER_RECIPIENT_REJECTED',
    'ANIMAL_TRANSFER_MIXED_RESULT',
    NotificationItem.recipientMixedResult,
    'ANIMAL_TRANSFER_EXPIRED',
    'RECHAZO_HISTORICO',
  ]) {
    testWidgets('$type conserva la bandeja si no hay destino disponible', (
      tester,
    ) async {
      final auth = _AuthBloc();
      when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
      when(
        () => auth.stream,
      ).thenAnswer((_) => const Stream<AuthState>.empty());
      final repository = _Repository();
      final (originalTitle, body, formattedTitle, highlights) = switch (type) {
        'ANIMAL_TRANSFER_PENDING' => (
          'Transferencia de 1 animal a Vanessa . Pendiente de aceptación',
          '',
          'Transferencia de 1 animal a Vanessa. Pendiente de aceptación.',
          ['Pendiente de aceptación.'],
        ),
        'ANIMAL_TRANSFER_ACCEPTED' => (
          'Transferencia completada',
          'Bárbara James ha aceptado la transferencia',
          'Bárbara James ha aceptado la transferencia.',
          <String>[],
        ),
        'ANIMAL_TRANSFER_REJECTED' => (
          'Transferencia completada',
          'Bárbara ha rechazado la transferencia de 1 animal. Volverás a verlo en «Mis animales».',
          'Bárbara ha rechazado la transferencia de 1 animal. Volverás a verlo en «Mis animales».',
          ['Bárbara ha rechazado la transferencia de 1 animal.'],
        ),
        'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED' => (
          'Aceptaste la transferencia de 1 animal de Bárbara puedes verlo en «Mis animales».',
          '',
          'Aceptaste la transferencia de 1 animal de Bárbara. Puedes verlo en «Mis animales».',
          ['Aceptaste la transferencia de 1 animal de Bárbara.'],
        ),
        'ANIMAL_TRANSFER_RECIPIENT_REJECTED' => (
          'Rechazaste la transferencia de [1] animal(es) de [Bárbara James]',
          '',
          'Rechazaste la transferencia de [1] animal de [Bárbara James].',
          ['[1]', '[Bárbara James]'],
        ),
        'ANIMAL_TRANSFER_MIXED_RESULT' => (
          '[Bárbara] aceptó 3 de 5 animales. Los rechazados vuelven a «Mis animales».',
          '',
          '[Bárbara] aceptó [3/5] animales. Los rechazados vuelven a «Mis animales».',
          ['[Bárbara] aceptó [3/5] animales.'],
        ),
        NotificationItem.recipientMixedResult => (
          'Aceptaste [2/3] animales de Uberney.',
          'Consulta los animales aceptados en “Mis animales”.',
          'Aceptaste [2/3] animales de Uberney. Consulta los animales aceptados en “Mis animales”.',
          ['Aceptaste [2/3] animales de Uberney.'],
        ),
        'ANIMAL_TRANSFER_EXPIRED' => (
          'El tiempo de la transferencia expiró',
          '',
          'El tiempo de la transferencia expiró.',
          <String>[],
        ),
        _ => (
          'Rechazaste la transferencia de 1 animal de Uberney zapata',
          'Tu respuesta quedó registrada.',
          'Rechazaste la transferencia de 1 animal de Uberney zapata.',
          ['1', 'Uberney zapata'],
        ),
      };
      final item = NotificationItem(
        id: 'notice',
        transferId: 'transfer',
        title: originalTitle,
        text: body,
        type: type,
      );
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => TransferPage([item], null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => 1);
      when(
        () => repository.markNotificationRead(item.id),
      ).thenAnswer((_) async => DateTime.utc(2026, 11, 26));
      if (type == 'ANIMAL_TRANSFER_PENDING' ||
          type == 'ANIMAL_TRANSFER_EXPIRED') {
        when(() => repository.getDetail(item.transferId)).thenAnswer(
          (_) async => const TransferDetail(
            TransferRequest(
              id: 'transfer',
              status: 'PENDING',
              version: 1,
              recipientName: 'Tutor',
            ),
            TransferPage([], null),
          ),
        );
      }
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(
            home: AnimalTransferNotificationsScreen(repository: repository),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final message = find.text(formattedTitle, findRichText: true);
      expect(message, findsOneWidget);
      final styledMessage = tester.widget<RichText>(message).text as TextSpan;
      final fragments = styledMessage.children!.single as TextSpan;
      expect(styledMessage.style?.fontWeight, FontWeight.w400);
      for (final span in fragments.children!.cast<TextSpan>()) {
        expect(
          span.style?.fontWeight,
          highlights.contains(span.text) ? FontWeight.w700 : FontWeight.w400,
        );
      }
      expect(
        fragments.children!
            .whereType<TextSpan>()
            .where((span) => span.style?.fontWeight == FontWeight.w700)
            .map((span) => span.text),
        highlights,
      );
      await tester.tap(message);
      await tester.pumpAndSettle();
      verify(() => repository.markNotificationRead(item.id)).called(1);
      if (type != 'ANIMAL_TRANSFER_PENDING' &&
          type != 'ANIMAL_TRANSFER_EXPIRED') {
        verifyNever(() => repository.getDetail(any()));
      }
      expect(find.byType(AnimalTransferDetailScreen), findsNothing);
      expect(find.byType(AnimalTransferNotificationsScreen), findsOneWidget);
      await tester.tap(message);
      await tester.pumpAndSettle();
      verifyNever(() => repository.markNotificationRead(item.id));
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('une los dos avisos antiguos del receptor y marca ambos leídos', (
    tester,
  ) async {
    final auth = _AuthBloc();
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    final repository = _Repository();
    const accepted = NotificationItem(
      id: 'accepted',
      transferId: 'transfer',
      title: 'Aceptaste la transferencia de 2 animales de Uberney.',
      text: '',
      type: 'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED',
    );
    const rejected = NotificationItem(
      id: 'rejected',
      transferId: 'transfer',
      title: 'Rechazaste la transferencia de 1 animal de Uberney.',
      text: '',
      type: 'ANIMAL_TRANSFER_RECIPIENT_REJECTED',
    );
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => const TransferPage([rejected, accepted], null));
    var unread = 2;
    when(
      () => repository.unreadNotificationCount(),
    ).thenAnswer((_) async => unread);
    for (final item in [accepted, rejected]) {
      when(() => repository.markNotificationRead(item.id)).thenAnswer((
        _,
      ) async {
        unread--;
        return DateTime.utc(2026, 11, 26);
      });
    }
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          home: AnimalTransferNotificationsScreen(repository: repository),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final summary = find.text(
      'Aceptaste [2/3] animales de Uberney. Consulta los animales aceptados en “Mis animales”.',
      findRichText: true,
    );
    expect(summary, findsOneWidget);
    expect(find.text(accepted.title, findRichText: true), findsNothing);
    expect(find.text(rejected.title, findRichText: true), findsNothing);
    await tester.tap(summary);
    await tester.pumpAndSettle();
    verify(() => repository.markNotificationRead(accepted.id)).called(1);
    verify(() => repository.markNotificationRead(rejected.id)).called(1);
    verifyNever(() => repository.getDetail(any()));
  });

  const invitation = NotificationItem(
    id: '11111111-1111-4111-8111-111111111111',
    transferId: '22222222-2222-4222-8222-222222222222',
    title:
        '¡Te acaban de transferir 1 animal! Acéptalo y hazle seguimiento a su información.',
    text: '',
    type: NotificationItem.transferReceived,
  );

  for (final (source, status) in [
    ('campanita', 'PENDING'),
    ('campanita', 'EXPIRED'),
    ('campanita', 'ACCEPTED'),
    ('campanita', 'PARTIALLY_ACCEPTED'),
    ('campanita', 'REJECTED'),
    ('push', 'PENDING'),
    ('push', 'EXPIRED'),
    ('push', 'ACCEPTED'),
    ('primer plano', 'PENDING'),
  ]) {
    testWidgets('$source abre el detalle vigente de una solicitud $status', (
      tester,
    ) async {
      final auth = _AuthBloc();
      when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
      when(
        () => auth.stream,
      ).thenAnswer((_) => const Stream<AuthState>.empty());
      final repository = _Repository();
      const notice = invitation;
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => TransferPage([notice], null));
      final previewCache = IncomingTransferCache(repository);
      when(
        () => repository.getNotification(notice.id),
      ).thenAnswer((_) async => notice);
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => 1);
      when(
        () => repository.markNotificationRead(notice.id),
      ).thenAnswer((_) async => DateTime.utc(2026, 11, 26));
      final loadingDetail = Completer<TransferDetail>();
      final detail = TransferDetail(
        TransferRequest(
          id: notice.transferId,
          status: status,
          version: 1,
          senderName: 'Remitente',
          recipientName: 'Receptor',
          animalCount: 1,
        ),
        TransferPage([
          TransferItem(
            id: 'item-1',
            animalId: 'animal-1',
            animalName: 'Luna',
            animalCode: 'AR-1',
            status: status,
          ),
        ], null),
      );
      when(() => repository.getDetail(notice.transferId)).thenAnswer(
        (_) => source == 'push' ? loadingDetail.future : Future.value(detail),
      );
      final push = _Push();
      final foreground = StreamController<ForegroundPush>.broadcast();
      final opened = StreamController<Map<String, dynamic>>.broadcast();
      addTearDown(foreground.close);
      addTearDown(opened.close);
      final message = <String, dynamic>{
        'schemaVersion': '1',
        'type': notice.type,
        'notificationId': notice.id,
        'transferId': notice.transferId,
      };
      final foregroundMessage = (
        data: message,
        title: 'Transferencia',
        body: 'Revisa la solicitud.',
      );
      when(() => push.opened).thenAnswer((_) => opened.stream);
      when(() => push.received).thenAnswer((_) => foreground.stream);
      when(
        () => push.presentForeground(foregroundMessage),
      ).thenAnswer((_) async {});
      when(() => push.syncInstallation(any())).thenAnswer((_) async {});
      when(
        () => push.takeInitialMessage(),
      ).thenAnswer((_) async => source == 'push' ? message : null);

      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(
            home: source != 'campanita'
                ? TransferPushCoordinator(
                    repository: repository,
                    previewCache: previewCache,
                    push: push,
                    child: const Scaffold(body: Text('Inicio')),
                  )
                : AnimalTransferNotificationsScreen(
                    repository: repository,
                    previewCache: previewCache,
                  ),
          ),
        ),
      );
      if (source == 'campanita') {
        await tester.pumpAndSettle();
        final message = find.text(
          '¡Te acaban de transferir 1 animal!\nAcéptalo y hazle seguimiento a su información.',
          findRichText: true,
        );
        final styledMessage = tester.widget<RichText>(message).text as TextSpan;
        final fragments = (styledMessage.children!.single as TextSpan).children!
            .cast<TextSpan>();
        expect(fragments.first.style?.fontWeight, FontWeight.w700);
        expect(fragments.last.style?.fontWeight, FontWeight.w400);
        await tester.tap(message);
      } else if (source == 'primer plano') {
        foreground.add(foregroundMessage);
        await tester.pumpAndSettle();
        verify(() => push.presentForeground(foregroundMessage)).called(1);
        expect(find.byType(CustomSnackBar), findsNothing);
        verifyNever(() => repository.getDetail(notice.transferId));
        opened.add(message);
      } else {
        await tester.pump();
        expect(find.text('Inicio'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          find.byType(AnimalTransferNotificationsScreen, skipOffstage: false),
          findsNothing,
        );
        verifyNever(() => repository.markNotificationRead(notice.id));
        loadingDetail.complete(detail);
      }
      await tester.pumpAndSettle();

      final accept = find.text('Aceptar');
      final reject = find.text('Rechazar');
      if (status == 'PENDING') {
        expect(accept, findsWidgets);
        expect(
          tester
              .widget<AnimalTransferDetailScreen>(
                find.byType(AnimalTransferDetailScreen),
              )
              .previewCache,
          same(previewCache),
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Rechazar'),
              )
              .onPressed,
          isNotNull,
        );
      } else {
        expect(accept, findsNothing);
        expect(reject, findsNothing);
        expect(find.byType(AnimalTransferDetailScreen), findsNothing);
        expect(
          find.text('El tiempo de la transferencia expiró'),
          status == 'EXPIRED' ? findsOneWidget : findsNothing,
        );
      }
      await tester.pump(const Duration(seconds: 5));
      verify(() => repository.getDetail(notice.transferId)).called(1);
      verify(() => repository.markNotificationRead(notice.id)).called(1);
      if (source == 'push') {
        verifyNever(() => repository.listNotifications());
        expect(
          find.byType(AnimalTransferNotificationsScreen, skipOffstage: false),
          findsNothing,
        );
        if (status == 'PENDING') {
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();
        }
        expect(find.text('Inicio'), findsOneWidget);
      }
    });
  }
}
