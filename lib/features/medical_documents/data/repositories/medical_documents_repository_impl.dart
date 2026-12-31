import 'package:animal_record/features/home/domain/services/agenda_changes.dart';
import 'package:animal_record/features/medical_documents/data/datasources/medical_documents_remote_datasource.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_ai_feedback.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_requests.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_rejection_reason.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_field_catalog.dart';
import 'package:animal_record/features/medical_documents/domain/repositories/medical_documents_repository.dart';
import 'package:animal_record/features/medical_documents/domain/services/medical_document_write_access.dart';

class MedicalDocumentsRepositoryImpl implements MedicalDocumentsRepository {
  static const _fieldCatalogTtl = Duration(hours: 1);
  static const _fieldCatalogVersion = '1.2.0';

  final MedicalDocumentsRemoteDataSource remoteDataSource;
  final MedicalDocumentWriteAccess writeAccess;
  final void Function(Iterable<String>)? onClinicalHistoryAccepted;

  final Map<_MedicalDocumentsCacheKey, List<MedicalDocumentEntity>> _cache = {};
  final Map<_MedicalDocumentsCacheKey, Future<List<MedicalDocumentEntity>>>
  _inFlight = {};
  final Map<_MedicalDocumentsCacheKey, int> _cacheGenerations = {};
  int _cacheEpoch = 0;
  List<MedicalDocumentRejectionReasonEntity>? _rejectionReasons;
  Future<List<MedicalDocumentRejectionReasonEntity>>? _rejectionReasonsLoad;
  final Map<_MedicalFieldCatalogCacheKey, _CachedMedicalFieldCatalog>
  _fieldCatalogCache = {};
  final Map<_MedicalFieldCatalogCacheKey, Future<MedicalFieldCatalog>>
  _fieldCatalogInFlight = {};

  MedicalDocumentsRepositoryImpl({
    required this.remoteDataSource,
    required this.writeAccess,
    this.onClinicalHistoryAccepted,
  });

  @override
  Future<MedicalFieldCatalog> getFieldCatalog({
    required MedicalDocumentCategory category,
    String locale = 'es-CO',
  }) {
    final normalizedLocale = locale.trim().isEmpty ? 'es-CO' : locale.trim();
    final key = _MedicalFieldCatalogCacheKey(
      category,
      normalizedLocale,
      _fieldCatalogVersion,
    );
    final cached = _fieldCatalogCache[key];
    if (cached != null && !cached.isExpired(_fieldCatalogTtl)) {
      return Future.value(cached.catalog);
    }
    final pending = _fieldCatalogInFlight[key];
    if (pending != null) return pending;

    late final Future<MedicalFieldCatalog> request;
    request = remoteDataSource
        .getFieldCatalog(category: category, locale: normalizedLocale)
        .then((catalog) {
          if (catalog.catalogVersion == _fieldCatalogVersion) {
            _fieldCatalogCache[key] = _CachedMedicalFieldCatalog(
              catalog: catalog,
              cachedAt: DateTime.now(),
            );
          }
          return catalog;
        })
        .whenComplete(() {
          if (identical(_fieldCatalogInFlight[key], request)) {
            _fieldCatalogInFlight.remove(key);
          }
        });
    _fieldCatalogInFlight[key] = request;
    return request;
  }

  @override
  Future<MedicalDocumentEntity> analyze(
    AnalyzeMedicalDocumentRequest request,
  ) async {
    await writeAccess.ensureWritable(animalIds: request.animalIds);
    return remoteDataSource.analyze(request);
  }

  @override
  Future<MedicalDocumentEntity> analyzeReplacement(
    String documentId,
    AnalyzeMedicalDocumentReplacementRequest request,
  ) async {
    await writeAccess.ensureWritable(
      animalIds: request.animalIds,
      documentIds: [documentId],
    );
    return remoteDataSource.analyzeReplacement(documentId, request);
  }

