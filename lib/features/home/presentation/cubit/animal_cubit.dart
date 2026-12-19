import 'package:animal_record/features/home/domain/usecases/animal_history_usecases.dart';
import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:animal_record/core/errors/failure.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/entities/create_animal_params.dart';
import 'package:animal_record/features/home/domain/entities/update_animal_params.dart';
import 'package:animal_record/features/home/domain/usecases/create_animal_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/get_animals_by_owner_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/update_animal_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/delete_animal_picture_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/search_animals_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/upload_animal_picture_usecase.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';

class AnimalCubit extends Cubit<AnimalState> {
  final CreateAnimalUseCase createAnimalUseCase;
  final GetAnimalsByOwnerUseCase getAnimalsByOwnerUseCase;
  final GetAnimalByIdUseCase getAnimalByIdUseCase;
  final UpdateAnimalUseCase updateAnimalUseCase;
  final DeleteAnimalPictureUseCase deleteAnimalPictureUseCase;
  final SearchAnimalsUseCase searchAnimalsUseCase;
  final UploadAnimalPictureUseCase uploadAnimalPictureUseCase;
  final LoadHistoricalAnimalUseCase? historicalAnimalLoader;

  AnimalCubit({
    required this.createAnimalUseCase,
    required this.getAnimalsByOwnerUseCase,
    required this.getAnimalByIdUseCase,
    required this.updateAnimalUseCase,
    required this.deleteAnimalPictureUseCase,
    required this.searchAnimalsUseCase,
    required this.uploadAnimalPictureUseCase,
    this.historicalAnimalLoader,
  }) : super(AnimalInitial());

  /// Cached list so we can preserve it during create operations.
  List<AnimalEntity> _animals = [];

  /// The owner ID whose animals are currently loaded.
  String? _currentOwnerId;
  int _ownerLoadGeneration = 0;
  bool _ownerLoadInProgress = false;
  final _pictureDeletions = <String, Object>{};
  final _pictureConflicts = <String, ServerFailure>{};

  String? get currentOwnerId => _currentOwnerId;

  List<AnimalEntity> get animals => _animals;

  Future<void> refreshAnimals() async {
    final ownerId = _currentOwnerId;
    if (ownerId == null || _ownerLoadInProgress) return;
    await loadAnimals(ownerId, forceRefresh: true, silent: true);
  }

  Future<void> loadAnimals(
    String ownerId, {
    bool forceRefresh = false,
    bool silent = false,
  }) async {
    final sameOwner = _currentOwnerId == ownerId;
    if (!forceRefresh &&
        sameOwner &&
        (_ownerLoadInProgress || state is AnimalsLoaded)) {
      return;
    }

    final generation = ++_ownerLoadGeneration;
    _ownerLoadInProgress = true;
    if (!sameOwner) {
      _animals = [];
      _pictureDeletions.clear();
      _pictureConflicts.clear();
    }
    _currentOwnerId = ownerId;
    historicalAnimalLoader?.useAccount(ownerId);
    final preserveList = silent && sameOwner && state is AnimalsLoaded;
    if (!preserveList) emit(AnimalsLoading());

    final result = await getAnimalsByOwnerUseCase(ownerId);
    if (isClosed || generation != _ownerLoadGeneration) return;
    _ownerLoadInProgress = false;

    result.fold(
      (failure) {
        if (!preserveList) {
          emit(AnimalError(failure.message, existingAnimals: _animals));
        }
      },
      (animals) {
        _animals = _withCachedHistory(animals);
        emit(AnimalsLoaded(_animals));
        unawaited(_prefetchHistory(generation));
      },
    );
  }

  Future<void> searchAnimals(Map<String, dynamic> queryParams) async {
    emit(AnimalsLoading());

    // If an ownerId is set in the cubit, ensure we include it in the query so we only search their animals
    if (_currentOwnerId != null && !queryParams.containsKey('ownerId')) {
      queryParams['ownerId'] = _currentOwnerId;
    }

    final result = await searchAnimalsUseCase(queryParams);

    result.fold(
      (failure) {
        emit(AnimalError(failure.message, existingAnimals: _animals));
      },
      (animals) {
        _animals = _withCachedHistory(animals);
        emit(AnimalsLoaded(_animals));
        unawaited(_prefetchHistory(_ownerLoadGeneration));
      },
    );
  }

