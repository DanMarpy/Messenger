self.addEventListener('install', function (event) {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', function (event) {
  let title = 'Messenger';
  let body = 'Nachricht erhalten';
  let sender = '';
  let chatId = '';

  if (event.data) {
    try {
      const payload = event.data.json();
      if (payload && payload.title) title = String(payload.title).trim() || title;
      if (payload && payload.body) body = String(payload.body).trim() || body;
      if (payload && payload.sender) sender = String(payload.sender).trim();
      if (payload && payload.chat_id) chatId = String(payload.chat_id).trim();
    } catch (_) {
      const text = event.data.text();
      if (text) body = text;
    }
  }

  const effectiveTitle = sender ? `${title} · ${sender}` : title;
  const effectiveBody = sender ? `Neue Nachricht von ${sender}` : body;
  const notificationTag = sender
    ? `messenger-sender-${sender}`
    : (chatId ? `messenger-chat-${chatId}` : 'messenger-incoming');

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      const hasVisibleClient = clientList.some(
        (client) => client.visibilityState === 'visible'
      );

      if (hasVisibleClient) {
        return;
      }

      return self.registration.showNotification(effectiveTitle, {
        body: effectiveBody,
        icon: 'icons/Icon-192.png',
        badge: 'icons/Icon-192.png',
        tag: notificationTag,
        renotify: true,
        data: { sender, chatId },
      });
    })
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  const data = event.notification.data || {};
  const targetUrl = data.sender
    ? `./?sender=${encodeURIComponent(data.sender)}`
    : './';

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ('focus' in client) return client.focus();
      }
      if (clients.openWindow) return clients.openWindow(targetUrl);
      return null;
    })
  );
});