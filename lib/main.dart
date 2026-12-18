import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

class MessengerApp extends StatelessWidget {
  const MessengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Messenger',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.blueGrey,
        useMaterial3: true,
      ),
      home: const LoginGate(),
    );
  }
}

class LoginGate extends StatefulWidget {
  const LoginGate({super.key});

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

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => BottomMenuShell(session: session)), // GEÄNDERT: Übergibt UserSession statt nur Name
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
  const BottomMenuShell({super.key, required this.session}); // GEÄNDERT

  @override
  State<BottomMenuShell> createState() => _BottomMenuShellState();
}

class _BottomMenuShellState extends State<BottomMenuShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    if (!widget.session.isSeller) { // NEU: Käufer sehen keine Listen-Navigation
      return MessengerPage(session: widget.session); // NEU
    } // NEU

    final pages = [
      MessengerPage(session: widget.session), // GEÄNDERT
      const ExcelListPage(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Messenger',
          ),
          NavigationDestination(
            icon: Icon(Icons.table_chart_outlined),
            selectedIcon: Icon(Icons.table_chart),
            label: 'Liste',
          ),
        ],
      ),
    );
  }
}

class MessengerPage extends StatefulWidget {
  final UserSession session; // GEÄNDERT
  const MessengerPage({super.key, required this.session}); // GEÄNDERT

  @override
  State<MessengerPage> createState() => _MessengerPageState();
}

class _MessengerPageState extends State<MessengerPage> {
  final _msgCtrl = TextEditingController();

  final _stream = supabase
    .from('Messengerapp_Chat')
    .stream(primaryKey: ['id'])
    .order('created_at', ascending: true);

  List<String> _partners = []; // NEU: Isolierte Chatpartner des aktuellen Users
  String? _selectedPartner; // NEU: Aktuell geöffneter 1:1-Chat
  bool _loadingPartners = true; // NEU

  @override
  void initState() { // NEU
    super.initState(); // NEU
    _loadPartners(); // NEU: Partner beim Start laden
  } // NEU

  Future<void> _loadPartners() async { // NEU: Multi-Tenant-Filter für Chatpartner
    setState(() => _loadingPartners = true); // NEU
    try { // NEU
      if (widget.session.isSeller) { // NEU
        final rows = await supabase // NEU: Nur eigene Käufer des Verkäufers laden
            .from('Messengerapp_Login') // NEU
            .select('Name') // NEU
            .eq('rolle', 'kaeufer') // NEU
            .eq('erstellt_von', widget.session.name) // NEU
            .order('Name', ascending: true); // NEU

        final names = rows // NEU
            .map((r) => (r['Name'] ?? '').toString()) // NEU
            .where((n) => n.isNotEmpty) // NEU
            .toList(); // NEU

        if (!mounted) return; // NEU
        setState(() { // NEU
          _partners = names; // NEU
          if (_selectedPartner != null && !names.contains(_selectedPartner)) { // NEU
            _selectedPartner = null; // NEU
          } // NEU
          _selectedPartner ??= names.isNotEmpty ? names.first : null; // NEU
        }); // NEU
      } else { // NEU
        final seller = widget.session.createdBy; // NEU: Käufer sieht nur seinen Verkäufer
        if (!mounted) return; // NEU
        setState(() { // NEU
          _partners = (seller != null && seller.isNotEmpty) ? [seller] : []; // NEU
          _selectedPartner = _partners.isNotEmpty ? _partners.first : null; // NEU
        }); // NEU
      } // NEU
    } catch (e) { // NEU
      if (!mounted) return; // NEU
      ScaffoldMessenger.of(context).showSnackBar( // NEU
        SnackBar(content: Text('Chats konnten nicht geladen werden: $e')), // NEU
      ); // NEU
    } finally { // NEU
      if (mounted) setState(() => _loadingPartners = false); // NEU
    } // NEU
  } // NEU