  Future<void> loadAnimalDetails(String animalId) async {
    if (_animals.any(
      (animal) => animal.id == animalId && animal.isHistorical,
    )) {
      return;
    }
    final generation = _ownerLoadGeneration;
    final result = await getAnimalByIdUseCase(animalId);
    if (isClosed || generation != _ownerLoadGeneration) return;

    result.fold(
      (failure) =>
          emit(AnimalError(failure.message, existingAnimals: _animals)),
      (animal) {
        _cacheAnimalDetails(animal);
        emit(AnimalsLoaded(_animals));
      },
    );
  }

  Future<void> createAnimal(CreateAnimalParams params) async {
    emit(AnimalCreating(existingAnimals: _animals));

    final result = await createAnimalUseCase(params);

    result.fold(
      (failure) =>
          emit(AnimalError(failure.message, existingAnimals: _animals)),
      (animal) {
        _animals = [..._animals, animal];
        emit(AnimalCreated(animal, allAnimals: _animals));
      },
    );
  }

  Future<void> updateAnimal(UpdateAnimalParams params) async {
    if (!_allowWrite(params.id)) return;
    emit(AnimalUpdating(existingAnimals: _animals));

    final result = await updateAnimalUseCase(params);

    result.fold(
      (failure) =>
          emit(AnimalError(failure.message, existingAnimals: _animals)),
      (updatedAnimal) async {
        if (_currentOwnerId != null) {
          // Re-fetch to guarantee we have all backend-generated fields (like code, image, etc.)
          // especially since the API might just return a success boolean.
          final fetchResult = await getAnimalsByOwnerUseCase(_currentOwnerId!);
          fetchResult.fold(
            (l) {
              // Fallback if re-fetch fails
              _animals = _animals
                  .map((a) => a.id == updatedAnimal.id ? updatedAnimal : a)
                  .toList();
              emit(AnimalUpdated(updatedAnimal, allAnimals: _animals));
            },
            (fetchedAnimals) {
              _animals = _withCachedHistory(fetchedAnimals);
              AnimalEntity realUpdated = updatedAnimal;
              try {
                realUpdated = _animals.firstWhere(
                  (a) => a.id == updatedAnimal.id,
                );
              } catch (_) {}

              emit(AnimalUpdated(realUpdated, allAnimals: _animals));
            },
          );
        } else {
          _animals = _animals
              .map((a) => a.id == updatedAnimal.id ? updatedAnimal : a)
              .toList();
          emit(AnimalUpdated(updatedAnimal, allAnimals: _animals));
        }
      },
    );
  }

  Future<Failure?> inactivateAnimal(UpdateAnimalParams params) async {
    if (!_allowWrite(params.id)) {
      return const ServerFailure('El animal es de solo lectura.');
    }
    final generation = _ownerLoadGeneration;
    final result = await updateAnimalUseCase(params);
    if (isClosed || generation != _ownerLoadGeneration) {
      return const ServerFailure('La sesión cambió. Vuelve a abrir la ficha.');
    }
    return result.fold(
      (failure) async {
        if (failure is ServerFailure && failure.statusCode == 409) {
          await loadAnimalDetails(params.id);
        }
        return failure;
      },
      (saved) async {
        final cached = _animals
            .where((animal) => animal.id == saved.id && !animal.isHistorical)
            .firstOrNull;
        final updated = cached == null
            ? saved
            : saved.withOwnershipAccessFrom(cached);
        _animals = [
          for (final animal in _animals)
            if (identical(animal, cached)) updated else animal,
          if (cached == null) updated,
        ];
        emit(AnimalUpdated(updated, allAnimals: _animals));
        return null;
      },
    );
  }

