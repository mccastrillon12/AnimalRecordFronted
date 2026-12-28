import 'package:animal_record/core/widgets/dropdowns/app_multi_search_dropdown.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

class ReminderDaysField extends StatelessWidget {
  const ReminderDaysField({
    super.key,
    required this.selectedDays,
    required this.onChanged,
    this.label = 'Notificar recordatorio',
    this.labelTooltip,
    this.showInfoIcon = false,
    this.optional = false,
    this.errorText,
  });

  static const options = [7, 1, 0];
  static const labelColor = Color(0xFF2F2F2F);
  static String formatDay(int days) => switch (days) {
    7 => 'Una semana antes',
    1 => 'Un día antes',
    0 => 'El mismo día',
    _ => '$days días antes',
  };

  final List<int> selectedDays;
  final ValueChanged<List<int>>? onChanged;
  final String label;
  final String? labelTooltip;
  final bool showInfoIcon;
  final bool optional;
  final String? errorText;

  @override
  Widget build(BuildContext context) => AppMultiSearchDropdown<int>(
    label: optional ? '$label (opcional)' : label,
    labelTooltip: labelTooltip,
    labelIcon: showInfoIcon
        ? const Icon(Icons.info, size: 14, color: AppColors.greyMedio)
        : null,
    labelStyle: optional
        ? AppTypography.body6
        : AppTypography.body6.copyWith(color: labelColor),
    hint: 'Seleccionar',
    items: options,
    selectedItems: selectedDays,
    itemAsString: formatDay,
    errorText: errorText,
    isInline: true,
    searchable: false,
    closeOnSelection: true,
    enabled: onChanged != null,
    onChanged: onChanged ?? (_) {},
  );
}
