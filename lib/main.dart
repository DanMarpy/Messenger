import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'push_notifications_stub.dart'
    if (dart.library.js_interop) 'push_notifications_web.dart';

import 'list.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://wiyahmmnbnfieathaytb.supabase.co',
    publishableKey: 'sb_publishable_a4iY-Ypnd_q-WoMc19s1iQ_6r-l4rhi',
  );
  runApp(const MessengerApp());
}

final supabase = Supabase.instance.client;

String buildChatId(String a, String b) { // NEU: Deterministische Chat-ID für 1:1-Trennung
  final pair = [a.trim(), b.trim()]..sort(); // NEU
  return '${pair[0]}|${pair[1]}'; // NEU
} // NEU

class UserSession { // NEU: Hält Rolle und Mandanten-Zuordnung nach Login
  final String name; // NEU
  final String role; // NEU: 'verkaeufer' oder 'kaeufer'
  final String? createdBy; // NEU: Zugehöriger Verkäufer bei Käufern

  const UserSession({ // NEU
    required this.name, // NEU
    required this.role, // NEU
    this.createdBy, // NEU
  }); // NEU

  bool get isSeller => role == 'verkaeufer'; // NEU
}

// NEU: Zentrale Einstellungen für Push-Benachrichtigungen (pro Session/User)
class AppSettingsController extends ChangeNotifier {
  static const _storagePrefix = 'messenger_push_enabled_v1_'; // NEU
  static const _vapidPublicKey = String.fromEnvironment(
    'VAPID_PUBLIC_KEY',
    defaultValue: 'Bi-EVVRWIaJpoMT3wT8_xFzez3iRyP2dEcTHt_k_Qe5UasgDpHJdUOS3itCdiv9Y6CHOJ4EUbdMnLn2OU7R3cDA',
  );

  String? _activeUserKey; // NEU
  bool _pushEnabled = false;
  bool get pushEnabled => _pushEnabled;

  // NEU: Beim Login/Session-Start gespeicherten Zustand laden
  void bindUser(String userName) {
    final normalized = userName.trim();
    if (normalized.isEmpty) return;
    if (_activeUserKey == normalized) return;

    _activeUserKey = normalized;
    final key = '$_storagePrefix$normalized';
    _pushEnabled = loadPushEnabledPref(key);
    notifyListeners();

    // Im Hintergrund Subscription auffrischen, falls Push bereits aktiv war
    if (_pushEnabled && getWebPushPermission() == 'granted') {
      Future<void>.microtask(() async {
        final ok = await syncWebPushSubscription(
          userName: normalized,
          enabled: true,
          vapidPublicKey: _vapidPublicKey,
        );
        if (!ok) return;
      });
    }
  }

  Future<bool> setPushEnabled(bool enabled) async {

    final user = (_activeUserKey ?? '').trim();
    final key = '$_storagePrefix${user.isEmpty ? 'default' : user}';

    if (!enabled) {
      _pushEnabled = false;
      savePushEnabledPref(key, false); // NEU
      if (user.isNotEmpty) {
        await syncWebPushSubscription(
          userName: user,
          enabled: false,
          vapidPublicKey: _vapidPublicKey,
        );
      }
      notifyListeners();
      return true;
    }
    // NEU: Fordert im Browser Notification-Berechtigung an (falls Web)
    final granted = await requestWebPushPermission();
    if (!granted) {
      _pushEnabled = false;
      savePushEnabledPref(key, false);
      notifyListeners();
      return false;
    }

    final synced = user.isEmpty
        ? false
        : await syncWebPushSubscription(
            userName: user,
            enabled: true,
            vapidPublicKey: _vapidPublicKey,
          );

    _pushEnabled = synced;
    savePushEnabledPref(key, synced); // NEU
    notifyListeners();
    return synced;
  }
}

// NEU: Verwaltet ungelesene Chats im RAM (für Tab-Punkt & ChoiceChip-Punkt)
class UnreadChatsController extends ChangeNotifier {
  final Set<String> _unreadPartners = <String>{}; // Bestehend
  final Set<String> _seenMessageKeys = <String>{}; // Bestehend
  bool _initializedOnce = false; // NEU: Verhindert Punkte beim allerersten Snapshot
  String? _boundUser; // NEU: Aktiver Benutzer für den lokalen Stand
  final Map<String, String> _lastReadWatermarkByChat = <String, String>{}; // NEU: chatId -> letzter Stand

