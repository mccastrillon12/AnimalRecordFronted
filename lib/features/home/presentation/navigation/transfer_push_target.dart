import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';

class TransferPushTarget {
  const TransferPushTarget(
    this.notificationId,
    this.transferId, {
    this.transferType = NotificationItem.transferReceived,
  }) : genealogyRequestId = null,
       genealogyType = null,
       documentId = null,
       vaccinationId = null,
       animalId = null,
       calendarEventId = null,
       dewormingRecordId = null;

  const TransferPushTarget.genealogy(
    this.notificationId,
    this.genealogyRequestId, {
    this.genealogyType = NotificationItem.genealogyReceived,
    this.animalId,
  }) : transferId = '',
       transferType = null,
       documentId = null,
       vaccinationId = null,
       calendarEventId = null,
       dewormingRecordId = null;

  const TransferPushTarget.vaccination(
    this.notificationId,
    this.documentId,
    this.vaccinationId,
    this.animalId,
  ) : transferId = '',
      transferType = null,
      genealogyRequestId = null,
      genealogyType = null,
      calendarEventId = null,
      dewormingRecordId = null;

  const TransferPushTarget.calendar(this.notificationId, this.calendarEventId)
    : transferId = '',
      transferType = null,
      genealogyRequestId = null,
      genealogyType = null,
      documentId = null,
      vaccinationId = null,
      animalId = null,
      dewormingRecordId = null;

  const TransferPushTarget.deworming(
    this.notificationId,
    this.animalId,
    this.dewormingRecordId,
  ) : transferId = '',
      transferType = null,
      genealogyRequestId = null,
      genealogyType = null,
      documentId = null,
      vaccinationId = null,
      calendarEventId = null;

  final String? dewormingRecordId;
  final String notificationId;
  final String transferId;
  final String? transferType;
  bool get isTransferResult =>
      NotificationItem.senderResults.contains(transferType);
  final String? genealogyRequestId;
  final String? genealogyType;
  final String? documentId;
  final String? vaccinationId;
  final String? animalId;
  final String? calendarEventId;
  static final _id = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static TransferPushTarget? parse(Map<String, dynamic>? data) {
    if (data == null || data['schemaVersion'] != '1') return null;
    final notification = data['notificationId'];
    if (notification is! String || !_id.hasMatch(notification)) return null;
    if (data['type'] == NotificationItem.dewormingReminderType) {
      final animal = data['animalId'];
      final record = data['dewormingRecordId'];
      return animal is String &&
              _id.hasMatch(animal) &&
              record is String &&
              record.trim().isNotEmpty
          ? TransferPushTarget.deworming(notification, animal, record)
          : null;
    }
    if (data['type'] == NotificationItem.calendarReminderType) {
      final eventId = data['calendarEventId'];
      return eventId is String && _id.hasMatch(eventId)
          ? TransferPushTarget.calendar(notification, eventId)
          : null;
    }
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
    final type = data['type'];
    if (type == NotificationItem.genealogyLinkAdded) {
      final animal = data['animalId'];
      if (animal is! String || !_id.hasMatch(animal)) return null;
      return TransferPushTarget.genealogy(
        notification,
        null,
        genealogyType: NotificationItem.genealogyLinkAdded,
        animalId: animal,
      );
    }
    if (type == NotificationItem.genealogyReceived ||
        NotificationItem.genealogySenderResults.contains(type)) {
      final request = data['genealogyRequestId'];
      if (request is! String || !_id.hasMatch(request)) return null;
      return TransferPushTarget.genealogy(
        notification,
        request,
        genealogyType: type as String,
      );
    }
    if (type != NotificationItem.transferReceived &&
        type != 'TRANSFER_REQUEST_RECEIVED' &&
        !NotificationItem.senderResults.contains(type)) {
      return null;
    }
    final id = data['transferId'];
    if (id is! String || !_id.hasMatch(id)) return null;
    return TransferPushTarget(
      notification,
      id,
      transferType: data['type'] as String,
    );
  }

  bool matches(NotificationItem item) {
    if (item.id != notificationId) return false;
    if (dewormingRecordId != null) {
      return item.isDewormingReminder &&
          item.animalId == animalId &&
          item.dewormingRecordId == dewormingRecordId;
    }
    if (calendarEventId != null) {
      return item.isCalendarReminder && item.calendarEventId == calendarEventId;
    }
    if (documentId != null) {
      return item.isVaccinationReminder &&
          item.animalId == animalId &&
          item.vaccinationReminder?.documentId == documentId &&
          item.vaccinationReminder?.vaccinationId == vaccinationId;
    }
    if (genealogyType == NotificationItem.genealogyLinkAdded) {
      return item.type == genealogyType && item.animalId == animalId;
    }
    if (genealogyRequestId != null) {
      return item.type == genealogyType &&
          item.genealogyRequestId == genealogyRequestId;
    }
    if (item.transferId != transferId) return false;
    return isTransferResult
        ? item.type == transferType
        : item.isTransferInvitation;
  }
}
