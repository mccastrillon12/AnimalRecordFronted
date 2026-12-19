import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'dart:async';

import 'package:animal_record/core/utils/string_formatters.dart';

import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/display/app_user_avatar.dart';
import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/widgets/feedback/process_cancellation_dialog.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_state.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_recipient.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_record_search_field.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_animals_summary.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_recipient_confirmation_form.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_verification_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_success_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_requests_screen.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AnimalTransferScreen extends StatefulWidget {
  final bool hasAnimalSelection;

  const AnimalTransferScreen({super.key, this.hasAnimalSelection = false});

  @override
  State<AnimalTransferScreen> createState() => _AnimalTransferScreenState();
}

class _AnimalTransferScreenState extends State<AnimalTransferScreen> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final _scrollController = _TransferScrollController();
  final _resultsHeading = GlobalKey();
  final _firstResult = GlobalKey();
  double _temporarySpace = 0;
  bool _openingBehindKeyboard = false;
  double _keyboardInset = 0;
  bool _revealScheduled = false;
  bool _animalsExpanded = false;
  bool _allowPop = false;
  bool _isCancelling = false;
  bool _isFinishing = false;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _searchController.text = context.read<AnimalTransferCubit>().state.query;
    _searchController.addListener(_search);
    _searchFocus.addListener(_revealResults);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (_keyboardInset == inset) return;
    _keyboardInset = inset;
    _revealResults();
  }

  void _revealResults() {
    if (!_searchFocus.hasFocus || _keyboardInset == 0 || _revealScheduled) {
      return;
    }
    _revealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revealScheduled = false;
      if (!mounted || !_searchFocus.hasFocus || _keyboardInset == 0) return;
      final target =
          _firstResult.currentContext ?? _resultsHeading.currentContext;
      if (target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  void _search() {
    _searchDebounce?.cancel();
    final query = _searchController.text;
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) context.read<AnimalTransferCubit>().search(query);
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController
      ..removeListener(_search)
      ..dispose();
    _scrollController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _backToSearch() {
    context.read<AnimalTransferCubit>().backToSearch();
    _scrollToTop();
  }

  void _backToConfirmation() {
    context.read<AnimalTransferCubit>().backToConfirmation();
    _scrollToTop();
  }

  void _scrollToTop() {
    _openingBehindKeyboard = false;
    _scrollController.reasonOpen = false;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  void _onReasonOpenChanged(bool open) {
    setState(() {
      _openingBehindKeyboard = open && _keyboardInset > 0;
      // Keep the old offset valid even when the full viewport is taller.
      _temporarySpace = _openingBehindKeyboard ? _keyboardInset : 0;
    });
    _scrollController.reasonOpen = open && !_openingBehindKeyboard;
    if (!open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scrollController.hasClients ||
          !(_scrollController.reasonOpen || _openingBehindKeyboard)) {
        return;
      }
      final position = _scrollController.position;
      if (_openingBehindKeyboard) {
        final target = (position.maxScrollExtent - _temporarySpace)
            .clamp(0.0, position.maxScrollExtent)
            .toDouble();
        position
            .animateTo(
              target,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            )
            .whenComplete(() {
              if (mounted && _openingBehindKeyboard)
                setState(() => _temporarySpace = 0);
            });
      } else if (position.extentAfter > 0) {
        position.jumpTo(position.maxScrollExtent);
      }
    });
  }

  Future<void> _cancel() async {
    if (_isCancelling) return;
    _isCancelling = true;
    final state = context.read<AnimalTransferCubit>().state;
    final hasChanges =
        widget.hasAnimalSelection ||
        state.selectedRecipient != null ||
        _searchController.text.trim().isNotEmpty;
    final confirmed =
        !hasChanges || await showProcessCancellationDialog(context);
    if (!mounted) return;
    _isCancelling = false;
    if (!confirmed) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _finish() async {
    if (_isFinishing) return;
    _isFinishing = true;
    final animals = context.read<AnimalCubit?>();
    final ownerId = animals?.currentOwnerId;
    if (animals != null && ownerId != null) {
      await animals.loadAnimals(ownerId, forceRefresh: true);
    }
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil<void>(
      AppRoutes.home,
      (_) => false,
      arguments: const {homeInitialSectionArgument: homeMyAnimalsSection},
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AnimalTransferCubit, AnimalTransferState>(
      listenWhen: (previous, current) =>
          current.results.isNotEmpty &&
          (previous.results.isEmpty ||
              previous.results.first.id != current.results.first.id),
      listener: (_, _) => _revealResults(),
      builder: (context, state) {
        final confirming = state.step == AnimalTransferStep.confirmUser;
        final verifying = state.step == AnimalTransferStep.verifyContact;
        final completed = state.step == AnimalTransferStep.completed;
        final cubit = context.read<AnimalTransferCubit>();
        final media = MediaQuery.of(context);
        return PopScope(
          canPop: _allowPop,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (completed) return;
            if (verifying) {
              _backToConfirmation();
            } else if (confirming) {
              _backToSearch();
            } else {
              _cancel();
            }
          },
          child: MediaQuery(
            data: confirming && _openingBehindKeyboard
                ? media.copyWith(
                    viewInsets: EdgeInsets.zero,
                    padding: media.viewPadding,
                  )
                : media,
            child: completed
                ? AnimalTransferSuccessScreen(
                    recipientName: state.selectedRecipient!.name,
                    onFinish: _finish,
                  )
                : verifying
                ? AnimalTransferVerificationScreen(
                    challenge: state.challenge!,
                    onBack: _backToConfirmation,
                    onVerify: cubit.verifyAndCreate,
                    onResend: cubit.resendCode,
                    isLoading: state.isLoading,
                    error: state.error,
                    canRetryCreation: state.canRetryCreation,
                    onRetryCreation: cubit.retryCreation,
                    onRenewAuthorization: cubit.renewAuthorization,
                    authorizationExpiresAt: state.authorizationExpiresAt,
                    canRenewAuthorization: cubit.canRenewAuthorization,
                    canBack: !cubit.hasPendingIntent,
                    onInspectRequests: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AnimalTransferRequestsScreen(
                          repository: cubit.repository,
                          initialDirection: 'OUTGOING',
                        ),
                      ),
                    ),
                  )
                : ModalPageLayout(
                    title: 'Transferencia de animal(es)',
                    titlePadding: EdgeInsets.only(
                      top: confirming ? 80 : 88,
                      bottom: 6,
                    ),
                    fixedTitle: true,
                    fixedHeaderHeight: confirming ? 152 : 176,
                    fixedHeaderChild: Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                      child: Text.rich(
                        TextSpan(
                          text: confirming
                              ? 'Confirmar usuario'
                              : 'Buscar usuario',
                          style: AppTypography.body4.copyWith(
                            color: AppColors.greyTextos,
                          ),
                          children: [
                            TextSpan(
                              text: confirming ? ' - 2 de 2' : ' - 1 de 2',
                              style: AppTypography.body4.copyWith(
                                color: AppColors.greyBordes,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    bottomSafeAreaColor: AppColors.white,
                    showBottomActionWhenUnobstructed: true,
                    scrollController: _scrollController,
                    onClose: _cancel,
                    headerChildren: [
                      if (confirming)
                        Positioned(
                          top: 18,
                          left: 16,
                          child: IconButton(
                            key: const Key('transfer-back'),
                            tooltip: 'Volver a buscar usuario',
                            onPressed: _backToSearch,
                            icon: const Icon(Icons.arrow_back, size: 20),
                            color: AppColors.greyMedio,
                          ),
                        ),
                    ],
                    bottomPadding: !confirming && state.results.isNotEmpty
                        ? const EdgeInsets.only(
                            left: AppSpacing.l,
                            top: AppSpacing.l,
                            right: AppSpacing.l,
                          )
                        : null,
                    bottomChild: confirming
                        ? CustomButton(
                            key: const Key('transfer-confirm'),
                            text: 'Transferir',
                            isLoading: state.isLoading,
                            onPressed: state.canTransfer
                                ? () {
                                    FocusScope.of(context).unfocus();
                                    cubit.startVerification();
                                    _scrollToTop();
                                  }
                                : null,
                          )
                        : state.results.isEmpty
                        ? const SizedBox.shrink()
                        : CustomButton(
                            key: const Key('transfer-select-recipient'),
                            text: 'Seleccionar',
                            onPressed: state.canContinue
                                ? () {
                                    FocusScope.of(context).unfocus();
                                    cubit.confirmRecipient();
                                    _scrollToTop();
                                  }
                                : null,
                          ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.l,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!confirming) ...[
                            Text(
                              'Enviarás una solicitud de transferencia. Mientras '
                              'esté pendiente, sigues siendo el propietario y '
                              'puedes consultar sus datos.',
                              style: AppTypography.body4.copyWith(height: 1.6),
                            ),
                            const SizedBox(height: AppSpacing.l),
                          ],
                          TransferAnimalsSummary(
                            animals: state.animals,
                            expanded: _animalsExpanded,
                            onToggle: () => setState(
                              () => _animalsExpanded = !_animalsExpanded,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.l),
                          if (confirming) ...[
                            TransferRecipientConfirmationForm(
                              state: state,
                              onReasonOpenChanged: _onReasonOpenChanged,
                              onIdentificationChanged:
                                  cubit.updateIdentificationNumber,
                              onReasonChanged: cubit.selectTransferReason,
                              onOtherReasonChanged:
                                  cubit.updateOtherReasonDetail,
                            ),
                            if (state.error != null)
                              Text(
                                state.error!,
                                style: AppTypography.body4.copyWith(
                                  color: AppColors.error,
                                ),
                              ),
                          ] else ...[
                            Text(
                              'Utiliza la barra de búsqueda para encontrar el '
                              'usuario al que se le realizará la transferencia.',
                              style: AppTypography.body4.copyWith(height: 1.6),
                            ),
                            const SizedBox(height: AppSpacing.l),
                            AnimalRecordSearchField(
                              controller: _searchController,
                              focusNode: _searchFocus,
                              fieldKey: const Key('transfer-recipient-search'),
                              maxLength: 20,
                              onClear: state.query.isEmpty
                                  ? null
                                  : _searchController.clear,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            const Divider(
                              height: 1,
                              color: AppColors.greyDelineante,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            Text(
                              'Resultados',
                              key: _resultsHeading,
                              style: AppTypography.body3,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            if (state.isLoading)
                              const Center(child: CircularProgressIndicator()),
                            if (!state.isLoading &&
                                state.query.trim().length >= 2 &&
                                state.results.isEmpty)
                              Text(
                                'No se han encontrado resultados',
                                style: AppTypography.body4.copyWith(
                                  color: AppColors.greyMedio,
                                ),
                              ),
                            for (final (index, recipient)
                                in state.results.indexed)
                              _RecipientTile(
                                key: index == 0
                                    ? _firstResult
                                    : ValueKey(recipient.id),
                                recipient: recipient,
                                selected: state.selectedRecipient == recipient,
                                onTap: () {
                                  FocusScope.of(context).unfocus();
                                  cubit.selectRecipient(recipient);
                                },
                              ),
                            if (state.nextRecipientCursor != null)
                              TextButton(
                                onPressed: state.isLoading
                                    ? null
                                    : cubit.loadMoreRecipients,
                                child: const Text('Cargar más usuarios'),
                              ),
                            if (state.results.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.l),
                            ],
                          ],
                          if (confirming && _temporarySpace > 0)
                            SizedBox(height: _temporarySpace),
                          const SizedBox(height: AppSpacing.l),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _TransferScrollController extends ScrollController {
  bool reasonOpen = false;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => super.createScrollPosition(
    _TransferScrollPhysics(this, physics),
    context,
    oldPosition,
  );
}

class _TransferScrollPhysics extends ScrollPhysics {
  final _TransferScrollController controller;

  const _TransferScrollPhysics(this.controller, ScrollPhysics parent)
    : super(parent: parent);

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // Align before painting, including the frame when the footer returns.
    if (controller.reasonOpen) return newPosition.maxScrollExtent;
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

class _RecipientTile extends StatelessWidget {
  final AnimalTransferRecipient recipient;
  final bool selected;
  final VoidCallback? onTap;

  const _RecipientTile({
    super.key,
    required this.recipient,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = StringFormatters.formatName(recipient.name);
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: Material(
        color: selected ? AppColors.bgBlancoAntiFlash : AppColors.white,
        child: InkWell(
          key: ValueKey('transfer-recipient-${recipient.id}'),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 63),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              children: [
                AppUserAvatar(
                  name: name,
                  imageUrl: recipient.imageUrl,
                  size: 32,
                  borderRadius: 4,
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body3,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        recipient.maskedIdentification,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body6.copyWith(
                          color: AppColors.greyBordes,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