  Future<void> _showAddBuyerDialog() async { // NEU: Verkäufer legt Käufer mit erstellt_von an
    if (!widget.session.isSeller) return; // NEU

    final nameCtrl = TextEditingController(); // NEU
    final passCtrl = TextEditingController(); // NEU
    String? dialogError; // NEU

    final created = await showDialog<bool>( // NEU
      context: context, // NEU
      builder: (context) => StatefulBuilder( // NEU
        builder: (context, setDialogState) => AlertDialog( // NEU
          title: const Text('Käufer hinzufügen'), // NEU
          content: Column( // NEU
            mainAxisSize: MainAxisSize.min, // NEU
            children: [ // NEU
              TextField( // NEU
                controller: nameCtrl, // NEU
                decoration: const InputDecoration(labelText: 'Käufer-Name'), // NEU
              ), // NEU
              const SizedBox(height: 10), // NEU
              TextField( // NEU
                controller: passCtrl, // NEU
                obscureText: true, // NEU
                decoration: const InputDecoration(labelText: 'Passwort'), // NEU
              ), // NEU
              if (dialogError != null) ...[ // NEU
                const SizedBox(height: 8), // NEU
                Text(dialogError!, style: const TextStyle(color: Colors.red)), // NEU
              ], // NEU
            ], // NEU
          ), // NEU
          actions: [ // NEU
            TextButton( // NEU
              onPressed: () => Navigator.pop(context, false), // NEU
              child: const Text('Abbrechen'), // NEU
            ), // NEU
            FilledButton( // NEU
              onPressed: () async { // NEU
                final buyerName = nameCtrl.text.trim(); // NEU
                final buyerPass = passCtrl.text.trim(); // NEU
                if (buyerName.isEmpty || buyerPass.isEmpty) { // NEU
                  setDialogState(() => dialogError = 'Bitte Name und Passwort angeben.'); // NEU
                  return; // NEU
                } // NEU

                try { // NEU
                  final existing = await supabase // NEU
                      .from('Messengerapp_Login') // NEU
                      .select('Name') // NEU
                      .eq('Name', buyerName) // NEU
                      .maybeSingle(); // NEU

                  if (existing != null) { // NEU
                    setDialogState(() => dialogError = 'Name existiert bereits.'); // NEU
                    return; // NEU
                  } // NEU

                  await supabase.from('Messengerapp_Login').insert({ // NEU
                    'Name': buyerName, // NEU
                    'Passwort': buyerPass, // NEU
                    'rolle': 'kaeufer', // NEU: Rolle fest auf Käufer gesetzt
                    'erstellt_von': widget.session.name, // NEU: Bindung an aktuellen Verkäufer
                  }); // NEU

                  if (context.mounted) Navigator.pop(context, true); // NEU
                } catch (e) { // NEU
                  setDialogState(() => dialogError = 'Fehler: $e'); // NEU
                } // NEU
              }, // NEU
              child: const Text('Anlegen'), // NEU
            ), // NEU
          ], // NEU
        ), // NEU
      ), // NEU
    ); // NEU

    final addedName = nameCtrl.text.trim(); // NEU: Vor dispose sichern
    nameCtrl.dispose(); // NEU
    passCtrl.dispose(); // NEU

    if (created == true && mounted) { // NEU
      await _loadPartners(); // NEU
      setState(() { // NEU
        if (_partners.contains(addedName)) { // NEU
          _selectedPartner = addedName; // NEU: Direkt in den neuen Chat wechseln
        } // NEU
      }); // NEU
    } // NEU
  } // NEU

  void _logout() { // NEU: Zurück zum LoginGate
    Navigator.of(context).pushAndRemoveUntil( // NEU
      MaterialPageRoute(builder: (_) => const LoginGate()), // NEU
      (_) => false, // NEU
    ); // NEU
  }

