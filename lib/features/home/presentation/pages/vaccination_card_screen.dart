import 'package:animal_record/core/constants/app_icons.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/core/widgets/layout/app_header.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_group_detail_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/vaccination_send_menu.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_field_catalog.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/animal_medical_documents_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/vaccination_group_mapper.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/medical_document_app_profile_mapper.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_document_original_preview.dart';
import 'package:animal_record/features/shared_files/domain/usecases/export_shared_file_analysis_pdf_usecase.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';

class VaccinationCardScreen extends StatefulWidget {
  final AnimalModel animal;
  final VaccinationGroupViewData? selectedGroup;

  const VaccinationCardScreen({
    super.key,
    required this.animal,
    this.selectedGroup,
  });

  @override
  State<VaccinationCardScreen> createState() => _VaccinationCardScreenState();
}

class _VaccinationCardScreenState extends State<VaccinationCardScreen> {
  bool _exporting = false;
  MedicalFieldCatalog? _catalog;
  Object? _catalogError;

  bool get _isCertificate => widget.selectedGroup != null;
  String get _title =>
      _isCertificate ? 'Certificado de vacunación' : 'Carné de vacunación';

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    setState(() => _catalogError = null);
    try {
      final catalog = await di.sl<GetMedicalFieldCatalogUseCase>()(
        category: MedicalDocumentCategory.vaccinationCard,
      );
      if (mounted) setState(() => _catalog = catalog);
    } catch (error) {
      if (mounted) setState(() => _catalogError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_catalog == null) {
      return Scaffold(
        body: Center(
          child: _catalogError == null
              ? const CircularProgressIndicator()
              : TextButton(
                  onPressed: _loadCatalog,
                  child: const Text('Reintentar'),
                ),
        ),
      );
    }
    final user = _currentUser(context);
    return Scaffold(
      backgroundColor: AppColors.bgOxford,
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              key: Key('vaccination-card-gradient-background'),
              decoration: BoxDecoration(gradient: AppColors.backgroundDegrade),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SvgPicture.asset(
              AppIcons.vaccinationCertificateBackground,
              key: Key(
                _isCertificate
                    ? 'vaccination-certificate-background'
                    : 'vaccination-card-background',
              ),
              width: double.infinity,
              height: 296,
              fit: BoxFit.fill,
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                CertificateHeader(
                  title: _title,
                  keyPrefix: 'vaccination-card',
                  trailing: VaccinationSendMenu(
                    menuKey: Key(
                      _isCertificate
                          ? 'vaccination-certificate-menu'
                          : 'vaccination-card-menu',
                    ),
                    onSend: _exporting ? () {} : () => _export(user),
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      const SizedBox(
                        key: Key('vaccination-card-fixed-content-gap'),
                        height: AppSpacing.xl,
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                key: const Key(
                                  'vaccination-card-content-background',
                                ),
                                clipBehavior: Clip.antiAlias,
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    CertificateAnimalPhoto(
                                      animal: widget.animal,
                                    ),
                                    const SizedBox(height: 20),
                                    CertificateProfileInformation(
                                      animal: widget.animal,
                                      user: user,
                                    ),
                                    const SizedBox(height: 20),
                                    _VaccinationCardDocuments(
                                      animalId: widget.animal.id,
                                      selectedGroup: widget.selectedGroup,
                                      catalog: _catalog!,
                                    ),
                                  ],
                                ),
                              ),
                              const CertificateFooter(
                                logoKey: Key('vaccination-card-footer-logo'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  UserEntity? _currentUser(BuildContext context) {
    try {
      final state = context.read<AuthBloc>().state;
      return state is AuthSuccess ? state.user : null;
    } catch (_) {
      return null;
    }
  }

  List<VaccinationGroupViewData> _groups() {
    if (widget.selectedGroup case final selected?) return [selected];
    final state = context.read<AnimalMedicalDocumentsCubit>().state;
    return state is AnimalMedicalDocumentsLoaded
        ? sortVaccinationGroupsByLatest(
            groupVaccinations(state.documents, _catalog!),
          )
        : const [];
  }

  Future<void> _export(UserEntity? user) async {
    final groups = _groups();
    if (groups.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final documents = <String, MedicalDocumentEntity>{
        for (final group in groups)
          for (final application in group.applications)
            application.document.id: application.document,
      };
      final downloadUri = di.sl<GetMedicalDocumentDownloadUriUseCase>();
      final originalEntries = await Future.wait(
        documents.values.map((document) async {
          final uri = await downloadUri(document.id);
          return MapEntry(document.id, uri.toString());
        }),
      );
      final analysis = vaccinationGroupsToPdfAnalysis(
        groups,
        catalog: _catalog!,
        documentType: _title,
        patient: sharedFilePatientFromAnimal(widget.animal),
        tutor: sharedFileTutorFromApp(user, widget.animal),
        originalUrls: Map.fromEntries(originalEntries),
      );
      final shared = await di.sl<ExportSharedFileAnalysisPdfUseCase>()(
        analysis,
      );
      if (shared && mounted) {
        ErrorDisplay.showSuccess(context, 'El archivo se compartió con éxito.');
      }
    } catch (error) {
      if (mounted) ErrorDisplay.showError(context, error.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class CertificateHeader extends StatelessWidget {
  const CertificateHeader({
    super.key,
    required this.title,
    required this.keyPrefix,
    this.trailing,
  });

  final String title;
  final String keyPrefix;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
    child: AppHeader(
      onBack: () => Navigator.pop(context),
      customCenter: _CertificateHeaderTitle(title: title, keyPrefix: keyPrefix),
      customTrailing: trailing,
    ),
  );
}

class _CertificateHeaderTitle extends StatelessWidget {
  final String title;
  final String keyPrefix;

  const _CertificateHeaderTitle({required this.title, required this.keyPrefix});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          key: Key('$keyPrefix-logo-top-spacing'),
          height: AppSpacing.xxl,
        ),
        Image.asset(
          'assets/Logo/Imagotipo_blanco.png',
          key: Key('$keyPrefix-logo'),
          width: 34,
          height: 28,
          fit: BoxFit.contain,
        ),
        SizedBox(key: Key('$keyPrefix-title-spacing'), height: AppSpacing.m),
        Text(
          title,
          key: Key('$keyPrefix-title'),
          textAlign: TextAlign.center,
          style: AppTypography.heading1.copyWith(color: AppColors.white),
        ),
      ],
    );
  }
}

class CertificateAnimalPhoto extends StatelessWidget {
  final AnimalModel animal;

  const CertificateAnimalPhoto({super.key, required this.animal});

  @override
  Widget build(BuildContext context) {
    final imageUrl = animal.imageUrl?.trim() ?? '';
    return ClipRRect(
      key: const Key('vaccination-card-animal-photo-card'),
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 180,
        child: imageUrl.isEmpty
            ? _fallback()
            : CachedNetworkImage(
                key: const Key('vaccination-card-animal-photo'),
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
                placeholder: (_, _) => _fallback(),
                errorWidget: (_, _, _) => _fallback(),
              ),
      ),
    );
  }

  Widget _fallback() {
    return Container(
      key: const Key('vaccination-card-animal-photo-fallback'),
      color: AppColors.bgHielo,
      alignment: Alignment.center,
      child: SvgPicture.asset(
        _familyIcon(animal.family),
        width: 72,
        height: 72,
        colorFilter: const ColorFilter.mode(
          AppColors.primaryFrances,
          BlendMode.srcIn,
        ),
      ),
    );
  }
}

const _emailLabel = 'Correo electrónico';

class CertificateProfileInformation extends StatelessWidget {
  final AnimalModel animal;
  final UserEntity? user;

  final String? weightText;

  const CertificateProfileInformation({
    super.key,
    required this.animal,
    required this.user,
    this.weightText,
  });

  @override
  Widget build(BuildContext context) {
    final ownerName = _firstNotEmpty([user?.name, animal.ownerName]);
    final ownerDetails = <(String, String)>[
      (
        'Identificación',
        _maskedIdentification(
          user?.identificationType,
          user?.identificationNumber,
        ),
      ),
      ('Número celular', _colombianPhone(user?.cellPhone)),
      (_emailLabel, user?.email.trim() ?? ''),
    ].where((detail) => detail.$2.isNotEmpty).toList(growable: false);
    final animalDetails = <(String, String)>[
      ('Animal Record ID', animal.code.trim()),
      ('Familia', animal.family.trim()),
      ('Raza', animal.breed?.trim() ?? ''),
      ('Sexo', animal.sexDisplay.trim()),
      ('Edad', animal.ageDisplay.trim()),
      ('Peso', weightText ?? _weight(animal.weight)),
    ].where((detail) => detail.$2.isNotEmpty).toList(growable: false);

    return CertificateInformationCard(
      key: const Key('vaccination-card-app-information'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CertificateInformationSection(
            label: 'Paciente',
            name: animal.name,
            details: animalDetails,
          ),
          if (ownerName.isNotEmpty || ownerDetails.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.l),
            const Divider(height: 1, color: AppColors.greyDelineante),
            const SizedBox(height: AppSpacing.l),
            CertificateInformationSection(
              label: 'Propietario',
              name: ownerName,
              details: ownerDetails,
            ),
          ],
        ],
      ),
    );
  }
}

class CertificateInformationSection extends StatelessWidget {
  final String label;
  final String name;
  final List<(String, String)> details;

