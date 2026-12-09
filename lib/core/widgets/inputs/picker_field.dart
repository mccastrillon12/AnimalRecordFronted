import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.text,
    required this.icon,
    required this.onTap,
    this.enabled = true,
    this.textStyle,
    this.labelStyle,
    this.ellipsize = false,
  });

  final String label;
  final String text;
  final Widget icon;
  final VoidCallback onTap;
  final bool enabled;
  final TextStyle? textStyle;
  final TextStyle? labelStyle;
  final bool ellipsize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          SizedBox(
            height: AppSpacing.labelHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(label, style: labelStyle ?? AppTypography.body6),
            ),
          ),
          const SizedBox(height: AppSpacing.inputTopPadding),
        ],
        Semantics(
          button: true,
          enabled: enabled,
          child: GestureDetector(
            onTap: enabled ? onTap : null,
            child: Container(
              height: AppSpacing.inputHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
              decoration: BoxDecoration(
                color: enabled ? AppColors.white : AppColors.bgBlancoAntiFlash,
                borderRadius: AppBorders.small(),
                border: Border.all(
                  color: enabled
                      ? AppColors.greyBordes
                      : AppColors.greyDelineante,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      maxLines: ellipsize ? 1 : null,
                      overflow: ellipsize ? TextOverflow.ellipsis : null,
                      style:
                          textStyle ?? AppTypography.inputValue(enabled: true),
                    ),
                  ),
                  icon,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
