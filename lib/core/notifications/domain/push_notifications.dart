const calendarEventReminderType = 'CALENDAR_EVENT_REMINDER';

typedef ForegroundPush = ({
  Map<String, dynamic> data,
  String? title,
  String? body,
});

abstract interface class PushNotifications {
  Stream<ForegroundPush> get received;
  Stream<Map<String, dynamic>> get opened;
  Future<void> presentForeground(ForegroundPush message);
  Future<Map<String, dynamic>?> takeInitialMessage();
  Future<void> syncInstallation(String accountId);
  Future<void> detachInstallation();
}
