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

  test(
    'abre solo el registro de desparasitación que coincide con el aviso',
    () {
      const animalId = '33333333-3333-4333-8333-333333333333';
      const recordId = '44444444-4444-4444-8444-444444444444';
      final target = TransferPushTarget.parse({
        ...valid,
        'type': NotificationItem.dewormingReminderType,
        'animalId': animalId,
        'dewormingRecordId': recordId,
      });
      expect(target, isNotNull);
      NotificationItem notice(String record) => NotificationItem(
        id: valid['notificationId'] as String,
        transferId: '',
        animalId: animalId,
        dewormingRecordId: record,
        title: '',
        text: '',
        type: NotificationItem.dewormingReminderType,
      );
      expect(target!.matches(notice(recordId)), isTrue);
      expect(target.matches(notice('otro-registro')), isFalse);
    },
  );

  test('vínculo directo exige el mismo aviso, tipo y animal autorizado', () {
    const type = NotificationItem.genealogyLinkAdded;
    const animal = '44444444-4444-4444-8444-444444444444';
    final data = {
      'schemaVersion': '1',
      'type': type,
      'notificationId': valid['notificationId'],
      'animalId': animal,
      'relationship': 'SIBLING',
      'sourceName': 'Luna',
      'targetName': 'Thor',
    };
    final target = TransferPushTarget.parse(data)!;
    NotificationItem notice(String id, String kind, String animalId) =>
        NotificationItem(
          id: id,
          transferId: '',
          type: kind,
          animalId: animalId,
          title: '',
          text: '',
        );
    final id = target.notificationId;
    expect(target.matches(notice(id, type, animal)), isTrue);
    expect(target.matches(notice('other', type, animal)), isFalse);
    expect(
      target.matches(notice(id, NotificationItem.genealogyLinkRemoved, animal)),
      isFalse,
    );
    expect(target.matches(notice(id, type, 'other')), isFalse);
    expect(TransferPushTarget.parse({...data, 'animalId': '../other'}), isNull);
  });

  test('rechaza los pushes que no son solicitudes recibidas', () {
    expect(TransferPushTarget.parse(valid), isNotNull);
    for (final changes in [
      {'type': 'AGENDA_REMINDER'},
      {'schemaVersion': '2'},
      {'transferId': '../other'},
      {'notificationId': 123},
    ]) {
      expect(TransferPushTarget.parse({...valid, ...changes}), isNull);
    }
  });

  for (final type in ['ANIMAL_TRANSFER_ACCEPTED', 'ANIMAL_TRANSFER_REJECTED']) {
    test('validates $type against the notice type and transfer ID', () {
      final target = TransferPushTarget.parse({...valid, 'type': type})!;
      NotificationItem notice(String noticeType, String transfer) =>
          NotificationItem(
            id: valid['notificationId'] as String,
            transferId: transfer,
            title: '',
            text: '',
            type: noticeType,
          );
      expect(target.isTransferResult, isTrue);
      expect(
        target.matches(notice(type, valid['transferId'] as String)),
        isTrue,
      );
      expect(
        target.matches(
          notice('ANIMAL_TRANSFER_RECEIVED', valid['transferId'] as String),
        ),
        isFalse,
      );
      expect(target.matches(notice(type, 'other')), isFalse);
    });
  }
  test('valida la solicitud de genealogía contra el aviso del servidor', () {
    const requestId = '33333333-3333-4333-8333-333333333333';
    final data = {
      'schemaVersion': '1',
      'type': NotificationItem.genealogyReceived,
      'notificationId': valid['notificationId'],
      'genealogyRequestId': requestId,
    };
    final target = TransferPushTarget.parse(data)!;
    expect(
      target.matches(
        NotificationItem(
          id: valid['notificationId'] as String,
          transferId: '',
          genealogyRequestId: requestId,
          type: NotificationItem.genealogyReceived,
          title: '',
          text: '',
        ),
      ),
      isTrue,
    );
    expect(
      TransferPushTarget.parse({...data, 'genealogyRequestId': '../other'}),
      isNull,
    );
    for (final type in [
      NotificationItem.genealogyResponseAccepted,
      NotificationItem.genealogyResponseRejected,
    ]) {
      expect(TransferPushTarget.parse({...data, 'type': type}), isNull);
    }
    for (final type in NotificationItem.genealogySenderResults) {
      final result = TransferPushTarget.parse({...data, 'type': type})!;
      NotificationItem notice(String kind, String id) => NotificationItem(
        id: valid['notificationId'] as String,
        transferId: '',
        genealogyRequestId: id,
        type: kind,
        title: '',
        text: '',
      );
      expect(result.matches(notice(type, requestId)), isTrue);
      expect(result.matches(notice(type, 'other')), isFalse);
      expect(
        result.matches(notice(NotificationItem.genealogyReceived, requestId)),
        isFalse,
      );
    }
    expect(
      TransferPushTarget.parse({...data, 'type': 'ANIMAL_GENEALOGY_EXPIRED'}),
      isNull,
    );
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

  test('matches the authorized vaccination notification and its dose', () {
    const notice = NotificationItem(
      id: '11111111-1111-4111-8111-111111111111',
      transferId: '',
      animalId: '22222222-2222-4222-8222-222222222222',
      type: NotificationItem.vaccinationReminderType,
      title: 'Recordatorio de vacunación',
      text: '',
      vaccinationReminder: VaccinationReminderNotification(
        documentId: '33333333-3333-4333-8333-333333333333',
        vaccinationId: 'vaccination-1',
        nextDoseDate: '2027-03-10',
        daysBefore: 1,
      ),
    );
    final data = <String, dynamic>{
      'schemaVersion': '1',
      'type': notice.type,
      'notificationId': notice.id,
      'animalId': notice.animalId,
      'documentId': notice.vaccinationReminder!.documentId,
      'vaccinationId': notice.vaccinationReminder!.vaccinationId,
    };
    final target = TransferPushTarget.parse(data)!;
    expect(target.matches(notice.withReadAt(DateTime(2027, 3, 9))), isTrue);
    expect(
      TransferPushTarget.parse({
        ...data,
        'vaccinationId': 'other',
      })!.matches(notice),
      isFalse,
    );
    expect(TransferPushTarget.parse({...data, 'documentId': null}), isNull);
  });

  test('accepts a calendar reminder carrying the event UUID', () {
    const id = '22222222-2222-4222-8222-222222222222';
    final data = {
      'schemaVersion': '1',
      'type': NotificationItem.calendarReminderType,
      'notificationId': valid['notificationId'],
      'calendarEventId': id,
    };
    expect(TransferPushTarget.parse(data)?.calendarEventId, id);
    expect(
      TransferPushTarget.parse({...data, 'calendarEventId': '../other'}),
      isNull,
    );
    expect(
      TransferPushTarget.parse({...data, 'calendarEventId': null}),
      isNull,
    );
  });
}
