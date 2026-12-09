import 'package:dio/dio.dart';

/// A single policy for every HTTP logger. Secrets never enter log arguments.
class HttpLogRedactor {
  static final _genealogyPath = RegExp(
    r'^/(?:animal-genealogy|(?:animals|animal-ownership-history)/[^/]+/genealogy)(?:/|$)',
  );
  static final _genealogyCreatePath = RegExp(
    r'^/(?:animal-genealogy/requests|animals/[^/]+/genealogy/(?:registered-links|manual-relatives))$',
  );
  static final _genealogyAssignPath = RegExp(
    r'^/animals/[^/]+/genealogy/children/[^/]+/family$',
  );
  static final _email = RegExp(
    r'[\w.+%-]+@[\w.-]+\.[a-z]{2,}',
    caseSensitive: false,
  );
  static final _url = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);
  static final _bearer = RegExp(r'\bBearer\s+[^\s,;]+', caseSensitive: false);
  static final _jwt = RegExp(r'\beyJ[\w-]+\.[\w-]+\.[\w-]+\b');
  static final _secretAssignment = RegExp(
    r'''\b(?:[\w-]*(?:token|password|secret|signature|credential|otp)[\w-]*|authorization|cookie|api[-_]?key|installation[-_]?key)\s*["']?\s*[:=]\s*(?:"[^"]*"|'[^']*'|[^\s,;\]}]+)''',
    caseSensitive: false,
  );
  static final _privateField = RegExp(
    r'(?:name|email|phone|documentnumber|identificationnumber|address|url|birthdate|deathdate)$',
    caseSensitive: false,
  );

  static bool isGenealogy(RequestOptions options) =>
      _genealogyPath.hasMatch(Uri.tryParse(options.path)?.path ?? '');

  static bool isGenealogyLinkWrite(RequestOptions options) {
    final path = Uri.tryParse(options.path)?.path ?? '';
    return switch (options.method.toUpperCase()) {
      'POST' => _genealogyCreatePath.hasMatch(path),
      'PUT' => _genealogyAssignPath.hasMatch(path),
      _ => false,
    };
  }

  static Object? debugData(Object? value, RequestOptions request) {
    // Remove exact credential values even if the server echoes one without a label.
    final payload = request.data;
    final privateValues = <String>{
      for (final entry in request.headers.entries)
        if (_secretKey(entry.key) &&
            entry.value is String &&
            (entry.value as String).length >= 8)
          (entry.value as String).replaceFirst(
            RegExp(r'^Bearer\s+', caseSensitive: false),
            '',
          ),
      if (payload is Map)
        for (final entry in payload.entries)
          if ((_secretKey(entry.key.toString()) ||
                  _privateField.hasMatch(entry.key.toString())) &&
              entry.value is String &&
              (entry.value as String).length >= 4)
            entry.value as String,
    };

    String sanitize(String text) {
      for (final value in privateValues) {
        if (value.isNotEmpty) text = text.replaceAll(value, '[redacted]');
      }
      return text
          .replaceAll(_bearer, 'Bearer [redacted]')
          .replaceAll(_jwt, '[redacted]')
          .replaceAll(_url, '[redacted URL]')
          .replaceAll(_email, '[redacted email]')
          .replaceAll(_secretAssignment, '[redacted]');
    }

    Object? sanitizeValue(Object? data) => switch (data) {
      Map() => {
        for (final entry in data.entries)
          sanitize(entry.key.toString()):
              _secretKey(entry.key.toString()) ||
                  _privateField.hasMatch(entry.key.toString())
              ? '[redacted]'
              : sanitizeValue(entry.value),
      },
      List() => data.map(sanitizeValue).toList(),
      String() => sanitize(data),
      num() || bool() || null => data,
      _ => '[redacted]',
    };

    return sanitizeValue(value);
  }

  static bool isSensitive(RequestOptions options) {
    final path = Uri.tryParse(options.path)?.path ?? options.path;
    return options.extra['redactTransferPayload'] == true ||
        const [
          '/auth',
          '/users',
          '/animals',
          '/medical-documents',
          '/animal-transfers',
          '/animal-genealogy',
          '/animal-ownership-history',
          '/notifications',
          '/calendar',
          '/support/contact',
          '/notification-devices',
        ].any((prefix) => path == prefix || path.startsWith('$prefix/')) ||
        path.contains('/download-url') ||
        options.uri.queryParameters.keys.any((key) => _secretKey(key));
  }

  static String target(RequestOptions options) {
    final path = Uri.tryParse(options.path)?.path ?? '[invalid path]';
    if (path == '/auth' || path.startsWith('/auth/')) return '/auth/[redacted]';
    if (path == '/users' || path.startsWith('/users/')) {
      return '/users/[redacted]';
    }
    return isSensitive(options) ? path : options.uri.toString();
  }

  static Map<String, dynamic> headers(Map<String, dynamic> headers) => {
    for (final entry in headers.entries)
      entry.key: _secretKey(entry.key) ? '[redacted]' : entry.value,
  };

  static bool _secretKey(String key) {
    final lower = key.toLowerCase();
    return lower.startsWith('x-amz-') ||
        lower.startsWith('x-goog-') ||
        RegExp(
          r'authorization|cookie|token|proof|otp|password|secret|signature|credential|api[-_]?key|installation[-_]?key|idempotency|publicationhash',
        ).hasMatch(lower);
  }
}
