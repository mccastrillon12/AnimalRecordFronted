import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/home/presentation/navigation/deworming_notification_destination.dart';
import 'dart:async';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/features/home/presentation/utils/transfer_notification_feedback.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';

import 'package:animal_record/core/notifications/domain/push_notifications.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_overlay.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/presentation/navigation/transfer_push_target.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/navigation/vaccination_notification_destination.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_requests_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_notifications_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class TransferPushCoordinator extends StatefulWidget {
  const TransferPushCoordinator({
    super.key,
    required this.push,
    required this.repository,
    required this.child,
    this.notifications,
    this.previewCache,
  });

  final PushNotifications push;
  final AnimalTransferRepository repository;
  final Widget child;
  final TransferNotificationsCubit? notifications;
  final IncomingTransferPreviewRepository? previewCache;

  @override
  State<TransferPushCoordinator> createState() =>
      _TransferPushCoordinatorState();
}

class _TransferPushCoordinatorState extends State<TransferPushCoordinator> {
  late final StreamSubscription<Map<String, dynamic>> _opened;
  late final StreamSubscription<ForegroundPush> _received;
  late final AppLifecycleListener _lifecycle;
  TransferPushTarget? _pending;
  bool _opening = false;
  String? _openingId;
  String? _lastForegroundId;
  String? _accountId;
  final Set<String> _openedIds = {};
  final _loading = AppLoadingOverlay(barrierColor: Colors.black26);
  Timer? _updates;
  bool _active = true;

  bool get _authenticated => context.read<AuthBloc>().state is AuthSuccess;
  String? get _currentUserId {
    final state = context.read<AuthBloc>().state;
    return state is AuthSuccess ? state.user.id : null;
  }

