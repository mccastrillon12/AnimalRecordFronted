import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class SelectedFileTile extends StatelessWidget {
  const SelectedFileTile({
    super.key,
    required this.name,
    required this.thumbnail,
    this.sizeText,
    this.dateText,
    this.onDelete,
    this.deleteTooltip = 'Eliminar archivo',
    this.horizontalPadding = AppSpacing.m,
    this.deleteAlignment = Alignment.center,
  });

  final String name;
  final Widget thumbnail;
  final String? sizeText;
  final String? dateText;
  final VoidCallback? onDelete;
  final String deleteTooltip;
  final double horizontalPadding;
  final AlignmentGeometry deleteAlignment;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 73,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.greyDelineante, width: 1),
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(width: 60, height: 40, child: thumbnail),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body3.copyWith(
                    color: AppColors.greyNegro,
                  ),
                ),
                if (sizeText != null || dateText != null)
                  Row(
                    children: [
                      if (sizeText case final size?)
                        Text(
                          size,
                          style: AppTypography.body6.copyWith(
                            color: AppColors.greyBordes,
                          ),
                        ),
                      if (sizeText != null && dateText != null)
                        const SizedBox(width: AppSpacing.xs),
                      if (dateText case final date?)
                        Flexible(
                          child: Text(
                            date,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body6.copyWith(
                              color: AppColors.greyTextos,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          SizedBox(
            width: 40,
            child: IconButton(
              tooltip: deleteTooltip,
              onPressed: onDelete,
              padding: EdgeInsets.zero,
              alignment: deleteAlignment,
              icon: SvgPicture.asset(
                'assets/icons/icon_trash.svg',
                width: 22,
                height: 22,
                colorFilter: const ColorFilter.mode(
                  AppColors.errorRojo,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
