import 'dart:async';

import 'package:animal_record/core/notifications/data/push_installation_registry.dart';
import 'package:animal_record/core/notifications/domain/push_notifications.dart';
import 'package:animal_record/core/services/app_logger.dart';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirebasePushNotifications implements PushNotifications {
  FirebasePushNotifications(
    this._registry,
    this._preferences,
    this._logger,
    this._readUserId,
  );

  static const _permissionKey = 'push_permission_requested';
  static const _apnsPollInterval = Duration(milliseconds: 500);
  static const _apnsWaitLimit = Duration(seconds: 10);
  final PushInstallationRegistry _registry;
  final SharedPreferences _preferences;
  final AppLogger _logger;
  final Future<String?> Function() _readUserId;
  FirebaseMessaging? _messaging;
  Future<void>? _initialization;
  Future<void> _writes = Future.value();
  CancelToken? _pendingWrite;
  int _sessionGeneration = 0;
  int? _syncingGeneration;
  String? _account;
  String? _registeredToken;
  bool _initialConsumed = false;
  StreamSubscription<String>? _tokenRefresh;
  bool get _mobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> initialize() async {
    if (!_mobile || _messaging != null) return;
    await (_initialization ??= _initialize().whenComplete(() {
      _initialization = null;
    }));
  }

  Future<void> _initialize() async {
    try {
      await Firebase.initializeApp();
      final client = FirebaseMessaging.instance;
      _tokenRefresh = client.onTokenRefresh.listen((token) {
        if (_active) unawaited(_register(token, _sessionGeneration));
      }, onError: (Object _) {});
      _messaging = client;
    } catch (_) {
      _logger.warning('No se pudo iniciar Firebase Messaging.');
    }
  }

  bool _active = false;

  @override
  Stream<Map<String, dynamic>> get received => _mobile
      ? FirebaseMessaging.onMessage.map((m) => m.data)
      : const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get opened => _mobile
      ? FirebaseMessaging.onMessageOpenedApp.map((m) => m.data)
      : const Stream.empty();

  @override
  Future<Map<String, dynamic>?> takeInitialMessage() async {
    await initialize();
    if (_initialConsumed || _messaging == null) return null;
    _initialConsumed = true;
    try {
      return (await _messaging?.getInitialMessage())?.data;
    } catch (_) {
      _logger.warning('No se pudo recuperar la notificación inicial.');
      return null;
    }
  }

  @override
  Future<void> syncInstallation(String accountId) async {
    if (!_mobile || accountId.isEmpty) return;
    if (_account != accountId) {
      _sessionGeneration++;
      _pendingWrite?.cancel();
      _registeredToken = null;
      _active = false;
      _account = accountId;
    }
    final generation = _sessionGeneration;
    if (_syncingGeneration == generation) return;
    _syncingGeneration = generation;
    try {
      if (await _readUserId() != accountId ||
          generation != _sessionGeneration) {
        return;
      }
      await initialize();
      final client = _messaging;
      if (client == null || generation != _sessionGeneration) return;
      var settings = await client.getNotificationSettings();
      if (generation != _sessionGeneration) return;
      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      final shouldRequest = isIos
          ? settings.authorizationStatus == AuthorizationStatus.notDetermined
          : !(_preferences.getBool(_permissionKey) ?? false);
      if (!granted && shouldRequest) {
        settings = await client.requestPermission();
        await _preferences.setBool(_permissionKey, true);
      }
      if (generation != _sessionGeneration) return;
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        if (isIos) {
          _logger.warning('iOS: permiso de notificaciones desactivado.');
        }
        await detachInstallation();
        return;
      }
      if (isIos && !await _waitForApns(client, generation)) return;
      if (generation != _sessionGeneration) return;
      _active = true;
      final token = await client.getToken();
      if (token != null) {
        await _register(token, generation);
      } else if (generation == _sessionGeneration) {
        _logger.warning('Firebase Messaging no devolvió un token de registro.');
      }
    } on FirebaseException catch (error) {
      _logger.warning(
        'No se pudo obtener el registro de Firebase Messaging (${error.code}).',
      );
    } catch (_) {
      _logger.warning(
        'No se pudo sincronizar la instalación para notificaciones.',
      );
    } finally {
      if (_syncingGeneration == generation) _syncingGeneration = null;
    }
  }

  Future<bool> _waitForApns(FirebaseMessaging client, int generation) async {
    final elapsed = Stopwatch()..start();
    while (generation == _sessionGeneration) {
      final token = await client.getAPNSToken();
      if (generation != _sessionGeneration) return false;
      if (token != null && token.isNotEmpty) return true;
      if (elapsed.elapsed >= _apnsWaitLimit) {
        _logger.warning('iOS: APNs no entregó un token de dispositivo.');
        return false;
      }
      await Future<void>.delayed(_apnsPollInterval);
    }
    return false;
  }

  Future<void> _register(String token, int generation) {
    return _writes = _writes.then((_) async {
      if (!_active ||
          generation != _sessionGeneration ||
          token.isEmpty ||
          token == _registeredToken) {
        return;
      }
      try {
        final account = _account;
        if (account == null ||
            await _readUserId() != account ||
            generation != _sessionGeneration) {
          return;
        }
        await _send(
          account,
          registration: {
            'provider': 'FCM',
            'token': token,
            'platform': defaultTargetPlatform == TargetPlatform.iOS
                ? 'IOS'
                : 'ANDROID',
          },
        );
        if (generation == _sessionGeneration) _registeredToken = token;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        _logger.warning(
          'No se pudo registrar la instalación para notificaciones '
          '(${status == null ? error.type.name : 'HTTP $status'}).',
        );
      } catch (_) {
        _logger.warning(
          'No se pudo registrar la instalación para notificaciones.',
        );
      }
    });
  }

  @override
  Future<void> detachInstallation() {
    final account = _account;
    _account = null;
    _active = false;
    _sessionGeneration++;
    _registeredToken = null;
    _pendingWrite?.cancel();
    return _writes = _writes.then((_) async {
      if (!_mobile) return;
      try {
        final user = account ?? await _readUserId();
        if (user != null && user.isNotEmpty) await _send(user);
      } catch (_) {
        _logger.warning(
          'No se pudo desvincular la instalación para notificaciones.',
        );
      }
    });
  }

  Future<void> _send(
    String account, {
    Map<String, String>? registration,
  }) async {
    final cancellation = CancelToken();
    _pendingWrite = cancellation;
    final timeout = Timer(const Duration(seconds: 4), cancellation.cancel);
    try {
      await _registry.reconcile(
        account: account,
        cancellation: cancellation,
        registration: registration,
      );
    } finally {
      timeout.cancel();
      _pendingWrite = null;
    }
  }

  Future<void> dispose() async {
    _pendingWrite?.cancel();
    await _tokenRefresh?.cancel();
  }
}
