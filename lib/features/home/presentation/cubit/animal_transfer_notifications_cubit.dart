import 'dart:async';

import 'package:animal_record/features/home/presentation/utils/transfer_error_feedback.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

class TransferNotificationsState {
  final List<NotificationItem> items;
  final String? cursor;
  final int? unreadCount;
  final bool loading;
  final String? error;
  const TransferNotificationsState({
    this.items = const [],
    this.cursor,
    this.unreadCount,
    this.loading = false,
    this.error,
  });
}

class TransferNotificationsCubit extends Cubit<TransferNotificationsState> {
  static const updateInterval = Duration(seconds: 15);

  final AnimalTransferRepository repository;
  final void Function(String accountId)? onAnimalOwnershipChanged;
  int _generation = 0;
  int _sessionGeneration = 0;
  String? _readAllKey;
  bool _markingAll = false;
  String? _accountId;
  DateTime? _lastRefresh;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  bool _checkingForUpdates = false;
  Set<String> _firstPageIds = {};
  String? _firstPageCursor;
  final _markingRead = <String>{};
  TransferNotificationsCubit(this.repository, {this.onAnimalOwnershipChanged})
    : super(const TransferNotificationsState());

  void useAccount(String accountId) {
    if (_accountId == accountId) return;
    clear();
    _accountId = accountId;
  }

  void clear() {
    ++_generation;
    ++_sessionGeneration;
    _accountId = null;
    _lastRefresh = null;
    _refreshing = null;
    _refreshAgain = false;
    _checkingForUpdates = false;
    _firstPageIds = {};
    _firstPageCursor = null;
    _readAllKey = null;
    _markingAll = false;
    _markingRead.clear();
    if (!isClosed) emit(const TransferNotificationsState());
  }

  Future<void> ensureLoaded() async {
    if (_lastRefresh != null &&
        DateTime.now().difference(_lastRefresh!) < const Duration(minutes: 1)) {
      return;
    }
    await refresh();
  }

  void invalidate() {
    _lastRefresh = null;
    if (_refreshing != null) _refreshAgain = true;
  }

  void compact() {
    if (isClosed || state.loading || _firstPageIds.isEmpty) return;
    emit(
      TransferNotificationsState(
        items: state.items
            .where((item) => _firstPageIds.contains(item.id))
            .toList(growable: false),
        cursor: _firstPageCursor,
        unreadCount: state.unreadCount,
        error: state.error,
      ),
    );
  }

  Future<void> checkForUpdates() async {
    if (state.loading ||
        _markingAll ||
        _markingRead.isNotEmpty ||
        _checkingForUpdates) {
      return;
    }
    _checkingForUpdates = true;
    final session = _sessionGeneration;
    final generation = _generation;
    try {
      final count = await repository.unreadNotificationCount();
      if (isClosed || generation != _generation) return;
      if (count != state.unreadCount) {
        await refresh();
      } else {
        await ensureLoaded();
      }
    } catch (_) {
      // Keep the last successful snapshot while connectivity is unavailable.
    } finally {
      if (session == _sessionGeneration) _checkingForUpdates = false;
    }
  }

  Future<void> refresh() {
    if (_refreshing case final pending?) return pending;
    final pending = _refresh();
    _refreshing = pending;
    return pending.whenComplete(() async {
      if (!identical(_refreshing, pending)) return;
      _refreshing = null;
      if (_refreshAgain && !isClosed) {
        _refreshAgain = false;
        await refresh();
      }
    });
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    emit(
      TransferNotificationsState(
        items: state.items,
        cursor: state.cursor,
        unreadCount: state.unreadCount,
        loading: true,
      ),
    );
    try {
      final page = await repository.listNotifications();
      if (isClosed || generation != _generation) return;
      final hasNewOutcome = page.items.any(
        (item) => item.changesOwnedAnimals && !_firstPageIds.contains(item.id),
      );
      _firstPageIds = page.items.map((item) => item.id).toSet();
      _firstPageCursor = page.nextCursor;
      final accountId = _accountId;
      if (hasNewOutcome && accountId != null) {
        onAnimalOwnershipChanged?.call(accountId);
      }
      emit(
        TransferNotificationsState(
          items: page.items,
          cursor: page.nextCursor,
          unreadCount: state.unreadCount,
          loading: true,
        ),
      );
      try {
        final count = await repository.unreadNotificationCount();
        if (isClosed || generation != _generation) return;
        _lastRefresh = DateTime.now();
        emit(
          TransferNotificationsState(
            items: page.items,
            cursor: page.nextCursor,
            unreadCount: count,
          ),
        );
      } catch (error) {
        if (isClosed || generation != _generation) return;
        emit(
          TransferNotificationsState(
            items: page.items,
            cursor: page.nextCursor,
            unreadCount: state.unreadCount,
            error: _message(error),
          ),
        );
      }
    } catch (error) {
      if (!isClosed && generation == _generation) {
        emit(
          TransferNotificationsState(
            items: state.items,
            cursor: state.cursor,
            unreadCount: state.unreadCount,
            error: _message(error),
          ),
        );
      }
    }
  }

