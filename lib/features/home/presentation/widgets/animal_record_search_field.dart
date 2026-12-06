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
  final String? prefixText;
  final String? hintText;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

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
    this.prefixText,
    this.hintText = 'Buscar',
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final hasPrefix = prefixText != null;
    final border = OutlineInputBorder(
      borderRadius: AppBorders.small(),
      borderSide: BorderSide(color: borderColor, width: 1),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: AppBorders.small(),
      borderSide: const BorderSide(color: AppColors.primaryFrances, width: 1),
    );
    final searchIcon = SvgPicture.asset(
      'assets/icons/vuesax-linear-search-2.svg',
      width: 24,
      height: 24,
      colorFilter: const ColorFilter.mode(AppColors.greyMedio, BlendMode.srcIn),
    );

    return SizedBox(
      height: AppSpacing.iconSizeMedium,
      child: TextField(
        key: fieldKey,
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        inputFormatters: maxLength == null
            ? inputFormatters
            : [
                ...?inputFormatters,
                LengthLimitingTextInputFormatter(maxLength),
              ],
        textCapitalization: textCapitalization,
        textInputAction: textInputAction,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: AppTypography.body4,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          filled: true,
          fillColor: fillColor,
          isDense: true,
          hintText: hintText,
          hintStyle: AppTypography.body4.copyWith(color: AppColors.greyBordes),
          prefixIcon: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.m,
              right: hasPrefix ? 0 : 10,
            ),
            child: !hasPrefix
                ? searchIcon
                : SizedBox(
                    height: AppSpacing.iconSizeMedium,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        searchIcon,
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          prefixText!,
                          style: AppTypography.body4.copyWith(
                            color: AppColors.greyMedio,
                          ),
                        ),
                      ],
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
          suffixIconConstraints: hasPrefix
              ? const BoxConstraints.tightFor(
                  width: AppSpacing.iconSizeMedium,
                  height: AppSpacing.iconSizeMedium,
                )
              : null,
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: focusedBorder,
          contentPadding: hasPrefix
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(vertical: 11),
        ),
      ),
    );
  }
}