  bool isUnread(String partner) => _unreadPartners.contains(partner); // Bestehend
  bool get hasUnread => _unreadPartners.isNotEmpty; // NEU: Für den roten Punkt am Messenger-Tab

  void bindUser(String userName) { // NEU: Beim Login aufrufen
    if (_boundUser == userName) return; // NEU
    _boundUser = userName; // NEU
    _unreadPartners.clear(); // NEU
    _seenMessageKeys.clear(); // NEU
    _lastReadWatermarkByChat.clear(); // NEU
    _initializedOnce = false; // NEU
    notifyListeners(); // NEU
  } // NEU

  void markRead(String? partner, {String? currentUser, String? watermark}) { // GEÄNDERT: Speichert Wasserstand mit
    if (partner == null || partner.isEmpty) return; // Bestehend
    final removed = _unreadPartners.remove(partner); // Bestehend
    if (currentUser != null && currentUser.isNotEmpty) { // NEU
      final chatId = buildChatId(currentUser, partner); // NEU
      if (watermark != null && watermark.isNotEmpty) { // NEU
        _lastReadWatermarkByChat[chatId] = watermark; // NEU
      } // NEU
    } // NEU
    if (removed) notifyListeners(); // Bestehend
  } // GEÄNDERT

  String _messageWatermark(Map<String, dynamic> row) { // NEU: Sortierbarer Stand (created_at oder id)
    final createdAt = (row['created_at'] ?? '').toString(); // NEU
    final id = (row['id'] ?? '').toString(); // NEU
    return '$createdAt|$id'; // NEU
  } // NEU

  void handleIncomingMessages(
    List<Map<String, dynamic>> rows, {
    required String currentUser,
    required String? activePartner,
    required bool isMessengerTabActive,
  }) {
    bindUser(currentUser);

    if (rows.isEmpty) return; // NEU: Leeren Start-Snapshot nach Reload nicht als Seed werten

    // Beim allerersten Stream-Snapshot nur Keys merken, damit alte Chats
    // nach einem Reload nicht alle sofort als "neu" aufleuchten.
    if (!_initializedOnce) { // NEU
      for (final r in rows) { // NEU
        final sender = (r['Name'] ?? '').toString(); // NEU
        final recipient = (r['Empfaenger'] ?? '').toString(); // NEU
        final partner = sender == currentUser ? recipient : sender; // NEU
        if (partner.isEmpty || partner == currentUser) continue; // NEU
        final chatId = (r['chat_id'] ?? '').toString().isNotEmpty // NEU
            ? (r['chat_id'] ?? '').toString() // NEU
            : buildChatId(currentUser, partner); // NEU
        final wm = _messageWatermark(r); // NEU
        final prev = _lastReadWatermarkByChat[chatId]; // NEU
        if (prev == null || wm.compareTo(prev) > 0) { // NEU
          _lastReadWatermarkByChat[chatId] = wm; // NEU
        } // NEU
        final key = _messageKey(r); // GEÄNDERT: Nutzt _messageKey statt doppeltem String-Bau
        if (key != null) _seenMessageKeys.add(key); // NEU
      } // NEU
      _initializedOnce = true; // NEU
      if (isMessengerTabActive && activePartner != null) { // NEU
        _unreadPartners.remove(activePartner); // NEU
      } // NEU
      notifyListeners(); // NEU
      return; // NEU
    } // NEU

    var changed = false; // NEU
    for (final r in rows) { // Bestehend
      final sender = (r['Name'] ?? '').toString(); // Bestehend
      if (sender.isEmpty || sender == currentUser) continue; // Bestehend

      final chatId = (r['chat_id'] ?? '').toString().isNotEmpty // NEU
          ? (r['chat_id'] ?? '').toString() // NEU
          : buildChatId(currentUser, sender); // NEU
      final wm = _messageWatermark(r); // NEU
      final key = _messageKey(r) ?? '${r['id']}|${r['created_at']}|$sender'; // GEÄNDERT: Fallback ohne wm im Key
      if (!_seenMessageKeys.add(key)) continue; // Bestehend

      final isCurrentChatOpen = isMessengerTabActive && activePartner == sender; // NEU
      final lastRead = _lastReadWatermarkByChat[chatId]; // NEU
      final isNewerThanRead = lastRead == null || wm.compareTo(lastRead) > 0; // NEU

      if (isCurrentChatOpen) { // NEU
        _lastReadWatermarkByChat[chatId] = wm; // NEU
        if (_unreadPartners.remove(sender)) changed = true; // NEU
      } else if (isNewerThanRead) { // NEU
        if (_unreadPartners.add(sender)) changed = true; // NEU
      } // NEU
    } // Bestehend

    if (changed) notifyListeners();
  }

