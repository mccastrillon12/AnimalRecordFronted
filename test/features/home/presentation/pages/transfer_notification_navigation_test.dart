import 'dart:async';

import 'package:animal_record/core/notifications/domain/push_notifications.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_notifications_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_requests_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_push_coordinator.dart';
import 'package:animal_record/features/home/presentation/widgets/notification_bell.dart';
import 'package:animal_record/core/widgets/feedback/custom_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AnimalTransferRepository {}

class _AuthBloc extends Mock implements AuthBloc {}

class _Push extends Mock implements PushNotifications {}

void main() {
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
    ).thenAnswer((_) async => const TransferPage([item], null));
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
  ]) {
    testWidgets('$type solo marca como leída sin navegar', (tester) async {
      final auth = _AuthBloc();
      when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
      when(
        () => auth.stream,
      ).thenAnswer((_) => const Stream<AuthState>.empty());
      final repository = _Repository();
      final item = NotificationItem(
        id: 'notice',
        transferId: 'transfer',
        title: 'Aviso de transferencia',
        text: '',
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
      if (type == 'ANIMAL_TRANSFER_PENDING') {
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
      await tester.tap(find.textContaining(item.title, findRichText: true));
      await tester.pumpAndSettle();
      verify(() => repository.markNotificationRead(item.id)).called(1);
      if (type != 'ANIMAL_TRANSFER_PENDING') {
        verifyNever(() => repository.getDetail(any()));
      }
      expect(find.byType(AnimalTransferDetailScreen), findsNothing);
      expect(find.byType(AnimalTransferNotificationsScreen), findsOneWidget);
      await tester.tap(find.textContaining(item.title, findRichText: true));
      await tester.pumpAndSettle();
      verifyNever(() => repository.markNotificationRead(item.id));
    });
  }

  const notice = NotificationItem(
    id: '11111111-1111-4111-8111-111111111111',
    transferId: '22222222-2222-4222-8222-222222222222',
    title: 'Te acaban de transferir un animal',
    text: 'Revisa la solicitud',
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
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => const TransferPage([notice], null));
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
      when(() => push.opened).thenAnswer((_) => const Stream.empty());
      when(() => push.received).thenAnswer((_) => const Stream.empty());
      when(() => push.syncInstallation(any())).thenAnswer((_) async {});
      when(() => push.takeInitialMessage()).thenAnswer(
        (_) async => {
          'schemaVersion': '1',
          'type': notice.type,
          'notificationId': notice.id,
          'transferId': notice.transferId,
        },
      );

      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(
            home: source == 'push'
                ? TransferPushCoordinator(
                    repository: repository,
                    push: push,
                    child: const Scaffold(body: Text('Inicio')),
                  )
                : AnimalTransferNotificationsScreen(repository: repository),
          ),
        ),
      );
      if (source == 'campanita') {
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining(notice.title, findRichText: true));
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
