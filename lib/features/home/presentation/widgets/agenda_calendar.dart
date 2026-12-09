import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:flutter/material.dart';

const _daysPerWeek = DateTime.daysPerWeek;
const _dayRowHeight = 50.0;
const _pageDuration = Duration(milliseconds: 220);
const _weekdays = ['DOM', 'LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB'];
const _headerPadding = EdgeInsets.symmetric(horizontal: AppSpacing.xxs);

DateTime _startOfWeek(DateTime date) =>
    DateUtils.addDaysToDate(date, -(date.weekday % _daysPerWeek));

int _monthPage(DateTime month) => month.year * 12 + month.month - 1;

int _weeksInMonth(DateTime month) =>
    (month.weekday % _daysPerWeek +
        DateUtils.getDaysInMonth(month.year, month.month) +
        _daysPerWeek -
        1) ~/
    _daysPerWeek;

String _monthAndYear(DateTime date) =>
    '${StringFormatters.spanishMonthName(date.month)} ${date.year}';

class AgendaCalendar extends StatefulWidget {
  const AgendaCalendar({
    super.key,
    required this.today,
    required this.selectedDay,
    required this.hasEvents,
    required this.onSelectDay,
    required this.onSwipeWeek,
    required this.onBrowseMonth,
  });

  final DateTime today;
  final DateTime selectedDay;
  final bool Function(DateTime) hasEvents;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<DateTime> onSwipeWeek;
  final ValueChanged<DateTime?> onBrowseMonth;

  @override
  State<AgendaCalendar> createState() => _AgendaCalendarState();
}

class _AgendaCalendarState extends State<AgendaCalendar> {
  static const _initialPage = 100000;
  late final DateTime _firstWeek = _startOfWeek(widget.selectedDay);
  late PageController _weekController = PageController(
    initialPage: _initialPage,
    keepPage: false,
  );
  PageController? _monthController;
  DateTime? _visibleMonth;
  int? _yearBeingBrowsed;
  double _swipeDistance = 0;

  int _pageFor(DateTime day) =>
      _initialPage +
      DateTime.utc(day.year, day.month, day.day)
              .difference(
                DateTime.utc(_firstWeek.year, _firstWeek.month, _firstWeek.day),
              )
              .inDays ~/
          _daysPerWeek;

  DateTime _weekFor(int page) =>
      DateUtils.addDaysToDate(_firstWeek, (page - _initialPage) * _daysPerWeek);

  void _resetWeekPage(DateTime day) {
    _weekController.dispose();
    _weekController = PageController(
      initialPage: _pageFor(_startOfWeek(day)),
      keepPage: false,
    );
  }

