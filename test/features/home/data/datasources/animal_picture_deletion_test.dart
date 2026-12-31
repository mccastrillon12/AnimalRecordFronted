import 'package:animal_record/core/errors/failure.dart';
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/features/home/data/datasources/animal_remote_datasource.dart';
import 'package:animal_record/features/home/data/repositories/animal_repository_impl.dart';
import 'package:animal_record/features/home/domain/services/animal_write_access.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

class _WriteAccess implements AnimalWriteAccess {
  @override
  Future<void> ensureWritable(Iterable<String> animalIds) async {
    expect(animalIds, ['animal-1']);
  }
}

void main() {
  for (final status in [204, 200, 403, 409]) {
    test('envía DELETE sin cuerpo y procesa HTTP $status', () async {
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              requests.add(request);
              final response = Response<void>(
                requestOptions: request,
                statusCode: status,
              );
              if (status >= 400) {
                handler.reject(
                  DioException.badResponse(
                    statusCode: status,
                    requestOptions: request,
                    response: response,
                  ),
                );
              } else {
                handler.resolve(response);
              }
            },
          ),
        );
      addTearDown(dio.close);
      final repository = AnimalRepositoryImpl(
        remoteDataSource: AnimalRemoteDataSourceImpl(
          apiClient: ApiClient(dio: dio, logger: Logger()),
        ),
        writeAccess: _WriteAccess(),
      );

      final result = await repository.deleteProfilePicture('animal-1');

      expect(requests.single.method, 'DELETE');
      expect(requests.single.path, '/animals/animal-1/profile-picture');
      expect(requests.single.data, isNull);
      if (status == 204) {
        expect(result, const Right<Failure, void>(null));
      } else {
        expect(
          result.swap().getOrElse(() => throw StateError('Expected a failure')),
          isA<ServerFailure>().having(
            (failure) => failure.statusCode,
            'statusCode',
            status,
          ),
        );
      }
    });
  }
}
