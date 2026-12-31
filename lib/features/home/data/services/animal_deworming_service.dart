import 'package:animal_record/features/home/domain/services/agenda_changes.dart';
import 'dart:convert';
import 'package:animal_record/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

class DewormingRecord {
  final Map<String, dynamic> data;
  const DewormingRecord(this.data);
  String get id => data['id']?.toString() ?? '';
  String get type => data['type']?.toString() ?? '';
  String get brand => data['brand']?.toString() ?? '';
  String get dose => data['dose']?.toString() ?? '';
  String? get productTypeId => data['productTypeId'] as String?;
  String? get productTypeName => data['productTypeName'] as String?;
  String? get authorName {
    final author = switch (data) {
      {'createdByName': final String name} => name.trim(),
      {'createdBy': {'name': final String name}} => name.trim(),
      _ => '',
    };
    return author.isEmpty ? null : author;
  }

  String get appliedOn => data['appliedOn']?.toString() ?? '';
  String get nextDoseDate => data['nextDoseDate']?.toString() ?? '';
  bool get readOnly => data['readOnly'] == true;
  DateTime? get editingDeadline => DateTime.tryParse(
    data['createdAt']?.toString() ?? '',
  )?.toUtc().add(const Duration(hours: 48));
  bool get canEdit =>
      !readOnly &&
      data['canEdit'] != false &&
      (editingDeadline?.isAfter(DateTime.now().toUtc()) ?? true);
  bool get canDelete => !readOnly && data['canDelete'] != false;
  bool get hasLabel => data['hasLabel'] == true;
  int get version => (data['version'] as num?)?.toInt() ?? 0;
}

class DewormingCurrent {
  final DewormingRecord? internal;
  final DewormingRecord? external;
  final DewormingRecord? mixed;
  final double? weightKg;
  final double? weightLb;
  const DewormingCurrent(
    this.internal,
    this.external,
    this.weightKg,
    this.weightLb, {
    this.mixed,
  });
}

class DewormingPage {
  final List<DewormingRecord> items;
  final String? nextCursor;
  const DewormingPage(this.items, this.nextCursor);
}

class AnimalDewormingService {
  Future<void> delete(String animalId, DewormingRecord record) async {
    await client.delete<void>(
      '${_path(animalId)}/${Uri.encodeComponent(record.id)}',
      queryParameters: {'version': record.version},
    );
    AgendaChanges.notify();
  }

  final ApiClient client;
  const AnimalDewormingService(this.client);

  Future<Map<String, String>> productTypes(String type) async {
    final response = await client.get<List<dynamic>>(
      '/catalogs/deworming-product-types',
      queryParameters: {'type': type},
    );
    return {
      for (final item in response.data ?? const [])
        if (item case {
          'id': final String id,
          'name': final String name,
          'type': final String itemType,
        } when itemType == type)
          id: name,
    };
  }

  String _path(String animalId, {String? periodId}) => periodId == null
      ? '/animals/${Uri.encodeComponent(animalId)}/deworming'
      : '/animal-ownership-history/${Uri.encodeComponent(periodId)}/deworming';
  DewormingRecord? _record(dynamic value) =>
      value is Map<String, dynamic> ? DewormingRecord(value) : null;

  Future<DewormingCurrent> current(String animalId) async {
    final response = await client.get<Map<String, dynamic>>(
      '${_path(animalId)}/current',
    );
    final data = response.data ?? {};
    return DewormingCurrent(
      _record(data['internal']),
      _record(data['external']),
      (data['currentWeightKg'] as num?)?.toDouble(),
      (data['currentWeightLb'] as num?)?.toDouble(),
      mixed: _record(data['mixed']),
    );
  }

  Future<DewormingPage> history(
    String animalId, {
    String? cursor,
    String? periodId,
  }) async {
    final response = await client.get<Map<String, dynamic>>(
      _path(animalId, periodId: periodId),
      queryParameters: {'limit': 50, if (cursor != null) 'cursor': cursor},
    );
    final data = response.data ?? {};
    return DewormingPage(
      (data['items'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(DewormingRecord.new)
          .toList(),
      data['nextCursor']?.toString(),
    );
  }

  Future<List<DewormingRecord>> allHistory(
    String animalId, {
    String? periodId,
  }) async {
    final records = <String, DewormingRecord>{};
    final visitedCursors = <String>{};
    String? cursor;
    do {
      final page = await history(animalId, cursor: cursor, periodId: periodId);
      for (final record in page.items) {
        if (record.id.isNotEmpty) records.putIfAbsent(record.id, () => record);
      }
      cursor = page.nextCursor;
      if (cursor == null || cursor.isEmpty) break;
      if (!visitedCursors.add(cursor)) {
        throw const FormatException(
          'El historial devolvió un cursor repetido.',
        );
      }
    } while (true);
    return records.values.toList();
  }

  Future<DewormingRecord> detail(
    String animalId,
    String recordId, {
    String? periodId,
  }) async {
    final response = await client.get<Map<String, dynamic>>(
      '${_path(animalId, periodId: periodId)}/${Uri.encodeComponent(recordId)}',
    );
    return DewormingRecord(response.data ?? {});
  }

  Future<String> labelUrl(
    String animalId,
    String recordId, {
    String? periodId,
  }) async {
    final response = await client.get<Map<String, dynamic>>(
      '${_path(animalId, periodId: periodId)}/${Uri.encodeComponent(recordId)}/label/download-url',
    );
    return response.data?['downloadUrl']?.toString() ?? '';
  }

  Future<void> save(
    String animalId,
    Map<String, dynamic> data, {
    DewormingRecord? editing,
    String? labelPath,
    String? idempotencyKey,
    bool removeLabel = false,
  }) async {
    final payload = {
      ...data,
      if (removeLabel && editing != null && labelPath == null)
        'removeLabel': true,
    };
    final body = labelPath == null
        ? payload
        : FormData.fromMap({
            'data': jsonEncode(payload),
            'label': await MultipartFile.fromFile(
              labelPath,
              contentType: DioMediaType(
                'image',
                labelPath.toLowerCase().endsWith('.png') ? 'png' : 'jpeg',
              ),
            ),
          });
    if (editing == null) {
      await client.post(
        _path(animalId),
        data: body,
        options: Options(
          headers: {'Idempotency-Key': idempotencyKey ?? const Uuid().v4()},
        ),
      );
    } else {
      await client.put(
        '${_path(animalId)}/${Uri.encodeComponent(editing.id)}',
        data: body,
      );
    }
    AgendaChanges.notify();
  }
}