  String? _messageKey(Map<String, dynamic> row) {
    final rawId = row['id']?.toString() ?? '';
    final sender = (row['Name'] ?? '').toString().trim();
    final createdAt = (row['created_at'] ?? '').toString();
    final content = (row['Nachricht'] ?? row['text'] ?? '').toString();
    if (rawId.isNotEmpty) return 'id:$rawId';
    if (sender.isEmpty && createdAt.isEmpty && content.isEmpty) return null;
    return 'ts:$createdAt|from:$sender|len:${content.length}';
  }
}

Widget _buildUnreadDotIcon(IconData icon, {required bool showDot}) {
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Icon(icon),
      if (showDot)
        Positioned(
          right: -2,
          top: -2,
          child: Container(
            width: 9,
            height: 9,
            decoration: const BoxDecoration(
              color: Colors.redAccent,
              shape: BoxShape.circle,
            ),
          ),
        ),
    ],
  );
}

class MessengerApp extends StatefulWidget { // GEÄNDERT: StatefulWidget für AppSettingsController
  const MessengerApp({super.key});

  @override
  State<MessengerApp> createState() => _MessengerAppState();
}

class _MessengerAppState extends State<MessengerApp> {
  final AppSettingsController _settings = AppSettingsController(); // NEU
  final UnreadChatsController _unreadChats = UnreadChatsController(); // NEU

  @override
  void dispose() {
    _unreadChats.dispose(); // NEU
    _settings.dispose(); // NEU
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Messenger',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.blueGrey,
        useMaterial3: true,
      ),
      home: LoginGate(
        settings: _settings,
        unreadChats: _unreadChats, // NEU
      ),
    );
  }
}