  @override
  void initState() {
    super.initState();
    _opened = widget.push.opened.listen((data) {
      final target = TransferPushTarget.parse(data);
      if (target == null ||
          !mounted ||
          target.notificationId == _openingId ||
          _openedIds.contains(target.notificationId)) {
        return;
      }
      _pending = target;
      _openPending();
    });
    _received = widget.push.received.listen((message) {
      final target = TransferPushTarget.parse(message.data);
      if (target == null ||
          !mounted ||
          !_authenticated ||
          target.notificationId == _lastForegroundId) {
        return;
      }
      _lastForegroundId = target.notificationId;
      widget.notifications?.invalidate();
      unawaited(widget.notifications?.ensureLoaded());
      unawaited(widget.push.presentForeground(message));
    });
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _active = true;
        _sync();
      },
      onInactive: () => _active = false,
      onHide: () => _active = false,
    );
    _updates = Timer.periodic(TransferNotificationsCubit.updateInterval, (_) {
      if (_active &&
          _authenticated &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        unawaited(widget.notifications?.checkForUpdates());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  void _sync() {
    final state = context.read<AuthBloc>().state;
    if (state is! AuthSuccess) return;
    if (_accountId != null && _accountId != state.user.id) _clearSession();
    _accountId = state.user.id;
    widget.notifications?.useAccount(state.user.id);
    unawaited(widget.notifications?.checkForUpdates());
    unawaited(widget.push.syncInstallation(state.user.id));
    unawaited(_consumeInitial());
    _openPending();
  }

  Future<void> _consumeInitial() async {
    final account = _accountId;
    final target = TransferPushTarget.parse(
      await widget.push.takeInitialMessage(),
    );
    if (!mounted || target == null || account != _accountId) return;
    _pending ??= target;
    _openPending();
  }

  Future<void> _openPending() async {
    final target = _pending;
    if (target == null ||
        _opening ||
        !_authenticated ||
        !_openedIds.add(target.notificationId)) {
      return;
    }
    _pending = null;
    _opening = true;
    _openingId = target.notificationId;
    final account = _currentUserId;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final overlay = Overlay.of(context, rootOverlay: true);
    bool sameSession() =>
        mounted && account != null && account == _currentUserId;
    _loading.show(context);
    try {
      if (target.calendarEventId case final eventId?) {
        _loading.hide();
        unawaited(_markRead(target.notificationId));
        openAgendaFromNotification(navigator, eventId);
        return;
      }
      final notice = await widget.repository.getNotification(
        target.notificationId,
      );
      if (!sameSession()) return;
      widget.notifications?.invalidate();
      if (!target.matches(notice)) throw const FormatException();
      if (notice.isVaccinationReminder || notice.isDewormingReminder) {
        final destination = notice.isDewormingReminder
            ? await loadDewormingNotificationDestination(notice)
            : await loadVaccinationNotificationDestination(notice);
        if (!sameSession()) return;
        _loading.hide();
        if (notice.readAt == null) unawaited(_markRead(notice.id));
        if (destination == null) {
          ErrorDisplay.showErrorOnOverlay(
            overlay,
            notice.isDewormingReminder
                ? dewormingCertificateUnavailable
                : vaccinationDocumentUnavailable,
          );
        } else {
          await navigator.push<void>(
            MaterialPageRoute(builder: (_) => destination),
          );
        }
        return;
      }
      if (target.genealogyRequestId != null) {
        _loading.hide();
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => AnimalTransferNotificationsScreen(
              repository: widget.repository,
              push: widget.push,
              notifications: widget.notifications,
              previewCache: widget.previewCache,
              initialNotification: notice,
            ),
          ),
        );
        return;
      }
      final detail = await widget.repository.getDetail(notice.transferId);
      if (!sameSession()) return;
      if (detail.request.id != notice.transferId) throw const FormatException();
      _loading.hide();
      if (target.isTransferResult) {
        if (notice.readAt == null) unawaited(_markRead(notice.id));
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => AnimalTransferDetailScreen(
              repository: widget.repository,
              transferId: notice.transferId,
              incoming: false,
              initialDetail: detail,
              previewCache: widget.previewCache,
            ),
          ),
        );
        return;
      }
      final feedback = TransferNotificationFeedback.expirationMessage(
        detail,
        incoming: true,
      );
      if (feedback != null) {
        ErrorDisplay.showErrorOnOverlay(overlay, feedback);
      }
      if (feedback != null || detail.request.status != 'PENDING') {
        if (notice.readAt == null) await _markRead(notice.id);
        return;
      }
      final navigation = navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => AnimalTransferDetailScreen(
            repository: widget.repository,
            transferId: notice.transferId,
            incoming: true,
            acceptanceLayout: true,
            initialDetail: detail,
            previewCache: widget.previewCache,
          ),
        ),
      );
      if (notice.readAt == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (sameSession()) unawaited(_markRead(notice.id));
        });
      }
      await navigation;
    } catch (error) {
      if (sameSession() &&
          target.isTransferResult &&
          error is ApiException &&
          error.statusCode == 404) {
        _loading.hide();
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => AnimalTransferNotificationsScreen(
              repository: widget.repository,
              push: widget.push,
              notifications: widget.notifications,
              previewCache: widget.previewCache,
            ),
          ),
        );
        return;
      }
      _openedIds.remove(target.notificationId);
      if (sameSession()) {
        messenger.showSnackBar(
          SnackBar(
            content: const Text('No se pudo abrir esta notificación.'),
            action: SnackBarAction(
              label: 'Reintentar',
              onPressed: () {
                if (!sameSession()) return;
                _pending = target;
                _openPending();
              },
            ),
          ),
        );
      }
    } finally {
      _loading.hide();
      _opening = false;
      _openingId = null;
      if (mounted) _openPending();
    }
  }

  Future<void> _markRead(String id) async {
    if (widget.notifications case final notifications?) {
      await notifications.markRead(id);
      return;
    }
    try {
      await widget.repository.markNotificationRead(id);
    } catch (_) {
      // The inbox still reflects the unread state reported by the server.
    }
  }

  void _clearSession() {
    _loading.hide();
    _accountId = null;
    _pending = null;
    _lastForegroundId = null;
    _openedIds.clear();
    widget.notifications?.clear();
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  }

  @override
  void dispose() {
    _updates?.cancel();
    _loading.hide();
    _lifecycle.dispose();
    unawaited(_opened.cancel());
    unawaited(_received.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listener: (_, state) {
      if (state is AuthSuccess) {
        if (_accountId != state.user.id) _sync();
      } else if (state is AuthUnauthenticated || state is AuthInitial) {
        _clearSession();
      }
    },
    child: widget.notifications == null
        ? widget.child
        : BlocProvider.value(value: widget.notifications!, child: widget.child),
  );
}
