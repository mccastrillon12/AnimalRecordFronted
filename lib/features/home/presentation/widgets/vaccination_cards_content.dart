import 'dart:async';

import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_indicator.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_vaccinations_screen.dart';
import 'package:animal_record/features/home/presentation/utils/animal_filter_matcher.dart';
import 'package:animal_record/features/home/presentation/utils/animal_family_label.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_card.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_filter_modal.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_list_control_button.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_record_search_field.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_field_catalog.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/animal_medical_documents_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/vaccination_group_mapper.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_field_catalog_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';

class VaccinationCardsContent extends StatefulWidget {
  final bool compactSearch;
  final AnimalMedicalDocumentsCubit Function()? createDocumentsCubit;

  const VaccinationCardsContent({
    super.key,
    this.createDocumentsCubit,
    this.compactSearch = false,
  });

  @override
  State<VaccinationCardsContent> createState() =>
      _VaccinationCardsContentState();
}

class _VaccinationCardsContentState extends State<VaccinationCardsContent> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _collapsedFamilies = {};
  String _searchQuery = '';
  String _filterSex = 'Ambos';
  List<String> _filterFamilies = [];
  List<String> _filterAges = [];

  bool get _hasActiveFilters =>
      _filterSex != 'Ambos' ||
      _filterFamilies.isNotEmpty ||
      _filterAges.isNotEmpty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AnimalCubit, AnimalState>(
      builder: (context, state) {
        final animals = _animalsFromState(
          state,
        ).where(_matchesSearch).where(_matchesFilters).toList(growable: false);
        final grouped = _groupAnimals(animals);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.compactSearch)
              const SizedBox.shrink()
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                child: Text(
                  'Carné vacunas',
                  key: const Key('vaccination-cards-title'),
                  style: AppTypography.heading2,
                ),
              ),
            SizedBox(height: widget.compactSearch ? 0 : AppSpacing.l),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
              child: Row(
                children: [
                  Expanded(
                    child: AnimalRecordSearchField(
                      controller: _searchController,
                      fieldKey: const Key('vaccination-cards-search-field'),
                      maxLength: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.l),
                  AnimalListControlButton(
                    buttonKey: const Key('vaccination-cards-filter-button'),
                    onTap: _openFilters,
                    child: SvgPicture.asset(
                      'assets/icons/vuesax-bold-setting-4.svg',
                      width: AppSpacing.iconSizeSmall,
                      height: AppSpacing.iconSizeSmall,
                      colorFilter: ColorFilter.mode(
                        _hasActiveFilters
                            ? AppColors.primaryFrances
                            : AppColors.greyMedio,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: widget.compactSearch ? 0 : AppSpacing.m),
            Expanded(
              child: state is AnimalsLoading
                  ? const Center(child: AppLoadingIndicator())
                  : grouped.isEmpty
                  ? Center(
                      child: Text(
                        'No se encontraron animales',
                        style: AppTypography.body4.copyWith(
                          color: AppColors.greyTextos,
                        ),
                      ),
                    )
                  : MedicalFieldCatalogBuilder(
                      category: MedicalDocumentCategory.vaccinationCard,
                      builder: (_, catalog) => _VaccinationDocumentsLoader(
                        animals: animals,
                        createDocumentsCubit:
                            widget.createDocumentsCubit ??
                            () => di.sl<AnimalMedicalDocumentsCubit>(),
                        builder: (documents) => ListView(
                          key: const Key('vaccination-cards-groups'),
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.l,
                            0,
                            AppSpacing.l,
                            AppSpacing.xl,
                          ),
                          children: [
                            for (final entry in grouped.entries)
                              _familySection(
                                entry.key,
                                entry.value,
                                catalog,
                                documents,
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _familySection(
    String family,
    List<AnimalModel> animals,
    MedicalFieldCatalog catalog,
    Map<String, AnimalMedicalDocumentsCubit> documents,
  ) {
    final collapsed = _collapsedFamilies.contains(family);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: Key('vaccination-family-$family'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            collapsed
                ? _collapsedFamilies.remove(family)
                : _collapsedFamilies.add(family);
          }),
          child: Container(
            height: AppSpacing.xxxl,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.greyDelineante, width: 2),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(family, style: AppTypography.heading2),
                RotatedBox(
                  quarterTurns: collapsed ? 0 : 1,
                  child: SvgPicture.asset(
                    'assets/icons/arrow-right.svg',
                    width: AppSpacing.iconSizeSmall,
                    height: AppSpacing.iconSizeSmall,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!collapsed)
          for (final animal in animals)
            BlocProvider.value(
              key: ValueKey('vaccination-summary-${animal.id}'),
              value: documents[animal.id]!,
              child: _AnimalVaccinationSummaryContent(
                animal: animal,
                catalog: catalog,
              ),
            ),
        const SizedBox(height: AppSpacing.l),
      ],
    );
  }

  Future<void> _openFilters() async {
    final result = await showAnimalFilterModal(
      context,
      initialSex: _filterSex,
      initialFamilies: _filterFamilies,
      initialAges: _filterAges,
    );
    if (!mounted || result == null) return;
    setState(() {
      _filterSex = result['sex'] as String? ?? 'Ambos';
      _filterFamilies = result['families'] as List<String>? ?? [];
      _filterAges = result['ages'] as List<String>? ?? [];
    });
  }

  bool _matchesSearch(AnimalModel animal) {
    final query = _searchQuery.trim().toLowerCase();
    return query.isEmpty ||
        animal.name.toLowerCase().contains(query) ||
        animal.code.toLowerCase().contains(query) ||
        (animal.breed?.toLowerCase().contains(query) ?? false);
  }

  bool _matchesFilters(AnimalModel animal) {
    return matchesAnimalFilters(
      animal,
      sex: _filterSex,
      families: _filterFamilies,
      ages: _filterAges,
    );
  }

  Map<String, List<AnimalModel>> _groupAnimals(List<AnimalModel> animals) {
    final grouped = <String, List<AnimalModel>>{};
    final inactive = <AnimalModel>[];
    for (final animal in animals) {
      if (!animal.isActive || animal.isHistorical) {
        inactive.add(animal);
        continue;
      }
      final family = pluralizeAnimalFamily(animal.family);
      grouped.putIfAbsent(family, () => []).add(animal);
    }
    if (inactive.isNotEmpty) grouped['Transferidos e inactivos'] = inactive;
    return grouped;
  }

  List<AnimalModel> _animalsFromState(AnimalState state) {
    final List<AnimalEntity> entities = switch (state) {
      AnimalsLoaded(:final animals) => animals,
      AnimalCreated(:final allAnimals) => allAnimals,
      AnimalCreating(:final existingAnimals) => existingAnimals,
      AnimalUpdated(:final allAnimals) => allAnimals,
      AnimalUpdating(:final existingAnimals) => existingAnimals,
      AnimalPictureUploaded(:final allAnimals) => allAnimals,
      AnimalPictureUploading(:final existingAnimals) => existingAnimals,
      AnimalError(:final existingAnimals) => existingAnimals,
      _ => const [],
    };
    return entities.map(AnimalModel.fromEntity).toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() => _searchQuery = _searchController.text);
    });
  }
}

class _VaccinationDocumentsLoader extends StatefulWidget {
  final List<AnimalModel> animals;
  final AnimalMedicalDocumentsCubit Function() createDocumentsCubit;
  final Widget Function(Map<String, AnimalMedicalDocumentsCubit>) builder;

  const _VaccinationDocumentsLoader({
    required this.animals,
    required this.createDocumentsCubit,
    required this.builder,
  });

  @override
  State<_VaccinationDocumentsLoader> createState() =>
      _VaccinationDocumentsLoaderState();
}

class _VaccinationDocumentsLoaderState
    extends State<_VaccinationDocumentsLoader> {
  final _documents = <String, AnimalMedicalDocumentsCubit>{};
  final _loads = <String, Future<void>>{};
  late Future<void> _ready;

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  @override
  void didUpdateWidget(covariant _VaccinationDocumentsLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = {
      for (final animal in oldWidget.animals) animal.id: animal,
    };
    for (final animal in widget.animals) {
      final old = previous.remove(animal.id);
      if (old != null &&
          (old.isHistorical != animal.isHistorical ||
              old.ownershipHistory != animal.ownershipHistory)) {
        _removeDocuments(animal.id);
      }
    }
    for (final id in previous.keys) {
      _removeDocuments(id);
    }
    _loadDocuments();
  }

  void _removeDocuments(String id) {
    _loads.remove(id);
    unawaited(_documents.remove(id)?.close());
  }

  void _loadDocuments() {
    for (final animal in widget.animals) {
      _loads.putIfAbsent(animal.id, () {
        final cubit = _documents[animal.id] = widget.createDocumentsCubit();
        return cubit.load(
          animal.id,
          history: animal.isHistorical ? animal.ownershipHistory : null,
          historical: animal.isHistorical,
          category: MedicalDocumentCategory.vaccinationCard,
        );
      });
    }
    _ready = Future.wait(_loads.values);
  }

  @override
  void dispose() {
    for (final cubit in _documents.values) {
      unawaited(cubit.close());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (_, _) =>
          _documents.values.any(
            (cubit) => cubit.state is AnimalMedicalDocumentsLoading,
          )
          ? const Center(child: AppLoadingIndicator())
          : widget.builder(_documents),
    );
  }
}

class _AnimalVaccinationSummaryContent extends StatelessWidget {
  final AnimalModel animal;
  final MedicalFieldCatalog catalog;

  const _AnimalVaccinationSummaryContent({
    required this.animal,
    required this.catalog,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<
      AnimalMedicalDocumentsCubit,
      AnimalMedicalDocumentsState
    >(
      builder: (context, state) {
        final summary = _summary(state, catalog);
        return InkWell(
          key: Key('vaccination-animal-${animal.id}'),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => BlocProvider.value(
                value: context.read<AnimalMedicalDocumentsCubit>(),
                child: AnimalVaccinationsScreen(animal: animal),
              ),
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 81),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s,
              vertical: AppSpacing.m,
            ),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.greyDelineante),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AnimalAvatar(animal: animal, size: 40, borderRadius: 6),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              animal.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.body3.copyWith(
                                color: AppColors.greyTextos,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            animal.code,
                            style: AppTypography.body5.copyWith(
                              color: AppColors.greyBordes,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      _SummaryValue(
                        label: 'Próx. dosis',
                        value: summary.vaccine,
                      ),
                      _SummaryValue(label: 'Fecha', value: summary.date),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  ({String vaccine, String date}) _summary(
    AnimalMedicalDocumentsState state,
    MedicalFieldCatalog catalog,
  ) {
    if (state is AnimalMedicalDocumentsLoading) {
      return (vaccine: 'Cargando...', date: '-');
    }
    if (state is! AnimalMedicalDocumentsLoaded) {
      return (vaccine: 'No tiene dosis pendiente', date: '-');
    }
    final groups = sortVaccinationGroupsByLatest(
      groupVaccinations(state.documents, catalog),
    );
    for (final group in groups) {
      if (group.latest.nextDoseDate.isNotEmpty) {
        return (vaccine: group.title, date: group.latest.nextDoseDate);
      }
    }
    return (vaccine: 'No tiene dosis pendiente', date: '-');
  }
}

class _SummaryValue extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 114,
          child: Text(
            label,
            style: AppTypography.body5.copyWith(color: AppColors.greyBordes),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body6.copyWith(color: AppColors.greyBordes),
          ),
        ),
      ],
    );
  }
}
