import 'package:animal_record/core/network/http_log_redactor.dart';
import 'package:animal_record/core/notifications/data/push_installation_registry.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const registration = {
    'provider': 'FCM',
    'platform': 'IOS',
    'token': 'test-token',
  };

  test(
    'replays an unconfirmed registration, then uses the revision for logout',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
      addTearDown(dio.close);
      final mutations = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final id = options.path.split('/').last;
            final key = options.headers['X-Installation-Key'] as String;
            expect(key, matches(RegExp(r'^[a-zA-Z0-9_-]{43}$')));
            expect(
              HttpLogRedactor.headers(options.headers)['X-Installation-Key'],
              '[redacted]',
            );
            expect(HttpLogRedactor.isSensitive(options), isTrue);
            Response<Map<String, dynamic>> response(
              int status, [
              Map<String, dynamic>? data,
            ]) => Response(
              requestOptions: options,
              statusCode: status,
              data: data,
            );
            Map<String, dynamic> state(int rev, String status) => {
              'installationId': id,
              'revision': rev,
              'state': status,
              'registeredToCurrentUser': status == 'ACTIVE',
            };

            if (options.method == 'GET') {
              return handler.resolve(
                mutations.isEmpty
                    ? response(404)
                    : response(200, state(1, 'ACTIVE')),
              );
            }
            mutations.add(options);
            if (mutations.length == 1) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
            }
            if (options.method == 'PUT') {
              return handler.resolve(response(200, state(1, 'ACTIVE')));
            }
            handler.resolve(response(200, state(2, 'DISABLED')));
          },
        ),
      );

      PushInstallationRegistry instance() =>
          PushInstallationRegistry(dio, storage);
      await expectLater(
        instance().reconcile(
          account: 'A',
          cancellation: CancelToken(),
          registration: registration,
        ),
        throwsA(isA<DioException>()),
      );
      await instance().reconcile(
        account: 'A',
        cancellation: CancelToken(),
        registration: registration,
      );
      await instance().reconcile(account: 'A', cancellation: CancelToken());
      expect(mutations.map((request) => request.method), [
        'PUT',
        'PUT',
        'DELETE',
      ]);
      expect(mutations[0].path, mutations[2].path);
      expect(
        mutations[0].headers['X-Installation-Key'],
        mutations[2].headers['X-Installation-Key'],
      );
      expect(mutations[0].headers['If-Match'], '"0"');
      expect(mutations[1].headers['If-Match'], '"0"');
      expect(
        mutations[0].headers['Idempotency-Key'],
        mutations[1].headers['Idempotency-Key'],
      );
      expect(mutations[0].data, mutations[1].data);
      expect(mutations[2].headers['If-Match'], '"1"');
      expect(
        mutations[2].headers['Idempotency-Key'],
        isNot(mutations[1].headers['Idempotency-Key']),
      );
    },
  );
}
