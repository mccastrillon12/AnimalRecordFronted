import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/exceptions/user_not_verified_exception.dart';
import 'package:animal_record/core/utils/error_mapper.dart';
import 'package:logger/logger.dart';

class ApiClient {
  final Dio dio;
  final Logger logger;

  ApiClient({required this.dio, required this.logger});

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _execute(
      () =>
          dio.get<T>(path, queryParameters: queryParameters, options: options),
    );
  }

  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _execute(
      () => dio.post<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<Response<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _execute(
      () => dio.put<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<Response<T>> patch<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _execute(
      () => dio.patch<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<Response<T>> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _execute(
      () => dio.delete<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<Response<T>> _execute<T>(
    Future<Response<T>> Function() request,
  ) async {
    try {
      final response = await request();
      return response;
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final path = e.requestOptions.path;
      if (path == '/calendar/events' || path.startsWith('/calendar/events/')) {
        throw ApiException(
          statusCode: statusCode,
          message: 'No se pudo completar la solicitud de Agenda.',
          data: e.response?.data,
          path: path,
          isTimeout: switch (e.type) {
            DioExceptionType.connectionTimeout ||
            DioExceptionType.sendTimeout ||
            DioExceptionType.receiveTimeout => true,
            _ => false,
          },
        );
      }
      final isTransfer =
          path.startsWith('/animal-transfers') ||
          path.startsWith('/animal-ownership-history');
      if (isTransfer) {
        final payload = _transferErrorPayload(e.response?.data);
        // Preserve the literal payload in ApiException without exposing it in UI/logs.
        throw ApiException(
          statusCode: statusCode,
          message: ErrorMapper.mapTransferMessage(statusCode, payload),
          data: payload,
          path: path,
          retryAfter: e.response?.headers.value('retry-after'),
        );
      }
      if (e.response?.statusCode == 401) {
        throw ApiException(
          statusCode: statusCode,
          message: 'No se pudo iniciar sesión. Verifica tus credenciales.',
          data: e.response?.data,
          path: path,
        );
      }
      if (e.response?.statusCode == 403) {
        final data = e.response?.data;
        if (data is Map<String, dynamic> && data.containsKey('timeRemaining')) {
          throw UserNotVerifiedException(timeRemaining: data['timeRemaining']);
        }
      }
      if (e.response?.statusCode == 404) {
        throw ApiException(
          statusCode: statusCode,
          message: 'Recurso no encontrado (404).',
          data: e.response?.data,
          path: path,
        );
      }
      if (e.response?.statusCode == 409) {
        final isMedicalDocument = path.contains('/medical-documents');
        throw ApiException(
          statusCode: statusCode,
          message: isMedicalDocument
              ? ErrorMapper.mapToUserMessage(e.response?.data)
              : 'El correo/celular ya se encuentra registrado. Por favor, inicie sesión.',
          data: e.response?.data,
          path: path,
          retryAfter: e.response?.headers.value('retry-after'),
        );
      }
      throw ApiException(
        statusCode: statusCode,
        message: ErrorMapper.mapToUserMessage(e.response?.data),
        data: e.response?.data,
        path: path,
        retryAfter: e.response?.headers.value('retry-after'),
      );
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Error inesperado: \$e.');
    }
  }

  Object? _transferErrorPayload(Object? data) {
    // Byte downloads can still return a JSON error envelope.
    if (data is List<int> && data.length <= 64 * 1024) {
      try {
        return jsonDecode(utf8.decode(data));
      } on FormatException {
        return data;
      }
    }
    return data;
  }
}
