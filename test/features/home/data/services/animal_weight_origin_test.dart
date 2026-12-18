import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements ApiClient {}

void main() {
  for (final entry in {
    'MANUAL': WeightRecordOrigin.manual,
    'CLINICAL_HISTORY': WeightRecordOrigin.clinicalHistory,
    'DEWORMING': WeightRecordOrigin.deworming,
    'OTHER': WeightRecordOrigin.unknown,
    null: WeightRecordOrigin.unknown,
  }.entries) {
    test('Weight permissions for source ${entry.key}', () async {
      final record = AnimalWeightRecord.fromJson({
        'id': 'r',
        'date': '2026-12-18',
        'weightKg': 4,
        'version': 1,
        if (entry.key != null) 'source': entry.key,
      });
      expect(record.origin, entry.value);
      expect(record.canModify, entry.value == WeightRecordOrigin.manual);
      if (record.canModify) {
        expect(record.requireManualOrigin, returnsNormally);
        return;
      }
      final client = _Client();
      final service = AnimalWeightService(client);
      await expectLater(
        service.update('a', record, record.date, 5, 'KG'),
        throwsStateError,
      );
      await expectLater(service.delete('a', record), throwsStateError);
      verifyZeroInteractions(client);
    });
  }
}
