import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_event.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/auth/presentation/pages/notification_preferences_screen.dart';
import 'package:animal_record/core/injection_container.dart';
import 'package:animal_record/core/services/token_storage.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_incoming_notice.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_refresh_header.dart';
import 'package:animal_record/features/shared_files/presentation/cubit/shared_files_cubit.dart';
import 'package:animal_record/features/shared_files/presentation/shared_file_upload_feedback.dart';
import 'package:animal_record/features/shared_files/presentation/shared_file_upload_result.dart';
import '../widgets/user_header.dart';
import '../widgets/agenda_content.dart';
import '../widgets/home_agenda_cards.dart';
import '../widgets/navigation_menu.dart';
import '../widgets/animals_section.dart';
import '../widgets/my_animals_content.dart';
import '../widgets/vaccination_cards_content.dart';

class HomeScreen extends StatefulWidget {
  final String? initialSection;
  final String? initialAgendaEventId;

  const HomeScreen({super.key, this.initialSection, this.initialAgendaEventId});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Which section of the nav menu is active.
  /// null = Inicio (home), 'mis_animales' = Mis animales page, etc.
  String? _activeSection;
  DateTime? _agendaDate;
  int _agendaRequest = 0;
  bool _agendaVisited = false;
  bool _isPresentingPendingSharedUpload = false;
  bool _restoringNotifications = false;
  final _homeRefreshKey = GlobalKey<RefreshIndicatorState>();
  final _myAnimalsRefreshKey = GlobalKey<RefreshIndicatorState>();

