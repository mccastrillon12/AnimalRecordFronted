import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

class LabeledToggle extends StatelessWidget {
  const LabeledToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.trailing = false,
    this.activeColor = AppColors.primaryFrances,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool trailing;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final control = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 44,
      height: AppSpacing.iconSizeSmall,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: value ? activeColor : AppColors.greyDelineante,
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 200),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 20,
          height: 20,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
        ),
      ),
    );
    final text = Expanded(
      child: Text(
        label,
        style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
      ),
    );
    const gap = SizedBox(width: AppSpacing.xs);
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null
            ? null
            : () {
                FocusManager.instance.primaryFocus?.unfocus();
                onChanged!(!value);
              },
        child: Row(
          children: trailing ? [text, gap, control] : [control, gap, text],
        ),
      ),
    );
  }
}