  @override
  Future<MedicalDocumentEntity> getById(String documentId) =>
      remoteDataSource.getById(documentId);

  @override
  Future<MedicalDocumentEntity> setVaccinationReminderEnabled(
    String documentId,
    String vaccinationId, {
    required int documentVersion,
    required bool enabled,
  }) async {
    final document = await remoteDataSource.setVaccinationReminderEnabled(
      documentId,
      vaccinationId,
      documentVersion: documentVersion,
      enabled: enabled,
    );
    for (final animalId in document.animalIds) {
      _invalidateAnimal(animalId);
    }
    AgendaChanges.notify();
    return document;
  }

  @override
  Future<List<MedicalDocumentEntity>> getRelatedDocuments(String documentId) =>
      remoteDataSource.getRelatedDocuments(documentId);

  @override
  Future<List<MedicalDocumentRejectionReasonEntity>> getRejectionReasons() {
    final cached = _rejectionReasons;
    if (cached != null) return Future.value(cached);
    final pending = _rejectionReasonsLoad;
    if (pending != null) return pending;

    late final Future<List<MedicalDocumentRejectionReasonEntity>> request;
    request = remoteDataSource
        .getRejectionReasons()
        .then((reasons) {
          final immutable =
              List<MedicalDocumentRejectionReasonEntity>.unmodifiable(reasons);
          _rejectionReasons = immutable;
          return immutable;
        })
        .whenComplete(() {
          if (identical(_rejectionReasonsLoad, request)) {
            _rejectionReasonsLoad = null;
          }
        });
    _rejectionReasonsLoad = request;
    return request;
  }

  @override
  Future<void> submitAiFeedback(MedicalDocumentAiFeedback feedback) =>
      remoteDataSource.submitAiFeedback(feedback);

  @override
  Future<MedicalDocumentEntity> review(
    String documentId,
    ReviewMedicalDocumentRequest request,
  ) async {
    await writeAccess.ensureWritable(
      animalIds: request.assignments.map((assignment) => assignment.animalId),
      documentIds: [documentId],
    );
    final document = await remoteDataSource.review(documentId, request);
    if (document.status == MedicalDocumentStatus.accepted) {
      final affectedAnimalIds = {
        ...document.animalIds,
        ...request.assignments.map((assignment) => assignment.animalId),
      };
      if (document.finalCategory == MedicalDocumentCategory.clinicalHistory) {
        onClinicalHistoryAccepted?.call(affectedAnimalIds);
      }
      for (final animalId in affectedAnimalIds) {
        _invalidateAnimal(animalId);
      }
    }
    AgendaChanges.notify();
    return document;
  }

  @override
  Future<List<MedicalDocumentEntity>> reviewReplacement(
    String documentId,
    ReviewMedicalDocumentReplacementRequest request,
  ) async {
    await writeAccess.ensureWritable(
      animalIds: request.assignments.map((assignment) => assignment.animalId),
      documentIds: {
        documentId,
        request.candidateDocumentId,
        ...request.documentVersions.map((version) => version.documentId),
      },
    );
    final documents = await remoteDataSource.reviewReplacement(
      documentId,
      request,
    );
    if (request.decision == MedicalDocumentReviewDecision.accept) {
      final affectedAnimalIds = {
        ...documents.expand((document) => document.animalIds),
        ...request.assignments.map((assignment) => assignment.animalId),
      };
      for (final animalId in affectedAnimalIds) {
        _invalidateAnimal(animalId);
      }
    }
    AgendaChanges.notify();
    return List<MedicalDocumentEntity>.unmodifiable(documents);
  }