  @override
  void initState() {
    super.initState();
    _activeSection = widget.initialSection;
    _restoringNotifications = NotificationPreferencesScreen.hasPendingReturn;
    _agendaVisited = _activeSection == homeAgendaSection;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sharedFiles = context.read<SharedFilesCubit>();
      sharedFiles.grantAccess();
      final state = context.read<AuthBloc>().state;
      NotificationPreferencesScreen.restoreAfterSettings(
        context,
        state is AuthSuccess &&
                !sharedFiles.hasPendingFiles &&
                _activeSection == null
            ? state.user.id
            : null,
      );
      if (_restoringNotifications) {
        setState(() => _restoringNotifications = false);
      }
      context.read<AuthBloc>().add(FetchUserRequested());
      _presentPendingSharedUpload();
      _checkBiometricActivation();
    });
  }

  Future<void> _presentPendingSharedUpload() async {
    final sharedFiles = context.read<SharedFilesCubit>();
    if (_isPresentingPendingSharedUpload || !sharedFiles.hasPendingFiles) {
      return;
    }

    _isPresentingPendingSharedUpload = true;
    final uploaded = await Navigator.of(context).pushNamed(
      AppRoutes.sharedFileUpload,
      arguments: const {sharedFileExternalUploadArgument: true},
    );
    if (!mounted) return;
    _isPresentingPendingSharedUpload = false;

    if (uploaded is SharedFileUploadResult) {
      setState(() => _activeSection = homeMyAnimalsSection);
      _openSingleAnimalUploadDestination(uploaded);
    } else if (uploaded == true) {
      setState(() => _activeSection = homeMyAnimalsSection);
      _showUploadSuccessOnTop();
    } else if (uploaded == SharedFileUploadCancellation.userCancelled) {
      setState(() => _activeSection = homeMyAnimalsSection);
    } else if (uploaded == false) {
      setState(() => _activeSection = homeMyAnimalsSection);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showUploadErrorOnTop();
      });
    }
  }

  void _openSingleAnimalUploadDestination(SharedFileUploadResult result) {
    final destination = resolveSharedFileUploadDestination(result);
    if (destination == null) {
      _showUploadSuccessOnTop();
      return;
    }

    final navigator = Navigator.of(context);
    navigator.pushNamed(AppRoutes.animalDetail, arguments: destination.animal);
    final sectionRouteName = destination.sectionRouteName;
    if (sectionRouteName != null) {
      navigator.pushNamed(
        sectionRouteName,
        arguments: destination.sectionArguments,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showUploadSuccessOnTop();
    });
  }

  void _showUploadSuccessOnTop() {
    final overlay = Navigator.of(context).overlay;
    if (overlay != null) {
      ErrorDisplay.showSuccessOnOverlay(
        overlay,
        sharedFileUploadSuccessMessage,
      );
    }
  }

  void _showUploadErrorOnTop() {
    final overlay = Navigator.of(context).overlay;
    if (overlay != null) {
      ErrorDisplay.showErrorOnOverlay(overlay, sharedFileUploadErrorMessage);
    }
  }

  Future<void> _checkBiometricActivation() async {
    final tokenStorage = sl<TokenStorage>();
    final isPending = await tokenStorage.isBiometricActivationPending();

    if (isPending && mounted) {
      await tokenStorage.setBiometricActivationPending(false);
      if (!mounted) return;

      ErrorDisplay.showSuccess(context, 'Biometría activada exitosamente.');
    }
  }

  void _navigateToSection(String? section) {
    if (openSingleAnimalVaccinations(context, section)) return;

    setState(() {
      _activeSection = section;
      _agendaVisited |= section == homeAgendaSection;
    });
  }

  void _handleExternalUploadCancelled() {
    setState(() => _activeSection = homeMyAnimalsSection);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showUploadErrorOnTop();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_restoringNotifications) return NotificationPreferencesScreen.restoring;
    final keyboard = _activeSection == homeMyAnimalsSection
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: BlocBuilder<AuthBloc, AuthState>(
          builder: (context, state) {
            if (state is! AuthSuccess) {
              return const Center(child: CircularProgressIndicator());
            }

            // Load animals for the authenticated user
            final cubit = context.read<AnimalCubit>();
            cubit.loadAnimals(state.user.id);
            final header = Column(
              children: [
                const UserHeader(),
                NavigationMenu(
                  onSectionChanged: _navigateToSection,
                  activeSection: _activeSection,
                  collapseOnSearch: keyboard > 0,
                ),
                const SizedBox(height: AppSpacing.l),
              ],
            );
            final refreshIndicator = switch (_activeSection) {
              homeMyAnimalsSection => _myAnimalsRefreshKey,
              homeAgendaSection || 'vaccination_cards' => null,
              _ => _homeRefreshKey,
            };

            return SafeArea(
              top: false,
              child: Column(
                children: [
                  if (refreshIndicator == null)
                    header
                  else
                    AnimalRefreshHeader(
                      indicator: refreshIndicator,
                      child: _activeSection == homeMyAnimalsSection
                          ? _searchHeader(context, header, keyboard)
                          : header,
                    ),

                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_activeSection != homeAgendaSection)
                          _buildContent(state.user.id),
                        if (_activeSection == homeAgendaSection ||
                            _agendaVisited)
                          Visibility(
                            visible: _activeSection == homeAgendaSection,
                            maintainState: true,
                            child: AgendaContent(
                              key: ValueKey((state.user.id, _agendaRequest)),
                              initialDate: _agendaDate,
                              active: _activeSection == homeAgendaSection,
                              repository: sl<AgendaRepository>(),
                              initialEventId: _agendaDate == null
                                  ? widget.initialAgendaEventId
                                  : null,
                              getAnimals: () => cubit.animals,
                              refreshAnimals: () async {
                                await cubit.refreshAnimals();
                                return cubit.animals;
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _searchHeader(BuildContext context, Widget header, double keyboard) {
    // Leave room for the title, search controls and floating action.
    const controlsHeight =
        2 * (AppSpacing.m + AppSpacing.l + AppSpacing.iconSizeMedium);
    final available = MediaQuery.sizeOf(context).height - keyboard;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: keyboard > 0
            ? (available - controlsHeight).clamp(0.0, available)
            : double.infinity,
      ),
      child: SingleChildScrollView(
        reverse: true,
        primary: false,
        physics: keyboard > 0 ? null : const NeverScrollableScrollPhysics(),
        child: header,
      ),
    );
  }

  Widget _buildContent(String userId) {
    switch (_activeSection) {
      case homeMyAnimalsSection:
        return MyAnimalsContent(
          onUploadCancelled: _handleExternalUploadCancelled,
          refreshIndicatorKey: _myAnimalsRefreshKey,
        );
      case 'vaccination_cards':
        return const VaccinationCardsContent();
      default:
        // Home / Inicio
        return Column(
          children: [
            AnimalRefreshHeader(
              indicator: _homeRefreshKey,
              child: TransferIncomingNotice(
                key: ValueKey(userId),
                repository: sl<AnimalTransferRepository>(),
                previewCache: sl<IncomingTransferPreviewRepository>(),
                accountId: userId,
              ),
            ),
            Expanded(
              child: AnimalsSection(
                beforeAnimals: HomeAgendaCards(
                  key: ValueKey(userId),
                  repository: sl<AgendaRepository>(),
                  onSelect: (day) {
                    _agendaDate = day;
                    _agendaRequest++;
                    _navigateToSection(homeAgendaSection);
                  },
                ),
                onViewAll: () => _navigateToSection(homeMyAnimalsSection),
                refreshIndicatorKey: _homeRefreshKey,
              ),
            ),
          ],
        );
    }
  }
}