  /// Uploads a profile picture for the given animal.
  ///
  /// The upload workflow is coordinated by [UploadAnimalPictureUseCase].
  Future<void> updateProfilePicture(String animalId, String imagePath) async {
    if (_pictureDeletions.containsKey(animalId) || !_allowWrite(animalId)) {
      return;
    }
    emit(AnimalPictureUploading(existingAnimals: _animals, animalId: animalId));

    try {
      final result = await uploadAnimalPictureUseCase(
        animalId: animalId,
        imagePath: imagePath,
      );

      await result.fold(
        (failure) async {
          emit(AnimalError(failure.message, existingAnimals: _animals));
        },
        (finalUrl) async {
          // Re-fetch animals to get the updated data.
          if (_currentOwnerId != null) {
            final fetchResult = await getAnimalsByOwnerUseCase(
              _currentOwnerId!,
            );
            fetchResult.fold(
              (failure) {
                // Preserve the previous fallback when the refresh fails.
                _updateAnimalPictureInList(animalId, finalUrl);
              },
              (fetchedAnimals) {
                _animals = _withCachedHistory(fetchedAnimals);
              },
            );
          } else {
            _updateAnimalPictureInList(animalId, finalUrl);
          }

          AnimalEntity updatedAnimal;
          try {
            updatedAnimal = _animals.firstWhere((a) => a.id == animalId);
          } catch (_) {
            _updateAnimalPictureInList(animalId, finalUrl);
            updatedAnimal = _animals.firstWhere((a) => a.id == animalId);
          }

          emit(AnimalPictureUploaded(updatedAnimal, allAnimals: _animals));
        },
      );
    } catch (e) {
      emit(
        AnimalError(
          'Error inesperado: ${e.toString()}.',
          existingAnimals: _animals,
        ),
      );
    }
  }

  Future<Failure?> deleteProfilePicture(AnimalEntity animal) async {
    final animalId = animal.id;
    if (!animal.canWrite || !_canWrite(animalId)) {
      return const ServerFailure(
        'Tu cuenta no tiene permiso para editar este animal.',
        statusCode: 403,
      );
    }
    final currentState = state;
    if (_pictureDeletions.containsKey(animalId) ||
        (currentState is AnimalPictureUploading &&
            currentState.animalId == animalId)) {
      return const ServerFailure('Ya hay un cambio de foto en curso.');
    }

    final request = Object();
    final ownerId = _currentOwnerId;
    _pictureDeletions[animalId] = request;
    emit(AnimalPictureUploading(existingAnimals: _animals, animalId: animalId));

    try {
      var failure =
          _pictureConflicts[animalId] ??
          (await deleteAnimalPictureUseCase(
            animalId,
          )).fold<Failure?>((failure) => failure, (_) => null);
      var pictureChanged = failure == null;
      if (isClosed || _pictureDeletions[animalId] != request) {
        return const ServerFailure(
          'La sesión cambió. Vuelve a abrir la ficha.',
        );
      }

      if (failure is ServerFailure && failure.statusCode == 409) {
        _pictureConflicts[animalId] = failure;
        final refreshed = await getAnimalByIdUseCase(animalId);
        if (isClosed || _pictureDeletions[animalId] != request) {
          return const ServerFailure(
            'La sesión cambió. Vuelve a abrir la ficha.',
          );
        }
        refreshed.fold<void>(
          (_) {
            failure = const ServerFailure(
              'No se pudo cargar la foto actual. Vuelve a abrir la ficha.',
              statusCode: 409,
            );
          },
          (current) {
            _cacheAnimalDetails(current);
            pictureChanged = true;
          },
        );
      } else if (failure == null) {
        if (!_animals.any(
          (item) => item.id == animalId && !item.isHistorical,
        )) {
          _cacheAnimalDetails(animal);
        }
        _updateAnimalPictureInList(animalId, null);
      }

      emit(AnimalsLoaded(_animals));
      if (pictureChanged && _ownerLoadInProgress && ownerId != null) {
        unawaited(loadAnimals(ownerId, forceRefresh: true, silent: true));
      }
      return failure;
    } catch (_) {
      if (!isClosed && _pictureDeletions[animalId] == request) {
        emit(AnimalsLoaded(_animals));
      }
      return const ServerFailure('No se pudo eliminar la foto.');
    } finally {
      if (_pictureDeletions[animalId] == request) {
        _pictureDeletions.remove(animalId);
      }
    }
  }

  void _cacheAnimalDetails(AnimalEntity animal) {
    _pictureConflicts.remove(animal.id);
    _animals = List.of(_animals);
    final index = _animals.indexWhere(
      (a) => a.id == animal.id && !a.isHistorical,
    );
    if (index == -1) {
      _animals.add(animal);
    } else {
      _animals[index] = animal.withOwnershipAccessFrom(_animals[index]);
    }
  }

