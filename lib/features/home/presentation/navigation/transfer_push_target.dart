import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';

class TransferPushTarget {
  const TransferPushTarget(this.notificationId, this.transferId)
    : genealogyRequestId = null;

  const TransferPushTarget.genealogy(
    this.notificationId,
    this.genealogyRequestId,
  ) : transferId = '';

  final String notificationId;
  final String transferId;
  final String? genealogyRequestId;
  static final _id = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static TransferPushTarget? parse(Map<String, dynamic>? data) {
    if (data == null || data['schemaVersion'] != '1') return null;
    final notification = data['notificationId'];
    if (notification is! String || !_id.hasMatch(notification)) return null;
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

  bool matches(NotificationItem item) =>
      item.id == notificationId &&
      (genealogyRequestId == null
          ? item.type == NotificationItem.transferReceived &&
                item.transferId == transferId
          : item.type == NotificationItem.genealogyReceived &&
                item.genealogyRequestId == genealogyRequestId);
}
