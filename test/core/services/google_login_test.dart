import 'package:animal_record/core/services/google_login.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements GoogleSignIn {}

class _Account extends Mock implements GoogleSignInAccount {}

void main() {
  test('Android abre el selector sin cerrar una sesión inexistente', () async {
    final client = _Client();
    when(() => client.currentUser).thenReturn(null);
    when(client.signIn).thenAnswer((_) async => null);
    expect(await selectGoogleAccount(client, isAndroid: true), isNull);
    verifyNever(client.signOut);
    verify(client.signIn).called(1);
  });

  test('con sesión previa vuelve a elegir la cuenta', () async {
    final client = _Client();
    final account = _Account();
    when(() => client.currentUser).thenReturn(_Account());
    when(client.signOut).thenAnswer((_) async => null);
    when(client.signIn).thenAnswer((_) async => account);
    expect(await selectGoogleAccount(client, isAndroid: true), same(account));
    verifyInOrder([client.signOut, client.signIn]);
  });

  test('solo muestra el código de Google', () {
    final message = googleLoginError(
      PlatformException(
        code: 'sign_in_failed',
        message: 'ApiException: 10: private@example.org',
      ),
    );
    expect(message, contains('G-10'));
    expect(message, isNot(contains('private')));
  });

  test('reconoce el nombre ofuscado por R8 en la versión 5', () {
    final message = googleLoginError(
      PlatformException(
        code: 'sign_in_failed',
        message: 'com.google.android.gms.common.api.j: 10: private@example.org',
      ),
    );
    expect(message, contains('G-10'));
    expect(message, isNot(contains('private')));
  });

  test('distingue la etapa sin revelar detalles ni números de la cuenta', () {
    final error = PlatformException(
      code: 'sign_in_failed',
      message: 'private@example.org: 12345: error',
    );
    for (final entry in {
      GoogleLoginStage.account: 'G-ACCOUNT',
      GoogleLoginStage.credential: 'G-AUTH',
      GoogleLoginStage.dispatch: 'G-APP',
    }.entries) {
      final message = googleLoginError(error, stage: entry.key);
      expect(message, contains(entry.value));
      expect(message, isNot(contains('private')));
      expect(message, isNot(contains('12345')));
    }
  });
}
