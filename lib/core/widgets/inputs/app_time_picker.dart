import 'dart:math' as math;

import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:flutter/material.dart';

class AppTimePicker extends StatefulWidget {
  const AppTimePicker({super.key, required this.initialTime});

  final TimeOfDay initialTime;

  @override
  State<AppTimePicker> createState() => _AppTimePickerState();
}

class _AppTimePickerState extends State<AppTimePicker> {
  late int _hour = widget.initialTime.hourOfPeriod % 12;
  late int _minute = widget.initialTime.minute;
  late DayPeriod _period = widget.initialTime.period;
  late String _hourInput = _hourLabel;
  late String _minuteInput = _minuteLabel;
  bool _choosingHour = true;
  bool _keyboard = false;

  String get _hourLabel => (_hour == 0 ? 12 : _hour).toString();
  String get _minuteLabel => _minute.toString().padLeft(2, '0');

  ({int hour, int minute})? get _selection {
    if (!_keyboard) return (hour: _hour, minute: _minute);
    final hour = int.tryParse(_hourInput);
    final minute = int.tryParse(_minuteInput);
    if (hour == null ||
        hour < 1 ||
        hour > 12 ||
        minute == null ||
        minute < 0 ||
        minute > 59) {
      return null;
    }
    return (hour: hour % 12, minute: minute);
  }

