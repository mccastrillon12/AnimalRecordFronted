import 'dart:math' as math;

import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:flutter/material.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';

class AnimalWeightChart extends StatefulWidget {
  final List<AnimalWeightRecord> records;
  final WeightPreferences preferences;

  const AnimalWeightChart({
    super.key,
    required this.records,
    required this.preferences,
  });

  @override
  State<AnimalWeightChart> createState() => _AnimalWeightChartState();
}

class _AnimalWeightChartState extends State<AnimalWeightChart> {
  static const _recent = 0;
  static const _recentLimit = 6;
  int _days = _recent;
  int _page = 0;
  int? _selected;
  DateTimeRange? _customRange;

  Future<void> _pickRange(DateTime start, DateTime last) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (start.isAfter(today)) start = today;
    if (last.isAfter(today)) last = today;
    final from = await CustomDateField.pickDate(
      context,
      value: start,
      lastDate: today,
    );
    if (!mounted || from == null) return;
    final to = await CustomDateField.pickDate(
      context,
      value: last,
      firstDate: from,
      lastDate: today,
    );
    if (!mounted || to == null) return;
    final selection = DateTimeRange(start: from, end: to);
    setState(() {
      _customRange = selection;
      _selected = null;
    });
  }

  @override
  void didUpdateWidget(AnimalWeightChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.records != oldWidget.records) {
      _page = 0;
      _selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordered = widget.records.indexed.toList()
      ..sort((a, b) {
        final byDate = a.$2.date.compareTo(b.$2.date);
        return byDate == 0 ? b.$1.compareTo(a.$1) : byDate;
      });
    final sorted = ordered.map((entry) => entry.$2).toList();
    if (sorted.isEmpty) return const SizedBox.shrink();
    final first = _civilDate(sorted.first.date);
    final latest = _civilDate(sorted.last.date);
    final range = _customRange;
    final showRecent = range == null && _days == _recent;
    final lastIndex = math.max(1, sorted.length - _page * _recentLimit);
    final firstIndex = math.max(0, lastIndex - _recentLimit);
    final recent = showRecent ? sorted.sublist(firstIndex, lastIndex) : null;
    final end = recent != null
        ? _civilDate(recent.last.date)
        : range == null
        ? latest.subtract(Duration(days: _page * _days))
        : _civilDate(range.end);
    final start = recent != null
        ? _civilDate(recent.first.date)
        : range == null
        ? end.subtract(Duration(days: _days - 1))
        : _civilDate(range.start);
    final records =
        recent ??
        sorted.where((record) {
          final date = _civilDate(record.date);
          return !date.isBefore(start) && !date.isAfter(end);
        }).toList();
    final hasOlder = showRecent ? firstIndex > 0 : first.isBefore(start);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: range == null && hasOlder
                        ? () => _move(1)
                        : null,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    tooltip: 'Periodo anterior',
                    icon: const Icon(Icons.chevron_left, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: InkWell(
                      onTap: () => _pickRange(start, end),
                      child: SizedBox(
                        height: 40,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${_shortDate(start)} - ${_shortDate(end)}',
                            maxLines: 1,
                            style: AppTypography.body5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: range == null && _page > 0
                        ? () => _move(-1)
                        : null,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    color: AppColors.primaryFrances,
                    tooltip: 'Periodo siguiente',
                    icon: const Icon(Icons.chevron_right, size: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppDropdown<int>(
              label: '',
              hint: 'Personalizado',
              width: range == null && !showRecent ? 109 : 137,
              value: range == null ? _days : null,
              items: const [_recent, 7, 30, 365],
              itemAsString: (days) => switch (days) {
                _recent => 'Recientes',
                7 => 'Semana',
                30 => 'Mes',
                _ => 'Año',
              },
              showClearOption: false,
              pushContent: false,
              scrollIntoViewOnOpen: false,
              preserveOrder: true,
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _days = value;
                  _customRange = null;
                  _page = 0;
                  _selected = null;
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          height: 236,
          width: double.infinity,
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(4)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (event) => setState(() {
                if (records.isEmpty) return;
                final painter = _WeightPainter(
                  records,
                  start,
                  end,
                  null,
                  widget.preferences,
                );
                final points = painter.points(constraints.biggest);
                _selected = List<int>.generate(records.length, (index) => index)
                    .reduce((a, b) {
                      double distance(int index) =>
                          (points[index] - event.localPosition).distanceSquared;
                      return distance(a) <= distance(b) ? a : b;
                    });
              }),
              child: Semantics(
                label:
                    'Gráfica del historial de peso. Toca un punto para ver el detalle.',
                child: CustomPaint(
                  painter: _WeightPainter(
                    records,
                    start,
                    end,
                    _selected,
                    widget.preferences,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _move(int offset) => setState(() {
    _page += offset;
    _selected = null;
  });
}

class _WeightPainter extends CustomPainter {
  final List<AnimalWeightRecord> records;
  final DateTime start;
  final DateTime end;
  final int? selected;
  final WeightPreferences preferences;
  static const blue = Color(0xFF5DBDFF);
  static const _plotTop = 72.0;

  _WeightPainter(
    this.records,
    this.start,
    this.end,
    this.selected,
    this.preferences,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final card = RRect.fromRectAndCorners(
      Offset.zero & size,
      bottomLeft: const Radius.circular(4),
      bottomRight: const Radius.circular(4),
    );
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, size.height, size.width, 12));
    const shadows = [
      BoxShadow(
        color: Color(0x26000000),
        offset: Offset(0, 1),
        blurRadius: 3,
        spreadRadius: 1,
      ),
      BoxShadow(color: Color(0x4D000000), offset: Offset(0, 1), blurRadius: 2),
    ];
    for (final shadow in shadows) {
      canvas.drawRRect(
        card.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
    canvas.restore();
    const top = _plotTop;
    final bottom = size.height - 39;
    const left = 40.0;
    final right = size.width - 28;
    final (lower, upper) = _bounds();
    final grid = Paint()..color = const Color(0xFFE7E9ED);
    _text(canvas, preferences.unitLabel, const Offset(12, 13));
    for (var i = 0; i <= 4; i++) {
      final y = top + (bottom - top) * i / 4;
      canvas.drawLine(Offset(left, y), Offset(right, y), grid);
      _text(
        canvas,
        _number(upper - (upper - lower) * i / 4),
        Offset(14, y - 7),
      );
    }
    for (var i = 0; i <= 6; i++) {
      final x = left + (right - left) * i / 6;
      canvas.drawLine(Offset(x, bottom), Offset(x, bottom + 7), grid);
      if (i % 3 == 0 && (start != end || i == 6)) {
        final date = DateTime(
          start.year,
          start.month,
          start.day + (end.difference(start).inDays * i / 6).round(),
        );
        _text(canvas, _shortDate(date), Offset(x - 16, bottom + 12));
      }
    }
    if (records.isEmpty) return;
    final points = this.points(size);
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final before = points[i - 1];
      final after = points[i];
      final middle = (before.dx + after.dx) / 2;
      line.cubicTo(middle, before.dy, middle, after.dy, after.dx, after.dy);
    }
    final area = Path.from(line)
      ..lineTo(points.last.dx, bottom)
      ..lineTo(points.first.dx, bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFBAE4FC), Color(0x00BAE4FC)],
        ).createShader(Rect.fromLTRB(left, top, right, bottom)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = blue
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(
        points[i],
        i == selected ? 6 : 4.5,
        Paint()..color = blue,
      );
      if (i == selected) {
        canvas.drawCircle(points[i], 4.6, Paint()..color = Colors.white);
      }
    }
    final selectedIndex = selected;
    if (selectedIndex != null && selectedIndex < points.length) {
      _paintTooltip(
        canvas,
        size,
        points[selectedIndex],
        records[selectedIndex],
      );
    }
  }

  void _paintTooltip(
    Canvas canvas,
    Size size,
    Offset point,
    AnimalWeightRecord record,
  ) {
    const horizontalPadding = 11.0;
    const verticalPadding = 8.0;
    const rowGap = 4.0;
    const arrowSize = 16.0;
    const arrowGap = 4.0;
    const pointerHeight = 6.0;

    final delta = record.deltaKg;
    final hasArrow = delta != null && delta != 0;
    final unit = preferences.unitLabel;
    final title = _label(
      '${_number(preferences.displayWeight(record.weightKg))} ${preferences.usePounds ? unit : 'Kg'}',
      AppTypography.body3.copyWith(fontWeight: FontWeight.w700),
    );
    final detail = _label(
      delta == null
          ? 'Inicial'
          : '${_number(preferences.displayWeight(delta.abs()))} $unit',
      AppTypography.body6.copyWith(color: AppColors.greyBordes),
    );
    final detailHeight = math.max(detail.height, hasArrow ? arrowSize : 0.0);
    final arrowSpace = hasArrow ? arrowSize + arrowGap : 0.0;
    final detailWidth = detail.width + arrowSpace;
    final width = math.max(title.width, detailWidth) + horizontalPadding * 2;
    final height = verticalPadding * 2 + title.height + rowGap + detailHeight;
    final boxBottom = point.dy - pointerHeight - 8;
    final box = Rect.fromLTWH(
      (point.dx - width / 2).clamp(0.0, math.max(0.0, size.width - width)),
      boxBottom - height,
      width,
      height,
    );
    final pointerX = point.dx.clamp(box.left + 9, box.right - 9);
    final pointer = Path()
      ..moveTo(pointerX - 6, box.bottom - 1)
      ..lineTo(pointerX, box.bottom + pointerHeight)
      ..lineTo(pointerX + 6, box.bottom - 1)
      ..close();
    final shape = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(box, const Radius.circular(3))),
      pointer,
    );
    canvas.drawPath(
      shape.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0x48000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(shape, Paint()..color = Colors.white);
    title.paint(
      canvas,
      Offset(box.center.dx - title.width / 2, box.top + verticalPadding),
    );
    final detailLeft = box.center.dx - detailWidth / 2;
    final detailTop = box.top + verticalPadding + title.height + rowGap;
    detail.paint(
      canvas,
      Offset(
        detailLeft + arrowSpace,
        detailTop + (detailHeight - detail.height) / 2,
      ),
    );
    if (hasArrow) {
      final color = (delta > 0) == preferences.favorGain
          ? const Color(0xFF00C58A)
          : AppColors.errorRojo;
      final center = Offset(
        detailLeft + arrowSize / 2,
        detailTop + detailHeight / 2,
      );
      final direction = delta > 0 ? -1 : 1;
      final tip = center.translate(0, 6.0 * direction);
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(center.translate(0, -6.0 * direction), tip, stroke);
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx - 4, tip.dy - 4.0 * direction)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx + 4, tip.dy - 4.0 * direction),
        stroke,
      );
    }
    title.dispose();
    detail.dispose();
  }

  (num, num) _bounds() {
    final weights = records.map(
      (item) => preferences.displayWeight(item.weightKg),
    );
    final min = weights.fold(double.infinity, math.min);
    final max = weights.fold(0.0, math.max);
    final step = records.isEmpty ? 1 : math.max(1, ((max - min) / 3).ceil());
    final lower = records.isEmpty
        ? 0
        : math.max(0, (min / step).floor() * step - step);
    final upper = records.isEmpty
        ? 4
        : math.max(lower + 4 * step, (max / step).ceil() * step);
    return (lower, upper);
  }

  List<Offset> points(Size size) {
    const top = _plotTop;
    final bottom = size.height - 39;
    final (lower, upper) = _bounds();
    return records.indexed
        .map(
          (entry) => Offset(
            start == end && records.length > 1
                ? 40 + (size.width - 68) * entry.$1 / (records.length - 1)
                : _chartX(entry.$2.date, start, end, size.width),
            bottom -
                (preferences.displayWeight(entry.$2.weightKg) - lower) /
                    (upper - lower) *
                    (bottom - top),
          ),
        )
        .toList();
  }

  void _text(Canvas canvas, String value, Offset offset) {
    final painter = _label(value, AppTypography.body6.copyWith(fontSize: 10));
    painter.paint(canvas, offset);
    painter.dispose();
  }

  TextPainter _label(String value, TextStyle style) => TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  bool shouldRepaint(_WeightPainter oldDelegate) =>
      records != oldDelegate.records ||
      start != oldDelegate.start ||
      end != oldDelegate.end ||
      selected != oldDelegate.selected ||
      preferences != oldDelegate.preferences;
}

DateTime _civilDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

double _chartX(DateTime date, DateTime start, DateTime end, double width) =>
    start == end
    ? width - 28
    : 40 +
          (width - 68) *
              _civilDate(date).difference(start).inDays /
              math.max(1, end.difference(start).inDays);

String _number(num value) =>
    value.toStringAsFixed(value % 1 == 0 ? 0 : 1).replaceAll('.', ',');

String _shortDate(DateTime date) {
  const months = [
    'Ene',
    'Feb',
    'Mar',
    'Abr',
    'May',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Oct',
    'Nov',
    'Dic',
  ];
  return '${months[date.month - 1]} ${date.day}';
}
