import 'dart:async';

import 'package:animal_record/features/home/data/services/incoming_transfer_cache.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_incoming_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AnimalTransferRepository {}

void main() {
  testWidgets(
    'muestra el aviso al llegar a la bandeja y lo conserva al volver a Inicio',
    (tester) async {
      final repository = _Repository();
      const request = TransferRequest(
        id: 'transfer',
        status: 'PENDING',
        version: 1,
        recipientName: 'Receptor',
        animalCount: 1,
      );
      const notification = NotificationItem(
        id: 'notice',
        transferId: 'transfer',
        title: 'Transferencia recibida',
        text: '',
        type: NotificationItem.transferReceived,
      );
      final cache = IncomingTransferCache(repository);
      final notifications = TransferNotificationsCubit(repository)
        ..useAccount('owner');
      final showingHome = ValueNotifier(true);
      addTearDown(notifications.close);
      addTearDown(showingHome.dispose);
      when(
        () => repository.listRequests(direction: 'INCOMING', status: 'PENDING'),
      ).thenAnswer((_) async => const TransferPage<TransferRequest>([], null));
      when(() => repository.getDetail(request.id)).thenAnswer(
        (_) async => const TransferDetail(request, TransferPage([], null)),
      );
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => const TransferPage([notification], null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => 1);

      await tester.pumpWidget(
        BlocProvider.value(
          value: notifications,
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<bool>(
                valueListenable: showingHome,
                builder: (_, home, _) => home
                    ? TransferIncomingNotice(
                        accountId: 'owner',
                        repository: repository,
                        previewCache: cache,
                      )
                    : const Text('Mis animales'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final banner = find.byKey(const Key('transfer-incoming-notice'));
      expect(banner, findsNothing);

      when(
        () => repository.listRequests(direction: 'INCOMING', status: 'PENDING'),
      ).thenAnswer((_) async => const TransferPage([request], null));
      await notifications.refresh();
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget);

      showingHome.value = false;
      await tester.pumpAndSettle();
      final response = Completer<TransferPage<TransferRequest>>();
      when(
        () => repository.listRequests(direction: 'INCOMING', status: 'PENDING'),
      ).thenAnswer((_) => response.future);
      showingHome.value = true;
      await tester.pump();
      expect(banner, findsOneWidget);

      showingHome.value = false;
      await tester.pumpAndSettle();
      cache.removeRequest(request.id);
      showingHome.value = true;
      await tester.pump();
      expect(banner, findsNothing);

      response.complete(const TransferPage([], null));
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    },
  );
}
