Future<bool> requestWebPushPermission() async => false;

Future<void> showWebPushNotification({
  required String title,
  required String body,
  String? sender,
}) async {}

bool isRunningAsPwa() => false;

bool isIosWeb() => false;

Future<bool> triggerInstallPrompt() async => false;

String getWebPushPermission() => 'default';

bool loadPushEnabledPref(String storageKey) => false;

void savePushEnabledPref(String storageKey, bool enabled) {}

Future<bool> syncWebPushSubscription({
  required String userName,
  required bool enabled,
  required String vapidPublicKey,
}) async => false;