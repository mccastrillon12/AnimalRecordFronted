import 'package:animal_record/core/network/api_exception.dart';
import 'dart:async';

import 'package:animal_record/features/home/presentation/utils/transfer_error_feedback.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';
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
  final _genealogyRequests = <String, Future<GenealogyRequest?>>{};
  final _failedGenealogyRequests = <String>{};
  final _animalIcons = <String, Future<({String code, String species})?>>{};
  final _markingRead = <String>{};
  final _confirmedChanges = <String, NotificationItem?>{};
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
    _genealogyRequests.clear();
    _failedGenealogyRequests.clear();
    _animalIcons.clear();
    _readAllKey = null;
    _markingAll = false;
    _markingRead.clear();
    _confirmedChanges.clear();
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

  Future<GenealogyRequest?> genealogyRequest(
    String id,
    Future<GenealogyRequest> Function() load,
  ) => _genealogyRequests.putIfAbsent(id, () {
    late final Future<GenealogyRequest?> pending;
    pending = Future.microtask(load).then<GenealogyRequest?>(
      (request) {
        if (identical(_genealogyRequests[id], pending)) {
          updateGenealogyRequest(id, request);
        }
        return request;
      },
      onError: (Object error, StackTrace stack) {
        if (identical(_genealogyRequests[id], pending)) {
          _genealogyRequests[id] = SynchronousFuture(null);
          _failedGenealogyRequests.add(id);
        }
        return null;
      },
    );
    return pending;
  });

  void updateGenealogyRequest(String id, GenealogyRequest? request) {
    _failedGenealogyRequests.remove(id);
    if (request == null) {
      _genealogyRequests.remove(id);
    } else {
      _genealogyRequests[id] = SynchronousFuture(request);
    }
  }

  Future<({String code, String species})?> animalIcon(
    String id,
    Future<({String code, String species})?> Function() load,
  ) => _animalIcons.putIfAbsent(id, load);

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

  Future<void> refresh({bool reconcile = false}) {
    final session = _sessionGeneration;
    if (_refreshing case final pending? when reconcile) {
      return pending.then((_) async {
        if (!isClosed && session == _sessionGeneration) {
          await refresh(reconcile: true);
        }
      });
    }
    if (_refreshing case final pending?) return pending;
    final pending = _refresh(reconcile: reconcile);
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

  Future<void> _refresh({required bool reconcile}) async {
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
      final cachedIds = state.items.map((item) => item.id).toSet();
      var page = await repository.listNotifications();
      if (isClosed || generation != _generation) return;
      final fetched = <String, NotificationItem>{};
      final seenCursors = <String>{};
      while (true) {
        fetched.addEntries(page.items.map((item) => MapEntry(item.id, item)));
        final next = page.nextCursor;
        if (next == null ||
            !seenCursors.add(next) ||
            (reconcile
                ? fetched.length >= cachedIds.length
                : cachedIds.isEmpty ||
                      page.items.any((item) => cachedIds.contains(item.id)))) {
          break;
        }
        page = await repository.listNotifications(cursor: next);
        if (isClosed || generation != _generation) return;
      }
      // The write response can arrive before the list reflects the change.
      for (final entry in _confirmedChanges.entries) {
        if (entry.value case final notice?) {
          fetched[entry.key] = notice;
        } else {
          fetched.remove(entry.key);
        }
      }
      final additions = fetched.values.where(
        (item) => !cachedIds.contains(item.id),
      );
      final hasNewOutcome = additions.any((item) => item.changesOwnedAnimals);
      final accountId = _accountId;
      if (hasNewOutcome && accountId != null) {
        onAnimalOwnershipChanged?.call(accountId);
      }
      for (final item in additions) {
        if (item.genealogyRequestId case final id? when item.isGenealogy) {
          updateGenealogyRequest(id, null);
        }
      }
      for (final id in _failedGenealogyRequests) {
        _genealogyRequests.remove(id);
      }
      _failedGenealogyRequests.clear();
      final items = reconcile
          ? fetched.values.toList()
          : [
              ...additions,
              for (final item in state.items)
                if (item.readAt == null && fetched[item.id]?.readAt != null)
                  item.withReadAt(fetched[item.id]!.readAt!)
                else
                  item,
            ];
      final cursor = reconcile || cachedIds.isEmpty
          ? page.nextCursor
          : state.cursor;
      _lastRefresh = DateTime.now();
      emit(
        TransferNotificationsState(
          items: items,
          cursor: cursor,
          unreadCount: state.unreadCount,
          loading: true,
        ),
      );
      try {
        final count = await repository.unreadNotificationCount();
        if (isClosed || generation != _generation) return;
        emit(
          TransferNotificationsState(
            items: state.items,
            cursor: state.cursor,
            unreadCount: count,
          ),
        );
      } catch (error) {
        if (isClosed || generation != _generation) return;
        emit(
          TransferNotificationsState(
            items: state.items,
            cursor: state.cursor,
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
        final items = {for (final item in state.items) item.id: item};
        for (final item in page.items) {
          items.putIfAbsent(item.id, () => item);
        }
        emit(
          TransferNotificationsState(
            items: items.values.toList(growable: false),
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

  Future<void> changeNotice(String id, {required bool delete}) async {
    if (!_markingRead.add(id)) return;
    final session = _sessionGeneration;
    bool sameSession() => !isClosed && session == _sessionGeneration;
    NotificationItem? updated;
    try {
      try {
        if (delete) {
          await repository.deleteNotification(id);
        } else {
          updated = await repository.markNotificationUnread(id);
          if (updated.id != id || updated.readAt != null) {
            throw const FormatException('Respuesta de notificación inválida.');
          }
        }
      } on ApiException catch (error) {
        if (error.statusCode != 404) rethrow;
      }
      if (!sameSession()) return;
      _confirmedChanges[id] = updated;
      emit(
        TransferNotificationsState(
          items: [
            for (final item in state.items)
              if (item.id != id) item else if (updated != null) updated,
          ],
          cursor: state.cursor,
          unreadCount: state.unreadCount,
        ),
      );
      await refresh(reconcile: true);
    } catch (error) {
      if (sameSession()) {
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
      if (sameSession()) {
        _confirmedChanges.remove(id);
        _markingRead.remove(id);
      }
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
      final readAt = DateTime.now().toUtc();
      emit(
        TransferNotificationsState(
          items: [
            for (final item in state.items)
              item.readAt == null ? item.withReadAt(readAt) : item,
          ],
          cursor: state.cursor,
          unreadCount: state.unreadCount,
          loading: true,
        ),
      );
      await refresh();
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
