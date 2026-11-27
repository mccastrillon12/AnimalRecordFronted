abstract interface class PushNotifications {
  Stream<Map<String, dynamic>> get received;
  Stream<Map<String, dynamic>> get opened;
  Future<Map<String, dynamic>?> takeInitialMessage();
  Future<void> syncInstallation(String accountId);
  Future<void> detachInstallation();
}
