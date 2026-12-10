import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:flutter/material.dart';

class HomeFloatingAction extends StatelessWidget {
  const HomeFloatingAction({
    super.key,
    required this.buildAction,
    this.icon = Icons.more_vert_rounded,
    this.color = AppColors.secondaryCoral,
  });

  final Widget Function(Widget button) buildAction;
  final IconData icon;
  final Color color;

  static const scrollClearance = AppSpacing.iconSizeMedium + 2 * AppSpacing.l;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: AppSpacing.l,
      bottom: AppSpacing.l,
      child: buildAction(
        Container(
          width: AppSpacing.iconSizeMedium,
          height: AppSpacing.iconSizeMedium,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.4),
                offset: const Offset(0, 4),
                blurRadius: 8,
              ),
            ],
          ),
          child: Icon(
            icon,
            color: AppColors.white,
            size: AppSpacing.iconSizeSmall,
          ),
        ),
      ),
    );
  }
}