  @override
  void dispose() {
    _weekController.dispose();
    _monthController?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AgendaCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDay != widget.selectedDay) {
      if (_visibleMonth != null) return;
      final page = _pageFor(_startOfWeek(widget.selectedDay));
      if (!_weekController.hasClients) {
        _resetWeekPage(widget.selectedDay);
      } else if (_weekController.page?.round() != page) {
        _weekController.jumpToPage(page);
      }
    }
  }

  void _expand() {
    final day = widget.selectedDay;
    _openMonth(DateTime(day.year, day.month));
  }

  void _openMonth(DateTime month, {bool notify = true}) {
    _monthController?.dispose();
    _monthController = PageController(
      initialPage: _monthPage(month),
      keepPage: false,
    );
    _showMonth(month, notify: notify);
  }

  void _moveMonth(int step) {
    final controller = _monthController;
    final month = _visibleMonth;
    if (controller == null || !controller.hasClients || month == null) return;
    controller.animateToPage(
      _monthPage(month) + step,
      duration: _pageDuration,
      curve: Curves.easeOut,
    );
  }

  void _showMonth(DateTime month, {bool notify = true}) {
    setState(() {
      _visibleMonth = month;
      _yearBeingBrowsed = null;
    });
    if (notify) widget.onBrowseMonth(month);
  }

  void _collapse() {
    _resetWeekPage(widget.selectedDay);
    _reset();
    widget.onBrowseMonth(null);
  }

  void _reset() {
    setState(() {
      _visibleMonth = null;
      _yearBeingBrowsed = null;
    });
  }

  void _selectDay(DateTime day) {
    final month = _visibleMonth;
    if (month != null && (month.year != day.year || month.month != day.month)) {
      _openMonth(DateTime(day.year, day.month), notify: false);
    }
    widget.onSelectDay(day);
  }

  void _swipePeriod(DragEndDetails _) {
    if (_swipeDistance.abs() < AppSpacing.xl) return;
    final step = _swipeDistance < 0 ? 1 : -1;
    if (_visibleMonth != null) {
      _moveMonth(step);
      return;
    }
    _weekController.animateToPage(
      _pageFor(_startOfWeek(widget.selectedDay)) + step,
      duration: _pageDuration,
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final month = _visibleMonth;
    final isExpanded = month != null;
    final browsingYear = _yearBeingBrowsed;
    final referenceDay = month ?? widget.selectedDay;

    return Material(
      color: AppColors.white,
      elevation: 2,
      shadowColor: AppColors.greyBordes.withValues(alpha: 0.35),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: browsingYear != null
              ? null
              : (_) => _swipeDistance = 0,
          onHorizontalDragUpdate: browsingYear != null
              ? null
              : (details) => _swipeDistance += details.delta.dx,
          onHorizontalDragEnd: browsingYear != null ? null : _swipePeriod,
          child: Column(
            children: [
              Padding(
                padding: _headerPadding,
                child: Row(
                  children: [
                    const SizedBox(width: 48),
                    Expanded(
                      child: isExpanded
                          ? const SizedBox.shrink()
                          : TextButton(
                              onPressed: _expand,
                              child: Text(
                                _monthAndYear(referenceDay),
                                textAlign: TextAlign.center,
                                style: AppTypography.body3.copyWith(
                                  color: AppColors.primaryIndigo,
                                ),
                              ),
                            ),
                    ),
                    IconButton(
                      tooltip: isExpanded
                          ? 'Contraer calendario'
                          : 'Expandir calendario',
                      icon: Icon(
                        isExpanded
                            ? Icons.close_fullscreen
                            : Icons.open_in_full,
                        size: 20,
                      ),
                      color: AppColors.greyMedio,
                      onPressed: isExpanded ? _collapse : _expand,
                    ),
                  ],
                ),
              ),
              if (month == null)
                const Divider(height: 1, color: AppColors.border)
              else
                _CalendarHeader(
                  title: browsingYear?.toString() ?? _monthAndYear(month),
                  onChangePeriod: (step) {
                    if (browsingYear == null) {
                      _moveMonth(step);
                    } else {
                      setState(() => _yearBeingBrowsed = browsingYear + step);
                    }
                  },
                  unit: browsingYear == null ? 'Mes' : 'Año',
                  onTitlePressed: () {
                    if (browsingYear == null) {
                      setState(() => _yearBeingBrowsed = month.year);
                    } else {
                      _openMonth(month);
                    }
                  },
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s,
                  AppSpacing.m,
                  AppSpacing.s,
                  AppSpacing.s,
                ),
                child: !isExpanded
                    ? Column(
                        children: [
                          const _WeekdayLabels(),
                          const SizedBox(height: AppSpacing.xs),
                          SizedBox(
                            height: _dayRowHeight,
                            child: PageView.builder(
                              key: ObjectKey(_weekController),
                              controller: _weekController,
                              onPageChanged: (page) {
                                final selected = widget.selectedDay;
                                final day = DateUtils.addDaysToDate(
                                  _weekFor(page),
                                  selected.weekday % _daysPerWeek,
                                );
                                if (!DateUtils.isSameDay(day, selected))
                                  widget.onSwipeWeek(day);
                              },
                              itemBuilder: (context, page) {
                                final week = _weekFor(page);
                                final day = DateUtils.addDaysToDate(
                                  week,
                                  widget.selectedDay.weekday % _daysPerWeek,
                                );
                                return _CalendarDays(
                                  start: week,
                                  weekCount: 1,
                                  visibleMonth: day.month,
                                  today: widget.today,
                                  selectedDay: widget.selectedDay,
                                  hasEvents: widget.hasEvents,
                                  onSelectDay: _selectDay,
                                );
                              },
                            ),
                          ),
                        ],
                      )
                    : browsingYear == null
                    ? _buildMonthPager(month)
                    : _MonthPicker(
                        selectedMonth: browsingYear == month?.year
                            ? month?.month
                            : null,
                        onSelectMonth: (month) =>
                            _openMonth(DateTime(browsingYear, month)),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthPager(DateTime month) => Column(
    children: [
      const _WeekdayLabels(),
      const SizedBox(height: AppSpacing.xs),
      SizedBox(
        height: _weeksInMonth(month) * _dayRowHeight,
        child: PageView.builder(
          key: ObjectKey(_monthController),
          controller: _monthController,
          onPageChanged: (page) =>
              _showMonth(DateTime(page ~/ 12, page % 12 + 1)),
          itemBuilder: (context, page) {
            final visible = DateTime(page ~/ 12, page % 12 + 1);
            return OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: 6 * _dayRowHeight,
              child: _CalendarDays(
                start: _startOfWeek(visible),
                weekCount: _weeksInMonth(visible),
                visibleMonth: visible.month,
                today: widget.today,
                selectedDay: widget.selectedDay,
                hasEvents: widget.hasEvents,
                onSelectDay: _selectDay,
              ),
            );
          },
        ),
      ),
    ],
  );
}

class _CalendarHeader extends StatelessWidget {
  const _CalendarHeader({
    required this.title,
    required this.unit,
    required this.onChangePeriod,
    required this.onTitlePressed,
  });

  final String title;
  final String unit;
  final ValueChanged<int> onChangePeriod;
  final VoidCallback onTitlePressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: _headerPadding,
          child: Row(
            children: [
              IconButton(
                tooltip: '$unit anterior',
                color: AppColors.primaryFrances,
                icon: const Icon(Icons.chevron_left, size: 20),
                onPressed: () => onChangePeriod(-1),
              ),
              Expanded(
                child: TextButton(
                  onPressed: onTitlePressed,
                  child: Text(
                    title,
                    style: AppTypography.body1.copyWith(
                      color: AppColors.primaryIndigo,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: '$unit siguiente',
                color: AppColors.primaryFrances,
                icon: const Icon(Icons.chevron_right, size: 20),
                onPressed: () => onChangePeriod(1),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
      ],
    );
  }
}

class _WeekdayLabels extends StatelessWidget {
  const _WeekdayLabels();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final weekday in _weekdays)
        Expanded(
          child: Text(
            weekday,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: AppTypography.body6.copyWith(
              fontSize: 10,
              color: AppColors.greyMedio,
            ),
          ),
        ),
    ],
  );
}

class _CalendarDays extends StatelessWidget {
  const _CalendarDays({
    required this.start,
    required this.weekCount,
    required this.visibleMonth,
    required this.today,
    required this.selectedDay,
    required this.hasEvents,
    required this.onSelectDay,
  });

  final DateTime start;
  final int weekCount;
  final int visibleMonth;
  final DateTime today;
  final DateTime selectedDay;
  final bool Function(DateTime) hasEvents;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var week = 0; week < weekCount; week++)
          Row(
            children: [
              for (var weekday = 0; weekday < _daysPerWeek; weekday++)
                Expanded(
                  child: _buildDay(
                    DateUtils.addDaysToDate(
                      start,
                      week * _daysPerWeek + weekday,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildDay(DateTime day) {
    final isToday = DateUtils.isSameDay(day, today);
    final isSelected = DateUtils.isSameDay(day, selectedDay);
    final isFilled = isSelected && !isToday;
    final hasEvent = hasEvents(day);
    final Color color;
    if (isFilled) {
      color = AppColors.white;
    } else if (isToday) {
      color = AppColors.primaryFrances;
    } else if (day.month != visibleMonth) {
      color = AppColors.greyBordes;
    } else {
      color = AppColors.greyNegro;
    }

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label:
          '${StringFormatters.formatSpanishDate(day)}'
          '${isToday ? ', hoy' : ''}${hasEvent ? ', con eventos' : ''}',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.l),
        onTap: () => onSelectDay(day),
        child: SizedBox(
          height: _dayRowHeight,
          child: Center(
            child: Container(
              width: AppSpacing.xxl,
              height: AppSpacing.xxl,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isFilled ? AppColors.primaryFrances : null,
                border: isToday
                    ? Border.all(color: AppColors.primaryFrances)
                    : null,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: ExcludeSemantics(
                      child: Text(
                        '${day.day}',
                        style: AppTypography.body2.copyWith(color: color),
                        maxLines: 1,
                      ),
                    ),
                  ),
                  if (hasEvent)
                    Positioned(
                      bottom: 6,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isToday || isFilled
                                ? color
                                : AppColors.greyBordes,
                          ),
                          child: const SizedBox.square(dimension: 4),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthPicker extends StatelessWidget {
  const _MonthPicker({
    required this.selectedMonth,
    required this.onSelectMonth,
  });

  final int? selectedMonth;
  final ValueChanged<int> onSelectMonth;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var row = 0; row < 4; row++)
          Row(
            children: [
              for (var column = 1; column <= 3; column++)
                Expanded(child: _buildMonth(row * 3 + column)),
            ],
          ),
      ],
    );
  }

  Widget _buildMonth(int month) {
    final isSelected = month == selectedMonth;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxs,
        vertical: AppSpacing.xs,
      ),
      child: Semantics(
        selected: isSelected,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            backgroundColor: isSelected ? AppColors.bgHielo : null,
            foregroundColor: isSelected
                ? AppColors.primaryFrances
                : AppColors.greyNegro,
            side: isSelected
                ? const BorderSide(color: AppColors.primaryFrances)
                : null,
            shape: RoundedRectangleBorder(borderRadius: AppBorders.small()),
            textStyle: AppTypography.body4,
          ),
          onPressed: () => onSelectMonth(month),
          child: Text(
            StringFormatters.spanishMonthName(month),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
