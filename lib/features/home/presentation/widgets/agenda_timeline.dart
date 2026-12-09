import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:flutter/material.dart';

class AgendaTimeline extends StatelessWidget {
  const AgendaTimeline({
    super.key,
    required this.groups,
    required this.today,
    required this.onOpenEvent,
    required this.selectedDay,
    required this.selectedDayAnchor,
  });

  final Map<DateTime, List<AgendaEvent>> groups;
  final DateTime today;
  final DateTime selectedDay;
  final GlobalKey selectedDayAnchor;
  final ValueChanged<AgendaEvent> onOpenEvent;

  static const _weekdays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  @override
  Widget build(BuildContext context) {
    final months = <DateTime, List<MapEntry<DateTime, List<AgendaEvent>>>>{};
    for (final entry in groups.entries) {
      final month = DateTime.utc(entry.key.year, entry.key.month);
      months.putIfAbsent(month, () => []).add(entry);
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        children: [
          for (final month in months.entries)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: AppSpacing.s),
              padding: const EdgeInsets.all(AppSpacing.m),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: AppBorders.medium(),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    StringFormatters.spanishMonthName(month.key.month),
                    style: AppTypography.body6.copyWith(
                      fontSize: 10,
                      color: AppColors.greyMedio,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  for (final day in month.value) _dayGroup(day.key, day.value),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _dayGroup(DateTime day, List<AgendaEvent> events) {
    return Padding(
      key: DateUtils.isSameDay(day, selectedDay) ? selectedDayAnchor : null,
      padding: const EdgeInsets.only(bottom: AppSpacing.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppSpacing.xl,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s),
              child: Column(
                children: [
                  Text(
                    _weekdays[day.weekday - 1],
                    style: AppTypography.body6.copyWith(
                      color: AppColors.greyMedio,
                    ),
                  ),
                  Text(
                    '${day.day}',
                    style: AppTypography.body3.copyWith(
                      color: DateUtils.isSameDay(day, today)
                          ? AppColors.primaryFrances
                          : AppColors.greyTextos,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                for (var index = 0; index < events.length; index++)
                  _eventRow(
                    events[index],
                    startsLine: index == 0,
                    endsLine: index == events.length - 1,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _eventRow(
    AgendaEvent event, {
    required bool startsLine,
    required bool endsLine,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: AppSpacing.l,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                if (!startsLine || !endsLine)
                  Positioned(
                    top: startsLine ? 30 : 0,
                    bottom: endsLine ? null : 0,
                    height: endsLine ? 30 : null,
                    child: const ColoredBox(
                      color: AppColors.primaryAzulClaro,
                      child: SizedBox(width: 1),
                    ),
                  ),
                const Positioned(
                  top: 26,
                  child: CircleAvatar(
                    radius: 4,
                    backgroundColor: AppColors.primaryAzulClaro,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: endsLine ? 0 : AppSpacing.m),
              child: Material(
                borderRadius: AppBorders.medium(),
                color: AppColors.white,
                elevation: 3,
                shadowColor: AppColors.greyBordes.withValues(alpha: 0.25),
                child: InkWell(
                  borderRadius: AppBorders.medium(),
                  onTap: () => onOpenEvent(event),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.m,
                      vertical: AppSpacing.s,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(event.draft.name, style: AppTypography.body4),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          event.draft.allDay
                              ? 'Todo el día'
                              : AgendaDates.clockRange(
                                  event.viewStart,
                                  event.viewEnd,
                                ),
                          style: AppTypography.body6.copyWith(
                            color: AppColors.greyMedio,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