  const CertificateInformationSection({
    super.key,
    required this.label,
    required this.name,
    required this.details,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            style: AppTypography.body4.copyWith(
              color: AppColors.greyTextos,
              fontWeight: FontWeight.w700,
            ),
            children: [
              TextSpan(text: '$label '),
              if (name.isNotEmpty)
                TextSpan(
                  text: name,
                  style: AppTypography.body4.copyWith(
                    color: AppColors.primaryAzulClaro,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        if (details.isNotEmpty) const SizedBox(height: AppSpacing.m),
        for (var index = 0; index < details.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpacing.xs),
          CertificateDetailRow(
            label: details[index].$1,
            value: Text(
              details[index].$2,
              maxLines: details[index].$1 == _emailLabel ? 1 : 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}

class CertificateInformationCard extends StatelessWidget {
  const CertificateInformationCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.m),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: AppBorders.medium(),
      boxShadow: const [
        BoxShadow(
          color: Color(0x16000000),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: child,
  );
}

class CertificateDetailRow extends StatelessWidget {
  const CertificateDetailRow({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 112,
        child: Text(
          label,
          style: AppTypography.body4.copyWith(color: AppColors.greyBordes),
        ),
      ),
      const SizedBox(width: AppSpacing.xs),
      Expanded(
        child: DefaultTextStyle.merge(
          style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
          child: value,
        ),
      ),
    ],
  );
}

class _VaccinationCardDocuments extends StatelessWidget {
  final String animalId;
  final VaccinationGroupViewData? selectedGroup;
  final MedicalFieldCatalog catalog;

  const _VaccinationCardDocuments({
    required this.animalId,
    this.selectedGroup,
    required this.catalog,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<
      AnimalMedicalDocumentsCubit,
      AnimalMedicalDocumentsState
    >(
      builder: (context, state) {
        if (state is AnimalMedicalDocumentsLoading) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.white),
          );
        }
        if (state is AnimalMedicalDocumentsError) {
          return Center(
            child: TextButton(
              onPressed: () => context.read<AnimalMedicalDocumentsCubit>().load(
                animalId,
                category: MedicalDocumentCategory.vaccinationCard,
              ),
              child: const Text('Reintentar'),
            ),
          );
        }
        if (state is! AnimalMedicalDocumentsLoaded) {
          return const SizedBox.shrink();
        }
        final groups = selectedGroup == null
            ? sortVaccinationGroupsByLatest(
                groupVaccinations(state.documents, catalog),
              )
            : [selectedGroup!];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < groups.length; index++) ...[
              VaccinationRecordList(
                detail: vaccinationDetailViewData(groups[index], catalog),
                onViewOriginal: (document) => _showOriginal(context, document),
                onViewOriginalWithText: (document, searchText) =>
                    _showOriginal(context, document, searchText: searchText),
                recordSpacing: 20,
                groupDoses: true,
              ),
              if (index < groups.length - 1) const SizedBox(height: 20),
            ],
          ],
        );
      },
    );
  }

  Future<void> _showOriginal(
    BuildContext context,
    MedicalDocumentEntity document, {
    String? searchText,
  }) async {
    final preview = MedicalDocumentOriginalPreview(
      getDownloadUriUseCase: di.sl<GetMedicalDocumentDownloadUriUseCase>(),
      saveOriginalUseCase: di.sl<SaveMedicalDocumentOriginalUseCase>(),
    );
    try {
      await preview.show(
        context,
        document: document,
        acceptedDocumentId: document.id,
        fileName: document.originalFileName,
        mimeType: document.mimeType,
        searchText: searchText,
      );
    } catch (error) {
      if (context.mounted) ErrorDisplay.showError(context, error.toString());
    }
  }
}

class CertificateFooter extends StatelessWidget {
  const CertificateFooter({super.key, this.logoKey});

