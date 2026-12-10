import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_page_layout.dart';
import 'package:flutter/material.dart';

class GenealogyRegisteredDetail extends StatelessWidget {
  const GenealogyRegisteredDetail({
    super.key,
    required this.animal,
    required this.photo,
    this.approximateAge,
    this.loading = false,
    this.hasError = false,
  });

  static const photoSize = 120.0;

  final GenealogyRelative animal;
  final Widget photo;
  final String? approximateAge;
  final bool loading;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final birth = animal.birthDate;
    final death = animal.deathDate;
    final tutor =
        animal.tutorName ?? (animal.isManual ? 'No disponible' : null);
    final alive = death == null && animal.isAlive == true;
    final sex = switch (animal.sex?.trim().toUpperCase()) {
      'MALE' || 'MACHO' => 'Macho',
      'FEMALE' || 'HEMBRA' => 'Hembra',
      _ => 'No disponible',
    };
    final Widget? status = alive
        ? Row(
            children: [
              const Icon(
                Icons.monitor_heart,
                size: AppSpacing.m,
                color: AppColors.primaryAzulClaro,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Está vivo',
                style: AppTypography.body6.copyWith(
                  color: AppColors.primaryAzulClaro,
                ),
              ),
            ],
          )
        : null;

    return GenealogyPageLayout(
      title: animal.name,
      useBackButton: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ClipRRect(
                borderRadius: AppBorders.medium(),
                child: SizedBox.square(dimension: photoSize, child: photo),
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            if (loading) const Center(child: CircularProgressIndicator()),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: Text(
                  'No se pudieron cargar todos los detalles.',
                  style: AppTypography.body5,
                ),
              ),
            if (tutor != null) _field('Nombre del Tutor', tutor),
            if (birth != null)
              _field(
                'Fecha de nacimiento',
                _date(
                  birth,
                  age: alive
                      ? StringFormatters.ageInYears(birth, DateTime.now())
                      : null,
                ),
                footer: status,
              )
            else if (approximateAge case final estimate?)
              _field('Edad aproximada', estimate, footer: status)
            else if (status != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.l),
                child: status,
              ),
            if (death != null)
              _field(
                'Fecha de fallecimiento',
                _date(
                  death,
                  age: birth == null
                      ? null
                      : StringFormatters.ageInYears(birth, death),
                ),
              ),
            _field('Sexo', sex),
            if (animal.isManual)
              _field('ID AnimalRecord', 'Animal no registrado en Animal Record')
            else if (animal.code?.trim() case final code? when code.isNotEmpty)
              _field('ID AnimalRecord', code),
          ],
        ),
      ),
    );
  }

  Widget _field(String label, String value, {Widget? footer}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.l),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.body6.copyWith(color: AppColors.greyBordes),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value,
          style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
        ),
        if (footer != null) ...[const SizedBox(height: AppSpacing.xs), footer],
      ],
    ),
  );

  String _date(DateTime date, {int? age}) {
    final formatted = StringFormatters.formatSpanishDate(date);
    return age == null || age < 0
        ? formatted
        : '$formatted ($age ${age == 1 ? 'año' : 'años'})';
  }
}
