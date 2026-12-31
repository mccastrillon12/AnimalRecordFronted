import 'package:animal_record/core/constants/app_icons.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_card_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AnimalShareInfoScreen extends StatelessWidget {
  final AnimalModel animal;
  final UserEntity? owner;
  final bool showPhone;
  final bool showEmail;

  const AnimalShareInfoScreen({
    super.key,
    required this.animal,
    required this.owner,
    required this.showPhone,
    required this.showEmail,
  });

  @override
  Widget build(BuildContext context) {
    final tutor = animal.ownerId.isNotEmpty && animal.ownerId == owner?.id
        ? owner
        : null;
    final name = animal.ownerName?.trim() ?? '';
    final ownerName = name.isNotEmpty ? name : tutor?.name.trim() ?? '';
    final weight = animal.weight;
    final sex = switch (animal.sex?.toUpperCase()) {
      'MALE' => 'Macho',
      'FEMALE' => 'Hembra',
      _ => animal.sex,
    };
    final reproduction = switch (animal.reproductiveStatus.toUpperCase()) {
      'INTACT' || 'NO_ESTERILIZADO' => 'No esterilizado',
      'NEUTERED' || 'SPAYED' || 'ESTERILIZADO' => 'Esterilizado',
      'UNKNOWN' || 'DESCONOCIDO' => 'Desconocido',
      _ => animal.reproductiveStatus,
    };
    final animalDetails = <(String, String?)>[
      ('Animal Record ID', animal.code),
      ('Familia', animal.family),
      ('Raza', animal.breed),
      ('Sexo', sex),
      ('Estado reproductivo', reproduction),
      // Conservar la unidad del frontend: antes de 30 días, mostrar N día(s).
      ('Edad', animal.ageDisplay),
      (
        'Peso',
        weight == null
            ? null
            : '${weight.toString().replaceFirst(RegExp(r'\.0$'), '')} kg',
      ),
      ('Temperamento', animal.temperament.join(', ')),
      ('Alergia a', animal.allergies),
      ('Diagnosticado con', animal.diagnosis.join(', ')),
      ('Propósito', animal.purpose),
      ('Tipo de alimentación', animal.feedingType),
    ];
    final ownerDetails = <(String, String?)>[
      if (showPhone) ('Número celular', tutor?.cellPhone),
      if (showEmail) ('Correo electrónico', tutor?.email),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bgOxford,
        body: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: AppColors.backgroundDegrade,
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + AppSpacing.s,
              left: 0,
              right: 0,
              child: Center(
                child: SvgPicture.asset(
                  AppIcons.vaccinationCertificateBackground,
                  width: MediaQuery.sizeOf(context).shortestSide,
                  height: 296,
                  fit: BoxFit.fill,
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const CertificateHeader(
                    title: 'Información del animal',
                    keyPrefix: 'animal-share-info',
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
                          children: [
                            Container(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.m,
                                AppSpacing.m,
                                AppSpacing.m,
                                AppSpacing.xl,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.bgHielo,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  CertificateAnimalPhoto(animal: animal),
                                  const SizedBox(height: 20),
                                  CertificateInformationCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        CertificateInformationSection(
                                          label: 'Paciente',
                                          name: _initialCapital(animal.name),
                                          details: _visibleDetails(
                                            animalDetails,
                                          ),
                                        ),
                                        const SizedBox(height: AppSpacing.l),
                                        const Divider(
                                          height: 1,
                                          color: AppColors.greyDelineante,
                                        ),
                                        const SizedBox(height: AppSpacing.l),
                                        CertificateInformationSection(
                                          label: 'Propietario',
                                          name: _initialCapital(ownerName),
                                          details: _visibleDetails(
                                            ownerDetails,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const CertificateFooter(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<(String, String)> _visibleDetails(List<(String, String?)> details) => [
    for (final (label, value) in details)
      if (value != null && value.trim().isNotEmpty)
        (
          _initialCapital(label),
          label == 'Correo electrónico' ? value.trim() : _initialCapital(value),
        ),
  ];

  String _initialCapital(String value) {
    final text = value.trim();
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }
}
