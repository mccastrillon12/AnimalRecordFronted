import 'package:flutter/material.dart';
import 'package:animal_record/features/home/presentation/utils/animal_family_label.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_list_arrow.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/navigation/animal_transfer_navigation.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_card.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_creation_modal.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_filter_modal.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_list_control_button.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_refresh_header.dart';
import 'package:animal_record/features/home/presentation/widgets/home_floating_action.dart';
import 'package:animal_record/features/home/presentation/utils/animal_filter_matcher.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/core/widgets/feedback/empty_state_message.dart';
import 'package:animal_record/features/shared_files/presentation/shared_file_upload_feedback.dart';

/// Full "Mis Animales" page with search bar, grid/list toggle, filter, and
/// animals grouped by species (family).
class MyAnimalsContent extends StatefulWidget {
  final bool compactSearch;
  final VoidCallback? onUploadCancelled;
  final GlobalKey<RefreshIndicatorState>? refreshIndicatorKey;

  const MyAnimalsContent({
    super.key,
    this.compactSearch = false,
    this.onUploadCancelled,
    this.refreshIndicatorKey,
  });

  @override
  State<MyAnimalsContent> createState() => _MyAnimalsContentState();
}

class _MyAnimalsContentState extends State<MyAnimalsContent> {
  static final _modeKey = Object();
  AnimalCardMode _viewMode = AnimalCardMode.grid;
  String _searchQuery = '';
  final Set<String> _collapsedFamilies = {};
  final TextEditingController _searchController = TextEditingController();
  String? _searchErrorText;
  final _localRefreshKey = GlobalKey<RefreshIndicatorState>();

  String _currentFilterSex = 'Ambos';
  List<String> _currentFilterFamilies = [];
  List<String> _currentFilterAges = [];

