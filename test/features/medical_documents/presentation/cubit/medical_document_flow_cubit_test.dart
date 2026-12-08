import 'dart:async';

import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/medical_documents/data/models/medical_document_model.dart';
import 'package:animal_record/features/medical_documents/data/datasources/pending_medical_document_local_datasource.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_field_catalog.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_ai_feedback.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_requests.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_rejection_reason.dart';
import 'package:animal_record/features/medical_documents/domain/repositories/medical_documents_repository.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_state.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_entity.dart';
import 'package:flutter_test/flutter_test.dart';

const animal1Id = '11111111-1111-4111-8111-111111111111';
const animal2Id = '22222222-2222-4222-8222-222222222222';

void main() {
  const file = SharedFileEntity(
    path: '/tmp/formula.pdf',
    name: 'formula.pdf',
    mimeType: 'application/pdf',
    type: SharedFileType.pdf,
    size: 2048,
  );

  test(
    'confirms the civil date and only schedules the assigned vaccine',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [_mismatchedVaccinationDocument()],
        reviewResponse: _document(MedicalDocumentStatus.accepted, version: 2),
      );
      final cubit = _buildCubit(repository, _MemoryPendingDataSource());
      addTearDown(cubit.close);
      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
        requestedCategory: MedicalDocumentCategory.clinicalHistory,
      );
      cubit.selectFinalCategory(MedicalDocumentCategory.vaccinationCard);
      cubit.updateAssignment(animal2Id, const []);
      final extraction = cubit.state.draftExtraction!;
      cubit.updateDraft(
        extraction.copyWith(
          vaccinations: [
            extraction.vaccinations.single.copyWith(
              fields: {
                ...extraction.vaccinations.single.fields,
                'nextDoseDate': '2027-05-01',
                'próxima dosis': '1 de mayo de 2027',
              },
            ),
          ],
        ),
      );
      await cubit.accept(
        vaccinationDrafts: {
          'vaccination-1': (
            date: DateTime(2027, 3, 10),
            daysBefore: [7, 1, 0],
            enabled: false,
          ),
        },
      );

      final request = repository.lastReviewRequest!;
      final vaccination = request.validatedExtraction!.vaccinations.single;
      expect(vaccination.fields['nextDoseDate'], '2027-03-10');
      expect(vaccination.fields['próxima dosis'], '2027-03-10');
      expect(
        MedicalDocumentModel.reviewRequestToJson(
          request,
        )['vaccinationReminders'],
        [
          {
            'animalId': animal1Id,
            'vaccinationId': 'vaccination-1',
            'daysBefore': [7, 1, 0],
            'enabled': false,
          },
        ],
      );
    },
  );

  test(
    'polls, keeps one final category and accepts different assignments',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [_document(MedicalDocumentStatus.reviewPending)],
        reviewResponse: _document(MedicalDocumentStatus.accepted, version: 2),
      );
      final pending = _MemoryPendingDataSource();
      final cubit = _buildCubit(repository, pending);
      addTearDown(cubit.close);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
        requestedCategory: MedicalDocumentCategory.prescription,
        description: '  Control veterinario de agosto  ',
      );

      expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
      expect(
        cubit.state.selectedFinalCategory,
        MedicalDocumentCategory.prescription,
      );
      expect(cubit.state.draftExtraction?.medications, hasLength(1));
      expect(cubit.state.draftExtraction?.vaccinations, isEmpty);
      expect(cubit.state.assignmentsByAnimalId[animal1Id], [
        'diagnosis-1',
        'medication-1',
      ]);
      expect(pending.value?.documentId, 'document-1');
      expect(
        repository.lastAnalyzeRequest?.description,
        'Control veterinario de agosto',
      );

      cubit.updateAssignment(animal2Id, const []);
      await cubit.accept();

      expect(cubit.state.phase, MedicalDocumentFlowPhase.completed);
      final request = repository.lastReviewRequest!;
      expect(request.finalCategory, MedicalDocumentCategory.prescription);
      expect(request.validatedExtraction?.vaccinations, isEmpty);
      expect(request.assignments, hasLength(2));
      expect(request.assignments.first.extractedItemIds, [
        'diagnosis-1',
        'medication-1',
      ]);
      expect(request.assignments.last.extractedItemIds, isEmpty);
      expect(pending.value, isNull);
    },
  );

  test(
    'refreshes the latest version after a 409 without losing the draft',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [
          _document(MedicalDocumentStatus.reviewPending),
          _document(MedicalDocumentStatus.reviewPending, version: 7),
        ],
        reviewError: const ApiException(
          statusCode: 409,
          message: 'Version conflict',
        ),
      );
      final cubit = _buildCubit(repository, _MemoryPendingDataSource());
      addTearDown(cubit.close);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
        requestedCategory: MedicalDocumentCategory.prescription,
      );
      final draftBeforeConflict = cubit.state.draftExtraction;
      await cubit.accept();

      expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
      expect(cubit.state.remoteDocument?.version, 7);
      expect(cubit.state.versionConflict, isTrue);
      expect(cubit.state.draftExtraction, same(draftBeforeConflict));
      expect(cubit.state.message, contains('confirma nuevamente'));
    },
  );

  test(
    'reset discards the previous result and allows a fresh analysis',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [
          _document(MedicalDocumentStatus.reviewPending),
          _document(MedicalDocumentStatus.reviewPending),
        ],
      );
      final pending = _MemoryPendingDataSource();
      final cubit = _buildCubit(repository, pending);
      addTearDown(cubit.close);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
      );
      expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);

      await cubit.reset();
      expect(cubit.state.phase, MedicalDocumentFlowPhase.selecting);
      expect(cubit.state.remoteDocument, isNull);
      expect(pending.value, isNull);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
      );
      expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
      expect(repository.analyzeCalls, 2);
    },
  );

  test('clears a cancelled review locally without rejecting it', () async {
    final repository = _FakeMedicalDocumentsRepository(
      analyzeResponse: _document(MedicalDocumentStatus.analyzing),
      getResponses: [_document(MedicalDocumentStatus.reviewPending)],
      reviewResponse: _document(MedicalDocumentStatus.rejected, version: 2),
    );
    final pending = _MemoryPendingDataSource();
    final cubit = _buildCubit(repository, pending);
    addTearDown(cubit.close);

    await cubit.startAnalysis(
      file: file,
      animalIds: const [animal1Id, animal2Id],
    );
    expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);

    final discarded = await cubit.discardCurrentFlow();

    expect(discarded, isTrue);
    expect(repository.lastReviewRequest, isNull);
    expect(cubit.state.phase, MedicalDocumentFlowPhase.selecting);
    expect(cubit.state.remoteDocument, isNull);
    expect(pending.value, isNull);
  });

  test(
    'does not restore a pending flow after cancelling during upload',
    () async {
      final repository = _DelayedAnalyzeMedicalDocumentsRepository();
      final pending = _MemoryPendingDataSource();
      final cubit = _buildCubit(repository, pending);
      addTearDown(cubit.close);

      final upload = cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
      );
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.phase, MedicalDocumentFlowPhase.uploading);

      await cubit.discardCurrentFlow();
      repository.analyzeCompleter.complete(
        _document(MedicalDocumentStatus.analyzing),
      );
      await upload;

      expect(cubit.state.phase, MedicalDocumentFlowPhase.selecting);
      expect(cubit.pendingFlow, isNull);
      expect(repository.getResponses, isEmpty);
    },
  );

  test('sends the selected reason when rejecting an AI review', () async {
    final repository = _FakeMedicalDocumentsRepository(
      analyzeResponse: _document(MedicalDocumentStatus.analyzing),
      getResponses: [_document(MedicalDocumentStatus.reviewPending)],
      reviewResponse: _document(MedicalDocumentStatus.rejected, version: 2),
    );
    final cubit = _buildCubit(repository, _MemoryPendingDataSource());
    addTearDown(cubit.close);

    await cubit.startAnalysis(
      file: file,
      animalIds: const [animal1Id, animal2Id],
    );
    final emittedPhases = <MedicalDocumentFlowPhase>[];
    final subscription = cubit.stream.listen(
      (state) => emittedPhases.add(state.phase),
    );
    addTearDown(subscription.cancel);
    await cubit.reject(reasonCode: 'OTHER', comment: 'La imagen está borrosa');

    expect(repository.lastReviewRequest?.rejectionReasonCode, 'OTHER');
    expect(
      repository.lastReviewRequest?.rejectionComment,
      'La imagen está borrosa',
    );
    expect(emittedPhases, contains(MedicalDocumentFlowPhase.rejecting));
    expect(emittedPhases, isNot(contains(MedicalDocumentFlowPhase.submitting)));
    expect(cubit.state.phase, MedicalDocumentFlowPhase.rejected);
  });

  test('discards a review without exposing the submitting phase', () async {
    final repository = _FakeMedicalDocumentsRepository(
      analyzeResponse: _document(MedicalDocumentStatus.analyzing),
      getResponses: [_document(MedicalDocumentStatus.reviewPending)],
      reviewResponse: _document(MedicalDocumentStatus.rejected, version: 2),
    );
    final pending = _MemoryPendingDataSource();
    final cubit = _buildCubit(repository, pending);
    addTearDown(cubit.close);

    await cubit.startAnalysis(
      file: file,
      animalIds: const [animal1Id, animal2Id],
    );
    final emittedPhases = <MedicalDocumentFlowPhase>[];
    final subscription = cubit.stream.listen(
      (state) => emittedPhases.add(state.phase),
    );
    addTearDown(subscription.cancel);

    final discarded = await cubit.discardCurrentFlow(
      showSubmittingState: false,
      resetStateAfterDiscard: false,
    );

    expect(discarded, isTrue);
    expect(repository.lastReviewRequest, isNull);
    expect(emittedPhases, isNot(contains(MedicalDocumentFlowPhase.submitting)));
    expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
    expect(pending.value, isNull);
  });

  test(
    'keeps the pending id after a polling error and resumes with GET',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: const [],
      );
      final pending = _MemoryPendingDataSource();
      final cubit = _buildCubit(repository, pending);
      addTearDown(cubit.close);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
      );

      expect(cubit.state.phase, MedicalDocumentFlowPhase.pollingPaused);
      expect(pending.value?.documentId, 'document-1');

      repository.getResponses.add(
        _document(MedicalDocumentStatus.reviewPending),
      );
      await cubit.resumePolling();

      expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
      expect(repository.analyzeCalls, 1);
    },
  );

  test('restores a persisted flow with GET without uploading again', () async {
    final repository = _FakeMedicalDocumentsRepository(
      analyzeResponse: _document(MedicalDocumentStatus.analyzing),
      getResponses: [_document(MedicalDocumentStatus.reviewPending)],
    );
    final pending = _MemoryPendingDataSource()
      ..value = PendingMedicalDocumentFlow(
        documentId: 'document-1',
        animalIds: const [animal1Id, animal2Id],
        startedAt: DateTime.utc(2026, 8, 8),
        requestedCategory: MedicalDocumentCategory.prescription,
      );
    final cubit = _buildCubit(repository, pending);
    addTearDown(cubit.close);

    final restored = await cubit.resumePending();

    expect(restored, isTrue);
    expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
    expect(cubit.state.animalIds, const [animal1Id, animal2Id]);
    expect(repository.analyzeCalls, 0);
  });

  test('keeps a failed flow until the user explicitly resets it', () async {
    final repository = _FakeMedicalDocumentsRepository(
      analyzeResponse: _document(MedicalDocumentStatus.analyzing),
      getResponses: [_document(MedicalDocumentStatus.failed)],
    );
    final pending = _MemoryPendingDataSource();
    final cubit = _buildCubit(repository, pending);
    addTearDown(cubit.close);

    await cubit.startAnalysis(
      file: file,
      animalIds: const [animal1Id, animal2Id],
    );

    expect(cubit.state.phase, MedicalDocumentFlowPhase.failed);
    expect(pending.value?.documentId, 'document-1');

    await cubit.reset();
    expect(pending.value, isNull);
  });

  for (final finalCategory in MedicalDocumentCategory.values.where(
    (category) => category != MedicalDocumentCategory.other,
  )) {
    test(
      'keeps the $finalCategory review UI and sends OTHER as document type',
      () async {
        final repository = _FakeMedicalDocumentsRepository(
          analyzeResponse: _document(MedicalDocumentStatus.analyzing),
          getResponses: [_unclassifiedDocument()],
          reviewResponse: _document(MedicalDocumentStatus.accepted, version: 2),
        );
        final cubit = _buildCubit(repository, _MemoryPendingDataSource());
        addTearDown(cubit.close);

        await cubit.startAnalysis(
          file: file,
          animalIds: const [animal1Id, animal2Id],
          requestedCategory: finalCategory,
        );

        expect(cubit.state.remoteDocument?.detectedCategories, isEmpty);
        expect(cubit.state.remoteDocument?.primaryDetectedCategory, isNull);
        expect(
          cubit.state.remoteDocument?.classificationOutcome,
          MedicalDocumentClassificationOutcome.unclassified,
        );
        expect(
          cubit.state.selectedFinalCategory,
          MedicalDocumentCategory.other,
        );
        expect(
          cubit.state.draftExtraction?.documentType,
          MedicalDocumentCategory.other,
        );
        cubit.selectFinalCategory(finalCategory);
        expect(
          cubit.state.draftExtraction?.documentType,
          MedicalDocumentCategory.other,
        );

        await cubit.accept();

        final request = repository.lastReviewRequest!;
        expect(request.finalCategory, finalCategory);
        expect(
          request.validatedExtraction?.documentType,
          MedicalDocumentCategory.other,
        );
        expect(
          request.validatedExtraction?.summary,
          'Contenido no clasificado',
        );
      },
    );
  }

  test('refreshes the latest version when rejection conflicts', () async {
    final repository = _FakeMedicalDocumentsRepository(
      analyzeResponse: _document(MedicalDocumentStatus.analyzing),
      getResponses: [
        _document(MedicalDocumentStatus.reviewPending),
        _document(MedicalDocumentStatus.reviewPending, version: 5),
      ],
      reviewError: const ApiException(
        statusCode: 409,
        message: 'Version conflict',
      ),
    );
    final pending = _MemoryPendingDataSource();
    final cubit = _buildCubit(repository, pending);
    addTearDown(cubit.close);

    await cubit.startAnalysis(
      file: file,
      animalIds: const [animal1Id, animal2Id],
    );
    await cubit.reject(reasonCode: 'WRONG_ANIMAL');

    expect(cubit.state.phase, MedicalDocumentFlowPhase.reviewing);
    expect(cubit.state.remoteDocument?.version, 5);
    expect(cubit.state.versionConflict, isTrue);
    expect(pending.value?.documentId, 'document-1');
  });

  test(
    'keeps multiple category extractions separate when accepting one',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [_multipleDocument()],
        reviewResponse: _document(MedicalDocumentStatus.accepted, version: 2),
      );
      final cubit = _buildCubit(repository, _MemoryPendingDataSource());
      addTearDown(cubit.close);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
      );
      expect(cubit.state.remoteDocument?.detectedCategories, hasLength(2));

      cubit.selectFinalCategory(MedicalDocumentCategory.vaccinationCard);
      cubit.useExtractionCategory(MedicalDocumentCategory.vaccinationCard);
      await cubit.accept();

      final extraction = repository.lastReviewRequest?.validatedExtraction;
      expect(
        repository.lastReviewRequest?.finalCategory,
        MedicalDocumentCategory.vaccinationCard,
      );
      expect(extraction?.vaccinations, hasLength(1));
      expect(extraction?.medications, isEmpty);
      expect(extraction?.clinicalHistory, isNull);
    },
  );

  test(
    'preserves backend content when the final category is different',
    () async {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [_mismatchedVaccinationDocument()],
        reviewResponse: _document(MedicalDocumentStatus.accepted, version: 2),
      );
      final cubit = _buildCubit(repository, _MemoryPendingDataSource());
      addTearDown(cubit.close);

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
        requestedCategory: MedicalDocumentCategory.clinicalHistory,
      );
      cubit.selectFinalCategory(MedicalDocumentCategory.clinicalHistory);

      final draft = cubit.state.draftExtraction!;
      expect(draft.documentType, MedicalDocumentCategory.vaccinationCard);
      expect(draft.vaccinations, hasLength(1));
      expect(draft.patient?.name, 'Chuleta');
      expect(draft.additionalFields, isEmpty);
      expect(draft.warnings, isNotEmpty);

      await cubit.accept();

      final request = repository.lastReviewRequest!;
      expect(request.finalCategory, MedicalDocumentCategory.clinicalHistory);
      expect(
        request.validatedExtraction?.documentType,
        MedicalDocumentCategory.vaccinationCard,
      );
      expect(request.validatedExtraction?.vaccinations, hasLength(1));
      expect(request.validatedExtraction?.additionalFields, isEmpty);
      expect(request.validatedExtraction?.warnings, isNotEmpty);
    },
  );

  test('keeps structured blocks across category overrides', () async {
    final cases =
        <
          ({
            MedicalDocumentCategory detected,
            MedicalDocumentCategory selected,
            MedicalDocumentExtractionEntity extraction,
            String preservedKey,
          })
        >[
          (
            detected: MedicalDocumentCategory.prescription,
            selected: MedicalDocumentCategory.other,
            extraction: const MedicalDocumentExtractionEntity(
              documentType: MedicalDocumentCategory.prescription,
              diagnoses: [
                MedicalDocumentItemEntity(
                  id: 'diagnosis-1',
                  fields: {'name': 'Otitis'},
                ),
              ],
              medications: [
                MedicalDocumentItemEntity(
                  id: 'medication-1',
                  fields: {'name': 'Medication A', 'dose': '5 ml'},
                ),
              ],
            ),
            preservedKey: 'medications',
          ),
          (
            detected: MedicalDocumentCategory.clinicalHistory,
            selected: MedicalDocumentCategory.vaccinationCard,
            extraction: const MedicalDocumentExtractionEntity(
              documentType: MedicalDocumentCategory.clinicalHistory,
              clinicalHistory: {'reasonForConsultation': 'Annual control'},
              diagnosticResults: [
                MedicalDocumentItemEntity(
                  id: 'result-1',
                  fields: {'test': 'CBC', 'result': 'Normal'},
                ),
              ],
            ),
            preservedKey: 'clinicalHistory',
          ),
          (
            detected: MedicalDocumentCategory.medicalOrder,
            selected: MedicalDocumentCategory.referral,
            extraction: const MedicalDocumentExtractionEntity(
              documentType: MedicalDocumentCategory.medicalOrder,
              medicalOrders: [
                MedicalDocumentItemEntity(
                  id: 'order-1',
                  fields: {'procedure': 'Ultrasound'},
                ),
              ],
            ),
            preservedKey: 'medicalOrders',
          ),
          (
            detected: MedicalDocumentCategory.referral,
            selected: MedicalDocumentCategory.prescription,
            extraction: const MedicalDocumentExtractionEntity(
              documentType: MedicalDocumentCategory.referral,
              referral: {'destination': 'Cardiology'},
            ),
            preservedKey: 'referral',
          ),
        ];

    for (final testCase in cases) {
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [
          _mismatchedDocument(
            detected: testCase.detected,
            selected: testCase.selected,
            extraction: testCase.extraction,
          ),
        ],
      );
      final cubit = _buildCubit(repository, _MemoryPendingDataSource());

      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
        requestedCategory: testCase.selected,
      );
      cubit.selectFinalCategory(testCase.selected);

      final draft = cubit.state.draftExtraction!;
      expect(draft.documentType, testCase.detected);
      final isPreserved = switch (testCase.preservedKey) {
        'medications' => draft.medications.isNotEmpty,
        'clinicalHistory' => draft.clinicalHistory != null,
        'medicalOrders' => draft.medicalOrders.isNotEmpty,
        'referral' => draft.referral != null,
        _ => false,
      };
      expect(
        isPreserved,
        isTrue,
        reason:
            '${testCase.detected.wireValue} -> '
            '${testCase.selected.wireValue}',
      );
      await cubit.close();
    }
  });

  test(
    'archives diagnostic narrative under laboratory without changing it',
    () async {
      const extraction = MedicalDocumentExtractionEntity(
        documentType: MedicalDocumentCategory.diagnosticImage,
        reportedSummary: 'Resumen escrito',
        reportedRecommendations: 'Control posterior',
        reportedObservations: 'Estudio dinámico',
        diagnosticImages: [
          MedicalDocumentItemEntity(
            id: 'image-1',
            confidence: 0.9,
            fields: {
              'name': 'Ecografía',
              'reportedTechnique': 'Sonda de 9 MHz',
              'reportedFindings': 'Hallazgos por órgano',
              'reportedConclusion': 'Conclusión escrita',
              'reportedDiagnosis': 'Diagnóstico escrito',
            },
          ),
        ],
        additionalFields: {'otherDocumentField': 'Conservar'},
      );
      final repository = _FakeMedicalDocumentsRepository(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: [
          _mismatchedDocument(
            detected: MedicalDocumentCategory.diagnosticImage,
            selected: MedicalDocumentCategory.laboratoryResult,
            extraction: extraction,
          ),
        ],
        reviewResponse: _document(MedicalDocumentStatus.accepted, version: 2),
      );
      final cubit = _buildCubit(repository, _MemoryPendingDataSource());
      addTearDown(cubit.close);
      await cubit.startAnalysis(
        file: file,
        animalIds: const [animal1Id, animal2Id],
      );
      final draft = cubit.state.draftExtraction;
      cubit.selectFinalCategory(MedicalDocumentCategory.laboratoryResult);
      expect(cubit.state.draftExtraction, same(draft));
      expect(
        cubit.state.draftExtraction?.documentType,
        MedicalDocumentCategory.diagnosticImage,
      );
      expect(cubit.state.assignmentsByAnimalId[animal1Id], ['image-1']);
      await cubit.accept();
      final reviewed = repository.lastReviewRequest!;
      expect(reviewed.finalCategory, MedicalDocumentCategory.laboratoryResult);
      expect(reviewed.validatedExtraction, same(draft));
      expect(
        reviewed.validatedExtraction?.diagnosticImages.single.reportedFindings,
        'Hallazgos por órgano',
      );
      expect(reviewed.validatedExtraction?.laboratoryResults, isEmpty);
      expect(reviewed.validatedExtraction?.additionalFields, {
        'otherDocumentField': 'Conservar',
      });
    },
  );
}