  Future<void> _sendMessage() async {
    final partner = _selectedPartner; // NEU: Aktiver Chatpartner erforderlich
    if (partner == null || partner.isEmpty) { // NEU
      ScaffoldMessenger.of(context).showSnackBar( // NEU
        const SnackBar(content: Text('Bitte zuerst einen Chatpartner auswählen.')), // NEU
      ); // NEU
      return; // NEU
    }

    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    if (text.length > 4000) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nachricht ist zu lang (max. 4000 Zeichen).')),
      );
      return;
    }

    final me = widget.session.name; // NEU

    try {
      await supabase.from('Messengerapp_Chat').insert({
        'Name': me, // GEÄNDERT
        'Empfaenger': partner, // NEU: Zielperson speichern
        'chat_id': buildChatId(me, partner), // NEU: 1:1-Chat-Schlüssel speichern
        'Nachricht': text,
      });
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

  @override
  Widget build(BuildContext context) {
    final me = widget.session.name; // NEU
    final partner = _selectedPartner; // NEU
    final activeChatId = partner == null ? null : buildChatId(me, partner); // NEU
    
    return Scaffold(
      appBar: AppBar(
        title: Text( // GEÄNDERT: Zeigt aktives 1:1-Gespräch
          partner == null ? 'Messenger ($me)' : '$me ↔ $partner', // NEU
        ),
        actions: [ // NEU: Käufer anlegen & Logout
          if (widget.session.isSeller) // NEU
            IconButton( // NEU
              onPressed: _showAddBuyerDialog, // NEU
              icon: const Icon(Icons.person_add), // NEU
              tooltip: 'Käufer hinzufügen', // NEU
            ), // NEU
          IconButton( // NEU
            onPressed: _logout, // NEU
            icon: const Icon(Icons.logout), // NEU
            tooltip: 'Abmelden', // NEU
          ), // NEU
        ], // NEU
      ),
      body: Column(
        children: [
          Container( // NEU: Horizontale Chat-Auswahlleiste
            width: double.infinity, // NEU
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), // NEU
            decoration: BoxDecoration( // NEU
              color: Theme.of(context).colorScheme.surfaceContainerLow, // NEU
              border: Border( // NEU
                bottom: BorderSide(color: Theme.of(context).dividerColor), // NEU
              ), // NEU
            ), // NEU
            child: _loadingPartners // NEU
                ? const SizedBox( // NEU
                    height: 36, // NEU
                    child: Align( // NEU
                      alignment: Alignment.centerLeft, // NEU
                      child: CircularProgressIndicator(strokeWidth: 2), // NEU
                    ), // NEU
                  ) // NEU
                : _partners.isEmpty // NEU
                    ? const Text('Noch keine Chatpartner zugewiesen.') // NEU
                    : SingleChildScrollView( // NEU
                        scrollDirection: Axis.horizontal, // NEU
                        child: Row( // NEU
                          children: _partners.map((p) { // NEU
                            final selected = p == _selectedPartner; // NEU
                            return Padding( // NEU
                              padding: const EdgeInsets.only(right: 8), // NEU
                              child: ChoiceChip( // NEU
                                label: Text(p), // NEU
                                selected: selected, // NEU
                                onSelected: (_) => setState(() => _selectedPartner = p), // NEU
                              ), // NEU
                            ); // NEU
                          }).toList(), // NEU
                        ), // NEU
                      ), // NEU
          ),
          Expanded(
            child: activeChatId == null // NEU: Guard wenn kein Partner gewählt ist
                ? const Center(child: Text('Kein Chat ausgewählt.')) // NEU
                : StreamBuilder(
                  stream: _stream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text('Fehler: ${snapshot.error}'));
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final messages = snapshot.data!.where((msg) { // GEÄNDERT: Filtert auf aktiven 1:1-Chat
                        final chatId = (msg['chat_id'] ?? '').toString(); // NEU
                        final sender = (msg['Name'] ?? '').toString(); // NEU
                        final receiver = (msg['Empfaenger'] ?? '').toString(); // NEU

                        final matchesChatId = chatId == activeChatId; // NEU
                        final matchesPair = (sender == me && receiver == partner) || // NEU
                            (sender == partner && receiver == me); // NEU
                        return matchesChatId || (chatId.isEmpty && matchesPair); // NEU
                    }).toList(); // NEU
                    if (messages.isEmpty) {
                      return const Center(child: Text('Noch keine Nachrichten.'));
                    }

                    return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length,
                        itemBuilder: (context, i) {
                          final msg = messages[i];
                          final sender = (msg['Name'] ?? 'Unbekannt').toString(); // GEÄNDERT: Nutzt me statt widget.currentUser
                          final content = (msg['Nachricht'] ?? '').toString();
                          final isMe = sender == me; // GEÄNDERT
                          return Align(
                            alignment:
                                isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.75,
                                minWidth: 80,
                              ),
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? Theme.of(context).colorScheme.primaryContainer
                                      : Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      sender,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      content.isEmpty ? '(leere Nachricht)' : content,
                                      softWrap: true,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      enabled: partner != null, // NEU: Senden nur mit gewähltem Partner
                      decoration: const InputDecoration(
                        hintText: 'Nachricht schreiben...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: partner == null ? null : _sendMessage, // GEÄNDERT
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