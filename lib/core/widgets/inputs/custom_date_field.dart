import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/utils/string_formatters.dart';

class CustomDateField extends StatefulWidget {
  final String label;
  final String hint;
  final DateTime? value;
  final ValueChanged<DateTime>? onChanged;
  final bool enabled;
  final bool showAge;
  final TextStyle? valueStyle;
  final DateTime? lastDate;

  const CustomDateField({
    super.key,
    required this.label,
    this.hint = 'month dd, yyyy',
    this.value,
    this.onChanged,
    this.enabled = true,
    this.showAge = false,
    this.valueStyle,
    this.lastDate,
  });

  @override
  State<CustomDateField> createState() => _CustomDateFieldState();
}

class _CustomDateFieldState extends State<CustomDateField>
    with WidgetsBindingObserver {
  bool _waitingForKeyboard = false;
  bool _dialogOpen = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (!_waitingForKeyboard || View.of(context).viewInsets.bottom > 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_waitingForKeyboard ||
          View.of(context).viewInsets.bottom > 0) {
        return;
      }
      _waitingForKeyboard = false;
      WidgetsBinding.instance.removeObserver(this);
      if (ModalRoute.of(context)?.isCurrent != false) _pickDate(context);
    });
  }

  void _openCalendar() {
    if (!widget.enabled || _waitingForKeyboard || _dialogOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (View.of(context).viewInsets.bottom == 0) {
      _pickDate(context);
    } else {
      _waitingForKeyboard = true;
      WidgetsBinding.instance.addObserver(this);
    }
  }

  String _formatDate(DateTime date) {
    final formattedDate = StringFormatters.formatSpanishDate(
      date,
      padDay: true,
    );

    if (!widget.showAge) return formattedDate;

    final now = DateTime.now();
    int ageYears = now.year - date.year;
    int ageMonths = now.month - date.month;

    if (now.day < date.day) {
      ageMonths--;
    }

    if (ageMonths < 0) {
      ageYears--;
      ageMonths += 12;
    }

    String ageDisplay = '';
    if (ageYears > 0) {
      ageDisplay = '$ageYears ${ageYears == 1 ? 'año' : 'años'}';
    } else if (ageMonths > 0) {
      ageDisplay = '$ageMonths ${ageMonths == 1 ? 'mes' : 'meses'}';
    } else {
      final days = now.difference(date).inDays;
      if (days > 0) {
        ageDisplay = '$days ${days == 1 ? 'día' : 'días'}';
      } else {
        ageDisplay = 'Recién nacido';
      }
    }

    return '$formattedDate ($ageDisplay)';
  }

  Future<void> _pickDate(BuildContext context) async {
    if (!widget.enabled || _dialogOpen) return;
    _dialogOpen = true;

    final now = DateTime.now();
    final lastDate = widget.lastDate ?? now;
    final firstDate = DateTime(1990);
    final value = widget.value ?? now;
    DateTime tempDate = value.isBefore(firstDate)
        ? firstDate
        : (value.isAfter(lastDate) ? lastDate : value);

    final picked = await showDialog<DateTime>(
      context: context,
      builder: (context) {
        return Localizations.override(
          context: context,
          locale: const Locale('es', 'ES'),
          delegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          child: Theme(
            data: Theme.of(context).copyWith(
              textTheme: GoogleFonts.notoSansTextTheme(
                Theme.of(context).textTheme,
              ),
              colorScheme: const ColorScheme.light(
                primary: AppColors.primaryFrances,
                onPrimary: Colors.white,
                surface: Colors.white,
                onSurface: AppColors.greyTextos,
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryFrances,
                  textStyle: AppTypography.body3,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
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
                    child: StatefulBuilder(
                      builder: (context, setState) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Compact header
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Seleccionar fecha',
                                    style: AppTypography.body6.copyWith(
                                      color: AppColors.greyMedio,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatDate(tempDate),
                                    style: AppTypography.heading1.copyWith(
                                      fontSize: 24,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Divider(height: 1),

                            // Calendar body
                            CalendarDatePicker(
                              initialDate: tempDate,
                              firstDate: firstDate,
                              lastDate: lastDate,
                              onDateChanged: (DateTime date) {
                                setState(() {
                                  tempDate = date;
                                });
                              },
                            ),

                            // Actions tightly packed
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancelar'),
                                  ),
                                  const SizedBox(width: 16),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, tempDate),
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    _dialogOpen = false;
    if (mounted && picked != null) {
      widget.onChanged?.call(DateUtils.dateOnly(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final enabled = widget.enabled;
    final value = widget.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty)
          SizedBox(
            height: 18,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(label, style: AppTypography.body6),
            ),
          ),

        if (label.isNotEmpty)
          const SizedBox(height: AppSpacing.inputTopPadding),

        GestureDetector(
          onTap: _openCalendar,
          child: Container(
            height: AppSpacing.inputHeight,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: enabled ? AppColors.white : const Color(0xFFF5F6FA),
              borderRadius: AppBorders.small(),
              border: Border.all(
                color: enabled
                    ? AppColors.greyBordes
                    : AppColors.greyDelineante,
                width: 1.0,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value != null ? _formatDate(value) : widget.hint,
                    style: value == null
                        ? AppTypography.body4.copyWith(
                            color: AppColors.greyBordes,
                          )
                        : widget.valueStyle ??
                              AppTypography.inputValue(enabled: true),
                  ),
                ),
                SvgPicture.asset(
                  'assets/icons/calendar.svg',
                  width: 20,
                  height: 20,
                  colorFilter: ColorFilter.mode(
                    enabled
                        ? AppColors.greyMedio
                        : Color.lerp(AppColors.greyMedio, Colors.white, 0.6)!,
                    BlendMode.srcIn,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
