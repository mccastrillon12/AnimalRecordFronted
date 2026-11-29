import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/presentation/navigation/transfer_push_target.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const valid = <String, dynamic>{
    'schemaVersion': '1',
    'type': 'ANIMAL_TRANSFER_RECEIVED',
    'notificationId': '11111111-1111-4111-8111-111111111111',
    'transferId': '22222222-2222-4222-8222-222222222222',
  };

  test('solo la recepción de transferencias se abre desde push', () {
    expect(TransferPushTarget.parse(valid), isNotNull);
    for (final changes in [
      {'type': 'ANIMAL_TRANSFER_ACCEPTED'},
      {'type': 'AGENDA_REMINDER'},
      {'schemaVersion': '2'},
      {'transferId': '../other'},
      {'notificationId': 123},
    ]) {
      expect(TransferPushTarget.parse({...valid, ...changes}), isNull);
    }
  });

  test('exige que el aviso del servidor corresponda a la ruta del push', () {
    final target = TransferPushTarget.parse(valid)!;
    NotificationItem item(String type, String transferId) => NotificationItem(
      id: '11111111-1111-4111-8111-111111111111',
      transferId: transferId,
      type: type,
      title: '',
      text: '',
    );
    expect(
      target.matches(
        item(
          'ANIMAL_TRANSFER_RECEIVED',
          '22222222-2222-4222-8222-222222222222',
        ),
      ),
      isTrue,
    );
    expect(
      target.matches(
        item(
          'ANIMAL_TRANSFER_RECEIVED',
          '33333333-3333-4333-8333-333333333333',
        ),
      ),
      isFalse,
    );
    expect(
      target.matches(
        item(
          'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED',
          '22222222-2222-4222-8222-222222222222',
        ),
      ),
      isFalse,
    );
  });
}
