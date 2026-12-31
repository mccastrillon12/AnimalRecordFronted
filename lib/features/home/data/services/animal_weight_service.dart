import 'package:animal_record/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

enum WeightRecordOrigin {
  manual,
  clinicalHistory,
  deworming,
  unknown;

  static WeightRecordOrigin fromApi(Object? value) => switch (value) {
    'MANUAL' => manual,
    'CLINICAL_HISTORY' => clinicalHistory,
    'DEWORMING' => deworming,
    _ => unknown,
  };
}

class AnimalWeightRecord {
  final WeightRecordOrigin origin;
  bool get canModify => origin == WeightRecordOrigin.manual;

  void requireManualOrigin() {
    if (!canModify)
      throw StateError('Solo se pueden modificar pesos manuales.');
  }

  final String id;
  final DateTime date;
  final double weightKg;
  final double? deltaKg;
  final int version;

  const AnimalWeightRecord({
    required this.origin,
    required this.id,
    required this.date,
    required this.weightKg,
    required this.deltaKg,
    required this.version,
  });

  factory AnimalWeightRecord.fromJson(Map<String, dynamic> json) =>
      AnimalWeightRecord(
        origin: WeightRecordOrigin.fromApi(json['source']),
        id: json['id'].toString(),
        date: DateTime.parse(json['date'].toString()),
        weightKg: (json['weightKg'] as num).toDouble(),
        deltaKg: (json['deltaKg'] as num?)?.toDouble(),
        version: (json['version'] as num).toInt(),
      );
}

class AnimalWeightService {
  final ApiClient client;
  AnimalWeightService(this.client);

  final _histories = <(String, String?), List<AnimalWeightRecord>>{};
  final _loads = <(String, String?), Future<List<AnimalWeightRecord>>>{};
  WeightPreferences? _preferences;
  int _session = 0;

  List<AnimalWeightRecord>? cachedHistory(String id, {String? periodId}) =>
      _histories[(id, periodId)];
  WeightPreferences? get cachedPreferences => _preferences;

  void invalidateAnimals(Iterable<String> ids) {
    final animalIds = ids.toSet();
    _histories.removeWhere((key, _) => animalIds.contains(key.$1));
    _loads.removeWhere((key, _) => animalIds.contains(key.$1));
  }

  void clearCache() {
    _session++;
    _histories.clear();
    _loads.clear();
    _preferences = null;
  }

  Future<WeightPreferences> getPreferences() async {
    if (_preferences case final cached?) return cached;
    final session = _session;
    final response = await client.get<Map<String, dynamic>>(
      '/users/me/weight-preferences',
    );
    final preferences = WeightPreferences.fromJson(response.data!);
    if (session == _session) _preferences ??= preferences;
    return preferences;
  }

  Future<void> savePreferences(WeightPreferences preferences) async {
    final session = _session;
    await client.put(
      '/users/me/weight-preferences',
      data: {
        'unit': preferences.usePounds ? 'LB' : 'KG',
        'favorableTrend': preferences.favorGain ? 'GAIN' : 'LOSS',
      },
    );
    if (session == _session) _preferences = preferences;
  }

  String _historyPath(String animalId, String? periodId) => periodId == null
      ? '/animals/${Uri.encodeComponent(animalId)}/weights'
      : '/animal-ownership-history/${Uri.encodeComponent(periodId)}/weights';