  bool get _hasActiveFilters =>
      _currentFilterSex != 'Ambos' ||
      _currentFilterFamilies.isNotEmpty ||
      _currentFilterAges.isNotEmpty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = PageStorage.maybeOf(
      context,
    )?.readState(context, identifier: _modeKey);
    if (mode is AnimalCardMode) _viewMode = mode;
  }

  void _toggleViewMode() {
    setState(() {
      _viewMode = _viewMode == AnimalCardMode.list
          ? AnimalCardMode.grid
          : AnimalCardMode.list;
    });
    PageStorage.maybeOf(
      context,
    )?.writeState(context, _viewMode, identifier: _modeKey);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AnimalCubit, AnimalState>(
      builder: (context, state) {
        final List<AnimalModel> allAnimals;
        if (state is AnimalsLoaded) {
          allAnimals = state.animals
              .map((e) => AnimalModel.fromEntity(e))
              .toList();
        } else if (state is AnimalCreated) {
          allAnimals = state.allAnimals
              .map((e) => AnimalModel.fromEntity(e))
              .toList();
        } else if (state is AnimalCreating) {
          allAnimals = state.existingAnimals
              .map((e) => AnimalModel.fromEntity(e))
              .toList();
        } else if (state is AnimalPictureUploading) {
          allAnimals = state.existingAnimals
              .map((e) => AnimalModel.fromEntity(e))
              .toList();
        } else if (state is AnimalError) {
          allAnimals = state.existingAnimals
              .map((e) => AnimalModel.fromEntity(e))
              .toList();
        } else {
          allAnimals = [];
        }

        if (state is AnimalsLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final filtered = allAnimals
            .where(_matchesSearch)
            .where(_matchesFilters)
            .toList(growable: false);

        // Group by family
        final Map<String, List<AnimalModel>> grouped = {};
        final List<AnimalModel> inactiveAnimals = [];

        for (final animal in filtered) {
          if (!animal.isActive || animal.isHistorical) {
            inactiveAnimals.add(animal);
          } else {
            final pluralFamily = pluralizeAnimalFamily(animal.family);
            grouped.putIfAbsent(pluralFamily, () => []);
            grouped[pluralFamily]!.add(animal);
          }
        }

        if (inactiveAnimals.isNotEmpty) {
          grouped['Transferidos e inactivos'] = inactiveAnimals;
        }

        final refreshKey = widget.refreshIndicatorKey ?? _localRefreshKey;
        // Only landscape shares its scroll position with the collapsible menu.
        // Recreate the viewport when switching controller types on rotation.
        final landscape =
            MediaQuery.orientationOf(context) == Orientation.landscape;
        final content = Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.compactSearch)
                  const SizedBox.shrink()
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.l,
                    ),
                    child: Text(
                      'Mis animales',
                      style: AppTypography.heading2.copyWith(),
                    ),
                  ),

                SizedBox(height: widget.compactSearch ? 0 : AppSpacing.l),

                // Search bar + view toggle + filter
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search field
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: AppSpacing.iconSizeMedium,
                              child: TextField(
                                controller: _searchController,
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                                style: AppTypography.body4,
                                textAlignVertical: TextAlignVertical.center,
                                inputFormatters: [
                                  ErrorTriggeringTextInputFormatter(
                                    allowPattern: RegExp(r'^[a-zA-Z0-9\s]+$'),
                                    maxLength: 20,
                                    onError: (error) {
                                      if (_searchErrorText != error) {
                                        WidgetsBinding.instance
                                            .addPostFrameCallback((_) {
                                              if (mounted) {
                                                setState(
                                                  () =>
                                                      _searchErrorText = error,
                                                );
                                              }
                                            });
                                      }
                                    },
                                    onSuccess: () {
                                      if (_searchErrorText != null) {
                                        WidgetsBinding.instance
                                            .addPostFrameCallback((_) {
                                              if (mounted) {
                                                setState(
                                                  () => _searchErrorText = null,
                                                );
                                              }
                                            });
                                      }
                                    },
                                  ),
                                ],
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: AppColors.white,
                                  isDense: true,
                                  hintText: 'Buscar',
                                  hintStyle: AppTypography.body4.copyWith(
                                    color: AppColors.greyBordes,
                                  ),
                                  prefixIcon: Padding(
                                    padding: const EdgeInsets.only(
                                      left: 16,
                                      right: 8,
                                    ),
                                    child: SvgPicture.asset(
                                      'assets/icons/vuesax-linear-search-2.svg',
                                      width: AppSpacing.iconSizeSmall,
                                      height: AppSpacing.iconSizeSmall,
                                      colorFilter: const ColorFilter.mode(
                                        Color(0xFF59667A),
                                        BlendMode.srcIn,
                                      ),
                                    ),
                                  ),
                                  prefixIconConstraints: const BoxConstraints(
                                    minWidth: 0,
                                    minHeight: 0,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(4),
                                    borderSide: BorderSide(
                                      color: _searchErrorText != null
                                          ? AppColors.error
                                          : const Color(0xFFA8AFBD),
                                      width: 1,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(4),
                                    borderSide: BorderSide(
                                      color: _searchErrorText != null
                                          ? AppColors.error
                                          : const Color(0xFFA8AFBD),
                                      width: 1,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(4),
                                    borderSide: BorderSide(
                                      color: _searchErrorText != null
                                          ? AppColors.error
                                          : const Color(0xFF0072BB),
                                      width: 1,
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                ),
                              ),
                            ),
                            if (_searchErrorText != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _searchErrorText!,
                                style: AppTypography.body5.copyWith(
                                  color: AppColors.error,
                                  height: 1.2,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(width: AppSpacing.l),

                      // View toggle
                      AnimalListControlButton(
                        onTap: _toggleViewMode,
                        child: SvgPicture.asset(
                          _viewMode == AnimalCardMode.list
                              ? 'assets/icons/vuesax-bold-element-3.svg'
                              : 'assets/icons/vuesax-bold-fatrows.svg',
                          colorFilter: const ColorFilter.mode(
                            AppColors.greyMedio,
                            BlendMode.srcIn,
                          ),
                          width: AppSpacing.iconSizeSmall,
                          height: AppSpacing.iconSizeSmall,
                        ),
                      ),

                      const SizedBox(width: AppSpacing.m),

                      // Filter button
                      AnimalListControlButton(
                        buttonKey: const Key('my-animals-filter-button'),
                        onTap: _openFilters,
                        child: SvgPicture.asset(
                          'assets/icons/vuesax-bold-setting-4.svg',
                          colorFilter: ColorFilter.mode(
                            _hasActiveFilters
                                ? AppColors.primaryFrances
                                : AppColors.greyMedio,
                            BlendMode.srcIn,
                          ),
                          width: AppSpacing.iconSizeSmall,
                          height: AppSpacing.iconSizeSmall,
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: widget.compactSearch ? 0 : AppSpacing.m),

                // Grouped animals
                Expanded(
                  child: RefreshIndicator(
                    key: refreshKey,
                    color: AppColors.primaryFrances,
                    onRefresh: context.read<AnimalCubit>().refreshAnimals,
                    child: CustomScrollView(
                      key: ValueKey(landscape),
                      primary: landscape,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        if (grouped.isEmpty)
                          const SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: EmptyStateMessage(
                                'No se encontraron animales',
                              ),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: const EdgeInsets.only(
                              left: AppSpacing.l,
                              right: AppSpacing.l,
                              bottom: 60,
                            ),
                            sliver: SliverList.list(
                              children: [
                                for (final entry in grouped.entries)
                                  _buildGroup(entry.key, entry.value),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            if (!widget.compactSearch)
              HomeFloatingAction(
                buildAction: (button) => _buildFab(context, button),
              ),
          ],
        );
        return AnimalRefreshHeader(indicator: refreshKey, child: content);
      },
    );
  }

  Future<void> _openFilters() async {
    final result = await showAnimalFilterModal(
      context,
      initialSex: _currentFilterSex,
      initialFamilies: _currentFilterFamilies,
      initialAges: _currentFilterAges,
    );
    if (!mounted || result == null) return;

    setState(() {
      _currentFilterSex = result['sex'] as String? ?? 'Ambos';
      _currentFilterFamilies = result['families'] as List<String>? ?? [];
      _currentFilterAges = result['ages'] as List<String>? ?? [];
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
      sex: _currentFilterSex,
      families: _currentFilterFamilies,
      ages: _currentFilterAges,
    );
  }

  Widget _buildGroup(String family, List<AnimalModel> animals) {
    final bool isCollapsed = _collapsedFamilies.contains(family);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Group header
        GestureDetector(
          onTap: () {
            setState(() {
              if (isCollapsed) {
                _collapsedFamilies.remove(family);
              } else {
                _collapsedFamilies.add(family);
              }
            });
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.greyDelineante, width: 2),
              ),
            ),
            height: AppSpacing.xxxl,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(family, style: AppTypography.heading2.copyWith()),
                AnimalListArrow(expanded: !isCollapsed),
              ],
            ),
          ),
        ),

        if (!isCollapsed) ...[
          if (_viewMode == AnimalCardMode.grid)
            const SizedBox(height: AppSpacing.m),
          _viewMode == AnimalCardMode.grid
              ? _buildGroupGrid(animals)
              : _buildGroupList(animals),
        ],

        const SizedBox(height: AppSpacing.l),
      ],
    );
  }

  Widget _buildGroupGrid(List<AnimalModel> animals) {
    return SizedBox(
      height: 131,
      child: Center(
        child: ListView.separated(
          shrinkWrap: true,
          scrollDirection: Axis.horizontal,
          itemCount: animals.length,
          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
          itemBuilder: (context, index) {
            return SizedBox(
              width: 103,
              child: AnimalCard(
                animal: animals[index],
                mode: AnimalCardMode.grid,
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.animalDetail,
                    arguments: animals[index],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildGroupList(List<AnimalModel> animals) {
    return Column(
      children: animals.map((animal) {
        return AnimalCard(
          animal: animal,
          mode: AnimalCardMode.compactList,
          onTap: () {
            Navigator.pushNamed(
              context,
              AppRoutes.animalDetail,
              arguments: animal,
            );
          },
        );
      }).toList(),
    );
  }

  Widget _buildFab(BuildContext context, Widget button) {
    return PopupMenuButton<String>(
      key: const Key('my-animals-actions-menu'),
      onSelected: (value) async {
        if (value == 'agregar') {
          showAnimalCreationModal(context);
        } else if (value == 'subir_documento') {
          final activeAnimals = context
              .read<AnimalCubit>()
              .animals
              .where((animal) => animal.isActive && animal.canWrite)
              .toList(growable: false);
          final uploaded = await Navigator.pushNamed(
            context,
            AppRoutes.sharedFileUpload,
            arguments: {
              'manualUpload': true,
              if (activeAnimals.length == 1)
                'preselectedAnimal': activeAnimals.single,
            },
          );
          if (!context.mounted) return;
          if (uploaded == true) {
            final navigator = Navigator.of(context);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final overlay = navigator.overlay;
              if (overlay != null) {
                ErrorDisplay.showSuccessOnOverlay(
                  overlay,
                  'El archivo ha sido subido exitosamente.',
                );
              }
            });
            return;
          }
          if (uploaded != false) return;
          final onUploadCancelled = widget.onUploadCancelled;
          if (onUploadCancelled != null) {
            onUploadCancelled();
          } else {
            final overlay = Navigator.of(context).overlay;
            if (overlay != null) {
              ErrorDisplay.showErrorOnOverlay(
                overlay,
                sharedFileUploadErrorMessage,
              );
            }
          }
        } else if (value == 'transferir') {
          await openAnimalTransfer(context);
        }
      },
      offset: const Offset(0, -162),
      shape: const RoundedRectangleBorder(),
      constraints: const BoxConstraints(minWidth: 203, maxWidth: 203),
      color: AppColors.white,
      elevation: 4,
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'agregar',
          height: 47,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              SvgPicture.asset(
                'assets/icons/add-circle.svg',
                width: AppSpacing.iconSizeSmall,
                height: AppSpacing.iconSizeSmall,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Agregar animal',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.greyTextos,
                  ),
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'subir_documento',
          height: 47,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              SvgPicture.asset(
                'assets/icons/document-upload.svg',
                width: AppSpacing.iconSizeSmall,
                height: AppSpacing.iconSizeSmall,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Subir archivo',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.greyTextos,
                  ),
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'transferir',
          height: 47,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              SvgPicture.asset(
                'assets/icons/vuesax-bold-send-sqaure-2.svg',
                width: AppSpacing.iconSizeSmall,
                height: AppSpacing.iconSizeSmall,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Transferir animales',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.greyTextos,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      child: button,
    );
  }
}
