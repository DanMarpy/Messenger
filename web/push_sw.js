self.addEventListener('install', function (event) {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', function (event) {
  let title = 'Messenger';
  let body = 'Nachricht erhalten';

  if (event.data) {
    try {
      const payload = event.data.json();
      if (payload && payload.title) title = String(payload.title);
      if (payload && payload.body) body = String(payload.body);
    } catch (_) {
      const text = event.data.text();
      if (text) body = text;
    }
  }

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      const hasFocusedClient = clientList.some(
        (client) => client.visibilityState === 'visible' && client.focused
      );

      if (hasFocusedClient) {
        return;
      }

      return self.registration.showNotification(title, {
        body,
        icon: 'icons/Icon-192.png',
        badge: 'icons/Icon-192.png',
        tag: 'messenger-incoming',
        renotify: true,
      });
    })
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ('focus' in client) return client.focus();
      }
      if (clients.openWindow) return clients.openWindow('./');
      return null;
    })
  );
});