import 'package:animal_record/features/home/domain/services/transfer_expiry.dart';
import 'dart:async';
import '../cubit/animal_transfer_notifications_cubit.dart';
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
  final _sections = GlobalKey<NestedScrollViewState>();
  final _myAnimalsRefreshKey = GlobalKey<RefreshIndicatorState>();

  Timer? _expiryTimer;
  StreamSubscription<void>? _expiryUpdates;
  AppLifecycleListener? _lifecycle;
  int _scan = 0;

  Future<void> _scheduleExpiry(AnimalTransferRepository repository) async {
    final scan = ++_scan;
    final deadlines = <DateTime>[];
    await Future.wait(
      ['INCOMING', 'OUTGOING'].map((direction) async {
        try {
          final date = await TransferExpiry.nearest(repository, direction);
          if (date != null) deadlines.add(date);
        } catch (_) {
          deadlines.add(DateTime.now().add(const Duration(minutes: 1)));
        }
      }),
    );
    if (!mounted || scan != _scan) return;
    deadlines.sort();
    _expiryTimer?.cancel();
    final delay = deadlines.isEmpty
        ? const Duration(minutes: 5)
        : deadlines.first.difference(DateTime.now());
    final expiry = TransferExpiry.of(repository);
    _expiryTimer = Timer(
      delay.isNegative
          ? const Duration(seconds: 5)
          : delay > const Duration(minutes: 5)
          ? const Duration(minutes: 5)
          : delay + const Duration(milliseconds: 250),
      () {
        if (deadlines.isNotEmpty && !deadlines.first.isAfter(DateTime.now())) {
          expiry.refresh();
        } else {
          _scheduleExpiry(repository);
        }
      },
    );
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _expiryUpdates?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _activeSection = widget.initialSection;
    if (sl.isRegistered<AnimalTransferRepository>()) {
      final repository = sl<AnimalTransferRepository>();
      final expiry = TransferExpiry.of(repository);
      _expiryUpdates = expiry.updates.listen((_) {
        if (!mounted || context.read<AuthBloc>().state is! AuthSuccess) return;
        unawaited(context.read<AnimalCubit>().refreshAnimals());
        if (sl.isRegistered<TransferNotificationsCubit>()) {
          unawaited(sl<TransferNotificationsCubit>().refresh());
        }
        unawaited(_scheduleExpiry(repository));
      });
      _lifecycle = AppLifecycleListener(onResume: expiry.refresh);
      unawaited(_scheduleExpiry(repository));
    }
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
    if (MediaQuery.orientationOf(context) == Orientation.landscape) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final scroll = _sections.currentState?.outerController;
        if (scroll == null || !scroll.hasClients) return;
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }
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
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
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
                UserHeader(statusBarPinned: landscape),
                NavigationMenu(
                  onSectionChanged: _navigateToSection,
                  activeSection: _activeSection,
                  collapseOnSearch:
                      !landscape &&
                      keyboard > 0 &&
                      _activeSection == homeMyAnimalsSection,
                ),
                const SizedBox(height: AppSpacing.l),
              ],
            );
            final refreshIndicator = switch (_activeSection) {
              homeMyAnimalsSection => _myAnimalsRefreshKey,
              homeAgendaSection || 'vaccination_cards' => null,
              _ => _homeRefreshKey,
            };

            final content = Stack(
              fit: StackFit.expand,
              children: [
                if (_activeSection != homeAgendaSection)
                  _buildContent(
                    state.user.id,
                    compactSearch: landscape && keyboard > 0,
                  ),
                if (_activeSection == homeAgendaSection || _agendaVisited)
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
            );
            return SafeArea(
              top: false,
              child: Column(
                children: [
                  if (landscape)
                    _statusBar(context)
                  else if (refreshIndicator == null)
                    header
                  else
                    AnimalRefreshHeader(
                      indicator: refreshIndicator,
                      child: _activeSection == homeMyAnimalsSection
                          ? _searchHeader(context, header, keyboard)
                          : header,
                    ),
                  Expanded(
                    child: NestedScrollView(
                      key: _sections,
                      floatHeaderSlivers: landscape,
                      headerSliverBuilder: (context, _) => [
                        if (landscape && keyboard == 0)
                          SliverToBoxAdapter(child: header),
                      ],
                      // Keep room for the section controls while the header
                      // scrolls away, even on a short landscape viewport.
                      body: LayoutBuilder(
                        builder: (context, constraints) {
                          final height = landscape && keyboard == 0
                              ? constraints.maxHeight.clamp(
                                  240.0,
                                  double.infinity,
                                )
                              : constraints.maxHeight;
                          return OverflowBox(
                            alignment: Alignment.topCenter,
                            minHeight: height,
                            maxHeight: height,
                            child: content,
                          );
                        },
                      ),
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

  Widget _statusBar(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: inset,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: inset + UserHeader.contentHeight,
            child: const DecoratedBox(
              decoration: BoxDecoration(gradient: AppColors.backgroundDegrade),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchHeader(BuildContext context, Widget header, double keyboard) {
    // Leave room for the title, search controls and floating action.
    const controlsHeight =
        2 * (AppSpacing.m + AppSpacing.l + AppSpacing.iconSizeMedium);
    final available = (MediaQuery.sizeOf(context).height - keyboard).clamp(
      0.0,
      double.infinity,
    );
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

  Widget _buildContent(String userId, {required bool compactSearch}) {
    switch (_activeSection) {
      case homeMyAnimalsSection:
        return MyAnimalsContent(
          compactSearch: compactSearch,
          onUploadCancelled: _handleExternalUploadCancelled,
          refreshIndicatorKey: _myAnimalsRefreshKey,
        );
      case 'vaccination_cards':
        return VaccinationCardsContent(compactSearch: compactSearch);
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