MedicalDocumentFlowCubit _buildCubit(
  _FakeMedicalDocumentsRepository repository,
  _MemoryPendingDataSource pending,
) {
  return MedicalDocumentFlowCubit(
    analyzeUseCase: AnalyzeMedicalDocumentUseCase(repository),
    getDocumentUseCase: GetMedicalDocumentUseCase(repository),
    reviewUseCase: ReviewMedicalDocumentUseCase(repository),
    pendingLocalDataSource: pending,
    pollDelay: (_) async {},
  );
}

MedicalDocumentEntity _document(
  MedicalDocumentStatus status, {
  int version = 1,
}) {
  const extraction = MedicalDocumentExtractionEntity(
    documentType: MedicalDocumentCategory.prescription,
    summary: 'Fórmula veterinaria',
    diagnoses: [
      MedicalDocumentItemEntity(
        id: 'diagnosis-1',
        fields: {'name': 'Pancreatitis'},
      ),
    ],
    medications: [
      MedicalDocumentItemEntity(
        id: 'medication-1',
        fields: {'name': 'ProtectionPets', 'route': 'oral'},
      ),
    ],
  );
  return MedicalDocumentEntity(
    id: 'document-1',
    animalIds: const [animal1Id, animal2Id],
    originalFileName: 'formula.pdf',
    mimeType: 'application/pdf',
    fileSize: 2048,
    status: status,
    requestedCategory: MedicalDocumentCategory.prescription,
    primaryDetectedCategory: MedicalDocumentCategory.prescription,
    classificationOutcome: MedicalDocumentClassificationOutcome.match,
    extractionsByCategory: const {
      MedicalDocumentCategory.prescription: extraction,
    },
    finalCategory: status == MedicalDocumentStatus.accepted
        ? MedicalDocumentCategory.prescription
        : null,
    validatedExtraction: status == MedicalDocumentStatus.accepted
        ? extraction
        : null,
    version: version,
  );
}

