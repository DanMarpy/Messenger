self.addEventListener('push', function (event) {
  const options = {
    body: 'Nachricht erhalten',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
  };
  event.waitUntil(
    self.registration.showNotification('Messenger', options)
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(clients.openWindow('/'));
});