import 'dart:convert';

import 'http_log_redactor.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

class ApiLogInterceptor extends Interceptor {
  final Logger _logger;

  ApiLogInterceptor({Logger? logger})
    : _logger =
          logger ??
          Logger(
            printer: PrettyPrinter(
              methodCount: 0,
              errorMethodCount: 5,
              lineLength: 80,
              colors: true,
              printEmojis: true,
            ),
          );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final sensitive = _isSensitive(options);
    final payload = _genealogyPayload(options);
    _logger.d('''
--- HTTP REQUEST ---
URL: [${options.method}] ${HttpLogRedactor.target(options)}
Headers: ${_safeHeaders(options.headers)}
Payload: ${payload ?? (sensitive ? '[redacted]' : options.data)}
--------------------
''');
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final sensitive = _isSensitive(response.requestOptions);
    final showGenealogy =
        kDebugMode && HttpLogRedactor.isGenealogy(response.requestOptions);
    final data = showGenealogy
        ? const JsonEncoder.withIndent('  ').convert(
            HttpLogRedactor.debugData(response.data, response.requestOptions),
          )
        : sensitive
        ? '[redacted]'
        : response.data;
    _logger.i('''
--- HTTP RESPONSE ---
URL: [${response.requestOptions.method}] ${HttpLogRedactor.target(response.requestOptions)}
Status: ${response.statusCode} - ${response.statusMessage}
Data Type: ${response.data.runtimeType}
Data: $data
---------------------
''');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final request = err.requestOptions;
    final sensitive = _isSensitive(request);
    final payload = _genealogyPayload(request);
    final showGenealogyError =
        kDebugMode && HttpLogRedactor.isGenealogy(request);
    final data = showGenealogyError
        ? HttpLogRedactor.debugData(err.response?.data, request)
        : sensitive
        ? '[redacted]'
        : err.response?.data;
    final serverMessage = data is Map ? data['message'] : data;
    final message = showGenealogyError
        ? switch (serverMessage) {
            List() => serverMessage.join('\n'),
            String() when serverMessage.isNotEmpty => serverMessage,
            _ => HttpLogRedactor.debugData(err.message, request),
          }
        : sensitive
        ? '[redacted]'
        : err.message;
    _logger.e('''
--- HTTP ERROR ---
URL: [${request.method}] ${HttpLogRedactor.target(request)}
Status: ${err.response?.statusCode}
${showGenealogyError ? 'Hora UTC: ${DateTime.now().toUtc().toIso8601String()}\n' : ''}${payload == null ? '' : 'Payload enviado: $payload\n'}Message: $message
Data: $data
Type: ${err.type}
------------------
''');
    handler.next(err);
  }

  String? _genealogyPayload(RequestOptions request) {
    if (!kDebugMode ||
        request.data is! Map ||
        !HttpLogRedactor.isGenealogyLinkWrite(request)) {
      return null;
    }
    return const JsonEncoder.withIndent(
      '  ',
    ).convert(HttpLogRedactor.debugData(request.data, request));
  }

  bool _isSensitive(RequestOptions options) =>
      HttpLogRedactor.isSensitive(options);
  Map<String, dynamic> _safeHeaders(Map<String, dynamic> headers) =>
      HttpLogRedactor.headers(headers);
}