MedicalDocumentEntity _unclassifiedDocument() {
  return const MedicalDocumentEntity(
    id: 'document-1',
    animalIds: [animal1Id, animal2Id],
    originalFileName: 'menu.pdf',
    mimeType: 'application/pdf',
    fileSize: 2048,
    status: MedicalDocumentStatus.reviewPending,
    requestedCategory: MedicalDocumentCategory.prescription,
    classificationOutcome: MedicalDocumentClassificationOutcome.unclassified,
    extractionsByCategory: {
      MedicalDocumentCategory.other: MedicalDocumentExtractionEntity(
        documentType: MedicalDocumentCategory.other,
        summary: 'Contenido no clasificado',
      ),
    },
    version: 1,
  );
}

MedicalDocumentEntity _multipleDocument() {
  return const MedicalDocumentEntity(
    id: 'document-1',
    animalIds: [animal1Id, animal2Id],
    originalFileName: 'historia-vacunas.pdf',
    mimeType: 'application/pdf',
    fileSize: 2048,
    status: MedicalDocumentStatus.reviewPending,
    primaryDetectedCategory: MedicalDocumentCategory.clinicalHistory,
    detectedCategories: [
      DetectedMedicalDocumentCategoryEntity(
        category: MedicalDocumentCategory.clinicalHistory,
      ),
      DetectedMedicalDocumentCategoryEntity(
        category: MedicalDocumentCategory.vaccinationCard,
      ),
    ],
    classificationOutcome: MedicalDocumentClassificationOutcome.multiple,
    extractionsByCategory: {
      MedicalDocumentCategory.clinicalHistory: MedicalDocumentExtractionEntity(
        documentType: MedicalDocumentCategory.clinicalHistory,
        clinicalHistory: {'reasonForConsultation': 'Control'},
      ),
      MedicalDocumentCategory.vaccinationCard: MedicalDocumentExtractionEntity(
        documentType: MedicalDocumentCategory.vaccinationCard,
        vaccinations: [
          MedicalDocumentItemEntity(
            id: 'vaccination-1',
            fields: {'name': 'Rabies'},
          ),
        ],
      ),
    },
    version: 1,
  );
}

