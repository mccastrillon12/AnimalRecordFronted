import 'package:animal_record/core/widgets/feedback/confirm_dialog.dart';
import 'package:animal_record/core/widgets/menus/app_popup_action_menu.dart';
import 'package:animal_record/features/home/presentation/utils/genealogy_species_feedback.dart';
import 'package:animal_record/features/home/presentation/navigation/deworming_notification_destination.dart';
import 'dart:async';
import 'package:animal_record/features/home/presentation/navigation/vaccination_notification_destination.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/features/home/presentation/utils/transfer_notification_feedback.dart';

import 'package:animal_record/features/home/presentation/widgets/notification_bell.dart';
import 'package:animal_record/core/notifications/domain/push_notifications.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/app_back_button.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_overlay.dart';
import 'package:animal_record/core/widgets/feedback/empty_state_message.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/navigation/transfer_push_target.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_requests_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_genealogy_screen.dart';
import 'package:animal_record/features/home/presentation/utils/notification_date_label.dart';
import 'package:animal_record/features/home/presentation/utils/transfer_partial_result_text.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_notification_row.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AnimalTransferNotificationsScreen extends StatelessWidget {
  const AnimalTransferNotificationsScreen({
    super.key,
    required this.repository,
    this.push,
    this.notifications,
    this.previewCache,
    this.initialNotification,
    this.openInitialNotification = false,
  });

  final AnimalTransferRepository repository;
  final PushNotifications? push;
  final TransferNotificationsCubit? notifications;
  final IncomingTransferPreviewRepository? previewCache;
  final NotificationItem? initialNotification;
  final bool openInitialNotification;

  @override
  Widget build(BuildContext context) {
    final body = _NotificationsBody(
      repository: repository,
      push: push,
      previewCache: previewCache,
      initialNotification: initialNotification,
      openInitialNotification: openInitialNotification,
    );
    if (notifications case final cubit?) {
      return BlocProvider.value(value: cubit, child: body);
    }
    return BlocProvider(
      create: (_) => TransferNotificationsCubit(repository),
      child: body,
    );
  }
}

class _NotificationsBody extends StatefulWidget {
  const _NotificationsBody({
    required this.repository,
    this.push,
    this.previewCache,
    this.initialNotification,
    required this.openInitialNotification,
  });

  final AnimalTransferRepository repository;
  final PushNotifications? push;
  final IncomingTransferPreviewRepository? previewCache;
  final NotificationItem? initialNotification;
  final bool openInitialNotification;

  @override
  State<_NotificationsBody> createState() => _NotificationsBodyState();
}

class _NotificationsBodyState extends State<_NotificationsBody> {
  StreamSubscription<ForegroundPush>? _received;
  late final AppLifecycleListener _lifecycle;
  Timer? _updates;
  bool _active = true;
  bool _opening = false;
  final _loading = AppLoadingOverlay(barrierColor: Colors.black26);
  final _decisionsInProgress = <String>{};
  String? _ownerId;
  NotificationItem? _focusedNotification;
  final _calendarMessages = <String, Future<String?>>{};
  static final _calendarDate = RegExp(
    r'\b(?:\d{2}/\d{2}/\d{4}|\d{4}-\d{2}-\d{2})\b',
  );

  late final TransferNotificationsCubit _cubit;
  AuthSuccess? get _session {
    final state = context.read<AuthBloc?>()?.state;
    return state is AuthSuccess ? state : null;
  }

