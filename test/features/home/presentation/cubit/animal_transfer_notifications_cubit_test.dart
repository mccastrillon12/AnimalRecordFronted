import 'dart:async';

import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AnimalTransferRepository {}

void main() {
  test(
    'reconciles individual unread and delete actions with the server count',
    () async {
      final repository = _Repository();
      final read = NotificationItem(
        id: 'first',
        transferId: '',
        title: '',
        text: '',
        readAt: DateTime.utc(2026),
      );
      final unread = read.withReadAt(null);
      const other = NotificationItem(
        id: 'other',
        transferId: '',
        title: '',
        text: '',
      );
      var items = [read, other];
      var count = 41;
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => TransferPage(items, null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => count);
      when(() => repository.markNotificationUnread('first')).thenAnswer((
        _,
      ) async {
        // The list can still return the old read state on the first refresh.
        count = 42;
        return unread;
      });
      when(() => repository.deleteNotification('first')).thenAnswer((_) async {
        items = [other];
        count = 41;
      });
      final cubit = TransferNotificationsCubit(repository)..useAccount('owner');
      addTearDown(cubit.close);
      await cubit.refresh();
      await cubit.changeNotice('first', delete: false);
      expect(cubit.state.items.first.readAt, isNull);
      expect(cubit.state.unreadCount, 42);
      await cubit.changeNotice('first', delete: true);
      expect(cubit.state.items, [other]);
      expect(cubit.state.unreadCount, 41);
      verifyNever(() => repository.deleteNotification('other'));
    },
  );
  test('conserva las páginas cargadas y agrega avisos nuevos por id', () async {
    const latest = NotificationItem(
      id: 'latest',
      transferId: '',
      title: '',
      text: '',
    );
    const older = NotificationItem(
      id: 'older',
      transferId: '',
      title: '',
      text: '',
    );
    const added = NotificationItem(
      id: 'added',
      transferId: '',
      title: '',
      text: '',
    );
    final repository = _Repository();
    var firstPage = const TransferPage([latest], 'older-page');
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => firstPage);
    when(
      () => repository.listNotifications(cursor: 'older-page'),
    ).thenAnswer((_) async => const TransferPage([older], 'remaining'));
    when(() => repository.unreadNotificationCount()).thenAnswer((_) async => 2);
    final cubit = TransferNotificationsCubit(repository)..useAccount('owner');
    addTearDown(cubit.close);

    await cubit.ensureLoaded();
    await cubit.loadMore();
    await cubit.ensureLoaded();
    verify(() => repository.listNotifications()).called(1);

    firstPage = const TransferPage([added, latest], 'new-cursor');
    await cubit.refresh();
    expect(cubit.state.items, [added, latest, older]);
    expect(cubit.state.cursor, 'remaining');
  });

  test(
    'omite una comprobación si el contador aún se está consultando',
    () async {
      final repository = _Repository();
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => const TransferPage<NotificationItem>([], null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => 0);
      final cubit = TransferNotificationsCubit(repository)..useAccount('owner');
      addTearDown(cubit.close);
      await cubit.refresh();
      verify(() => repository.unreadNotificationCount()).called(1);

      final pending = Completer<int>();
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) => pending.future);
      final first = cubit.checkForUpdates();
      final second = cubit.checkForUpdates();
      pending.complete(0);
      await Future.wait([first, second]);

      verify(() => repository.unreadNotificationCount()).called(1);
      await cubit.checkForUpdates();
      verify(() => repository.unreadNotificationCount()).called(1);
    },
  );

  test(
    'los resultados nuevos refrescan los animales una vez por consulta',
    () async {
      final repository = _Repository();
      final refreshedAccounts = <String>[];
      var items = [
        const NotificationItem(
          id: 'pending',
          transferId: 't',
          title: '',
          text: '',
          type: 'ANIMAL_TRANSFER_PENDING',
        ),
      ];
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => TransferPage(items, null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => items.length);
      final cubit = TransferNotificationsCubit(
        repository,
        onAnimalOwnershipChanged: refreshedAccounts.add,
      )..useAccount('owner');
      addTearDown(cubit.close);
      await cubit.ensureLoaded();
      expect(refreshedAccounts, isEmpty);
      items = [
        const NotificationItem(
          id: 'accepted',
          transferId: 'a',
          title: '',
          text: '',
          type: 'ANIMAL_TRANSFER_ACCEPTED',
        ),
        const NotificationItem(
          id: 'rejected',
          transferId: 'r',
          title: '',
          text: '',
          type: 'ANIMAL_TRANSFER_REJECTED',
        ),
        ...items,
      ];
      await cubit.checkForUpdates();
      await cubit.refresh();
      expect(refreshedAccounts, ['owner']);
    },
  );

  test('reutiliza la sesión y agrupa consultas concurrentes', () async {
    final repository = _Repository();
    final response = Completer<TransferPage<NotificationItem>>();
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) => response.future);
    when(() => repository.unreadNotificationCount()).thenAnswer((_) async => 2);
    final cubit = TransferNotificationsCubit(repository)..useAccount('a');
    addTearDown(cubit.close);
    final first = cubit.ensureLoaded();
    final second = cubit.ensureLoaded();
    response.complete(const TransferPage([], null));
    await Future.wait([first, second]);
    await cubit.ensureLoaded();
    verify(() => repository.listNotifications()).called(1);
    expect(cubit.state.unreadCount, 2);
    cubit.invalidate();
    await cubit.ensureLoaded();
    verify(() => repository.listNotifications()).called(1);
  });

  test(
    'descarta respuestas de la cuenta anterior al cambiar de sesión',
    () async {
      final repository = _Repository();
      final old = Completer<TransferPage<NotificationItem>>();
      when(() => repository.listNotifications()).thenAnswer((_) => old.future);
      final cubit = TransferNotificationsCubit(repository)..useAccount('a');
      addTearDown(cubit.close);
      final pending = cubit.ensureLoaded();
      cubit.useAccount('b');
      old.complete(
        const TransferPage([
          NotificationItem(
            id: 'private',
            transferId: 'a',
            title: 'Privado',
            text: '',
          ),
        ], null),
      );
      await pending;
      expect(cubit.state.items, isEmpty);
      expect(cubit.state.unreadCount, isNull);
      verifyNever(() => repository.unreadNotificationCount());
    },
  );

  test('revalida al detectar novedades en el contador', () async {
    final repository = _Repository();
    var count = 1;
    when(
      () => repository.listNotifications(),
    ).thenAnswer((_) async => const TransferPage<NotificationItem>([], null));
    when(
      () => repository.unreadNotificationCount(),
    ).thenAnswer((_) async => count);
    final cubit = TransferNotificationsCubit(repository)..useAccount('a');
    addTearDown(cubit.close);
    await cubit.ensureLoaded();
    await cubit.checkForUpdates();
    verify(() => repository.listNotifications()).called(1);
    count = 2;
    await cubit.checkForUpdates();
    verify(() => repository.listNotifications()).called(1);
    expect(cubit.state.unreadCount, 2);
    cubit.clear();
    expect(cubit.state.items, isEmpty);
    expect(cubit.state.unreadCount, isNull);
  });

  test(
    'reintenta el marcado global con la misma clave y reconcilia el contador',
    () async {
      final repository = _Repository();
      final keys = <String>[];
      var count = 3;
      when(
        () => repository.listNotifications(),
      ).thenAnswer((_) async => const TransferPage<NotificationItem>([], null));
      when(
        () => repository.unreadNotificationCount(),
      ).thenAnswer((_) async => count);
      when(() => repository.markAllNotificationsRead(any())).thenAnswer((
        call,
      ) async {
        keys.add(call.positionalArguments.single as String);
        if (keys.length == 1) throw Exception('timeout');
        count = 1;
      });

      final cubit = TransferNotificationsCubit(repository);
      addTearDown(cubit.close);
      await cubit.refresh();
      await cubit.markAllRead();
      expect(cubit.state.unreadCount, 3);
      expect(cubit.state.error, isNotNull);
      await cubit.markAllRead();
      expect(keys, hasLength(2));
      expect(keys.first, keys.last);
      expect(cubit.state.unreadCount, 1);
      expect(cubit.state.error, isNull);
      await cubit.markAllRead();
      expect(keys, hasLength(3));
      expect(keys.last, isNot(keys.first));
    },
  );
}