MedicalDocumentEntity _mismatchedVaccinationDocument() {
  return const MedicalDocumentEntity(
    id: 'document-1',
    animalIds: [animal1Id, animal2Id],
    originalFileName: 'vaccination-record.pdf',
    mimeType: 'application/pdf',
    fileSize: 2048,
    status: MedicalDocumentStatus.reviewPending,
    requestedCategory: MedicalDocumentCategory.clinicalHistory,
    primaryDetectedCategory: MedicalDocumentCategory.vaccinationCard,
    detectedCategories: [
      DetectedMedicalDocumentCategoryEntity(
        category: MedicalDocumentCategory.vaccinationCard,
      ),
    ],
    classificationOutcome: MedicalDocumentClassificationOutcome.mismatch,
    extractionsByCategory: {
      MedicalDocumentCategory.clinicalHistory: MedicalDocumentExtractionEntity(
        documentType: MedicalDocumentCategory.clinicalHistory,
      ),
      MedicalDocumentCategory.vaccinationCard: MedicalDocumentExtractionEntity(
        documentType: MedicalDocumentCategory.vaccinationCard,
        patient: MedicalDocumentPatientEntity(
          name: 'Chuleta',
          species: 'Canine',
        ),
        vaccinations: [
          MedicalDocumentItemEntity(
            id: 'vaccination-1',
            confidence: 0.869140625,
            source: MedicalDocumentSourceEntity(
              page: 1,
              text: 'Vaccination row',
            ),
            fields: {
              'name': 'Canine Combination',
              'applicationDate': 'February 23, 2023',
              'manufacturer': 'Nobivac',
              'route': 'INTRANASAL',
            },
          ),
        ],
        warnings: ['Do not display or persist'],
      ),
    },
    version: 1,
  );
}