class LoginGate extends StatefulWidget {
  final AppSettingsController settings;
  final UnreadChatsController unreadChats; // NEU
  const LoginGate({
    super.key,
    required this.settings,
    required this.unreadChats, // NEU
  });

  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _submit({required bool isRegister}) async {
    final name = _nameCtrl.text.trim();
    final pass = _passCtrl.text.trim();
    if (name.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Bitte Name und Passwort eingeben.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      Map<String, dynamic> row; // NEU: Speichert Login-Datensatz inkl. Rolle

      if (isRegister) {
        final existing = await supabase // NEU: Doppelte Namen verhindern
            .from('Messengerapp_Login') // NEU
            .select('Name') // NEU
            .eq('Name', name) // NEU
            .maybeSingle(); // NEU

        if (existing != null) { // NEU
          setState(() => _error = 'Dieser Name ist bereits vergeben.'); // NEU
          return; // NEU
        } // NEU

        row = await supabase // GEÄNDERT: Registrierung legt explizit Verkäufer an
            .from('Messengerapp_Login')
            .insert({
              'Name': name,
              'Passwort': pass,
              'rolle': 'verkaeufer', // NEU
              'erstellt_von': null, // NEU
            })
            .select() // NEU
            .single(); // NEU
      } else {
        final res = await supabase
            .from('Messengerapp_Login')
            .select()
            .eq('Name', name)
            .eq('Passwort', pass)
            .maybeSingle();

        if (res == null) {
          setState(() => _error = 'Name oder Passwort falsch.');
          return;
        }
        row = res; // NEU
      }

      final session = UserSession( // NEU: Session-Objekt aus DB-Zeile bauen
        name: (row['Name'] ?? name).toString(), // NEU
        role: (row['rolle'] ?? 'kaeufer').toString(), // NEU
        createdBy: row['erstellt_von']?.toString(), // NEU
      );

      widget.settings.bindUser(session.name); // NEU: Gespeicherten Push-Status für diesen User laden

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
       MaterialPageRoute(
          builder: (_) => BottomMenuShell( // GEÄNDERT: Übergibt UserSession + Settings
            session: session,
            settings: widget.settings, // NEU
            unreadChats: widget.unreadChats, // NEU
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = 'Fehler: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Anmeldung')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Passwort',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 20),
                if (_loading)
                  const CircularProgressIndicator()
                else
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _submit(isRegister: false),
                          child: const Text('Login'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _submit(isRegister: true),
                          child: const Text('Verkäufer-Registrierung'), // GEÄNDERT: Klarere Beschriftung
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Verkäufer: Messenger + Liste | Käufer: nur Messenger // GEÄNDERT
class BottomMenuShell extends StatefulWidget {
  final UserSession session; // GEÄNDERT: Nutzt UserSession statt currentUser-String
  final AppSettingsController settings; // NEU
  final UnreadChatsController unreadChats; // NEU
  const BottomMenuShell({
    super.key,
    required this.session,
    required this.settings, // NEU
    required this.unreadChats, // NEU
  });

  @override
  State<BottomMenuShell> createState() => _BottomMenuShellState();
}

class _BottomMenuShellState extends State<BottomMenuShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final isSeller = widget.session.isSeller;

    return AnimatedBuilder( // NEU: Reagiert auf Unread-Änderungen im Tab
      animation: widget.unreadChats,
      builder: (context, _) {
        final safeIndex = _selectedIndex.clamp(0, isSeller ? 2 : 1);

        final pages = <Widget>[
          MessengerPage(
            session: widget.session,
            settings: widget.settings,
            unreadChats: widget.unreadChats, // NEU
            isActiveTab: safeIndex == 0, // NEU
          ),
          if (isSeller) const ExcelListPage(),
          SettingsPage(session: widget.session, settings: widget.settings),
        ];

        final destinations = <NavigationDestination>[
          NavigationDestination(
            icon: _buildUnreadDotIcon(
              Icons.chat_bubble_outline,
              showDot: widget.unreadChats.hasUnread,
            ),
            selectedIcon: _buildUnreadDotIcon(
              Icons.chat_bubble,
              showDot: widget.unreadChats.hasUnread,
            ),
            label: 'Messenger',
          ),
          if (isSeller)
            const NavigationDestination(
              icon: Icon(Icons.table_chart_outlined),
              selectedIcon: Icon(Icons.table_chart),
              label: 'Liste',
            ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Einstellungen',
          ),
        ];

        return Scaffold(
          body: IndexedStack(
            index: safeIndex,
            children: pages,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: safeIndex,
            onDestinationSelected: (index) =>
                setState(() => _selectedIndex = index),
            destinations: destinations,
          ),
        );
      },
    );
  }
}

// NEU: Eigene Einstellungs-Seite für Push-Schalter & Chat-Löschung (nur Verkäufer)
class SettingsPage extends StatefulWidget {
  final UserSession session;
  final AppSettingsController settings;

  const SettingsPage({
    super.key,
    required this.session,
    required this.settings,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  List<String> _partners = [];
  String? _selectedChatPartner;
  bool _loadingPartners = true;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _loadPartnersForDelete();
  }

  Future<void> _loadPartnersForDelete() async {
    if (!widget.session.isSeller) { // NEU: Käufer laden keine Lösch-Liste
      setState(() => _loadingPartners = false);
      return;
    }
    setState(() => _loadingPartners = true);
    try {
      final rows = await supabase
          .from('Messengerapp_Login')
          .select('Name')
          .eq('rolle', 'kaeufer')
          .eq('erstellt_von', widget.session.name)
          .order('Name', ascending: true);

      final names = rows
          .map((r) => (r['Name'] ?? '').toString())
          .where((n) => n.isNotEmpty)
          .toList();

      if (!mounted) return;
      setState(() {
        _partners = names;
        _selectedChatPartner = names.isNotEmpty ? names.first : null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Partner konnten nicht geladen werden: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingPartners = false);
    }
  }

  Future<void> _deleteSelectedChatHistory() async {
    // NEU: Harte Rollen-Guard (nicht nur UI-Ausblendung)
    if (!widget.session.isSeller) { // NEU
      if (!mounted) return; // NEU
      ScaffoldMessenger.of(context).showSnackBar( // NEU
        const SnackBar(content: Text('Nur Verkäufer dürfen den Chatverlauf löschen.')), // NEU
      ); // NEU
      return; // NEU
    } // NEU

    final partner = _selectedChatPartner;
    if (partner == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chatverlauf löschen?'),
        content: Text(
          'Alle Nachrichten zwischen ${widget.session.name} und $partner werden unwiderruflich gelöscht.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Endgültig löschen'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _deleting = true);
    final chatId = buildChatId(widget.session.name, partner);
    try {
      // NEU: Löscht den kompletten 1:1-Chatverlauf anhand der deterministischen chat_id
      await supabase.from('Messengerapp_Chat').delete().eq('chat_id', chatId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar( // GEÄNDERT: Nach mounted-Guard aufrufen
        SnackBar(content: Text('Chatverlauf mit $partner wurde gelöscht.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar( // GEÄNDERT
        SnackBar(content: Text('Löschen fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: AnimatedBuilder( // NEU: Reagiert auf Änderungen am Push-Schalter
        animation: widget.settings,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!isRunningAsPwa()) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.install_mobile),
                            const SizedBox(width: 8),
                            Text(
                              'Auf Home-Bildschirm installieren',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ],
                        ),
                        if (!isIosWeb()) ...[
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => triggerInstallPrompt(),
                            icon: const Icon(Icons.download),
                            label: const Text('Installieren'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              SwitchListTile( // NEU: Pushnachrichten auf Ja/Nein stellen
                title: const Text('Pushnachrichten'),
                subtitle: Text(
                  widget.settings.pushEnabled
                      ? 'Status: Ja (Browser-Benachrichtigungen aktiv)'
                      : 'Status: Nein',
                ),
                value: widget.settings.pushEnabled,
                onChanged: (val) async {
                  final ok = await widget.settings.setPushEnabled(val);
                  if (!context.mounted) return;
                  if (val && !ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Browser hat Push-Berechtigung abgelehnt.'),
                      ),
                    );
                  }
                },
              ),
              const Divider(height: 32),
              if (widget.session.isSeller) ...[ // NEU: Lösch-Funktion ausschließlich für Verkäufer
                Text(
                  'Chatverlauf löschen (nur Verkäufer)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (_loadingPartners)
                  const LinearProgressIndicator()
                else if (_partners.isEmpty)
                  const Text('Keine Käufer-Chats vorhanden.')
                else ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey(_selectedChatPartner), // NEU: Synchronisiert bei Änderung
                    initialValue: _selectedChatPartner, // GEÄNDERT
                    decoration: const InputDecoration(
                      labelText: 'Chat auswählen',
                      border: OutlineInputBorder(),
                    ),
                    items: _partners
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (val) => setState(() => _selectedChatPartner = val),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.red),
                    onPressed: _deleting ? null : _deleteSelectedChatHistory,
                    icon: const Icon(Icons.delete_forever),
                    label: Text(_deleting ? 'Lösche...' : 'Chatverlauf komplett löschen'),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class MessengerPage extends StatefulWidget {
  final UserSession session;
  final AppSettingsController settings;
  final UnreadChatsController unreadChats;
  final bool isActiveTab;

  const MessengerPage({
    super.key,
    required this.session,
    required this.settings,
    required this.unreadChats,
    required this.isActiveTab,
  });

  @override
  State<MessengerPage> createState() => _MessengerPageState();
}

class _MessengerPageState extends State<MessengerPage> {
  final _msgCtrl = TextEditingController();

  final _stream = supabase
      .from('Messengerapp_Chat')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: true);

  List<String> _partners = [];
  String? _selectedPartner;
  bool _loadingPartners = true;
  List<Map<String, dynamic>> _latestRows = const []; // NEU: Letzter Snapshot für ChoiceChip.onSelected

  @override
  void initState() {
    super.initState();
    _loadPartners();
  }

  Future<void> _loadPartners() async {
    setState(() => _loadingPartners = true);
    try {
      if (widget.session.isSeller) {
        final rows = await supabase
            .from('Messengerapp_Login')
            .select('Name')
            .eq('rolle', 'kaeufer')
            .eq('erstellt_von', widget.session.name)
            .order('Name', ascending: true);

        final names = rows
            .map((r) => (r['Name'] ?? '').toString())
            .where((n) => n.isNotEmpty)
            .toList();

        if (!mounted) return;
        setState(() {
          _partners = names;
          if (_selectedPartner != null && !names.contains(_selectedPartner)) {
            _selectedPartner = null;
          }
          _selectedPartner ??= names.isNotEmpty ? names.first : null;
        });
        if (widget.isActiveTab && _selectedPartner != null) {
          widget.unreadChats.markRead(_selectedPartner);
        }
      } else {
        final seller = widget.session.createdBy;
        if (!mounted) return;
        setState(() {
          _partners = (seller != null && seller.isNotEmpty) ? [seller] : [];
          _selectedPartner = _partners.isNotEmpty ? _partners.first : null;
        });
        if (widget.isActiveTab && _selectedPartner != null) {
          widget.unreadChats.markRead(_selectedPartner);
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chats konnten nicht geladen werden: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingPartners = false);
    }
  }

  Future<void> _showAddBuyerDialog() async {
    if (!widget.session.isSeller) return;

    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? dialogError;
    String? createdBuyerName;

    final created = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Käufer hinzufügen'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Käufer-Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Passwort'),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(dialogError!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () async {
                final buyerName = nameCtrl.text.trim();
                final buyerPass = passCtrl.text.trim();
                if (buyerName.isEmpty || buyerPass.isEmpty) {
                  setDialogState(
                    () => dialogError = 'Bitte Name und Passwort angeben.',
                  );
                  return;
                }

                try {
                  final existing = await supabase
                      .from('Messengerapp_Login')
                      .select('Name')
                      .eq('Name', buyerName)
                      .maybeSingle();

                  if (!dialogContext.mounted) return;
                  if (existing != null) {
                    setDialogState(() => dialogError = 'Name existiert bereits.');
                    return;
                  }

                  await supabase.from('Messengerapp_Login').insert({
                    'Name': buyerName,
                    'Passwort': buyerPass,
                    'rolle': 'kaeufer',
                    'erstellt_von': widget.session.name,
                  });

                  createdBuyerName = buyerName;
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(() => dialogError = 'Fehler: $e');
                }
              },
              child: const Text('Anlegen'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    passCtrl.dispose();

    final buyerName = createdBuyerName;
    if (created == true && mounted && buyerName != null) {
      await _loadPartners();
      if (!mounted) return;
      setState(() {
        if (_partners.contains(buyerName)) {
          _selectedPartner = buyerName;
        }
      });
      widget.unreadChats.markRead(buyerName);
    }
  }

  void _logout() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginGate(
          settings: widget.settings,
          unreadChats: widget.unreadChats,
        ),
      ),
      (_) => false,
    );
  }

  Future<void> _notifyGitHubWorkflowStub({
    required String recipient,
    required String chatId,
  }) async {
    if (!widget.settings.pushEnabled) return;
    debugPrint(
      'Push hook (GitHub workflow stub): recipient=$recipient chatId=$chatId',
    );
  }

  Future<void> _sendMessage() async {
    final partner = _selectedPartner;
    if (partner == null || partner.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte zuerst einen Chatpartner auswählen.')),
      );
      return;
    }

    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    if (text.length > 4000) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nachricht ist zu lang (max. 4000 Zeichen).'),
        ),
      );
      return;
    }

    final me = widget.session.name;
    final chatId = buildChatId(me, partner);

    try {
      await supabase.from('Messengerapp_Chat').insert({
        'Name': me,
        'Empfaenger': partner,
        'chat_id': chatId,
        'Nachricht': text,
      });
      await _notifyGitHubWorkflowStub(recipient: partner, chatId: chatId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Senden fehlgeschlagen: $e')),
      );
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _castRows(Object? data) { // NEU: Muss direkt IN _MessengerPageState liegen
    if (data is! List) return const <Map<String, dynamic>>[]; // NEU
    return data // NEU
        .whereType<Map<String, dynamic>>() // NEU: Dein strikter Filter
        .map((e) => Map<String, dynamic>.from(e)) // NEU
        .toList(); // NEU
  } // NEU

  String? _latestWatermarkForChat( // NEU: Einheitliche Wasserstand-Berechnung
    List<Map<String, dynamic>> rows,
    String? chatId,
  ) {
    if (chatId == null || chatId.isEmpty) return null;
    String? latestWatermark;
    for (final r in rows) {
      if ((r['chat_id'] ?? '').toString() == chatId) {
        final wm = '${r['created_at'] ?? ''}|${r['id'] ?? ''}';
        if (latestWatermark == null || wm.compareTo(latestWatermark) > 0) {
          latestWatermark = wm;
        }
      }
    }
    return latestWatermark;
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.session.name;
    final partner = _selectedPartner;
    final activeChatId = partner == null ? null : buildChatId(me, partner);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          partner == null ? 'Messenger ($me)' : '$me ↔ $partner',
        ),
        actions: [
          if (widget.session.isSeller)
            IconButton(
              onPressed: _showAddBuyerDialog,
              icon: const Icon(Icons.person_add),
              tooltip: 'Käufer hinzufügen',
            ),
          IconButton(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            tooltip: 'Abmelden',
          ),
        ],
      ),
      body: Column(
        children: [
          AnimatedBuilder(
            animation: widget.unreadChats,
            builder: (context, _) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  border: Border(
                    bottom: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                ),
                child: _loadingPartners
                    ? const SizedBox(
                        height: 36,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _partners.isEmpty
                        ? const Text('Noch keine Chatpartner zugewiesen.')
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: _partners.map((p) {
                                final selected = p == _selectedPartner;
                                final unread = widget.unreadChats.isUnread(p);
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(p),
                                        if (unread) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(
                                              color: Colors.redAccent,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    selected: selected,
                                    onSelected: (_) {
                                      setState(() => _selectedPartner = p);
                                      widget.unreadChats.markRead( // GEÄNDERT: Mit currentUser & Wasserstand
                                        p,
                                        currentUser: me,
                                        watermark: _latestWatermarkForChat(
                                          _latestRows,
                                          buildChatId(me, p),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
              );
            },
          ),
          Expanded( // NEU: Nachrichtenbereich unter der Chip-Leiste
            child: StreamBuilder<List>( // GEÄNDERT: Kompatibel mit deinem Stream-Typ
              stream: _stream, // GEÄNDERT
              builder: (context, snapshot) { // GEÄNDERT
                final rows = _castRows(snapshot.data); // GEÄNDERT: Cast statt List<dynamic>
                _latestRows = rows; // NEU: Aktuelle Zeilen für Chip-Klick merken

                WidgetsBinding.instance.addPostFrameCallback((_) { // NEU: Unread-State nach Frame aktualisieren
                  if (!mounted) return; // NEU
                  widget.unreadChats.handleIncomingMessages( // NEU
                    rows, // NEU
                    currentUser: me, // NEU
                    activePartner: _selectedPartner, // NEU
                    isMessengerTabActive: widget.isActiveTab, // NEU
                  ); // NEU
                  if (widget.isActiveTab && _selectedPartner != null) {
                    widget.unreadChats.markRead( // GEÄNDERT
                      _selectedPartner, // Bestehend
                      currentUser: me, // Bestehend
                      watermark: _latestWatermarkForChat(rows, activeChatId), // GEÄNDERT: Ersetzt die Schleife
                    ); // GEÄNDERT
                  }
                }); // NEU

                if (activeChatId == null) { // NEU: Fallback ohne ausgewählten Chat
                  return const Center(child: Text('Kein Chat ausgewählt.')); // NEU
                } // NEU

                final chatRows = rows // NEU: Filter auf aktiven 1:1-Chat
                    .where((r) => (r['chat_id'] ?? '').toString() == activeChatId) // NEU
                    .toList(); // NEU

                return ListView.builder( // NEU: Nachrichtenliste
                  padding: const EdgeInsets.all(12), // NEU
                  itemCount: chatRows.length, // NEU
                  itemBuilder: (context, index) { // NEU
                    final r = chatRows[index]; // NEU
                    final sender = (r['Name'] ?? '').toString(); // NEU
                    final text = (r['Nachricht'] ?? '').toString(); // NEU
                    return Align( // NEU
                      alignment: sender == me // NEU
                          ? Alignment.centerRight // NEU
                          : Alignment.centerLeft, // NEU
                      child: Container( // NEU
                        margin: const EdgeInsets.symmetric(vertical: 4), // NEU
                        padding: const EdgeInsets.symmetric( // NEU
                          horizontal: 12, // NEU
                          vertical: 8, // NEU
                        ), // NEU
                        decoration: BoxDecoration( // NEU
                          color: sender == me // NEU
                              ? Theme.of(context).colorScheme.primaryContainer // NEU
                              : Theme.of(context) // NEU
                                  .colorScheme // NEU
                                  .surfaceContainerHigh, // NEU
                          borderRadius: BorderRadius.circular(12), // NEU
                        ), // NEU
                        child: Text(text), // NEU
                      ), // NEU
                    ); // NEU
                  }, // NEU
                ); // NEU
              }, // GEÄNDERT
            ), // GEÄNDERT
          ), // NEU
// Kontext danach: SafeArea mit TextField und Senden-Button
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Nachricht schreiben...',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sendMessage,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}