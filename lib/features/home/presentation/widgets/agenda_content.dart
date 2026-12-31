import '../navigation/dose_preview.dart';
import 'package:animal_record/features/home/domain/services/agenda_changes.dart';
import 'dart:async';

import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/injection_container.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_indicator.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_overlay.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/agenda_event_detail.dart';
import 'package:animal_record/features/home/presentation/pages/agenda_event_form.dart';
import 'package:animal_record/features/home/presentation/widgets/agenda_calendar.dart';
import 'package:animal_record/features/home/presentation/widgets/agenda_timeline.dart';
import 'package:animal_record/features/home/presentation/widgets/home_floating_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AgendaContent extends StatefulWidget {
  const AgendaContent({
    super.key,
    required this.repository,
    this.initialDate,
    this.initialEventId,
    this.getAnimals,
    this.refreshAnimals,
    this.active = true,
  });

  final AgendaRepository repository;
  final DateTime? initialDate;
  final String? initialEventId;
  final List<AnimalEntity> Function()? getAnimals;
  final Future<List<AnimalEntity>> Function()? refreshAnimals;
  final bool active;

  @override
  State<AgendaContent> createState() => _AgendaContentState();
}

class _AgendaContentState extends State<AgendaContent> {
  DateTime get _today =>
      AgendaDates.wallTime(DateTime.now(), agendaDefaultZone);
  late DateTime _selectedDay = AgendaDates.day(widget.initialDate ?? _today);
  List<AgendaEvent> _events = [];
  DateTime? _month;
  int _loadGeneration = 0;
  int _focusGeneration = 0;
  final _selectedDayAnchor = GlobalKey();
  bool _loading = false;
  bool _opening = false;
  static const _eventBarrierColor = Colors.black26;
  final _eventLoadingOverlay = AppLoadingOverlay(
    barrierColor: _eventBarrierColor,
  );
  bool _calendarReset = false;
  bool _routeWasCurrent = true;
  String? _loadError;

  AgendaRange get _range {
    final month = _month ?? _selectedDay;
    return (
      from: DateTime.utc(month.year, month.month),
      to: DateTime.utc(month.year, month.month + 1),
    );
  }

  late final StreamSubscription<void> _changes;
  @override
  void initState() {
    super.initState();
    _changes = AgendaChanges.updates.listen((_) {
      if (widget.active) unawaited(_load());
    });
    if (widget.active) unawaited(_loadInitial());
    final eventId = widget.initialEventId;
    if (eventId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) {
          unawaited(_openEvent(eventId, fromNotice: true));
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (routeIsCurrent && !_routeWasCurrent && widget.active) {
      unawaited(_load());
    }
    _routeWasCurrent = routeIsCurrent;
  }

  @override
  void didUpdateWidget(covariant AgendaContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) unawaited(_load());
  }

  @override
  void dispose() {
    _changes.cancel();
    _eventLoadingOverlay.hide();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final focus = _focusGeneration;
    await _load();
    if (mounted &&
        widget.active &&
        widget.initialDate != null &&
        widget.initialEventId == null &&
        focus == _focusGeneration) {
      await _selectDay(_selectedDay);
    }
  }