MedicalDocumentEntity _mismatchedDocument({
  required MedicalDocumentCategory detected,
  required MedicalDocumentCategory selected,
  required MedicalDocumentExtractionEntity extraction,
}) {
  return MedicalDocumentEntity(
    id: 'document-1',
    animalIds: const [animal1Id, animal2Id],
    originalFileName: 'mismatched-document.pdf',
    mimeType: 'application/pdf',
    fileSize: 2048,
    status: MedicalDocumentStatus.reviewPending,
    requestedCategory: selected,
    primaryDetectedCategory: detected,
    detectedCategories: [
      DetectedMedicalDocumentCategoryEntity(category: detected),
    ],
    classificationOutcome: MedicalDocumentClassificationOutcome.mismatch,
    extractionsByCategory: {
      selected: MedicalDocumentExtractionEntity.empty(selected),
      detected: extraction,
    },
    version: 1,
  );
}

class _FakeMedicalDocumentsRepository implements MedicalDocumentsRepository {
  @override
  Future<MedicalDocumentEntity> setVaccinationReminderEnabled(
    String documentId,
    String vaccinationId, {
    required int documentVersion,
    required bool enabled,
  }) => throw UnimplementedError();

  @override
  void invalidateAnimals(Iterable<String> animalIds) {}

  final MedicalDocumentEntity analyzeResponse;
  final List<MedicalDocumentEntity> getResponses;
  final MedicalDocumentEntity? reviewResponse;
  final Object? reviewError;
  ReviewMedicalDocumentRequest? lastReviewRequest;
  AnalyzeMedicalDocumentRequest? lastAnalyzeRequest;
  int analyzeCalls = 0;

