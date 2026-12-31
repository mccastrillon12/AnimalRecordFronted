import 'package:animal_record/core/errors/failure.dart';
import 'package:animal_record/features/home/domain/repositories/animal_repository.dart';
import 'package:dartz/dartz.dart';

class DeleteAnimalPictureUseCase {
  final AnimalRepository repository;

  DeleteAnimalPictureUseCase(this.repository);

  Future<Either<Failure, void>> call(String animalId) {
    return repository.deleteProfilePicture(animalId);
  }
}
