import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Stores the installation identity and journals mutations before sending them.
class PushInstallationRegistry {
  PushInstallationRegistry(this._dio, this._storage);

  final Dio _dio;
  final FlutterSecureStorage _storage;
  static const _identitySlot = 'push.installation.identity.v1';
  static const _operationSlot = 'push.installation.operation.v1';

  Future<void> reconcile({
    required String account,
    required CancelToken cancellation,
    Map<String, String>? registration,
  }) async {
    var identity = await _read(_identitySlot);
    if (identity == null) {
      if (registration == null || cancellation.isCancelled) return;
      final random = Random.secure();
      final bytes = List<int>.generate(32, (_) => random.nextInt(256));
      identity = {
        'id': const Uuid().v4(),
        'key': base64UrlEncode(bytes).replaceAll('=', ''),
      };
      await _write(_identitySlot, identity);
    }
    final id = identity['id'] as String;
    final path = '/notification-devices/${Uri.encodeComponent(id)}';
    final headers = <String, dynamic>{'X-Installation-Key': identity['key']};
    final method = registration == null ? 'DELETE' : 'PUT';

    Future<Map<String, dynamic>?> fetch() async {
      final response = await _dio.get<Map<String, dynamic>>(
        path,
        options: Options(
          headers: headers,
          validateStatus: (s) => s == 200 || s == 404,
        ),
        cancelToken: cancellation,
      );
      if (response.statusCode == 404) return null;
      return _validate(response.data, id);
    }

    var state = await fetch();
    var pending = await _read(_operationSlot);
    if (registration == null &&
        (state == null ||
            state['state'] == 'DISABLED' ||
            state['registeredToCurrentUser'] != true)) {
      if (pending?['account'] == account) {
        await _storage.delete(key: _operationSlot);
      }
      return;
    }

    // Resolve an uncertain mutation from this account before starting a new one.
    // Another account can only act using the revision returned by its own GET.
    for (var attempt = 0; attempt < 3; attempt++) {
      if (cancellation.isCancelled) return;
      final revision = state?['revision'] as int? ?? 0;
      if (pending?['account'] != account) pending = null;
      final operation =
          pending ??
          {
            'account': account,
            'method': method,
            'revision': revision,
            'key': const Uuid().v4(),
            'body': registration,
          };
      final matchesIntent =
          operation['method'] == method &&
          (operation['body'] as Map?)?['token'] == registration?['token'];
      await _write(_operationSlot, operation);
      if (cancellation.isCancelled) return;
      try {
        final response = await _dio.request<Map<String, dynamic>>(
          path,
          data: operation['body'],
          options: Options(
            method: operation['method'] as String,
            headers: {
              ...headers,
              'If-Match': '"${operation['revision']}"',
              'Idempotency-Key': operation['key'],
            },
          ),
          cancelToken: cancellation,
        );
        final result = _validate(response.data, id);
        if ((result['revision'] as int) < revision) {
          // Replay can return an older success than the state seen by GET.
          await _storage.delete(key: _operationSlot);
          pending = null;
          continue;
        }
        state = result;
        final registered =
            state['state'] == 'ACTIVE' &&
            state['registeredToCurrentUser'] == true;
        if (operation['method'] == 'PUT'
            ? !registered
            : state['state'] != 'DISABLED') {
          throw const FormatException('Unexpected push installation state');
        }
        await _storage.delete(key: _operationSlot);
        if (matchesIntent) return;
        pending = null;
      } on DioException catch (error) {
        if (error.response?.statusCode != 409) rethrow;
        state = await fetch();
        if ((state?['revision'] as int? ?? 0) == operation['revision']) {
          // Same revision suggests a token conflict. Keep the journal for retry.
          rethrow;
        }
        await _storage.delete(key: _operationSlot);
        if (method == 'DELETE' &&
            (state == null ||
                state['state'] == 'DISABLED' ||
                state['registeredToCurrentUser'] != true)) {
          return;
        }
        pending = null;
      }
    }
    throw StateError('Push installation changed during reconciliation');
  }

  static Map<String, dynamic> _validate(
    Map<String, dynamic>? state,
    String id,
  ) {
    if (state == null ||
        state['installationId'] != id ||
        state['revision'] is! int ||
        (state['revision'] as int) < 0 ||
        state['registeredToCurrentUser'] is! bool ||
        !const {'ACTIVE', 'DISABLED'}.contains(state['state'])) {
      throw const FormatException('Invalid push installation response');
    }
    return state;
  }

  Future<Map<String, dynamic>?> _read(String slot) async {
    final raw = await _storage.read(key: slot);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> _write(String slot, Map<String, dynamic> value) =>
      _storage.write(key: slot, value: jsonEncode(value));
}
