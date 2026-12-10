import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AnimalActionButton extends StatelessWidget {
  final String? iconPath;
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;

  const AnimalActionButton({
    super.key,
    this.iconPath,
    this.icon,
    required this.label,
    required this.onTap,
  }) : assert((iconPath == null) != (icon == null));

  @override
  Widget build(BuildContext context) {
    final disabledOverlay = Colors.black.withValues(alpha: 0.6);
    final enabled = onTap != null;
    final background = enabled
        ? AppColors.primaryIndigo
        : Color.alphaBlend(disabledOverlay, AppColors.primaryIndigo);
    final foreground = enabled
        ? AppColors.white
        : Color.alphaBlend(disabledOverlay, AppColors.white);

    return Semantics(
      button: true,
      enabled: enabled,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppBorders.medium(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: AppSpacing.iconSizeMedium,
                height: AppSpacing.iconSizeMedium,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: AppBorders.medium(),
                ),
                child: switch (iconPath) {
                  final path? => SvgPicture.asset(
                    path,
                    width: AppSpacing.iconSizeSmall,
                    height: AppSpacing.iconSizeSmall,
                    colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
                  ),
                  null => Icon(
                    icon,
                    size: AppSpacing.iconSizeSmall,
                    color: foreground,
                  ),
                },
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                label,
                style: AppTypography.body6.copyWith(
                  color: enabled
                      ? AppColors.white.withValues(alpha: 0.85)
                      : foreground,
                  height: 1.2,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
