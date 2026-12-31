import 'package:animal_record/features/home/domain/entities/animal_ownership.dart';
import 'package:animal_record/features/home/domain/usecases/animal_history_usecases.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

sealed class AnimalMedicalDocumentsState extends Equatable {
  const AnimalMedicalDocumentsState();
  @override
  List<Object?> get props => [];
}

class AnimalMedicalDocumentsInitial extends AnimalMedicalDocumentsState {}

class AnimalMedicalDocumentsLoading extends AnimalMedicalDocumentsState {}

class AnimalMedicalDocumentsLoaded extends AnimalMedicalDocumentsState {
  final MedicalDocumentCategory? category;
  final List<MedicalDocumentEntity> documents;
  const AnimalMedicalDocumentsLoaded(this.documents, {this.category});
  @override
  List<Object?> get props => [category, documents];
}

class AnimalMedicalDocumentsError extends AnimalMedicalDocumentsState {
  final String message;
  const AnimalMedicalDocumentsError(this.message);
  @override
  List<Object?> get props => [message];
}

class AnimalMedicalDocumentsCubit extends Cubit<AnimalMedicalDocumentsState> {
  final GetAnimalMedicalDocumentsUseCase getDocumentsUseCase;
  final GetHistoricalDocumentsUseCase? historicalDocumentsUseCase;
  AnimalOwnershipHistory? _history;
  bool _historical = false;
  String? _loadedAnimalId;
  MedicalDocumentCategory? _loadedCategory;
  int _loadGeneration = 0;

  AnimalMedicalDocumentsCubit({
    required this.getDocumentsUseCase,
    this.historicalDocumentsUseCase,
  }) : super(AnimalMedicalDocumentsInitial());

  AnimalMedicalDocumentsCubit.loaded({
    required this.getDocumentsUseCase,
    required String animalId,
    required AnimalMedicalDocumentsLoaded initial,
  }) : historicalDocumentsUseCase = null,
       _loadedAnimalId = animalId,
       _loadedCategory = initial.category,
       super(initial);

  Future<void> load(
    String animalId, {
    MedicalDocumentCategory? category,
    AnimalOwnershipHistory? history,
    bool historical = false,
  }) {
    if (_loadedAnimalId != animalId || history != null || historical) {
      _history = history;
      _historical = historical || history != null;
    }
    return _load(animalId, category: category, preserveExisting: false);
  }

  /// Refreshes the list after an accepted upload without replacing documents
  /// that are already visible for the same animal and category.
  Future<void> refreshAfterUpload(
    String animalId, {
    MedicalDocumentCategory? category,
  }) => _load(animalId, category: category, preserveExisting: true);

  Future<void> _load(
    String animalId, {
    required MedicalDocumentCategory? category,
    required bool preserveExisting,
  }) async {
    if (isClosed) return;
    final generation = ++_loadGeneration;

    final previousDocuments =
        preserveExisting &&
            _loadedAnimalId == animalId &&
            _loadedCategory == category &&
            state is AnimalMedicalDocumentsLoaded
        ? (state as AnimalMedicalDocumentsLoaded).documents
        : const <MedicalDocumentEntity>[];
    emit(AnimalMedicalDocumentsLoading());
    try {
      if (_historical && _history == null) {
        throw const FormatException(
          'No se encontró la publicación del expediente.',
        );
      }
      final history = _history;
      if (history != null) {
        final reader = historicalDocumentsUseCase;
        if (reader == null) throw StateError('Falta el lector de histórico.');
        final documents = await reader(history, category: category);
        if (isClosed || generation != _loadGeneration) return;
        _loadedAnimalId = animalId;
        _loadedCategory = category;
        emit(AnimalMedicalDocumentsLoaded(documents, category: category));
        return;
      }
      final fetchedDocuments = await getDocumentsUseCase(
        animalId,
        category: category,
        forceRefresh: preserveExisting,
      );
      if (isClosed || generation != _loadGeneration) return;

      final documents = preserveExisting
          ? _mergeDocuments(fetchedDocuments, previousDocuments)
          : fetchedDocuments;
      _loadedAnimalId = animalId;
      _loadedCategory = category;
      emit(AnimalMedicalDocumentsLoaded(documents, category: category));
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;

      emit(
        AnimalMedicalDocumentsError(
          error.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  List<MedicalDocumentEntity> _mergeDocuments(
    List<MedicalDocumentEntity> fetched,
    List<MedicalDocumentEntity> previous,
  ) {
    final fetchedIds = fetched.map((document) => document.id).toSet();
    return List.unmodifiable([
      ...fetched,
      for (final document in previous)
        if (!fetchedIds.contains(document.id)) document,
    ]);
  }
}
