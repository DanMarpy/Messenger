import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web/web.dart' as web;

@JS('window._deferredInstallPrompt')
external JSAny? get _deferredInstallPrompt;

@JS('JSON.stringify')
external String _stringifyJs(JSAny? value);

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
  String? sender,
}) async {
  if (web.Notification.permission != 'granted') return;

  final cleanSender = (sender ?? '').trim();
  final cleanBody = body.trim();
  final effectiveTitle =
      cleanSender.isNotEmpty ? '$title · $cleanSender' : title;
  final effectiveBody = cleanBody.isNotEmpty
      ? (cleanSender.isNotEmpty ? 'Neue Nachricht von $cleanSender' : cleanBody)
      : 'Nachricht erhalten';

  try {
    final container = web.window.navigator.serviceWorker;
    final registration = await container.ready.toDart;
    await registration
        .showNotification(
          effectiveTitle,
          web.NotificationOptions(
            body: effectiveBody,
            icon: 'icons/Icon-192.png',
            badge: 'icons/Icon-192.png',
          ),
        )
        .toDart;
    return;
  } catch (_) {
    // Fallback, falls kein aktiver Service Worker bereitsteht
  }

  web.Notification(
    effectiveTitle,
    web.NotificationOptions(body: effectiveBody),
  );
}

bool isRunningAsPwa() {
  return web.window.matchMedia('(display-mode: standalone)').matches;
}

bool isIosWeb() {
  final ua = web.window.navigator.userAgent.toLowerCase();
  return ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod');
}

Future<bool> triggerInstallPrompt() async {
  if (_deferredInstallPrompt == null) return false;
  web.window.alert(
    'Tippe im Browser-Menü (⋮) auf „App installieren“ oder „Zum Startbildschirm hinzufügen“.',
  );
  return true;
}

String getWebPushPermission() => web.Notification.permission;

bool loadPushEnabledPref(String storageKey) {
  return web.window.localStorage.getItem(storageKey) == 'true';
}

void savePushEnabledPref(String storageKey, bool enabled) {
  web.window.localStorage.setItem(storageKey, enabled ? 'true' : 'false');
}

Future<bool> syncWebPushSubscription({
  required String userName,
  required bool enabled,
  required String vapidPublicKey,
}) async {
  final normalizedUser = userName.trim();
  if (normalizedUser.isEmpty) return false;

  final supabase = Supabase.instance.client;
  final container = web.window.navigator.serviceWorker;
  final registration = await container.ready.toDart;
  final existingSub = await registration.pushManager.getSubscription().toDart;

  if (!enabled) {
    if (existingSub != null) {
      final map =
          jsonDecode(_stringifyJs(existingSub.toJSON())) as Map<String, dynamic>;
      final endpoint = (map['endpoint'] ?? '').toString();
      if (endpoint.isNotEmpty) {
        await supabase
            .from('push_subscriptions')
            .delete()
            .eq('endpoint', endpoint);
      }
      await existingSub.unsubscribe().toDart;
    }
    return true;
  }

  final cleanedKey = vapidPublicKey.trim();
  if (cleanedKey.isEmpty) return false;

  final keyBytes = _decodeVapidPublicKey(cleanedKey);
  if (keyBytes.length != 65 || keyBytes.first != 0x04) { 
    throw StateError(
      'Ungültiger VAPID_PUBLIC_KEY (Länge: ${keyBytes.length}, erstes Byte: ${keyBytes.first})',
    );
  }

  final sub = existingSub ??
      await registration.pushManager
          .subscribe(
            web.PushSubscriptionOptionsInit(
              userVisibleOnly: true,
              applicationServerKey: keyBytes.toJS,
            ),
          )
          .toDart;

  final map = jsonDecode(_stringifyJs(sub.toJSON())) as Map<String, dynamic>;
  final keys = (map['keys'] as Map<String, dynamic>? ?? {});
  final endpoint = (map['endpoint'] ?? '').toString();
  final p256dh = (keys['p256dh'] ?? '').toString();
  final auth = (keys['auth'] ?? '').toString();

  if (endpoint.isEmpty || p256dh.isEmpty || auth.isEmpty) return false;

  await supabase.from('push_subscriptions').upsert(
    {
      'user_name': normalizedUser,
      'endpoint': endpoint,
      'p256dh': p256dh,
      'auth': auth,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    },
    onConflict: 'endpoint',
  );

  return true;
}

Uint8List _decodeVapidPublicKey(String rawKey) {
  var cleaned = rawKey.trim();
  if ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
      (cleaned.startsWith("'") && cleaned.endsWith("'"))) {
    cleaned = cleaned.substring(1, cleaned.length - 1).trim();
  }
  final normalized = cleaned.replaceAll('-', '+').replaceAll('_', '/');
  final padded = normalized.padRight(
    normalized.length + ((4 - normalized.length % 4) % 4),
    '=',
  );
  return Uint8List.fromList(base64Decode(padded));
}