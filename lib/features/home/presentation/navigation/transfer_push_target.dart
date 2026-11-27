import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';

class TransferPushTarget {
  const TransferPushTarget(this.notificationId, this.transferId);

  final String notificationId;
  final String transferId;
  static final _id = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static TransferPushTarget? parse(Map<String, dynamic>? data) {
    if (data == null ||
        data['schemaVersion'] != '1' ||
        data['type'] != NotificationItem.transferReceived) {
      return null;
    }
    final notification = data['notificationId'];
    final transfer = data['transferId'];
    if (notification is! String ||
        transfer is! String ||
        !_id.hasMatch(notification) ||
        !_id.hasMatch(transfer)) {
      return null;
    }
    return TransferPushTarget(notification, transfer);
  }

  bool matches(NotificationItem item) =>
      item.type == NotificationItem.transferReceived &&
      item.id == notificationId &&
      item.transferId == transferId;
}
