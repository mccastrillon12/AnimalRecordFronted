import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/core/widgets/inputs/reminder_days_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:flutter/material.dart';

class VaccinationReminderFields extends StatelessWidget {
  const VaccinationReminderFields({
    super.key,
    this.vaccineName,
    this.date,
    this.dateValueStyle,
    this.onDateChanged,
    required this.enabled,
    required this.daysBefore,
    this.onEnabledChanged,
    this.onDaysChanged,
    this.showDate = false,
    this.showDateWhenDisabled = false,
    this.optionalDays = false,
  });

  final String? vaccineName;
  final DateTime? date;
  final TextStyle? dateValueStyle;
  final ValueChanged<DateTime>? onDateChanged;
  final bool enabled;
  final List<int> daysBefore;
  final ValueChanged<bool>? onEnabledChanged;
  final ValueChanged<List<int>>? onDaysChanged;
  final bool showDate;
  final bool showDateWhenDisabled;
  final bool optionalDays;

  @override
  Widget build(BuildContext context) {
    final lastYear = DateTime.now().year + 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1, color: AppColors.greyDelineante),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
          child: LabeledToggle(
            label: vaccineName == null
                ? 'Recordar próxima dosis'
                : 'Recordar próxima dosis de $vaccineName',
            value: enabled,
            onChanged: onEnabledChanged,
            trailing: true,
          ),
        ),
        if (showDate && (enabled || showDateWhenDisabled)) ...[
          CustomDateField(
            label: 'Fecha',
            labelStyle: AppTypography.body6.copyWith(
              color: ReminderDaysField.labelColor,
            ),
            value: date,
            valueStyle: dateValueStyle,
            lastDate: DateTime(
              date != null && date!.year > lastYear ? date!.year : lastYear,
              12,
              31,
            ),
            onChanged: onDateChanged,
            enabled: onDateChanged != null,
          ),
          const SizedBox(height: AppSpacing.l),
        ],
        if (enabled)
          ReminderDaysField(
            optional: optionalDays,
            showInfoIcon: !optionalDays,
            selectedDays: daysBefore,
            onChanged: onDaysChanged,
          ),
      ],
    );
  }
}
