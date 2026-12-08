import 'package:animal_record/features/home/presentation/utils/animal_picture.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AnimalFamilyIconBox extends StatelessWidget {
  final String family;
  final String species;
  final String code;
  final Key? boxKey;
  final double size;
  final double iconSize;
  final Color iconColor;

  const AnimalFamilyIconBox({
    super.key,
    required this.family,
    this.species = '',
    this.code = '',
    this.boxKey,
    this.size = 200,
    this.iconSize = 80,
    this.iconColor = AppColors.greyBordes,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: boxKey,
      width: size,
      height: size,
      decoration: const BoxDecoration(color: AppColors.greyDelineante),
      clipBehavior: Clip.antiAlias,
      child: Center(
        child: SvgPicture.asset(
          animalPictureIcon(family: family, species: species, code: code),
          width: iconSize,
          height: iconSize,
          colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
        ),
      ),
    );
  }
}
