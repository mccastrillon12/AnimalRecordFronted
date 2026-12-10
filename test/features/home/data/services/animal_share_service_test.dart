import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/features/home/data/services/animal_share_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

void main() {
  test(
    'updates privacy through the endpoint that issues a separate link',
    () async {
      const url = 'https://example.com/shared/Brownie';
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              requests.add(request);
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: request,
                  statusCode: 200,
                  data: {'url': url, 'showPhone': true, 'showEmail': false},
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);
      final service = AnimalShareService(ApiClient(dio: dio, logger: Logger()));

      final settings = await service.update(
        'animal-1',
        showPhone: true,
        showEmail: false,
      );

      expect(requests.map((request) => request.method), ['PUT']);
      expect(requests.map((request) => request.path).toSet(), {
        '/animals/animal-1/share',
      });
      expect(requests.first.data, {'showPhone': true, 'showEmail': false});
      expect(settings.url, url);
      expect(settings.showPhone, isTrue);
      expect(settings.showEmail, isFalse);
    },
  );
}
