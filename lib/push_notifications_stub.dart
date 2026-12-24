Future<bool> requestWebPushPermission() async => false;
void showWebPushNotification({required String title, required String body}) {}
bool isRunningAsPwa() => false;
bool isIosWeb() => false;
Future<bool> triggerInstallPrompt() async => false;
// NEU: Persistenz-Stubs für Nicht-Web-Targets
bool loadPushEnabledPref(String storageKey) => false;

void savePushEnabledPref(String storageKey, bool enabled) {}