import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

Future<GoogleSignInAccount?> selectGoogleAccount(
  GoogleSignIn client, {
  required bool isAndroid,
}) async {
  // Android can open the picker directly when there is no cached account.
  if (!isAndroid || client.currentUser != null) {
    await client.signOut();
  }
  return client.signIn();
}

enum GoogleLoginStage { account, credential, dispatch }

String googleLoginError(
  Object error, {
  GoogleLoginStage stage = GoogleLoginStage.account,
}) {
  // Never display raw provider messages, which can include account details.
  if (error is PlatformException) {
    if (error.code == 'network_error') {
      return 'Revisa tu conexión e intenta de nuevo (G-NET).';
    }
    if (error.code == 'sign_in_failed' || error.code == 'sign_in_required') {
      // R8 renames ApiException in release builds. Match the status prefix
      // sent by the Android plugin without displaying provider text.
      final status = RegExp(
        r'^(?:com\.google\.android\.gms\.common\.api\.[\w$]+|ApiException):\s*(\d{1,5})(?=:|$)',
      ).firstMatch(error.message ?? '')?.group(1);
      if (status != null) {
        return 'No se pudo iniciar sesión con Google (G-$status).';
      }
    }
  }
  return switch (stage) {
    GoogleLoginStage.account =>
      'No se pudo seleccionar la cuenta de Google (G-ACCOUNT).',
    GoogleLoginStage.credential =>
      'No se pudo obtener la credencial de Google (G-AUTH).',
    GoogleLoginStage.dispatch =>
      'No se pudo iniciar la sesión en Animal Record (G-APP).',
  };
}
