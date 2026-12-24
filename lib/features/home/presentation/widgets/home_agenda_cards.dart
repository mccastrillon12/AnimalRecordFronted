import '../navigation/dose_preview.dart';
import 'package:animal_record/features/home/domain/services/agenda_changes.dart';
import 'dart:async';

import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../domain/entities/agenda_event.dart';
import '../../domain/repositories/agenda_repository.dart';
import '../../domain/services/agenda_dates.dart';
import '../../domain/services/home_agenda.dart';

class HomeAgendaCards extends StatefulWidget {
  const HomeAgendaCards({
    super.key,
    required this.repository,
    required this.onSelect,
    this.now = DateTime.now,
  });

  final AgendaRepository repository;
  final ValueChanged<DateTime> onSelect;
  final DateTime Function() now;

  @override
  State<HomeAgendaCards> createState() => _HomeAgendaCardsState();
}

class _HomeAgendaCardsState extends State<HomeAgendaCards>
    with WidgetsBindingObserver {
  List<AgendaEvent> _events = [];
  Timer? _timer;
  int _generation = 0;
  bool _current = false;
  bool _paused = false;
  DateTime? _lastFetch;

  late final StreamSubscription<void> _changes;
  @override
  void initState() {
    super.initState();
    _changes = AgendaChanges.updates.listen((_) {
      _restart();
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_current == current) return;
    _current = current;
    _restart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _paused = state != AppLifecycleState.resumed;
    _restart();
  }

  bool _opening = false;
  Future<void> _open(AgendaEvent event) async {
    if (event.source == null) {
      widget.onSelect(AgendaDates.day(event.viewStart));
      return;
    }
    if (_opening) return;
    _opening = true;
    try {
      final source = (await widget.repository.get(event.id)).source;
      final destination =
          source == null ? null : await loadAgendaDoseDestination(source);
      if (!mounted || !_current) return;
      if (destination != null) {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => destination));
        return;
      }
    } catch (_) {
      if (!mounted || !_current) return;
    } finally {
      _opening = false;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir el registro.')),
    );
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    _generation++;
    if (_current && !_paused) _tick(force: true);
  }

  void _tick({bool force = false}) {
    final now = widget.now();
    setState(() {});
    final last = _lastFetch;
    if (force ||
        last == null ||
        !DateUtils.isSameDay(now, last) ||
        now.difference(last).abs() >= const Duration(minutes: 5)) {
      _lastFetch = now;
      unawaited(_load(now, ++_generation));
    }
    final next = DateTime.fromMillisecondsSinceEpoch(
      (now.millisecondsSinceEpoch ~/ 60000 + 1) * 60000,
    );
    _timer = Timer(next.difference(now), _tick);
  }

  Future<void> _load(DateTime now, int generation) async {
    try {
      final events = await widget.repository.list(HomeAgenda.range(now));
      if (mounted && generation == _generation) {
        setState(() => _events = events);
      }
    } catch (_) {
      // Keep enforcing expiry offline and retry on the next minute.
      if (generation == _generation) _lastFetch = null;
    }
  }

  @override
  void dispose() {
    _changes.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now();
    return Column(
      children: [
        for (final event in HomeAgenda.visible(_events, now))
          _ReminderCard(
            key: ValueKey(event.id),
            event: event,
            onTap: () => _open(event),
          ),
      ],
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({super.key, required this.event, required this.onTap});

  final AgendaEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AppSpacing.xs));
    final muted = AppTypography.body6.copyWith(color: AppColors.greyBordes);
    final start = event.viewStart;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x142E3949),
            offset: Offset(0, 4),
            blurRadius: 8,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Row(
              children: [
                Column(
                  children: [
                    Text('Día', style: muted),
                    Text(
                      '${start.day}',
                      style: AppTypography.body1.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.greyTextos,
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.l),
                  child: CircleAvatar(
                    radius: 4,
                    backgroundColor: AppColors.primaryAzulClaro,
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Recordatorio',
                              style: AppTypography.body3.copyWith(
                                color: AppColors.greyTextos,
                              ),
                            ),
                            Text(
                              event.draft.name,
                              style: AppTypography.body6.copyWith(
                                color: AppColors.greyTextos,
                              ),
                            ),
                            Text(
                              event.draft.allDay
                                  ? 'Todo el día'
                                  : AgendaDates.clockTime(start),
                              style: muted,
                            ),
                          ],
                        ),
                      ),
                      SvgPicture.asset(
                        'assets/icons/agenda.svg',
                        width: AppSpacing.iconSizeSmall,
                        height: AppSpacing.iconSizeSmall,
                        colorFilter: const ColorFilter.mode(
                          AppColors.greyIconos,
                          BlendMode.srcIn,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
