import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';

class TransferPushTarget {
  const TransferPushTarget(this.notificationId, this.transferId)
    : genealogyRequestId = null,
      documentId = null,
      vaccinationId = null,
      animalId = null;

  const TransferPushTarget.genealogy(
    this.notificationId,
    this.genealogyRequestId,
  ) : transferId = '',
      documentId = null,
      vaccinationId = null,
      animalId = null;

  const TransferPushTarget.vaccination(
    this.notificationId,
    this.documentId,
    this.vaccinationId,
    this.animalId,
  ) : transferId = '',
      genealogyRequestId = null;

  final String notificationId;
  final String transferId;
  final String? genealogyRequestId;
  final String? documentId;
  final String? vaccinationId;
  final String? animalId;
  static final _id = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static TransferPushTarget? parse(Map<String, dynamic>? data) {
    if (data == null || data['schemaVersion'] != '1') return null;
    final notification = data['notificationId'];
    if (notification is! String || !_id.hasMatch(notification)) return null;
    if (data['type'] == NotificationItem.vaccinationReminderType) {
      final document = data['documentId'];
      final vaccination = data['vaccinationId'];
      final animal = data['animalId'];
      if (document is! String ||
          !_id.hasMatch(document) ||
          vaccination is! String ||
          vaccination.trim().isEmpty ||
          animal is! String ||
          !_id.hasMatch(animal)) {
        return null;
      }
      return TransferPushTarget.vaccination(
        notification,
        document,
        vaccination,
        animal,
      );
    }
    final id = switch (data['type']) {
      NotificationItem.transferReceived => data['transferId'],
      NotificationItem.genealogyReceived => data['genealogyRequestId'],
      _ => null,
    };
    if (id is! String || !_id.hasMatch(id)) return null;
    return data['type'] == NotificationItem.genealogyReceived
        ? TransferPushTarget.genealogy(notification, id)
        : TransferPushTarget(notification, id);
  }

  bool matches(NotificationItem item) {
    if (item.id != notificationId) return false;
    if (documentId != null) {
      return item.isVaccinationReminder &&
          item.animalId == animalId &&
          item.vaccinationReminder?.documentId == documentId &&
          item.vaccinationReminder?.vaccinationId == vaccinationId;
    }
    if (genealogyRequestId != null) {
      return item.type == NotificationItem.genealogyReceived &&
          item.genealogyRequestId == genealogyRequestId;
    }
    return item.type == NotificationItem.transferReceived &&
        item.transferId == transferId;
  }
}
