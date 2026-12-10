import 'package:animal_record/core/network/api_client.dart';

class AnimalShareSettings {
  final String? url;
  final bool showPhone;
  final bool showEmail;

  const AnimalShareSettings({
    this.url,
    this.showPhone = false,
    this.showEmail = false,
  });

  factory AnimalShareSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null ||
        !json.containsKey('url') ||
        json['showPhone'] is! bool ||
        json['showEmail'] is! bool) {
      throw const FormatException('Configuración de enlace inválida.');
    }
    final url = json['url'];
    if (url != null) {
      final uri = url is String ? Uri.tryParse(url) : null;
      if (uri == null ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        throw const FormatException('Enlace público inválido.');
      }
    }
    return AnimalShareSettings(
      url: url as String?,
      showPhone: json['showPhone'] as bool,
      showEmail: json['showEmail'] as bool,
    );
  }
}

class AnimalShareService {
  final ApiClient _api;

  const AnimalShareService(this._api);

  String _path(String animalId) =>
      '/animals/${Uri.encodeComponent(animalId)}/share';

  Future<AnimalShareSettings> read(String animalId) async {
    final response = await _api.get<Map<String, dynamic>>(_path(animalId));
    return AnimalShareSettings.fromJson(response.data);
  }

  Future<AnimalShareSettings> create(String animalId) async {
    final response = await _api.post<Map<String, dynamic>>(_path(animalId));
    final settings = AnimalShareSettings.fromJson(response.data);
    if (settings.url == null) {
      throw const FormatException('El servidor no devolvió un enlace.');
    }
    return settings;
  }

  Future<AnimalShareSettings> update(
    String animalId, {
    required bool showPhone,
    required bool showEmail,
  }) async {
    final response = await _api.put<Map<String, dynamic>>(
      _path(animalId),
      data: {'showPhone': showPhone, 'showEmail': showEmail},
    );
    final settings = AnimalShareSettings.fromJson(response.data);
    if (settings.url == null ||
        settings.showPhone != showPhone ||
        settings.showEmail != showEmail) {
      throw const FormatException('El servidor no confirmó el enlace.');
    }
    return settings;
  }
}