  Future<void> _load({bool clear = false}) async {
    final generation = ++_loadGeneration;
    final range = _range;
    setState(() {
      _loading = true;
      _loadError = null;
      if (clear) _events = [];
    });
    try {
      final events = await widget.repository.list(range);
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _events = events);
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _loadError = 'No se pudo cargar la agenda.');
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _selectDay(DateTime day, {bool focus = true}) async {
    final generation = ++_focusGeneration;
    final previous = _range;
    setState(() {
      _selectedDay = AgendaDates.day(day);
      if (_month != null) _month = DateTime(day.year, day.month);
    });
    if (_range != previous) await _load(clear: true);
    if (!mounted || !focus || generation != _focusGeneration) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _focusGeneration) return;
      final target = _selectedDayAnchor.currentContext;
      if (target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: 0.06,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _browseMonth(DateTime? month) {
    _focusGeneration++;
    final previous = _range;
    setState(() => _month = month);
    if (_range != previous) unawaited(_load(clear: true));
  }

  Future<AgendaEvent?> _openForm(AgendaEvent? event) {
    final animals = widget.getAnimals?.call() ?? const <AnimalEntity>[];
    return Navigator.of(context).push<AgendaEvent>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AgendaEventForm(
          day: _selectedDay,
          animals: animals,
          initialEvent: event,
          repository: widget.repository,
          refreshAnimals: widget.refreshAnimals,
        ),
      ),
    );
  }

  Future<void> _addEvent() async {
    final saved = await _openForm(null);
    if (!mounted || saved == null) return;
    final previous = _range;
    setState(() {
      _selectedDay = AgendaDates.day(saved.viewStart);
      _month = null;
      _calendarReset = !_calendarReset;
      if (previous != _range) _events = [];
      _events = [
        for (final event in _events)
          if (event.id != saved.id) event,
        saved,
      ];
    });
    await _load();
  }

  Future<void> _openEvent(String id, {bool fromNotice = false}) async {
    if (_opening) return;
    _opening = true;
    _eventLoadingOverlay.show(context);
    try {
      final event = await widget.repository.get(id);
      if (!mounted || !widget.active) return;
      final source = event.source;
      final destination =
          source == null ? null : await loadAgendaDoseDestination(source);
      if (!mounted || !widget.active) return;
      _eventLoadingOverlay.hide();
      if (fromNotice) _selectDay(event.viewStart);
      if (source != null) {
        if (destination == null) {
          _unavailable();
        } else {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => destination));
        }
        return;
      }
      await showDialog<void>(
        context: context,
        barrierColor: _eventBarrierColor,
        builder: (_) => AgendaEventDetail(
          event: event,
          repository: widget.repository,
          edit: _openForm,
          openAnimal: _openAnimal,
          onChanged: _eventChanged,
        ),
      );
    } on ApiException catch (error) {
      if (error.statusCode == 404 && mounted) {
        setState(
          () => _events = _events.where((event) => event.id != id).toList(),
        );
        _unavailable();
      } else {
        _showOpenError(id, fromNotice);
      }
    } catch (_) {
      _showOpenError(id, fromNotice);
    } finally {
      _eventLoadingOverlay.hide();
      _opening = false;
    }
  }

  void _unavailable() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('El registro ya no está disponible.')),
    );
    unawaited(_load());
  }

  void _showOpenError(String id, bool fromNotice) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('No se pudo abrir el evento.'),
        action: SnackBarAction(
          label: 'Reintentar',
          onPressed: () => _openEvent(id, fromNotice: fromNotice),
        ),
      ),
    );
  }

  void _eventChanged(String id, AgendaEvent? updated) {
    if (!mounted) return;
    setState(() {
      _events = [
        for (final event in _events)
          if (event.id != id) event,
        if (updated != null) updated,
      ];
    });
    unawaited(_load());
  }

  Future<void> _openAnimal(BuildContext detailContext, String id) async {
    final cached = widget.getAnimals
        ?.call()
        .where((animal) => animal.id == id)
        .firstOrNull;
    final detailRoute = ModalRoute.of(detailContext);
    final animal =
        cached ??
        (await sl<GetAnimalByIdUseCase>()(
          id,
        )).fold((_) => null, (animal) => animal);
    if (!mounted ||
        !detailContext.mounted ||
        !widget.active ||
        detailRoute?.isCurrent == false) {
      return;
    }
    if (animal == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Este animal ya no está disponible.')),
      );
      return;
    }
    Navigator.of(context).pushNamed<void>(
      AppRoutes.animalDetail,
      arguments: AnimalModel.fromEntity(animal),
    );
  }

  Map<DateTime, List<AgendaEvent>> _groupByDay() {
    final range = _range;
    final sorted = [..._events]
      ..sort((a, b) {
        final order = a.viewStart.compareTo(b.viewStart);
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
    return {
      for (
        var day = range.from;
        day.isBefore(range.to);
        day = AgendaDates.day(day, 1)
      )
        if (sorted.where((event) => event.occursOn(day)).toList()
            case final events when events.isNotEmpty)
          day: events,
    };
  }

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      fit: StackFit.expand,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
              child: Text('Agenda', style: AppTypography.heading2),
            ),
            const SizedBox(height: AppSpacing.l),
            Expanded(child: _buildAgendaList(_groupByDay())),
          ],
        ),
        HomeFloatingAction(
          icon: Icons.add,
          buildAction: (button) => Tooltip(
            message: 'Añadir evento',
            child: Semantics(
              button: true,
              child: InkWell(onTap: _addEvent, child: button),
            ),
          ),
        ),
      ],
    );
    final notifications = context.read<TransferNotificationsCubit?>();
    if (notifications == null) return content;
    return BlocListener<TransferNotificationsCubit, TransferNotificationsState>(
      bloc: notifications,
      listenWhen: (previous, current) {
        if (!widget.active ||
            !_routeWasCurrent ||
            identical(previous.items, current.items)) {
          return false;
        }
        final previousIds = previous.items.map((item) => item.id).toSet();
        return current.items.any(
          (item) => item.changesOwnedAnimals && !previousIds.contains(item.id),
        );
      },
      listener: (_, _) => unawaited(_load()),
      child: content,
    );
  }

  Widget _buildAgendaList(Map<DateTime, List<AgendaEvent>> groups) {
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(
          bottom: HomeFloatingAction.scrollClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AgendaCalendar(
              key: ValueKey(_calendarReset),
              today: _today,
              selectedDay: _selectedDay,
              hasEvents: (day) => _events.any((event) => event.occursOn(day)),
              onSelectDay: _selectDay,
              onSwipeWeek: (day) => _selectDay(day, focus: false),
              onBrowseMonth: _browseMonth,
            ),
            if (_loadError case final error?)
              TextButton(onPressed: _load, child: Text('$error Reintentar'))
            else if (groups.isEmpty && _loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                child: Center(child: AppLoadingIndicator()),
              )
            else if (groups.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.l,
                  AppSpacing.xxl,
                  AppSpacing.l,
                  AppSpacing.l,
                ),
                child: Text(
                  'Toca el botón "+" para añadir un evento',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.greyMedio,
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else
              AgendaTimeline(
                groups: groups,
                today: _today,
                selectedDay: _selectedDay,
                selectedDayAnchor: _selectedDayAnchor,
                onOpenEvent: (event) => _openEvent(event.id),
              ),
          ],
        ),
      ),
    );
  }
}
