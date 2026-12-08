import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/core/widgets/feedback/process_cancellation_dialog.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_requests.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/vaccination_group_mapper.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/vaccination_reminder_fields.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_state.dart';
import 'package:animal_record/features/medical_documents/presentation/services/medical_document_analysis_presenter.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/medical_document_app_profile_mapper.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_document_original_preview.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_document_rejection_dialog.dart';
import 'package:animal_record/features/shared_files/presentation/pages/shared_file_analysis_review_screen.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_analysis_entity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum MedicalDocumentReviewOutcome { accepted, cancelled, dismissed, rejected }

/// Adapts the medical-document state to the existing analysis design.
/// Backend flow and UI remain separated: this page only coordinates them.
class MedicalDocumentReviewScreen extends StatefulWidget {
  const MedicalDocumentReviewScreen({super.key});

  @override
  State<MedicalDocumentReviewScreen> createState() =>
      _MedicalDocumentReviewScreenState();
}

class _MedicalDocumentReviewScreenState
    extends State<MedicalDocumentReviewScreen> {
  late final MedicalDocumentOriginalPreview _originalPreview;
  final _reviewCloseIconKey = GlobalKey();
  bool _completionHandled = false;
  bool _canPop = false;
  bool _isDiscarding = false;
  MedicalDocumentExtractionEntity? _analysisExtraction;
  MedicalDocumentCategory? _analysisFinalCategory;
  Future<SharedFileAnalysisEntity>? _analysisFuture;
  final _reminderEdits = <String, VaccinationReminderDraft>{};

  @override
  void initState() {
    super.initState();
    _originalPreview = MedicalDocumentOriginalPreview(
      getDownloadUriUseCase: di.sl<GetMedicalDocumentDownloadUriUseCase>(),
      saveOriginalUseCase: di.sl<SaveMedicalDocumentOriginalUseCase>(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _discardAndClose();
      },
      child: BlocConsumer<MedicalDocumentFlowCubit, MedicalDocumentFlowState>(
        listenWhen: (previous, current) =>
            previous.message != current.message ||
            previous.phase != current.phase,
        listener: (context, state) {
          if (state.message?.isNotEmpty ?? false) {
            ErrorDisplay.showError(context, state.message!);
          }
          if (state.phase == MedicalDocumentFlowPhase.rejected &&
              !_isDiscarding) {
            _popWithResult(MedicalDocumentReviewOutcome.rejected);
          }
          if (state.phase == MedicalDocumentFlowPhase.completed) {
            _finishAcceptedDocument();
          }
        },
        builder: (context, state) {
          final document = state.remoteDocument;
          final extraction = state.draftExtraction;
          if (document == null || extraction == null) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return FutureBuilder<SharedFileAnalysisEntity>(
            future: _analysisFor(
              document,
              extraction,
              state.selectedFinalCategory ?? extraction.documentType,
            ),
            builder: (context, snapshot) {
              final analysis = snapshot.data;
              if (snapshot.connectionState != ConnectionState.done) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              if (analysis == null) {
                return _CatalogLoadError(onRetry: _retryCatalog);
              }
              final isRejecting =
                  state.phase == MedicalDocumentFlowPhase.rejecting;
              final isSubmitting =
                  state.phase == MedicalDocumentFlowPhase.submitting;
              final vaccinations =
                  !state.isReplacement &&
                      state.selectedFinalCategory ==
                          MedicalDocumentCategory.vaccinationCard
                  ? extraction.vaccinations
                  : const <MedicalDocumentItemEntity>[];
              final drafts = {
                for (final vaccination in vaccinations)
                  vaccination.id:
                      _reminderEdits[vaccination.id] ??
                      (
                        date: suggestedVaccinationNextDose(vaccination),
                        daysBefore: const <int>[],
                        enabled: true,
                      ),
              };
              return Stack(
                children: [
                  IgnorePointer(
                    ignoring: isRejecting,
                    child: SharedFileAnalysisReviewScreen(
                      analysis: analysis,
                      isSubmitting: isSubmitting,
                      onSubmit: () => context
                          .read<MedicalDocumentFlowCubit>()
                          .accept(vaccinationDrafts: drafts),
                      documentFooter: vaccinations.isEmpty
                          ? null
                          : Column(
                              children: [
                                for (final vaccination in vaccinations)
                                  _reminderFields(
                                    vaccination,
                                    drafts[vaccination.id]!,
                                    showName: vaccinations.length > 1,
                                    editable: !isSubmitting && !isRejecting,
                                  ),
                              ],
                            ),
                      onDoNotUpload: _showRejectionDialog,
                      onViewOriginalText: (text) =>
                          _showOriginal(_reviewCloseIconKey, searchText: text),
                      onClose: _discardAndClose,
                      closeIconKey: _reviewCloseIconKey,
                    ),
                  ),
                  if (isRejecting)
                    Positioned.fill(
                      child: ColoredBox(
                        key: const Key('medical-document-retry-loading'),
                        color: AppColors.white.withValues(alpha: 0.72),
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.aiViolet,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _reminderFields(
    MedicalDocumentItemEntity vaccination,
    VaccinationReminderDraft draft, {
    required bool showName,
    required bool editable,
  }) {
    void update(VaccinationReminderDraft value) {
      setState(() => _reminderEdits[vaccination.id] = value);
    }

    return VaccinationReminderFields(
      key: ValueKey(vaccination.id),
      vaccineName: showName ? vaccinationDisplayName(vaccination.name) : null,
      showDate: true,
      date: draft.date,
      enabled: draft.enabled,
      daysBefore: draft.daysBefore,
      onDateChanged: editable
          ? (date) => update((
              date: date,
              daysBefore: draft.daysBefore,
              enabled: draft.enabled,
            ))
          : null,
      onEnabledChanged: editable
          ? (enabled) => update((
              date: draft.date,
              daysBefore: draft.daysBefore,
              enabled: enabled,
            ))
          : null,
      onDaysChanged: editable
          ? (days) => update((
              date: draft.date,
              daysBefore: days,
              enabled: draft.enabled,
            ))
          : null,
    );
  }

  Future<SharedFileAnalysisEntity> _analysisFor(
    MedicalDocumentEntity document,
    MedicalDocumentExtractionEntity extraction,
    MedicalDocumentCategory finalCategory,
  ) {
    if (!identical(_analysisExtraction, extraction) ||
        _analysisFinalCategory != finalCategory ||
        _analysisFuture == null) {
      _analysisExtraction = extraction;
      _analysisFinalCategory = finalCategory;
      final flowAnimalIds = context
          .read<MedicalDocumentFlowCubit>()
          .state
          .animalIds;
      final animalId = document.animalIds.isNotEmpty
          ? document.animalIds.first
          : (flowAnimalIds.isEmpty ? null : flowAnimalIds.first);
      final appProfile = animalId == null
          ? null
          : sharedFileAppProfileByAnimalId(context, animalId);
      _analysisFuture = di.sl<MedicalDocumentAnalysisPresenter>().forReview(
        document: document,
        extraction: extraction,
        finalCategory: finalCategory,
        appPatient: appProfile?.patient,
        appTutor: appProfile?.tutor,
      );
    }
    return _analysisFuture!;
  }

  void _retryCatalog() {
    setState(() => _analysisFuture = null);
  }

  Future<void> _discardAndClose() async {
    if (_isDiscarding) return;
    _isDiscarding = true;
    final confirmed = await showProcessCancellationDialog(context);
    if (!mounted) return;
    if (confirmed) {
      await _discardFlowAndClose();
    } else {
      _isDiscarding = false;
    }
  }

  Future<void> _discardFlowAndClose() async {
    _isDiscarding = true;
    final flow = context.read<MedicalDocumentFlowCubit>();
    final discarded = await flow.discardCurrentFlow();
    if (!mounted) return;
    if (!discarded) {
      _isDiscarding = false;
      ErrorDisplay.showError(
        context,
        flow.state.message ??
            'No fue posible cancelar el análisis. Inténtalo nuevamente.',
      );
      return;
    }
    _removeWithResult(MedicalDocumentReviewOutcome.cancelled);
  }

  Future<void> _showRejectionDialog() async {
    final flow = context.read<MedicalDocumentFlowCubit>();
    final reason = await showMedicalDocumentRejectionDialog(
      context: context,
      loadReasons: di.sl<GetMedicalDocumentRejectionReasonsUseCase>(),
      onCancel: () async {
        if (mounted) await _discardFlowAndClose();
      },
    );
    if (!mounted) return;
    if (reason == null) return;
    if (flow.state.isReplacement) {
      // Replacement rejection has no reason fields in the backend contract.
      // The shared dialog is still used to preserve the same retry UX.
      await flow.reject();
    } else {
      await flow.reject(
        reasonCode: reason.reason.code,
        comment: reason.comment,
      );
    }
  }

  void _popWithResult(MedicalDocumentReviewOutcome result) {
    if (!mounted) return;
    setState(() => _canPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop<MedicalDocumentReviewOutcome>(context, result);
    });
  }

  void _removeWithResult(MedicalDocumentReviewOutcome result) {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null) {
      _popWithResult(result);
      return;
    }
    Navigator.of(context).removeRoute(route, result);
  }

  void _finishAcceptedDocument() {
    if (_completionHandled) return;
    _completionHandled = true;
    if (!mounted) return;
    final isReplacement = context
        .read<MedicalDocumentFlowCubit>()
        .state
        .isReplacement;
    if (isReplacement) {
      _removeWithResult(MedicalDocumentReviewOutcome.accepted);
      return;
    }
    _popWithResult(MedicalDocumentReviewOutcome.accepted);
  }

  Future<void> _showOriginal(
    GlobalKey closeIconKey, {
    GlobalKey? downloadIconKey,
    String? searchText,
  }) async {
    final state = context.read<MedicalDocumentFlowCubit>().state;
    final document = state.remoteDocument!;
    try {
      await _originalPreview.show(
        context,
        localFile: state.sourceFile,
        document: document,
        acceptedDocumentId: document.status == MedicalDocumentStatus.accepted
            ? document.id
            : null,
        fileName: document.originalFileName,
        mimeType: document.mimeType,
        closeIconKey: closeIconKey,
        downloadIconKey: downloadIconKey,
        searchText: searchText,
      );
    } catch (error) {
      if (mounted) ErrorDisplay.showError(context, error.toString());
    }
  }
}

class _CatalogLoadError extends StatelessWidget {
  final VoidCallback onRetry;

  const _CatalogLoadError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'No pudimos cargar los campos del documento.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
            ],
          ),
        ),
      ),
    );
  }
}