  /// Helper to manually update the profilePictureUrl in the cached list.
  void _updateAnimalPictureInList(String animalId, String? url) {
    _animals = _animals.map((a) {
      if (a.id == animalId && !a.isHistorical) {
        return AnimalEntity(
          id: a.id,
          name: a.name,
          code: a.code,
          species: a.species,
          breed: a.breed,
          sex: a.sex,
          reproductiveStatus: a.reproductiveStatus,
          birthdate: a.birthdate,
          hasChip: a.hasChip,
          isAssociationMember: a.isAssociationMember,
          temperament: a.temperament,
          diagnosis: a.diagnosis,
          ownerId: a.ownerId,
          profilePictureUrl: url,
          weight: a.weight,
          colorAndMarkings: a.colorAndMarkings,
          allergies: a.allergies,
          housingType: a.housingType,
          purpose: a.purpose,
          feedingType: a.feedingType,
          birthType: a.birthType,
          birthCondition: a.birthCondition,
          otherDiagnosisDetail: a.otherDiagnosisDetail,
          isActive: a.isActive,
          deactivationReason: a.deactivationReason,
          deathDate: a.deathDate,
          transferStatus: a.transferStatus,
          readOnly: a.readOnly,
          ownershipHistory: a.ownershipHistory,
          identificationType: a.identificationType,
          identificationNumber: a.identificationNumber,
          registrationAssociations: a.registrationAssociations,
          isAdopted: a.isAdopted,
          adoptionSource: a.adoptionSource,
          adoptionPlaceName: a.adoptionPlaceName,
          unknownBirthDate: a.unknownBirthDate,
          approximateAgeMinMonths: a.approximateAgeMinMonths,
          approximateAgeMaxMonths: a.approximateAgeMaxMonths,
          nameHistory: a.nameHistory,
          ownerHistory: a.ownerHistory,
          createdAt: a.createdAt,
          updatedAt: a.updatedAt,
          ownerName: a.ownerName,
        );
      }
      return a;
    }).toList();
  }

  bool _canWrite(String animalId) {
    final matches = _animals.where((animal) => animal.id == animalId);
    return matches.isEmpty || matches.any((animal) => animal.canWrite);
  }

  bool _allowWrite(String animalId) {
    if (_canWrite(animalId)) return true;
    emit(
      AnimalError('El animal es de solo lectura.', existingAnimals: _animals),
    );
    return false;
  }

  List<AnimalEntity> _withCachedHistory(Iterable<AnimalEntity> animals) =>
      uniqueAnimalCards(animals).map((animal) {
        return historicalAnimalLoader?.cached(animal, includeEntries: false) ??
            animal;
      }).toList();

  Future<void> _prefetchHistory(int generation) async {
    final loader = historicalAnimalLoader;
    if (loader == null) return;
    final cards = _animals
        .where(
          (animal) => animal.isHistorical && animal.ownershipHistory != null,
        )
        .toList();
    var index = 0;
    Future<void> worker() async {
      while (!isClosed &&
          generation == _ownerLoadGeneration &&
          index < cards.length) {
        final card = cards[index++];
        try {
          final loaded = await loader(
            card,
            preloadPhoto: true,
            includeEntries: false,
          );
          if (isClosed || generation != _ownerLoadGeneration) return;
          _animals = _animals
              .map(
                (animal) =>
                    animal.cardKey == card.cardKey &&
                        animal.ownershipHistory?.publicationHash ==
                            loaded.ownershipHistory?.publicationHash
                    ? loaded
                    : animal,
              )
              .toList();
          // Do not interrupt an edit/upload in progress with a background read.
          if (state is AnimalsLoaded) emit(AnimalsLoaded(_animals));
        } catch (_) {
          // A failed prefetch can be retried when this particular card is opened.
        }
      }
    }

    await Future.wait(List.generate(cards.length.clamp(0, 3), (_) => worker()));
  }

  /// Resets to the loaded state with existing animals.
  void resetToLoaded() {
    emit(AnimalsLoaded(_animals));
  }

  /// Clears all cached data (call on logout).
  void reset() {
    ++_ownerLoadGeneration;
    _ownerLoadInProgress = false;
    _animals = [];
    _currentOwnerId = null;
    _pictureDeletions.clear();
    _pictureConflicts.clear();
    historicalAnimalLoader?.clear();
    emit(AnimalInitial());
  }
}
