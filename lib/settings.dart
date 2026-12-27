import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsSessionInfo {
  final String name;
  final String role;

  const SettingsSessionInfo({
    required this.name,
    required this.role,
  });

  bool get isSeller => role == 'verkaeufer';
}

abstract class SettingsController implements Listenable{
  bool get pushEnabled;
  Future<bool> setPushEnabled(bool value);
}

class SettingsPage extends StatefulWidget {
  final SettingsSessionInfo session;
  final SettingsController settings;
  final SupabaseClient supabaseClient;
  final String Function(String a, String b) buildChatId;
  final bool Function() isRunningAsPwa;
  final bool Function() isIosWeb;
  final VoidCallback onTriggerInstallPrompt;

  const SettingsPage({
    super.key,
    required this.session,
    required this.settings,
    required this.supabaseClient,
    required this.buildChatId,
    required this.isRunningAsPwa,
    required this.isIosWeb,
    required this.onTriggerInstallPrompt,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  List<String> _partners = [];
  String? _selectedChatPartner;
  bool _loadingPartners = true;
  bool _deleting = false;
  bool _deletingList = false;

  SupabaseClient get _supabase => widget.supabaseClient;

  @override
  void initState() {
    super.initState();
    _loadPartnersForDelete();
  }

  Future<void> _loadPartnersForDelete() async {
    if (!widget.session.isSeller) {
      setState(() => _loadingPartners = false);
      return;
    }
    setState(() => _loadingPartners = true);
    try {
      final rows = await _supabase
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
    if (!widget.session.isSeller) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nur Verkäufer dürfen den Chatverlauf löschen.')),
      );
      return;
    }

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
    final chatId = widget.buildChatId(widget.session.name, partner);
    try {
      await _supabase.from('Messengerapp_Chat').delete().eq('chat_id', chatId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chatverlauf mit $partner wurde gelöscht.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Löschen fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _deleteOwnList() async {
    if (!widget.session.isSeller) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nur Verkäufer dürfen ihre Liste löschen.')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eigene Liste löschen?'),
        content: Text(
          'Alle Einträge in Messengerapp_List für ${widget.session.name} werden unwiderruflich gelöscht.',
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

    setState(() => _deletingList = true);
    try {
      await _supabase
          .from('Messengerapp_List')
          .delete()
          .eq('owner', widget.session.name);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Deine Liste wurde komplett gelöscht.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Liste konnte nicht gelöscht werden: $e')),
      );
    } finally {
      if (mounted) setState(() => _deletingList = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.settings;

    Widget buildContent() {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!widget.isRunningAsPwa()) ...[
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
                    if (!widget.isIosWeb()) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: widget.onTriggerInstallPrompt,
                        icon: const Icon(Icons.download),
                        label: const Text('Installieren'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          SwitchListTile(
            title: const Text('Pushnachrichten'),
            subtitle: Text(
              controller.pushEnabled
                  ? 'Status: Ja (Browser-Benachrichtigungen aktiv)'
                  : 'Status: Nein',
            ),
            value: controller.pushEnabled,
            onChanged: (val) async {
              final ok = await controller.setPushEnabled(val);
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
          if (widget.session.isSeller) ...[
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
                key: ValueKey(_selectedChatPartner),
                initialValue: _selectedChatPartner,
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
            const SizedBox(height: 24),
            Text(
              'Eigene Liste löschen',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: _deletingList ? null : _deleteOwnList,
              icon: const Icon(Icons.playlist_remove),
              label: Text(_deletingList ? 'Lösche Liste...' : 'Eigene Liste komplett löschen'),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: AnimatedBuilder(
        animation: widget.settings,
        builder: (context, _) => buildContent(),
      ),
    );
  }
}