  final Key? logoKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        key: logoKey,
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/Logo/Imagotipo_blanco.png',
            width: AppSpacing.xl,
            height: 22,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'ANIMAL RECORD',
            style: AppTypography.body6.copyWith(
              color: AppColors.white,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

String _familyIcon(String family) {
  final normalized = family.toLowerCase();
  if (normalized.contains('felino') || normalized.contains('gato')) {
    return 'assets/illustrations/cat_icon.svg';
  }
  if (normalized.contains('bovino') || normalized.contains('vaca')) {
    return 'assets/illustrations/bovino_icon.svg';
  }
  if (normalized.contains('equino') || normalized.contains('caballo')) {
    return 'assets/illustrations/equino_icon.svg';
  }
  return 'assets/illustrations/dog_icon.svg';
}

String _weight(double? value) {
  if (value == null) return '';
  final formatted = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
  return '$formatted kg';
}

String _firstNotEmpty(List<String?> values) {
  for (final value in values) {
    final normalized = value?.trim() ?? '';
    if (normalized.isNotEmpty) return normalized;
  }
  return '';
}

String _joinValues(List<String?> values) => values
    .map((value) => value?.trim() ?? '')
    .where((value) => value.isNotEmpty)
    .join(' ');

String _maskedIdentification(String? rawType, String? rawNumber) {
  final type = _normalizedIdentificationType(rawType);
  final number = (rawNumber ?? '').replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  if (number.isEmpty) return type;

  final hiddenLength = number.length > 4 ? number.length - 4 : 0;
  final maskedNumber =
      '${List.filled(hiddenLength, '*').join()}${number.substring(hiddenLength)}';
  return _joinValues([type, maskedNumber]);
}

String _normalizedIdentificationType(String? value) {
  final raw = value?.trim() ?? '';
  final normalized = raw.replaceAll(RegExp(r'[.\s]'), '').toUpperCase();
  return switch (normalized) {
    'CC' => 'C.C.',
    'CE' => 'C.E.',
    'TI' => 'T.I.',
    _ => raw.toUpperCase(),
  };
}

String _colombianPhone(String? value) {
  var digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('0057') && digits.length > 10) {
    digits = digits.substring(4);
  } else if (digits.startsWith('57') && digits.length > 10) {
    digits = digits.substring(2);
  }
  return digits.isEmpty ? '' : '(+57) $digits';
}