  void _toggleKeyboard() {
    final selection = _selection;
    if (selection == null) return;
    setState(() {
      _hour = selection.hour;
      _minute = selection.minute;
      _hourInput = _hourLabel;
      _minuteInput = _minuteLabel;
      _keyboard = !_keyboard;
    });
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _setDialValue(int value, {required bool finish}) {
    setState(() {
      if (_choosingHour) {
        _hour = value;
        if (finish) _choosingHour = false;
      } else {
        _minute = value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selection = _selection;
    final actionStyle = ButtonStyle(
      textStyle: WidgetStatePropertyAll(AppTypography.body3),
      fixedSize: const WidgetStatePropertyAll(Size(92, AppSpacing.xxl)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: AppBorders.medium()),
      ),
    );
    return AlertDialog(
      scrollable: true,
      backgroundColor: AppColors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
      shape: RoundedRectangleBorder(borderRadius: AppBorders.large()),
      titlePadding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.xs,
        AppSpacing.xs,
        0,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text('Selecciona una hora', style: AppTypography.body3),
          ),
          IconButton(
            tooltip: 'Cerrar selector de hora',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: AppColors.greyMedio),
          ),
        ],
      ),
      content: SizedBox(
        width: 304,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: _keyboard
                      ? CustomTextField(
                          label: 'Hora',
                          initialValue: _hourInput,
                          maxLength: 2,
                          keyboardType: TextInputType.number,
                          onChanged: (value) =>
                              setState(() => _hourInput = value),
                        )
                      : _timeButton('Hora', _hourLabel, true),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xxs,
                  ),
                  child: Text(':', style: AppTypography.heading1),
                ),
                Expanded(
                  child: _keyboard
                      ? CustomTextField(
                          label: 'Minutos',
                          initialValue: _minuteInput,
                          maxLength: 2,
                          keyboardType: TextInputType.number,
                          onChanged: (value) =>
                              setState(() => _minuteInput = value),
                        )
                      : _timeButton('Minutos', _minuteLabel, false),
                ),
                const SizedBox(width: AppSpacing.xs),
                _DayPeriodSelector(
                  value: _period,
                  onChanged: (period) => setState(() => _period = period),
                ),
              ],
            ),
            if (!_keyboard) ...[
              const SizedBox(height: AppSpacing.l),
              _ClockDial(
                choosingHour: _choosingHour,
                selected: _choosingHour ? _hour : _minute,
                onChanged: _setDialValue,
              ),
            ],
          ],
        ),
      ),
      actions: [
        Row(
          children: [
            IconButton(
              tooltip: _keyboard ? 'Mostrar reloj' : 'Escribir la hora',
              onPressed: selection == null ? null : _toggleKeyboard,
              icon: Icon(
                _keyboard ? Icons.access_time : Icons.keyboard_outlined,
              ),
            ),
            const Spacer(),
            TextButton(
              style: actionStyle.merge(
                TextButton.styleFrom(
                  foregroundColor: AppColors.primaryFrances,
                  overlayColor: AppColors.primaryAzulClaro,
                ),
              ),
              onPressed: selection == null
                  ? null
                  : () => Navigator.of(context).pop(
                      TimeOfDay(
                        hour:
                            selection.hour + (_period == DayPeriod.pm ? 12 : 0),
                        minute: selection.minute,
                      ),
                    ),
              child: const Text('Aceptar'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _timeButton(String label, String value, bool hour) {
    final selected = hour == _choosingHour;
    return Semantics(
      label: label,
      selected: selected,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: selected
              ? AppColors.primaryFrances
              : AppColors.bgHielo,
          foregroundColor: selected ? AppColors.white : AppColors.greyNegro,
          minimumSize: const Size.fromHeight(64),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: AppBorders.medium()),
          textStyle: AppTypography.heading1.copyWith(fontSize: 32),
        ),
        onPressed: () => setState(() => _choosingHour = hour),
        child: Text(value),
      ),
    );
  }
}

class _DayPeriodSelector extends StatelessWidget {
  const _DayPeriodSelector({required this.value, required this.onChanged});

  final DayPeriod value;
  final ValueChanged<DayPeriod> onChanged;

  static const _segmentHeight = AppSpacing.xl;
  static const _inset = 2.0;

  void _selectAt(double position) {
    final period = position < _segmentHeight + _inset
        ? DayPeriod.am
        : DayPeriod.pm;
    if (period != value) onChanged(period);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => _selectAt(details.localPosition.dy),
      onVerticalDragEnd: (details) => _selectAt(details.localPosition.dy),
      child: Container(
        width: AppSpacing.xxxl,
        padding: const EdgeInsets.all(_inset),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: AppBorders.medium(),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              top: value == DayPeriod.am ? 0 : _segmentHeight,
              left: 0,
              right: 0,
              duration: const Duration(milliseconds: 150),
              child: Container(
                height: _segmentHeight,
                decoration: BoxDecoration(
                  color: AppColors.primaryFrances,
                  borderRadius: AppBorders.small(),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final period in DayPeriod.values)
                  Semantics(
                    selected: value == period,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: AppBorders.small(),
                        onTap: () => onChanged(period),
                        child: SizedBox(
                          height: _segmentHeight,
                          width: double.infinity,
                          child: Center(
                            child: Text(
                              period == DayPeriod.am ? 'a.m.' : 'p.m.',
                              style: AppTypography.body6.copyWith(
                                color: value == period
                                    ? AppColors.white
                                    : AppColors.greyMedio,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ClockDial extends StatelessWidget {
  const _ClockDial({
    required this.choosingHour,
    required this.selected,
    required this.onChanged,
  });

  final bool choosingHour;
  final int selected;
  final void Function(int value, {required bool finish}) onChanged;

  @override
  Widget build(BuildContext context) {
    final ticks = choosingHour ? 12 : 60;
    final size = (MediaQuery.sizeOf(context).width - 80).clamp(0.0, 224.0);
    const marker = 36.0;
    final center = Offset(size / 2, size / 2);
    final radius = (size - marker) / 2;
    Offset point(int value) {
      final angle = value * 2 * math.pi / ticks;
      return center + Offset(math.sin(angle), -math.cos(angle)) * radius;
    }

    void select(Offset position, {required bool finish}) {
      final offset = position - center;
      if (offset.distance < marker / 2) return;
      final turns = math.atan2(offset.dx, -offset.dy) / (2 * math.pi);
      onChanged((turns * ticks).round() % ticks, finish: finish);
    }

    final handAngle = selected * 2 * math.pi / ticks;
    return SizedBox.square(
      dimension: size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) => select(details.localPosition, finish: true),
        onPanUpdate: (details) => select(details.localPosition, finish: false),
        onPanEnd: (details) => select(details.localPosition, finish: true),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              top: center.dy - radius,
              child: Transform.rotate(
                angle: handAngle,
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: radius,
                  child: const VerticalDivider(
                    width: 2,
                    thickness: 2,
                    color: AppColors.primaryFrances,
                  ),
                ),
              ),
            ),
            const CircleAvatar(
              radius: 3,
              backgroundColor: AppColors.primaryFrances,
            ),
            for (var step = 0; step < 12; step++)
              _mark(
                value: choosingHour ? step : step * 5,
                position: point(choosingHour ? step : step * 5),
                size: marker,
              ),
            if (!choosingHour && selected % 5 != 0)
              _mark(value: selected, position: point(selected), size: marker),
          ],
        ),
      ),
    );
  }

  Widget _mark({
    required int value,
    required Offset position,
    required double size,
  }) {
    final active = value == selected;
    final label = choosingHour
        ? (value == 0 ? '12' : '$value')
        : '$value'.padLeft(2, '0');
    return Positioned(
      width: size,
      height: size,
      left: position.dx - size / 2,
      top: position.dy - size / 2,
      child: Semantics(
        button: true,
        label: choosingHour ? '$label horas' : '$label minutos',
        selected: active,
        onTap: () => onChanged(value, finish: true),
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: active ? AppColors.primaryFrances : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                label,
                style: AppTypography.body4.copyWith(
                  color: active ? AppColors.white : AppColors.greyNegro,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
