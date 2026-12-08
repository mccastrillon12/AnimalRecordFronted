import 'package:animal_record/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

class AppLoadingIndicator extends StatelessWidget {
  const AppLoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 36,
    child: CircularProgressIndicator(
      color: AppColors.primaryFrances,
      semanticsLabel: 'Cargando',
    ),
  );
}
