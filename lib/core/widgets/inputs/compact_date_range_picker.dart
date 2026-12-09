import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Compact range picker with the same single-month layout as CustomDateField.
Future<DateTimeRange?> showCompactDateRangePicker(
  BuildContext context, {
  required DateTimeRange initialRange,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showDialog<DateTimeRange>(
    context: context,
    builder: (context) => _CompactDateRangeDialog(
      initialRange: initialRange,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class _CompactDateRangeDialog extends StatefulWidget {
  const _CompactDateRangeDialog({
    required this.initialRange,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTimeRange initialRange;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_CompactDateRangeDialog> createState() =>
      _CompactDateRangeDialogState();
}

class _CompactDateRangeDialogState extends State<_CompactDateRangeDialog> {
  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  static const _weekdays = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

  late DateTime _month = DateTime(
    widget.initialRange.end.year,
    widget.initialRange.end.month,
  );
  late DateTime? _start = widget.initialRange.start;
  late DateTime? _end = widget.initialRange.end;
  bool _choosingStart = true;
  bool _showYearPicker = false;

  void _select(DateTime date) {
    setState(() {
      if (_choosingStart) {
        _start = date;
        _end = null;
        _choosingStart = false;
      } else if (date.isBefore(_start!)) {
        _end = _start;
        _start = date;
        _choosingStart = true;
      } else {
        _end = date;
        _choosingStart = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(_month.year, _month.month);
    final offset = firstOfMonth.weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final previous = DateTime(_month.year, _month.month - 1);
    final next = DateTime(_month.year, _month.month + 1);
    final canPrevious = !previous.isBefore(
      DateTime(widget.firstDate.year, widget.firstDate.month),
    );
    final canNext = !next.isAfter(
      DateTime(widget.lastDate.year, widget.lastDate.month),
    );

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.light(primary: AppColors.primaryFrances),
      ),
      child: Transform.scale(
        scale: 0.85,
        child: Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _choosingStart
                              ? 'Seleccionar fecha inicial'
                              : 'Seleccionar fecha final',
                          style: AppTypography.body6.copyWith(
                            color: AppColors.greyMedio,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _start == null
                              ? 'Seleccionar período'
                              : '${_start!.day} ${_months[_start!.month - 1]} ${_start!.year}'
                                    '${_end == null ? '' : ' - ${_end!.day} ${_months[_end!.month - 1]} ${_end!.year}'}',
                          style: AppTypography.heading1.copyWith(fontSize: 18),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Material(
                            color: _showYearPicker
                                ? const Color(0xFFE5E5E5)
                                : Colors.transparent,
                            child: InkWell(
                              hoverColor: const Color(0xFFE5E5E5),
                              highlightColor: const Color(0xFFE5E5E5),
                              onTap: () => setState(
                                () => _showYearPicker = !_showYearPicker,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_months[_month.month - 1]} de ${_month.year}',
                                      style: AppTypography.body6.copyWith(
                                        color: AppColors.greyMedio,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.arrow_drop_down,
                                      size: 18,
                                      color: AppColors.greyMedio,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: canPrevious
                            ? () => setState(() => _month = previous)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        onPressed: canNext
                            ? () => setState(() => _month = next)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  if (_showYearPicker)
                    SizedBox(
                      height: 288,
                      child: YearPicker(
                        firstDate: widget.firstDate,
                        lastDate: widget.lastDate,
                        selectedDate: _month,
                        currentDate: DateTime.now(),
                        onChanged: (date) => setState(() {
                          _month = DateTime(
                            date.year,
                            date.year == widget.lastDate.year &&
                                    _month.month > widget.lastDate.month
                                ? widget.lastDate.month
                                : _month.month,
                          );
                          _showYearPicker = false;
                        }),
                      ),
                    )
                  else ...[
                    Row(
                      children: [
                        for (final label in _weekdays)
                          Expanded(
                            child: Center(
                              child: Text(
                                label,
                                style: AppTypography.body5.copyWith(
                                  color: AppColors.greyTextos,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (var week = 0; week < 6; week++)
                      SizedBox(
                        height: 40,
                        child: Row(
                          children: [
                            for (var weekday = 0; weekday < 7; weekday++)
                              Expanded(
                                child: _dayCell(
                                  week * 7 + weekday - offset + 1,
                                  days,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                      const SizedBox(width: 16),
                      TextButton(
                        onPressed: _start != null && _end != null
                            ? () => Navigator.pop(
                                context,
                                DateTimeRange(start: _start!, end: _end!),
                              )
                            : null,
                        child: const Text('OK'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayCell(int day, int daysInMonth) {
    if (day < 1 || day > daysInMonth) return const SizedBox.shrink();
    final date = DateTime(_month.year, _month.month, day);
    final enabled =
        !date.isBefore(widget.firstDate) && !date.isAfter(widget.lastDate);
    final endpoint = date == _start || date == _end;
    final inRange =
        _start != null &&
        _end != null &&
        !date.isBefore(_start!) &&
        !date.isAfter(_end!);
    return InkWell(
      onTap: enabled ? () => _select(date) : null,
      child: Container(
        alignment: Alignment.center,
        color: inRange && !endpoint ? const Color(0xFFDCEFFA) : null,
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: endpoint
              ? const BoxDecoration(
                  color: AppColors.primaryFrances,
                  shape: BoxShape.circle,
                )
              : null,
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 14,
              color: !enabled
                  ? AppColors.greyBordes
                  : endpoint
                  ? Colors.white
                  : AppColors.greyTextos,
            ),
          ),
        ),
      ),
    );
  }
}
