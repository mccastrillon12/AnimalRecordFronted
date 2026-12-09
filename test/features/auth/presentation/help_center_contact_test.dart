import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/feedback/custom_snackbar.dart';
import 'package:animal_record/features/auth/presentation/pages/help_center_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

void main() {
  testWidgets('contact retries reuse the key and only SENT clears the draft', (
    tester,
  ) async {
    final requests = <RequestOptions>[];
    final statuses = [409, 503, 429, 200];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final status = statuses[requests.length];
          requests.add(options);
          final response = Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: status,
            data: status == 200 ? {'status': 'SENT'} : {},
          );
          if (status == 200) {
            handler.resolve(response);
          } else {
            handler.reject(
              DioException.badResponse(
                statusCode: status,
                requestOptions: options,
                response: response,
              ),
            );
          }
        },
      ),
    );
    di.sl.registerSingleton(ApiClient(dio: dio, logger: Logger()));
    addTearDown(() => di.sl.unregister<ApiClient>());

    await tester.pumpWidget(const MaterialApp(home: HelpCenterScreen()));
    await tester.tap(find.text('Contáctanos'));
    await tester.pumpAndSettle();

    final field = find.byType(EditableText);
    final button = find.byType(CustomButton);
    addTearDown(tester.view.resetViewInsets);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pump();
    expect(button, findsNothing);
    expect(field, findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pump();
    expect(button, findsOneWidget);

    await tester.enterText(field, '   ');
    await tester.pump();
    expect(tester.widget<CustomButton>(button).onPressed, isNull);
    await tester.enterText(field, List.filled(4001, 'a').join());
    await tester.pump();
    expect(tester.widget<CustomButton>(button).onPressed, isNull);

    await tester.enterText(field, '  Mensaje original  ');
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Comprobar envío'), findsOneWidget);
    expect(requests.single.method, 'POST');
    expect(requests.single.path, '/support/contact');
    expect(requests.single.data, {'message': 'Mensaje original'});
    final originalKey = requests.single.headers['Idempotency-Key'];
    expect(
      originalKey,
      isA<String>().having((key) => key.length, 'length', 36),
    );

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(requests[1].headers['Idempotency-Key'], originalKey);
    expect(find.textContaining('No pudimos confirmar'), findsOneWidget);
    expect(
      tester.widget<EditableText>(field).controller.text,
      '  Mensaje original  ',
    );

    await tester.enterText(field, 'Mensaje editado');
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(requests[2].headers['Idempotency-Key'], isNot(originalKey));
    expect(find.textContaining('límite de 5 envíos'), findsOneWidget);
    expect(
      tester.widget<EditableText>(field).controller.text,
      'Mensaje editado',
    );

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      requests[3].headers['Idempotency-Key'],
      requests[2].headers['Idempotency-Key'],
    );
    final feedback = tester.widget<CustomSnackBar>(find.byType(CustomSnackBar));
    expect(feedback.message, 'Mensaje enviado.');
    expect(feedback.isError, isFalse);
    expect(tester.widget<EditableText>(field).controller.text, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(find.text('Mensaje enviado.'), findsNothing);
  });
}
