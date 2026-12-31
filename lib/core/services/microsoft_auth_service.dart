import 'dart:io';

import 'package:msal_auth/msal_auth.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';

class MicrosoftAuthService {
  final Logger logger;
  SingleAccountPca? _pca;

  static const String _clientId = '91b57fa9-3b6e-450a-beb8-86303c7b6cd0';
  static const String _authority = "https://login.microsoftonline.com/common";
  static const _androidChannel = MethodChannel(
    'com.animalrecord/microsoft_auth',
  );
  static const List<String> _scopes = ['User.Read', 'email'];

  MicrosoftAuthService({required this.logger});

  bool get isInitialized => _pca != null;

  Future<void> initialize() async {
    try {
      AndroidConfig? androidConfig;
      if (Platform.isAndroid) {
        final redirect = await _androidChannel.invokeMethod<String>(
          'getRedirectUri',
        );
        if (redirect == null) throw StateError('Missing Android redirect URI');
        androidConfig = AndroidConfig(
          configFilePath: 'assets/msal_config.json',
          redirectUri: redirect,
        );
      }
      _pca = await SingleAccountPca.create(
        clientId: _clientId,
        androidConfig: androidConfig,
        appleConfig: AppleConfig(authority: _authority),
      );
      logger.i("Microsoft Auth Service Initialized");
    } catch (e) {
      logger.e("Failed to initialize Microsoft Auth Service.");
      rethrow;
    }
  }

  Future<String?> signIn() async {
    try {
      if (_pca == null) {
        await initialize();
      }

      await signOut();

      final result = await _pca!.acquireToken(scopes: _scopes);

      logger.i("Microsoft Sign In Successful. Token received.");
      return result.accessToken;
    } on MsalUserCancelException {
      logger.i("Microsoft Sign In canceled by user.");
      return null;
    } catch (e) {
      // MSAL messages can contain identifiers and request data. Keep only
      // Microsoft's numeric error code and the stage of the failed request.
      final message = switch (e) {
        MsalException() => e.message,
        PlatformException() => e.message ?? '',
        _ => '',
      };
      final code = RegExp(r'\bAADSTS\d+\b').firstMatch(message)?.group(0);
      final stage = isInitialized ? 'MS-LOGIN' : 'MS-INIT';
      final reference = code == null ? stage : '$stage / $code';
      logger.e('Microsoft sign-in failed ($reference).');
      if (code == 'AADSTS50011') {
        throw Exception(
          'Microsoft rechazó la dirección de retorno ($reference).',
        );
      }
      if (!isInitialized) {
        throw Exception(
          'No se pudo preparar el acceso a Microsoft ($reference).',
        );
      }
      throw Exception('No se pudo completar el inicio de sesión ($reference).');
    }
  }

  Future<void> signOut() async {
    try {
      if (_pca == null) {
        await initialize();
      }
      if (_pca != null) {
        await _pca!.signOut();
        logger.i("Microsoft Sign Out Successful");
      }
    } catch (e) {
      logger.e("Error during Microsoft Sign Out.");
    }
  }
}
