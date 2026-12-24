import 'dart:js_interop';
import 'package:web/web.dart' as web;

@JS('window._deferredInstallPrompt')
external JSAny? get _deferredInstallPrompt;

Future<bool> requestWebPushPermission() async {
  final permission = web.Notification.permission;
  if (permission == 'granted') return true;
  if (permission == 'denied') return false;
  final result = await web.Notification.requestPermission().toDart;
  return result.toDart == 'granted';
}

Future<void> showWebPushNotification({
  required String title,
  required String body,
}) async {
  if (web.Notification.permission != 'granted') return;

  const safeBody = 'Nachricht erhalten';

  try {
    final container = web.window.navigator.serviceWorker;
    final registration = await container.ready.toDart;
    final options = web.NotificationOptions(
      body: safeBody,
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
    );
    await registration.showNotification(title, options).toDart;
    return;
  } catch (_) {
    // Fallback, falls kein aktiver Service Worker bereitsteht
  }

  web.Notification(
    title,
    web.NotificationOptions(body: safeBody),
  );
}

// NEU: Prüft Standalone-/Home-Bildschirm-Modus
bool isRunningAsPwa() {
  return web.window.matchMedia('(display-mode: standalone)').matches;
}

// NEU: Erkennt iOS-Browser
bool isIosWeb() {
  final ua = web.window.navigator.userAgent.toLowerCase();
  return ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod');
}

// NEU: Install-Prompt-Fallback für Android/Chrome
Future<bool> triggerInstallPrompt() async {
  if (_deferredInstallPrompt == null) return false;
  web.window.alert(
    'Tippe im Browser-Menü (⋮) auf „App installieren“ oder „Zum Startbildschirm hinzufügen“.',
  );
  return true;
}

// NEU: Liest gespeicherten Schalter aus localStorage und gleicht mit Browser-Recht ab
bool loadPushEnabledPref(String storageKey) {
  final raw = web.window.localStorage.getItem(storageKey);
  if (raw != 'true') return false;
  return web.Notification.permission == 'granted';
}

// NEU: Speichert Schalter dauerhaft in localStorage
void savePushEnabledPref(String storageKey, bool enabled) {
  web.window.localStorage.setItem(storageKey, enabled ? 'true' : 'false');
}