  Future<void> loadMore() async {
    final before = state;
    final generation = _generation;
    if (before.cursor == null || before.loading) return;
    emit(
      TransferNotificationsState(
        items: before.items,
        cursor: before.cursor,
        unreadCount: before.unreadCount,
        loading: true,
      ),
    );
    try {
      final page = await repository.listNotifications(cursor: before.cursor);
      if (!isClosed && generation == _generation) {
        emit(
          TransferNotificationsState(
            items: [...before.items, ...page.items],
            cursor: page.nextCursor,
            unreadCount: before.unreadCount,
          ),
        );
      }
    } catch (error) {
      if (!isClosed && generation == _generation) {
        emit(
          TransferNotificationsState(
            items: before.items,
            cursor: before.cursor,
            unreadCount: before.unreadCount,
            error: _message(error),
          ),
        );
      }
    }
  }

  Future<DateTime?> markRead(String id) async {
    if (!_markingRead.add(id)) return null;
    final generation = _generation;
    final session = _sessionGeneration;
    try {
      final readAt = await repository.markNotificationRead(id);
      if (isClosed || generation != _generation) return null;
      emit(
        TransferNotificationsState(
          items: state.items
              .map(
                (current) =>
                    current.id == id ? current.withReadAt(readAt) : current,
              )
              .toList(growable: false),
          cursor: state.cursor,
          unreadCount: state.unreadCount,
        ),
      );
      try {
        final count = await repository.unreadNotificationCount();
        if (!isClosed && generation == _generation) {
          emit(
            TransferNotificationsState(
              items: state.items,
              cursor: state.cursor,
              unreadCount: count,
            ),
          );
        }
      } catch (error) {
        if (!isClosed && generation == _generation) {
          emit(
            TransferNotificationsState(
              items: state.items,
              cursor: state.cursor,
              unreadCount: state.unreadCount,
              error: _message(error),
            ),
          );
        }
      }
      return readAt;
    } catch (error) {
      if (!isClosed && generation == _generation) {
        emit(
          TransferNotificationsState(
            items: state.items,
            cursor: state.cursor,
            unreadCount: state.unreadCount,
            error: _message(error),
          ),
        );
      }
      return null;
    } finally {
      if (session == _sessionGeneration) _markingRead.remove(id);
    }
  }

  Future<void> markAllRead() async {
    if (_markingAll || state.loading || (state.unreadCount ?? 0) == 0) return;
    _markingAll = true;
    final key = _readAllKey ??= const Uuid().v4();
    final generation = _sessionGeneration;
    emit(
      TransferNotificationsState(
        items: state.items,
        cursor: state.cursor,
        unreadCount: state.unreadCount,
        loading: true,
      ),
    );
    try {
      await repository.markAllNotificationsRead(key);
      if (isClosed || generation != _sessionGeneration) return;
      _readAllKey = null;
      if (!isClosed) await refresh();
    } catch (error) {
      if (!isClosed && generation == _sessionGeneration) {
        emit(
          TransferNotificationsState(
            items: state.items,
            cursor: state.cursor,
            unreadCount: state.unreadCount,
            error: _message(error),
          ),
        );
      }
    } finally {
      if (generation == _sessionGeneration) _markingAll = false;
    }
  }
}

String _message(Object error) => TransferErrorFeedback.message(
  error,
  fallback: 'No se pudieron consultar los avisos. Inténtalo de nuevo.',
);