  _FakeMedicalDocumentsRepository({
    required this.analyzeResponse,
    required List<MedicalDocumentEntity> getResponses,
    this.reviewResponse,
    this.reviewError,
  }) : getResponses = [...getResponses];

  @override
  void clearCache() {}

  @override
  Future<MedicalFieldCatalog> getFieldCatalog({
    required MedicalDocumentCategory category,
    String locale = 'es-CO',
  }) => throw UnimplementedError();

  @override
  Future<MedicalDocumentEntity> analyze(
    AnalyzeMedicalDocumentRequest request,
  ) async {
    analyzeCalls++;
    lastAnalyzeRequest = request;
    return analyzeResponse;
  }

  @override
  Future<MedicalDocumentEntity> analyzeReplacement(
    String documentId,
    AnalyzeMedicalDocumentReplacementRequest request,
  ) => throw UnimplementedError();

  @override
  Future<MedicalDocumentEntity> getById(String documentId) async {
    if (getResponses.isEmpty) throw StateError('No GET response configured');
    return getResponses.removeAt(0);
  }

  @override
  Future<List<MedicalDocumentEntity>> getRelatedDocuments(String documentId) =>
      throw UnimplementedError();

  @override
  Future<List<MedicalDocumentRejectionReasonEntity>>
  getRejectionReasons() async => const [];

