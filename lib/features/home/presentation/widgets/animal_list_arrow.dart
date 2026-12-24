import 'package:animal_record/core/constants/app_icons.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AnimalListArrow extends StatelessWidget {
  const AnimalListArrow({super.key, required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) => RotatedBox(
    quarterTurns: expanded ? 1 : 0,
    child: SvgPicture.asset(
      AppIcons.arrowRight,
      width: AppSpacing.iconSizeSmall,
      height: AppSpacing.iconSizeSmall,
    ),
  );
}
