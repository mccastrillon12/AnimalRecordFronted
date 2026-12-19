import 'package:dartz/dartz.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/errors/failure.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/entities/create_animal_params.dart';
import 'package:animal_record/features/home/domain/entities/update_animal_params.dart';
import 'package:animal_record/features/home/domain/repositories/animal_repository.dart';
import 'package:animal_record/features/home/data/datasources/animal_remote_datasource.dart';
import 'package:animal_record/features/home/domain/services/animal_write_access.dart';

class AnimalRepositoryImpl implements AnimalRepository {
  final AnimalRemoteDataSource remoteDataSource;
  final AnimalWriteAccess writeAccess;
  final void Function(String)? onWeightChanged;

  AnimalRepositoryImpl({
    required this.remoteDataSource,
    required this.writeAccess,
    this.onWeightChanged,
  });

  @override
  Future<Either<Failure, AnimalEntity>> createAnimal(
    CreateAnimalParams params,
  ) async {
    try {
      final result = await remoteDataSource.createAnimal(params.toJson());
      return Right(result);
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }

  @override
  Future<Either<Failure, AnimalEntity>> updateAnimal(
    UpdateAnimalParams params,
  ) async {
    try {
      await writeAccess.ensureWritable([params.id]);
      final result = await remoteDataSource.updateAnimal(
        params.id,
        params.toJson(),
      );
      if (params.weight != null) onWeightChanged?.call(params.id);
      return Right(result);
    } on ApiException catch (error) {
      return Left(ServerFailure(error.message, statusCode: error.statusCode));
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }

  @override
  Future<Either<Failure, AnimalEntity>> getAnimalById(String id) async {
    try {
      final result = await remoteDataSource.getAnimalById(id);
      return Right(result);
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }

  @override
  Future<Either<Failure, List<AnimalEntity>>> getAnimalsByOwner(
    String ownerId,
  ) async {
    try {
      final result = await remoteDataSource.getAnimalsByOwner(ownerId);
      return Right(result);
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> getProfilePictureUploadUrl(
    String animalId,
    String mimeType,
    int fileSize,
  ) async {
    try {
      await writeAccess.ensureWritable([animalId]);
      final data = await remoteDataSource.getProfilePictureUploadUrl(
        animalId,
        mimeType,
        fileSize,
      );
      return Right(data);
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }

  @override
  Future<Either<Failure, void>> confirmProfilePicture(
    String animalId,
    String finalUrl,
  ) async {
    try {
      await writeAccess.ensureWritable([animalId]);
      await remoteDataSource.confirmProfilePicture(animalId, finalUrl);
      return const Right(null);
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }

  @override
  Future<Either<Failure, void>> deleteProfilePicture(String animalId) async {
    try {
      await writeAccess.ensureWritable([animalId]);
      await remoteDataSource.deleteProfilePicture(animalId);
      return const Right(null);
    } on ApiException catch (error) {
      final message = switch (error.statusCode) {
        403 => 'Tu cuenta no tiene permiso para editar este animal.',
        409 =>
          'La foto cambió. Revisa la foto actual antes de intentar de nuevo.',
        _ => error.message,
      };
      return Left(ServerFailure(message, statusCode: error.statusCode));
    } on AnimalReadOnlyException {
      return const Left(
        ServerFailure(
          'Tu cuenta no tiene permiso para editar este animal.',
          statusCode: 403,
        ),
      );
    } catch (error) {
      return Left(
        ServerFailure(error.toString().replaceFirst('Exception: ', '')),
      );
    }
  }

  @override
  Future<Either<Failure, List<AnimalEntity>>> searchAnimals(
    Map<String, dynamic> queryParams,
  ) async {
    try {
      final result = await remoteDataSource.searchAnimals(queryParams);
      return Right(result);
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return Left(ServerFailure(errorMsg));
    }
  }
}
