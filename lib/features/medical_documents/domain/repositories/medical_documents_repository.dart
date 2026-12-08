import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_ai_feedback.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_requests.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_rejection_reason.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_field_catalog.dart';

abstract interface class MedicalDocumentsRepository {
  Future<MedicalDocumentEntity> setVaccinationReminderEnabled(
    String documentId,
    String vaccinationId, {
    required int documentVersion,
    required bool enabled,
  });

  Future<MedicalFieldCatalog> getFieldCatalog({
    required MedicalDocumentCategory category,
    String locale = 'es-CO',
  });

  Future<MedicalDocumentEntity> analyze(AnalyzeMedicalDocumentRequest request);

  Future<MedicalDocumentEntity> analyzeReplacement(
    String documentId,
    AnalyzeMedicalDocumentReplacementRequest request,
  );

  Future<MedicalDocumentEntity> getById(String documentId);

  Future<List<MedicalDocumentEntity>> getRelatedDocuments(String documentId);

  Future<List<MedicalDocumentRejectionReasonEntity>> getRejectionReasons();

  Future<void> submitAiFeedback(MedicalDocumentAiFeedback feedback);

  Future<MedicalDocumentEntity> review(
    String documentId,
    ReviewMedicalDocumentRequest request,
  );

  Future<List<MedicalDocumentEntity>> reviewReplacement(
    String documentId,
    ReviewMedicalDocumentReplacementRequest request,
  );

  Future<List<MedicalDocumentEntity>> getByAnimal(
    String animalId, {
    MedicalDocumentCategory? category,
    bool forceRefresh = false,
  });

  void clearCache();

  void invalidateAnimals(Iterable<String> animalIds);

  Future<Uri> getDownloadUri(String documentId);

  Future<void> deleteDocument(
    String animalId,
    String documentId,
    int documentVersion,
  );
}