  Future<({List<int> bytes, String name})> export(
    String animalId, {
    String? periodId,
  }) async {
    final response = await client.get<List<int>>(
      '${_historyPath(animalId, periodId)}/export',
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    // XLSX is a ZIP container. A JSON or HTML response is not a workbook.
    if (bytes == null ||
        bytes.length < 4 ||
        bytes[0] != 0x50 ||
        bytes[1] != 0x4b ||
        bytes[2] != 0x03 ||
        bytes[3] != 0x04) {
      throw const FormatException(
        'El servidor no devolvió un archivo XLSX válido.',
      );
    }
    final disposition = response.headers.value('content-disposition') ?? '';
    final encoded = RegExp(
      r"filename\*=UTF-8''([^;]+)",
      caseSensitive: false,
    ).firstMatch(disposition)?.group(1);
    final plain = RegExp(
      r'filename\s*=\s*"?([^";]+)',
      caseSensitive: false,
    ).firstMatch(disposition)?.group(1);
    String? name = plain;
    if (encoded != null) {
      try {
        name = Uri.decodeComponent(encoded);
      } on FormatException {
        /* Use the plain filename. */
      }
    }
    final filename = name?.trim();
    return (
      bytes: bytes,
      name: filename != null && filename.toLowerCase().endsWith('.xlsx')
          ? filename
          : 'historial-de-peso.xlsx',
    );
  }

  Future<List<AnimalWeightRecord>> getAll(String animalId, {String? periodId}) {
    final key = (animalId, periodId);
    if (_histories[key] case final cached?) return Future.value(cached);
    if (_loads[key] case final pending?) return pending;
    late final Future<List<AnimalWeightRecord>> load;
    load = _fetchHistory(_historyPath(animalId, periodId))
        .then((records) {
          if (identical(_loads[key], load)) _histories[key] = records;
          return records;
        })
        .whenComplete(() {
          if (identical(_loads[key], load)) _loads.remove(key);
        });
    return _loads[key] = load;
  }

  Future<List<AnimalWeightRecord>> _fetchHistory(String path) async {
    final records = <AnimalWeightRecord>[];
    String? cursor;
    do {
      final response = await client.get(
        path,
        queryParameters: {'limit': 100, if (cursor != null) 'cursor': cursor},
      );
      final data = response.data as Map<String, dynamic>;
      final items = data['items'] as List;
      records.addAll(
        items.map(
          (item) => AnimalWeightRecord.fromJson(item as Map<String, dynamic>),
        ),
      );
      cursor = data['nextCursor'] as String?;
    } while (cursor != null && cursor.isNotEmpty);
    return List.unmodifiable(records);
  }

  Future<void> create(
    String animalId,
    DateTime date,
    double weight,
    String unit,
    String key,
  ) async {
    await client.post(
      '/animals/${Uri.encodeComponent(animalId)}/weights',
      data: _body(date, weight, unit),
      options: Options(headers: {'Idempotency-Key': key}),
    );
    invalidateAnimals([animalId]);
  }

  Future<void> update(
    String animalId,
    AnimalWeightRecord record,
    DateTime date,
    double weight,
    String unit,
  ) async {
    record.requireManualOrigin();
    await client.put(
      '/animals/${Uri.encodeComponent(animalId)}/weights/${Uri.encodeComponent(record.id)}',
      data: {..._body(date, weight, unit), 'version': record.version},
    );
    invalidateAnimals([animalId]);
  }

  Future<void> delete(String animalId, AnimalWeightRecord record) async {
    record.requireManualOrigin();
    await client.delete(
      '/animals/${Uri.encodeComponent(animalId)}/weights/${Uri.encodeComponent(record.id)}',
      queryParameters: {'version': record.version},
    );
    invalidateAnimals([animalId]);
  }

  static Map<String, dynamic> _body(
    DateTime date,
    double weight,
    String unit,
  ) => {
    'date':
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    'weight': weight,
    'unit': unit,
  };

  static String newKey() => const Uuid().v4();
}

class WeightPreferences {
  final bool usePounds;
  final bool favorGain;

  const WeightPreferences({this.usePounds = false, this.favorGain = true});

  factory WeightPreferences.fromJson(Map<String, dynamic> json) =>
      WeightPreferences(
        usePounds: json['unit'] == 'LB',
        favorGain: json['favorableTrend'] != 'LOSS',
      );

  double displayWeight(double kg) => usePounds ? kg / .45359237 : kg;
  String get unitLabel => usePounds ? 'lb' : 'kg';
}
