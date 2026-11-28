import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AnimalRecordSearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final Key? fieldKey;
  final Color fillColor;
  final Color borderColor;
  final bool enabled;
  final int? maxLength;
  final VoidCallback? onClear;

  const AnimalRecordSearchField({
    super.key,
    required this.controller,
    this.focusNode,
    this.fieldKey,
    this.fillColor = AppColors.white,
    this.borderColor = AppColors.greyBordes,
    this.enabled = true,
    this.maxLength,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: AppBorders.small(),
      borderSide: BorderSide(color: borderColor, width: 1),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: AppBorders.small(),
      borderSide: const BorderSide(color: AppColors.primaryFrances, width: 1),
    );

    return SizedBox(
      height: AppSpacing.iconSizeMedium,
      child: TextField(
        key: fieldKey,
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        inputFormatters: maxLength == null
            ? null
            : [LengthLimitingTextInputFormatter(maxLength)],
        style: AppTypography.body4,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          filled: true,
          fillColor: fillColor,
          isDense: true,
          hintText: 'Buscar',
          hintStyle: AppTypography.body4.copyWith(color: AppColors.greyBordes),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: AppSpacing.m, right: 10),
            child: SvgPicture.asset(
              'assets/icons/vuesax-linear-search-2.svg',
              width: 24,
              height: 24,
              colorFilter: const ColorFilter.mode(
                AppColors.greyMedio,
                BlendMode.srcIn,
              ),
            ),
          ),
          prefixIconConstraints: const BoxConstraints(),
          suffixIcon: onClear == null
              ? null
              : IconButton(
                  tooltip: 'Limpiar búsqueda',
                  onPressed: onClear,
                  icon: const Icon(Icons.close, size: 20),
                  color: AppColors.greyMedio,
                ),
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: focusedBorder,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
        ),
      ),
    );
  }
}