  @override
  Future<void> submitAiFeedback(MedicalDocumentAiFeedback feedback) async {}

  @override
  Future<MedicalDocumentEntity> review(
    String documentId,
    ReviewMedicalDocumentRequest request,
  ) async {
    lastReviewRequest = request;
    if (reviewError != null) throw reviewError!;
    return reviewResponse!;
  }

  @override
  Future<List<MedicalDocumentEntity>> reviewReplacement(
    String documentId,
    ReviewMedicalDocumentReplacementRequest request,
  ) => throw UnimplementedError();

  @override
  Future<List<MedicalDocumentEntity>> getByAnimal(
    String animalId, {
    MedicalDocumentCategory? category,
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<Uri> getDownloadUri(String documentId) async =>
      Uri.parse('https://example.test/original');

  @override
  Future<void> deleteDocument(
    String animalId,
    String documentId,
    int documentVersion,
  ) => throw UnimplementedError();
}

class _DelayedAnalyzeMedicalDocumentsRepository
    extends _FakeMedicalDocumentsRepository {
  final analyzeCompleter = Completer<MedicalDocumentEntity>();

  _DelayedAnalyzeMedicalDocumentsRepository()
    : super(
        analyzeResponse: _document(MedicalDocumentStatus.analyzing),
        getResponses: const [],
      );

  @override
  Future<MedicalDocumentEntity> analyze(AnalyzeMedicalDocumentRequest request) {
    analyzeCalls++;
    lastAnalyzeRequest = request;
    return analyzeCompleter.future;
  }
}

class _MemoryPendingDataSource
    implements PendingMedicalDocumentLocalDataSource {
  PendingMedicalDocumentFlow? value;

  @override
  Future<void> save(PendingMedicalDocumentFlow flow) async => value = flow;

  @override
  PendingMedicalDocumentFlow? read() => value;

  @override
  Future<void> clear() async => value = null;
}
