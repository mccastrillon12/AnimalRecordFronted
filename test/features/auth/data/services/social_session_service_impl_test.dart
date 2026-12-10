import 'package:animal_record/core/services/app_logger.dart';
import 'package:animal_record/core/services/microsoft_auth_service.dart';
import 'package:animal_record/features/auth/data/services/social_session_service_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';

class MockGoogleSignIn extends Mock implements GoogleSignIn {}

class MockMicrosoftAuthService extends Mock implements MicrosoftAuthService {}

class MockAppLogger extends Mock implements AppLogger {}

void main() {
  test('continúa con Microsoft si Google falla', () async {
    final googleSignIn = MockGoogleSignIn();
    final microsoftAuthService = MockMicrosoftAuthService();
    final logger = MockAppLogger();
    final service = SocialSessionServiceImpl(
      googleSignIn: googleSignIn,
      microsoftAuthService: microsoftAuthService,
      logger: logger,
    );
    const privateError = 'Google error with private credential';
    when(() => googleSignIn.signOut()).thenThrow(Exception(privateError));
    when(() => microsoftAuthService.signOut()).thenAnswer((_) async {});

    await service.signOut();

    verify(
      () => logger.warning('Error al desconectar GoogleSignIn.'),
    ).called(1);
    verifyNever(() => logger.warning(any(that: contains(privateError))));
    verify(() => microsoftAuthService.signOut()).called(1);
  });
}