  @override
  Future<List<MedicalDocumentEntity>> getByAnimal(
    String animalId, {
    MedicalDocumentCategory? category,
    bool forceRefresh = false,
  }) {
    final key = _MedicalDocumentsCacheKey(animalId, category);
    final epoch = _cacheEpoch;
    if (!forceRefresh) {
      final cached = _cache[key];
      if (cached != null) return Future.value(cached);

      final pending = _inFlight[key];
      if (pending != null) return pending;
    }

    final generation = forceRefresh
        ? (_cacheGenerations[key] ?? 0) + 1
        : _cacheGenerations[key] ?? 0;
    _cacheGenerations[key] = generation;

    late final Future<List<MedicalDocumentEntity>> request;
    request = remoteDataSource
        .getByAnimal(animalId, category: category)
        .then<List<MedicalDocumentEntity>>((documents) {
          if (epoch != _cacheEpoch) {
            throw StateError('La consulta ya no pertenece al estado vigente.');
          }
          if (_cacheGenerations[key] != generation) {
            // A targeted ownership change refreshes the affected query without
            // cancelling documents being read for unrelated animals.
            return getByAnimal(animalId, category: category);
          }
          final immutableDocuments = List<MedicalDocumentEntity>.unmodifiable(
            documents,
          );
          if (_cacheGenerations[key] == generation) {
            _cache[key] = immutableDocuments;
          }
          return immutableDocuments;
        })
        .whenComplete(() {
          if (identical(_inFlight[key], request)) {
            _inFlight.remove(key);
          }
        });
    _inFlight[key] = request;
    return request;
  }

  @override
  void invalidateAnimals(Iterable<String> animalIds) {
    for (final animalId in animalIds.toSet()) {
      _invalidateAnimal(animalId);
    }
  }

  @override
  void clearCache() {
    ++_cacheEpoch;
    final keys = {..._cache.keys, ..._inFlight.keys};
    for (final key in keys) {
      _cacheGenerations[key] = (_cacheGenerations[key] ?? 0) + 1;
    }
    _cache.clear();
    _inFlight.clear();
    _rejectionReasons = null;
    _rejectionReasonsLoad = null;
    _fieldCatalogCache.clear();
    _fieldCatalogInFlight.clear();
  }

  @override
  Future<Uri> getDownloadUri(String documentId) =>
      remoteDataSource.getDownloadUri(documentId);

  @override
  Future<void> deleteDocument(
    String animalId,
    String documentId,
    int documentVersion,
  ) async {
    await writeAccess.ensureWritable(
      animalIds: [animalId],
      documentIds: [documentId],
    );
    await remoteDataSource.deleteDocument(
      animalId,
      documentId,
      documentVersion,
    );
    _invalidateAnimal(animalId);
  }

  void _invalidateAnimal(String animalId) {
    final keys = {
      ..._cache.keys.where((key) => key.animalId == animalId),
      ..._inFlight.keys.where((key) => key.animalId == animalId),
    };
    for (final key in keys) {
      _cacheGenerations[key] = (_cacheGenerations[key] ?? 0) + 1;
      _cache.remove(key);
      _inFlight.remove(key);
    }
  }
}

class _MedicalFieldCatalogCacheKey {
  final MedicalDocumentCategory category;
  final String locale;
  final String version;

  const _MedicalFieldCatalogCacheKey(this.category, this.locale, this.version);

  @override
  bool operator ==(Object other) =>
      other is _MedicalFieldCatalogCacheKey &&
      category == other.category &&
      locale == other.locale &&
      version == other.version;

  @override
  int get hashCode => Object.hash(category, locale, version);
}

class _CachedMedicalFieldCatalog {
  final MedicalFieldCatalog catalog;
  final DateTime cachedAt;

  const _CachedMedicalFieldCatalog({
    required this.catalog,
    required this.cachedAt,
  });

  bool isExpired(Duration ttl) => DateTime.now().difference(cachedAt) >= ttl;
}

class _MedicalDocumentsCacheKey {
  final String animalId;
  final MedicalDocumentCategory? category;

  const _MedicalDocumentsCacheKey(this.animalId, this.category);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _MedicalDocumentsCacheKey &&
          animalId == other.animalId &&
          category == other.category;

  @override
  int get hashCode => Object.hash(animalId, category);
}