  @override
  void initState() {
    super.initState();
    _cubit = context.read<TransferNotificationsCubit>();
    _ownerId = _session?.user.id;
    _focusedNotification = widget.initialNotification;
    if (_ownerId case final id?) {
      _cubit.useAccount(id);
      unawaited(_cubit.refresh(reconcile: true));
    }
    if (widget.openInitialNotification && _focusedNotification != null) {
      final item = _focusedNotification!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sameAccount) {
          unawaited(_open(item, [if (item.readAt == null) item.id]));
        }
      });
    }
    _received = widget.push?.received.listen((message) {
      if (TransferPushTarget.parse(message.data) != null && _active) {
        _cubit.invalidate();
        _refresh();
      }
    });
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _active = true;
        if (_sameAccount) {
          unawaited(_cubit.refresh(reconcile: true));
        }
      },
      onHide: () => _active = false,
      onInactive: () => _active = false,
    );
    _updates = Timer.periodic(TransferNotificationsCubit.updateInterval, (_) {
      if (_active &&
          _sameAccount &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        unawaited(_cubit.checkForUpdates());
      }
    });
  }

  bool get _sameAccount => _ownerId != null && _ownerId == _session?.user.id;

  void _refresh() {
    if (mounted && _sameAccount) unawaited(_cubit.refresh());
  }

  Future<void> _refreshInbox() async {
    if (!_sameAccount) return;
    await _cubit.refresh(reconcile: true);
  }

  Future<void> _markRead(Iterable<String> ids) async {
    for (final id in ids) {
      if (!mounted || !_sameAccount) return;
      final readAt = await _cubit.markRead(id);
      final focused = _focusedNotification;
      if (mounted && _sameAccount && focused?.id == id && readAt != null) {
        setState(() => _focusedNotification = focused!.withReadAt(readAt));
      }
    }
  }

  List<NotificationItem> _itemsWithFocus(List<NotificationItem> items) {
    final focused = _focusedNotification;
    if (focused == null) return items;
    final loaded = items.where((item) => item.id == focused.id).firstOrNull;
    return [
      loaded ?? focused,
      for (final item in items)
        if (item.id != focused.id) item,
    ];
  }

  Future<void> _open(NotificationItem item, List<String> unreadIds) async {
    if (_opening || !_sameAccount) return;
    if (item.type == NotificationItem.genealogyLinkAdded) {
      _opening = true;
      try {
        await _markRead(unreadIds);
        if (mounted && _sameAccount && item.animalId != null) {
          await _openGenealogy(item.animalId!);
        }
      } finally {
        _opening = false;
      }
      return;
    }
    if (NotificationItem.genealogyResultTypes.contains(item.type)) {
      await _openGenealogyResult(item, unreadIds);
      return;
    }
    if (item.isGenealogy) {
      await _markRead(unreadIds);
      return;
    }
    _opening = true;
    if (item.isCalendarReminder) {
      try {
        if (item.calendarEventId case final eventId?) {
          if (item.readAt == null) unawaited(_markRead([item.id]));
          openAgendaFromNotification(Navigator.of(context), eventId);
        } else {
          ErrorDisplay.showError(
            context,
            'No se pudo abrir esta notificación.',
          );
        }
      } finally {
        _opening = false;
      }
      return;
    }
    if (item.isVaccinationReminder || item.isDewormingReminder) {
      await _openVaccination(item);
      return;
    }
    final sentPending = item.type == 'ANIMAL_TRANSFER_PENDING';
    final sentExpired = item.type == 'ANIMAL_TRANSFER_EXPIRED';
    if (!item.isTransferInvitation && !sentPending && !sentExpired) {
      try {
        await _markRead(unreadIds);
      } finally {
        _opening = false;
      }
      return;
    }
    final navigator = Navigator.of(context);
    var navigated = false;
    _loading.show(context);
    try {
      final detail = await widget.repository.getDetail(item.transferId);
      if (!mounted || !_sameAccount) return;
      _loading.hide();
      final feedback = TransferNotificationFeedback.expirationMessage(
        detail,
        incoming: item.isTransferInvitation,
      );
      if (feedback != null) ErrorDisplay.showError(context, feedback);
      if (feedback != null ||
          !item.isTransferInvitation ||
          detail.request.status != 'PENDING') {
        await _markRead(unreadIds);
        return;
      }
      navigated = true;
      final navigation = navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => AnimalTransferDetailScreen(
            repository: widget.repository,
            transferId: item.transferId,
            incoming: item.isIncomingTransfer,
            acceptanceLayout: item.isIncomingTransfer,
            initialDetail: detail,
            previewCache: widget.previewCache,
          ),
        ),
      );
      if (item.readAt == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _sameAccount) unawaited(_markRead(unreadIds));
        });
      }
      await navigation;
    } catch (_) {
      if (mounted && _sameAccount) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir esta notificación.')),
        );
      }
    } finally {
      _loading.hide();
      _opening = false;
      if (navigated) _refresh();
    }
  }

  Future<void> _openVaccination(NotificationItem item) async {
    final navigator = Navigator.of(context);
    _loading.show(context);
    try {
      final notice = await widget.repository.getNotification(item.id);
      if (!mounted || !_sameAccount) return;
      final destination = notice.isDewormingReminder
          ? await loadDewormingNotificationDestination(notice)
          : await loadVaccinationNotificationDestination(notice);
      if (!mounted || !_sameAccount) return;
      _loading.hide();
      if (notice.readAt == null) unawaited(_markRead([notice.id]));
      if (destination == null) {
        ErrorDisplay.showError(
          context,
          notice.isDewormingReminder
              ? dewormingCertificateUnavailable
              : vaccinationDocumentUnavailable,
        );
      } else {
        await navigator.push<void>(
          MaterialPageRoute(builder: (_) => destination),
        );
      }
    } catch (_) {
      if (mounted && _sameAccount) {
        ErrorDisplay.showError(context, 'No se pudo abrir esta notificación.');
      }
    } finally {
      _loading.hide();
      _opening = false;
    }
  }

  Widget _notificationRow(
    NotificationItem item,
    List<String> unreadIds, {
    required bool loading,
  }) {
    Widget row([String? calendarMessage]) => _NotificationRow(
      item: item,
      calendarMessage: calendarMessage,
      onOpen: () => _open(item, unreadIds),
    );
    final eventId = item.calendarEventId;
    if (!item.isCalendarReminder ||
        eventId == null ||
        _calendarDate.hasMatch(item.text) ||
        !di.sl.isRegistered<AgendaRepository>()) {
      return row();
    }
    return FutureBuilder<String?>(
      future: _calendarMessages.putIfAbsent(
        item.id,
        () => _loadCalendarMessage(eventId),
      ),
      builder: (_, snapshot) => row(snapshot.data),
    );
  }

  Future<String?> _loadCalendarMessage(String eventId) async {
    try {
      final event = (await di.sl<AgendaRepository>().get(eventId)).draft;
      String date(DateTime day) =>
          AgendaDates.dateKey(day).split('-').reversed.join('/');
      final intro = 'Recuerde que tiene un evento programado ${event.name}';
      if (event.allDay) {
        final end = AgendaDates.day(event.end, -1);
        return date(event.start) == date(end)
            ? '$intro el ${date(event.start)}, todo el día.'
            : '$intro del ${date(event.start)} al ${date(end)}, todo el día.';
      }
      return '$intro el ${date(event.start)} a las ${AgendaDates.clockTime(event.start)} '
          'hasta ${date(event.end)} a las ${AgendaDates.clockTime(event.end)}';
    } catch (_) {
      return null;
    }
  }

  Widget _inboxRow(NotificationItem item, List<String> ids, bool loading) {
    const menuButtonWidth = 48.0;
    final unread = ids.isNotEmpty;
    final effective = unread && item.readAt != null
        ? item.withReadAt(null)
        : item;
    return Column(
      key: ValueKey('inbox-${item.id}'),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: item.isGenealogy
                  ? _genealogyRow(effective, ids)
                  : _notificationRow(effective, ids, loading: loading),
            ),
            if (unread)
              IconButton(
                tooltip: 'Marcar como leída',
                onPressed: loading ? null : () => _markRead(ids),
                icon: const Icon(Icons.check, color: AppColors.greyMedio),
              )
            else
              AppPopupActionMenu<String>(
                keepOpeningPosition: true,
                enabled: !loading,
                position: PopupMenuPosition.under,
                offset: const Offset(-menuButtonWidth / 2, 0),
                menuPadding: EdgeInsets.zero,
                trigger: const SizedBox.square(
                  dimension: menuButtonWidth,
                  child: Center(
                    child: Icon(
                      Icons.more_vert,
                      color: AppColors.greyMedio,
                      semanticLabel: 'Opciones de notificación',
                    ),
                  ),
                ),
                actions: const [
                  AppPopupMenuAction(
                    value: 'unread',
                    label: 'Marcar no leída',
                    icon: Icons.mark_email_unread_outlined,
                    iconColor: AppColors.greyMedio,
                  ),
                  AppPopupMenuAction(
                    value: 'delete',
                    label: 'Eliminar',
                    iconAsset: 'assets/icons/icon_trash.svg',
                    iconColor: AppColors.errorRojo,
                    textColor: AppColors.errorRojo,
                  ),
                ],
                onSelected: (action) =>
                    _changeNotice(item, delete: action == 'delete'),
              ),
          ],
        ),
        const Divider(height: 1),
      ],
    );
  }

  Future<void> _changeNotice(
    NotificationItem item, {
    required bool delete,
  }) async {
    if (!_sameAccount) return;
    if (delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => ConfirmDialog(
          title: 'Eliminar notificación',
          description: '¿Está seguro de que desea eliminar esta notificación?',
          confirmLabel: 'Eliminar',
          closeOnConfirm: false,
          onConfirm: () => Navigator.of(dialogContext).pop(true),
        ),
      );
      if (confirmed != true || !mounted || !_sameAccount) return;
    }
    if (_focusedNotification?.id == item.id) {
      setState(() => _focusedNotification = null);
    }
    await _cubit.changeNotice(item.id, delete: delete);
  }

  Future<void> _openGenealogyResult(
    NotificationItem item,
    List<String> unreadIds,
  ) async {
    if (_opening || !_sameAccount) return;
    _opening = true;
    try {
      await _markRead(unreadIds);
      if (!mounted || !_sameAccount) return;
      final requestId = item.genealogyRequestId;
      final request = requestId == null
          ? null
          : await _cubit.genealogyRequest(
              requestId,
              () => di.sl<AnimalGenealogyRepository>().request(requestId),
            );
      if (!mounted ||
          !_sameAccount ||
          request == null ||
          request.id != requestId ||
          request.incoming ||
          (request.status != 'ACCEPTED' && request.status != 'REJECTED')) {
        return;
      }
      final id =
          request.initiatorAnimalId ?? request.sourceAnimalId ?? item.animalId;
      if (id == null || id.trim().isEmpty) {
        ErrorDisplay.showError(
          context,
          'No se pudo identificar el animal de la solicitud.',
        );
        return;
      }
      await _openGenealogy(id, requireOwnership: true);
    } finally {
      _opening = false;
    }
  }

  Future<void> _openGenealogy(
    String animalId, {
    bool requireOwnership = false,
  }) async {
    try {
      final result = await di.sl<GetAnimalByIdUseCase>()(animalId);
      if (!mounted || !_sameAccount) return;
      final animal = result.fold((_) => null, (animal) => animal);
      if (animal?.id == animalId &&
          (!requireOwnership || animal?.ownerId == _ownerId)) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => AnimalGenealogyScreen(
              animal: AnimalModel.fromEntity(animal!),
              repository: di.sl<AnimalGenealogyRepository>(),
            ),
          ),
        );
        return;
      }
    } catch (_) {
      // The confirmed decision stays recorded if the animal can't be loaded.
    }
    if (mounted && _sameAccount) {
      ErrorDisplay.showError(
        context,
        'No se pudo abrir la genealogía del animal.',
      );
    }
  }

  Future<void> _decideGenealogy(
    GenealogyRequest request,
    List<String> unreadIds,
    bool accept, {
    String? animalId,
  }) async {
    if (!_sameAccount ||
        !request.canDecide ||
        !_decisionsInProgress.add(request.id)) {
      return;
    }
    setState(() {});
    final genealogy = di.sl<AnimalGenealogyRepository>();
    GenealogyRequest? updated;
    try {
      updated = await genealogy.decide(request.id, accept: accept);
      if (!mounted || !_sameAccount) return;
      final processId = updated.parentProcessId ?? request.parentProcessId;
      GenealogyRequest? process;
      if (processId != null) {
        try {
          process = await genealogy.request(processId);
        } catch (_) {
          // The individual decision is already saved. The next refresh can read the process again.
        }
        if (!mounted || !_sameAccount) return;
        for (final child in process?.parentProcess?.children ?? const []) {
          if (child.requestId != request.id) {
            _cubit.updateGenealogyRequest(child.requestId, null);
          }
        }
      }
      await _markRead(unreadIds);
      final status = processId == null
          ? updated.status
          : process?.parentProcess?.status ?? process?.status;
      if (accept && status == 'ACCEPTED' && mounted && _sameAccount) {
        await _openGenealogy(animalId ?? updated.targetAnimalId);
      }
    } catch (error) {
      if (mounted && _sameAccount) {
        final message = genealogySpeciesError(error);
        if (message != null) updated = request;
        ErrorDisplay.showError(
          context,
          message ?? 'No se pudo registrar la decisión.',
        );
      }
    } finally {
      _decisionsInProgress.remove(request.id);
      if (mounted && _sameAccount) {
        setState(() => _cubit.updateGenealogyRequest(request.id, updated));
        _refresh();
      }
    }
  }

  Future<({String code, String species})?> _loadAnimalIcon(String id) async {
    if (!di.sl.isRegistered<GetAnimalByIdUseCase>()) return null;
    try {
      final result = await di.sl<GetAnimalByIdUseCase>()(id);
      return result.fold(
        (_) => null,
        (animal) => animal.id == id
            ? (code: animal.code ?? '', species: animal.species)
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  Widget _genealogyRow(NotificationItem item, List<String> unreadIds) =>
      Builder(
        key: ValueKey(item.id),
        builder: (context) {
          final id = item.genealogyRequestId;
          final animalId = item.animalId;
          return FutureBuilder<GenealogyRequest?>(
            future: id == null
                ? null
                : _cubit.genealogyRequest(
                    id,
                    () => di.sl<AnimalGenealogyRepository>().request(id),
                  ),
            builder: (context, snapshot) {
              final request = snapshot.data;
              final code = request?.codeFor(animalId) ?? '';
              final received = item.type == NotificationItem.genealogyReceived;
              final isSenderResult =
                  request?.incoming != true &&
                  NotificationItem.genealogySenderResults.contains(item.type);
              final canDecide = received && request?.canDecide == true;
              return FutureBuilder<({String code, String species})?>(
                future:
                    code.isEmpty &&
                        animalId != null &&
                        snapshot.connectionState != ConnectionState.waiting
                    ? _cubit.animalIcon(
                        animalId,
                        () => _loadAnimalIcon(animalId),
                      )
                    : null,
                builder: (context, icon) => GenealogyNotificationRow(
                  item: item,
                  request: request,
                  code: code.isEmpty ? icon.data?.code ?? '' : code,
                  species: code.isEmpty ? icon.data?.species ?? '' : '',
                  onOpen: isSenderResult
                      ? () => unawaited(_open(item, unreadIds))
                      : null,
                  onRead: item.type == NotificationItem.genealogyLinkAdded
                      ? () => unawaited(_open(item, unreadIds))
                      : unreadIds.isEmpty
                      ? null
                      : () => unawaited(_markRead(unreadIds)),
                  showActions: canDecide,
                  onDecide:
                      canDecide &&
                          snapshot.connectionState == ConnectionState.done &&
                          !_decisionsInProgress.contains(request?.id)
                      ? (accept) => _decideGenealogy(
                          request!,
                          unreadIds,
                          accept,
                          animalId: animalId,
                        )
                      : null,
                ),
              );
            },
          );
        },
      );

  @override
  void dispose() {
    _updates?.cancel();
    _loading.hide();
    _lifecycle.dispose();
    unawaited(_received?.cancel());
    super.dispose();
  }

  Widget _whenInboxReady(
    TransferNotificationsState state,
    Widget Function() inbox,
  ) {
    const loading = Center(child: CircularProgressIndicator());
    if (state.loading && state.items.isEmpty) return loading;

    final requestIds = {
      for (final item in _itemsWithFocus(state.items))
        if (item.isGenealogy && item.genealogyRequestId != null)
          item.genealogyRequestId!,
    };
    final pending = [
      for (final id in requestIds)
        _cubit.genealogyRequest(
          id,
          () => di.sl<AnimalGenealogyRepository>().request(id),
        ),
    ].where((request) => request is! SynchronousFuture<GenealogyRequest?>);
    if (pending.isEmpty) return inbox();
    return FutureBuilder<List<GenealogyRequest?>>(
      future: Future.wait(pending),
      builder: (_, snapshot) =>
          snapshot.connectionState == ConnectionState.done ? inbox() : loading,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthBloc?>()?.state;
    final unread =
        context.watch<TransferNotificationsCubit>().state.unreadCount ?? 0;
    final user = auth is AuthSuccess ? auth.user : null;
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        toolbarHeight: 80,
        backgroundColor: Colors.transparent,
        flexibleSpace: const SizedBox.expand(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.backgroundDegrade),
          ),
        ),
        foregroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 72,
        leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: AppBackButton(onPressed: () => Navigator.maybePop(context)),
        ),

        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NotificationBell(unread: unread, color: AppColors.primaryFrances),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                'Notificaciones',
                style: AppTypography.heading2.copyWith(color: AppColors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: user == null || user.id != _ownerId
          ? const Center(
              child: Text('Inicia sesión para ver tus notificaciones.'),
            )
          : BlocBuilder<TransferNotificationsCubit, TransferNotificationsState>(
              builder: (context, state) => _whenInboxReady(state, () {
                final rows = _notificationRows(
                  _itemsWithFocus(state.items),
                  focusedId:
                      widget.openInitialNotification ||
                          NotificationItem.senderResults.contains(
                            _focusedNotification?.type,
                          )
                      ? _focusedNotification?.id
                      : null,
                ).toList();
                bool isNew(
                  ({NotificationItem item, List<String> unreadIds}) r,
                ) => r.unreadIds.isNotEmpty;
                final previous = rows.where((r) => !isNew(r)).toList();
                return Column(
                  children: [
                    ColoredBox(
                      color: AppColors.bgBlancoAntiFlash,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.m,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                state.unreadCount == null
                                    ? 'Nuevas'
                                    : 'Nuevas ($unread)',
                                style: AppTypography.body4,
                              ),
                            ),
                            Flexible(
                              flex: 2,
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primaryFrances,
                                  textStyle: AppTypography.body4,
                                  minimumSize: const Size(0, AppSpacing.xl),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.xxs,
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: state.loading || unread == 0
                                    ? null
                                    : _cubit.markAllRead,
                                child: const Text(
                                  'Marcar todo leído',
                                  textAlign: TextAlign.end,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _refreshInbox,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (rows.isEmpty &&
                                !state.loading &&
                                state.error == null &&
                                state.cursor == null)
                              const SliverFillRemaining(
                                hasScrollBody: false,
                                child: Center(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: AppSpacing.m,
                                    ),
                                    child: EmptyStateMessage(
                                      'No tienes notificaciones todavía.',
                                    ),
                                  ),
                                ),
                              )
                            else
                              SliverList.list(
                                children: [
                                  if (state.error != null)
                                    ListTile(
                                      title: Text(state.error!),
                                      trailing: TextButton(
                                        onPressed: _refresh,
                                        child: const Text('Actualizar'),
                                      ),
                                    ),
                                  for (final row in rows.where(isNew))
                                    _inboxRow(
                                      row.item,
                                      row.unreadIds,
                                      state.loading,
                                    ),
                                  if (previous.isNotEmpty)
                                    Container(
                                      color: AppColors.bgBlancoAntiFlash,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.m,
                                        vertical: AppSpacing.xs,
                                      ),
                                      child: Text(
                                        'Notificaciones previas',
                                        style: AppTypography.body4,
                                      ),
                                    ),
                                  for (final row in previous)
                                    _inboxRow(
                                      row.item,
                                      const [],
                                      state.loading,
                                    ),
                                  if (state.cursor != null)
                                    TextButton(
                                      onPressed: state.loading
                                          ? null
                                          : _cubit.loadMore,
                                      child: const Text('Cargar más'),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
    );
  }
}

const _recipientAccepted = 'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED';
const _recipientRejected = 'ANIMAL_TRANSFER_RECIPIENT_REJECTED';
const _recipientOutcomeTypes = {
  _recipientAccepted,
  _recipientRejected,
  NotificationItem.recipientMixedResult,
};

final _legacyAnimalCount = RegExp(
  r'\[?(\d+)\]?\s+animal(?:\(es\)|es)?\b',
  caseSensitive: false,
);
final _legacySender = RegExp(
  r'\banimal(?:\(es\)|es)?\s+de\s+(\[[^\]]+\]|.+?)(?=\s+(?:puedes?|ahora puedes)\b|[.!?](?:\s|$)|$)',
  caseSensitive: false,
);

const _genealogyRecipientTypes = {
  NotificationItem.genealogyReceived,
  NotificationItem.genealogyResponseAccepted,
  NotificationItem.genealogyResponseRejected,
};

int? _outcomeCount(NotificationItem item) => item.itemIds.isNotEmpty
    ? item.itemIds.toSet().length
    : int.tryParse(
        _legacyAnimalCount.firstMatch('${item.title} ${item.text}')?.group(1) ??
            '',
      );

Iterable<({NotificationItem item, List<String> unreadIds})> _notificationRows(
  List<NotificationItem> items, {
  String? focusedId,
}) {
  final rows = _groupNotificationRows(items).indexed.toList();
  rows.sort((a, b) {
    if (a.$2.item.id != b.$2.item.id) {
      if (a.$2.item.id == focusedId) return -1;
      if (b.$2.item.id == focusedId) return 1;
    }
    final order = switch ((a.$2.item.createdAt, b.$2.item.createdAt)) {
      (final left?, final right?) => right.compareTo(left),
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
    };
    return order == 0 ? a.$1.compareTo(b.$1) : order;
  });
  return rows.map((entry) => entry.$2);
}

Iterable<({NotificationItem item, List<String> unreadIds})>
_groupNotificationRows(List<NotificationItem> items) sync* {
  final outcomesByTransfer = <String, List<NotificationItem>>{};
  final genealogyByRequest = <String, List<NotificationItem>>{};
  for (final item in items) {
    if (item.transferId.isNotEmpty &&
        _recipientOutcomeTypes.contains(item.type)) {
      (outcomesByTransfer[item.transferId] ??= []).add(item);
    }
    final requestId = item.genealogyRequestId;
    if (requestId != null &&
        requestId.isNotEmpty &&
        _genealogyRecipientTypes.contains(item.type)) {
      (genealogyByRequest[requestId] ??= []).add(item);
    }
  }

  final shownGenealogyRequests = <String>{};
  final shown = <String>{};
  for (final item in items) {
    final requestId = item.genealogyRequestId;
    final genealogy = _genealogyRecipientTypes.contains(item.type)
        ? genealogyByRequest[requestId]
        : null;
    if (requestId != null && genealogy != null && genealogy.length > 1) {
      final result = genealogy
          .where((notice) => notice.type != NotificationItem.genealogyReceived)
          .singleOrNull;
      if (result != null) {
        if (shownGenealogyRequests.add(requestId)) {
          yield (
            item: result,
            unreadIds: [
              for (final notice in genealogy)
                if (notice.readAt == null) notice.id,
            ],
          );
        }
        continue;
      }
    }
    final outcomes = _recipientOutcomeTypes.contains(item.type)
        ? outcomesByTransfer[item.transferId]
        : null;
    final mixed = outcomes
        ?.where((row) => row.type == NotificationItem.recipientMixedResult)
        .firstOrNull;
    final accepted = outcomes
        ?.where((row) => row.type == _recipientAccepted)
        .firstOrNull;
    final rejected = outcomes
        ?.where((row) => row.type == _recipientRejected)
        .firstOrNull;
    if (mixed == null && (accepted == null || rejected == null)) {
      yield (item: item, unreadIds: [if (item.readAt == null) item.id]);
      continue;
    }
    if (!shown.add(item.transferId)) continue;
    final unreadIds = {
      for (final row in outcomes!)
        if (row.readAt == null) row.id,
    }.toList(growable: false);
    final acceptedCount = accepted == null ? null : _outcomeCount(accepted);
    final rejectedCount = rejected == null ? null : _outcomeCount(rejected);
    final total = acceptedCount == null || rejectedCount == null
        ? null
        : acceptedCount + rejectedCount;
    final sender = accepted == null
        ? null
        : _legacySender
              .firstMatch('${accepted.title} ${accepted.text}'.trim())
              ?.group(1);
    yield (
      item: NotificationItem(
        id: mixed?.id ?? item.id,
        transferId: item.transferId,
        type: NotificationItem.recipientMixedResult,
        title:
            mixed?.title ??
            recipientPartialTransferTitle(acceptedCount, total, sender),
        text: mixed?.text ?? recipientPartialTransferBody,
        createdAt: mixed?.createdAt ?? item.createdAt,
        readAt: unreadIds.isEmpty ? item.readAt : null,
      ),
      unreadIds: unreadIds,
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.item,
    required this.onOpen,

    this.calendarMessage,
  });

  final NotificationItem item;
  final VoidCallback onOpen;

  final String? calendarMessage;

  static final _sentenceEnd = RegExp(r'[.!?…][»”"\]]*$');
  static final _vaccinationText = RegExp(
    r'^Próxima dosis de .+? para (.+): \d{4}-\d{2}-\d{2}\.?$',
    caseSensitive: false,
  );
  static final _animalCount = RegExp(
    r'(\[?)(\d+)(\]?)\s+animal\(es\)',
    caseSensitive: false,
  );
  static final _pending = RegExp(
    r'\bpendiente de aceptación[.!?]?',
    caseSensitive: false,
  );
  static final _rejectionDetails = RegExp(
    r'\banimal(?:es)? de (\[[^\]]+\]|[^.!?]+)(?=[.!?]|$)|(\[\d+\]|\b\d+\b)(?=\s+animal(?:es)?\b)',
    caseSensitive: false,
  );
  static final _recipientRejection = RegExp(
    r'^rechazaste la transferencia\b',
    caseSensitive: false,
  );
  static final _rejectionAcknowledgement = RegExp(
    r'\s+tu respuesta quedó registrada\.$',
    caseSensitive: false,
  );
  static final _incomingTitle = RegExp(
    r'¡?\bte (?:acaban? de transferir|han transferido)\b[^.!?]*[.!?]?',
    caseSensitive: false,
  );
  static final _senderRejection = RegExp(
    r'[^.!?]*\b(?:ha rechazado|rechazó) (?:la transferencia|[^.!?]*\banimal(?:es)?)\b[^.!?]*[.!?]?',
    caseSensitive: false,
  );
  static final _recipientAcceptance = RegExp(
    r'\baceptaste la transferencia\b[^.!?]*?(?=\s+(?:puedes?|ahora puedes)\b|[.!?]|$)[.!?]?',
    caseSensitive: false,
  );
  static final _mixedResult = RegExp(
    r'[^.!?]*\baceptó\s+\[?(\d+)\s*(?:/|de)\s*(\d+)\]?\s+animal(?:es)?\b[.!?]?',
    caseSensitive: false,
  );
  static final _mixedCount = RegExp(r'\[?\d+\s*(?:/|de)\s*\d+\]?');
  static final _senderAcceptance = RegExp(
    r'\b(?:ha aceptado|aceptó) la transferencia\b',
    caseSensitive: false,
  );
  static const _genericTitles = {
    'transferencia completada.',
    'transferencia pendiente.',
    'transferencia recibida.',
    'transferencia enviada.',
    'transferencia aceptada.',
    'transferencia rechazada.',
  };
  static final _punctuationSpacing = RegExp(r'\s+([,.!?;:])');
  static final _unfinishedEnd = RegExp(r'[,;:]$');

  static String _sentence(String value) {
    final text = value
        .trim()
        .replaceAllMapped(_punctuationSpacing, (match) => match[1]!)
        .replaceFirst(_unfinishedEnd, '')
        .replaceAllMapped(_animalCount, (match) {
          final count = match[2]!;
          return '${match[1]}$count${match[3]} ${count == '1' ? 'animal' : 'animales'}';
        });
    if (text.isEmpty) return text;
    final capitalized = '${text[0].toUpperCase()}${text.substring(1)}';
    return _sentenceEnd.hasMatch(capitalized) ? capitalized : '$capitalized.';
  }

  List<TextSpan> _messageSpans({
    required TextStyle regular,
    required TextStyle emphasis,
  }) {
    if (item.isCalendarReminder) {
      final message = calendarMessage ?? item.text.trim();
      return [
        TextSpan(text: message.isEmpty ? item.title : message, style: regular),
      ];
    }
    if (item.isDewormingReminder) {
      final message = item.text.trim();
      final parsed = DateTime.tryParse(item.dewormingDate ?? '');
      final date = parsed == null
          ? RegExp(r'\b\d{2}/\d{2}/\d{4}\b').stringMatch(message)
          : '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
      final name =
          item.dewormingAnimalName ??
          RegExp(
            r'desparasitación de (.+?)[.]?$',
            caseSensitive: false,
          ).firstMatch(message)?.group(1);
      if (date != null && name != null && name.trim().isNotEmpty) {
        return [
          TextSpan(text: 'Le recordamos que el ', style: regular),
          TextSpan(text: date, style: emphasis),
          TextSpan(
            text: ' corresponde aplicar una dosis de desparasitación de ',
            style: regular,
          ),
          TextSpan(text: name, style: emphasis),
        ];
      }
      return [
        TextSpan(text: message.isEmpty ? item.title : message, style: regular),
      ];
    }
    if (item.isVaccinationReminder) {
      final name = _vaccinationText.firstMatch(item.text.trim())?.group(1);
      final date = item.vaccinationReminder?.nextDoseDate ?? '';
      final dateParts = date.split('-');
      if (name != null && dateParts.length == 3) {
        return [
          TextSpan(text: 'Le recordamos que el ', style: regular),
          TextSpan(text: dateParts.reversed.join('/'), style: emphasis),
          TextSpan(
            text: ' corresponde aplicar una dosis de vacunación de ',
            style: regular,
          ),
          TextSpan(text: name, style: emphasis),
        ];
      }
      return [
        if (item.title.isNotEmpty) TextSpan(text: item.title, style: emphasis),
        if (item.text.isNotEmpty)
          TextSpan(
            text: item.title.isEmpty ? item.text : '\n${item.text}',
            style: regular,
          ),
      ];
    }
    final title = _sentence(item.title);
    final body = _sentence(item.text);
    final pattern = switch (item.type) {
      'ANIMAL_TRANSFER_PENDING' => _pending,
      'ANIMAL_TRANSFER_RECEIVED' ||
      'TRANSFER_REQUEST_RECEIVED' => _incomingTitle,
      'ANIMAL_TRANSFER_REJECTED' => _senderRejection,
      _recipientAccepted => _recipientAcceptance,
      _recipientRejected => _rejectionDetails,
      'ANIMAL_TRANSFER_MIXED_RESULT' => _mixedResult,
      _ => null,
    };
    if (item.type == NotificationItem.recipientMixedResult &&
        title.isNotEmpty) {
      return [
        TextSpan(text: title, style: emphasis),
        if (body.isNotEmpty && body != title)
          TextSpan(text: ' $body', style: regular),
      ];
    }
    final bodyDescribesResult =
        _incomingTitle.matchAsPrefix(body) != null ||
        _recipientRejection.hasMatch(body) ||
        (item.type == 'ANIMAL_TRANSFER_ACCEPTED'
            ? _senderAcceptance.hasMatch(body)
            : pattern?.hasMatch(body) ?? false);
    final omitTitle =
        _genericTitles.contains(title.toLowerCase()) && bodyDescribesResult;
    final message = [
      if (title.isNotEmpty && !omitTitle) title,
      if (body.isNotEmpty && body != title) body,
    ].join(' ');
    final incoming = _incomingTitle.matchAsPrefix(message);
    if (incoming != null) {
      final continuation = message.substring(incoming.end).trimLeft();
      return [
        TextSpan(text: incoming[0], style: emphasis),
        if (continuation.isNotEmpty)
          TextSpan(text: '\n$continuation', style: regular),
      ];
    }

    final isRecipientRejection = _recipientRejection.hasMatch(message);
    final displayMessage = isRecipientRejection
        ? message.replaceFirst(_rejectionAcknowledgement, '')
        : message;
    final highlightPattern = isRecipientRejection ? _rejectionDetails : pattern;
    if (highlightPattern == null) {
      return [TextSpan(text: displayMessage, style: regular)];
    }

    final spans = <TextSpan>[];
    var end = 0;
    for (final match in highlightPattern.allMatches(displayMessage)) {
      final highlighted = identical(highlightPattern, _rejectionDetails)
          ? match[1] ?? match[2]!
          : match[0]!.trimLeft();
      final start = match.end - highlighted.length;
      if (start > end) {
        spans.add(
          TextSpan(text: displayMessage.substring(end, start), style: regular),
        );
      }
      final acceptanceNeedsPeriod =
          identical(highlightPattern, _recipientAcceptance) &&
          !_sentenceEnd.hasMatch(highlighted);
      spans.add(
        TextSpan(
          text: identical(highlightPattern, _mixedResult)
              ? highlighted.replaceFirst(
                  _mixedCount,
                  '[${match[1]}/${match[2]}]',
                )
              : acceptanceNeedsPeriod
              ? '$highlighted.'
              : highlighted,
          style: emphasis,
        ),
      );
      end = match.end;
      if (acceptanceNeedsPeriod && end < displayMessage.length) {
        final continuation = displayMessage.substring(end).trimLeft();
        if (continuation.isNotEmpty) {
          spans.add(
            TextSpan(text: ' ${_sentence(continuation)}', style: regular),
          );
        }
        return spans;
      }
    }
    if (end < displayMessage.length) {
      spans.add(TextSpan(text: displayMessage.substring(end), style: regular));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final unread = item.readAt == null;
    final date = formatNotificationDate(item.createdAt);
    final reminder =
        item.isVaccinationReminder ||
        item.isCalendarReminder ||
        item.isDewormingReminder;
    final category = switch (item.type) {
      NotificationItem.calendarReminderType => 'Agenda',
      NotificationItem.vaccinationReminderType => 'Vacunación',
      NotificationItem.dewormingReminderType => 'Desparasitación',
      _ => null,
    };
    final regular = AppTypography.body4.copyWith(
      color: AppColors.primaryIndigo,
      height: 1.45,
    );
    final emphasis = AppTypography.body4Bold.copyWith(
      color: AppColors.primaryIndigo,
      height: 1.45,
    );
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 14),
        child: Row(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: AppColors.bgHielo,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: reminder
                                ? AppColors.greyNegroV2
                                : AppColors.primaryIndigo,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(5),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(
                              reminder ? Icons.event_note : Icons.north_east,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      if (unread)
                        const Positioned(
                          top: 3,
                          right: 1,
                          child: CircleAvatar(
                            radius: 4,
                            backgroundColor: AppColors.secondaryCoral,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: _messageSpans(
                              regular: regular,
                              emphasis: emphasis,
                            ),
                          ),
                          style: regular,
                          semanticsLabel: item.isVaccinationReminder
                              ? '${item.title}. ${item.text}'
                              : null,
                        ),
                        const SizedBox(height: 9),
                        Text(
                          category != null
                              ? (date == null ? category : '$category $date')
                              : date == null
                              ? 'Mis Animales.'
                              : 'Mis Animales - $date',
                          style: AppTypography.body6.copyWith(
                            color: AppColors.greyMedio,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
