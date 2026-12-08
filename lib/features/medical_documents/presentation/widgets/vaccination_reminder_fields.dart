import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/dropdowns/app_multi_search_dropdown.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:flutter/material.dart';

class VaccinationReminderFields extends StatelessWidget {
  const VaccinationReminderFields({
    super.key,
    this.vaccineName,
    this.date,
    this.onDateChanged,
    required this.enabled,
    required this.daysBefore,
    this.onEnabledChanged,
    this.onDaysChanged,
    this.showDate = false,
  });

  final String? vaccineName;
  final DateTime? date;
  final ValueChanged<DateTime>? onDateChanged;
  final bool enabled;
  final List<int> daysBefore;
  final ValueChanged<bool>? onEnabledChanged;
  final ValueChanged<List<int>>? onDaysChanged;
  final bool showDate;

  static String _label(int days) => switch (days) {
    7 => '1 semana antes',
    1 => '1 día antes',
    0 => 'Mismo día',
    _ => '$days días antes',
  };

  @override
  Widget build(BuildContext context) {
    final lastYear = DateTime.now().year + 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.xl),
        const Divider(height: 1, color: AppColors.greyDelineante),
        const SizedBox(height: AppSpacing.m),
        MergeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  vaccineName == null
                      ? 'Recordar próxima dosis'
                      : 'Recordar próxima dosis de $vaccineName',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Switch(
                value: enabled,
                onChanged: onEnabledChanged,
                activeThumbColor: AppColors.white,
                activeTrackColor: AppColors.primaryFrances,
              ),
            ],
          ),
        ),
        if (enabled && showDate) ...[
          const SizedBox(height: AppSpacing.l),
          CustomDateField(
            label: 'Fecha',
            hint: 'Seleccionar fecha',
            value: date,
            lastDate: DateTime(
              date != null && date!.year > lastYear ? date!.year : lastYear,
              12,
              31,
            ),
            onChanged: onDateChanged,
            enabled: onDateChanged != null,
          ),
        ],
        if (enabled) ...[
          const SizedBox(height: AppSpacing.l),
          AppMultiSearchDropdown<int>(
            label: 'Notificar recordatorio',
            labelTooltip: 'Elige cuándo recibir el aviso de la próxima dosis.',
            hint: 'Seleccionar',
            items: const [7, 1, 0],
            selectedItems: daysBefore,
            itemAsString: _label,
            isInline: true,
            searchable: false,
            closeOnSelection: true,
            onChanged: onDaysChanged ?? (_) {},
            enabled: onDaysChanged != null,
          ),
        ],
      ],
    );
  }
}
