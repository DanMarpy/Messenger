import 'dart:async'; // NEU: Für unawaited beim Channel-Cleanup
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ExcelListPage extends StatefulWidget {
  final String owner;

  const ExcelListPage({
    super.key,
    required this.owner,
  });

  @override
  State<ExcelListPage> createState() => _ExcelListPageState();
}

class _ExcelListPageState extends State<ExcelListPage> {
  static const String _tableName = 'Messengerapp_List';
  static final _supabase = Supabase.instance.client;
  final _wareCtrl = TextEditingController();
  final _betragCtrl = TextEditingController();
  final _notizCtrl = TextEditingController();
  String _typ = 'Ausgabe';
  bool _saving = false;
  bool _loading = true; // NEU
  String? _error; // NEU
  List<Map<String, dynamic>> _rows = const []; // GEÄNDERT: Expliziter State statt StreamBuilder

  RealtimeChannel? _channel; // NEU

  @override
  void initState() { // NEU
    super.initState(); // NEU
    _reloadEntries(); // NEU
    _subscribeRealtime(); // NEU
  } // NEU

  void _subscribeRealtime() { // NEU: Ergänzt den Reload um Live-Events anderer Clients
    final owner = widget.owner.trim();
    if (owner.isEmpty) return;

    _channel = _supabase
        .channel('public:$_tableName:$owner')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: _tableName,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner',
            value: owner,
          ),
          callback: (_) => _reloadEntries(silent: true),
        )
        .subscribe();
  }

  Future<void> _reloadEntries({bool silent = false}) async { // NEU: Zuverlässiger DB-Abgleich
    final owner = widget.owner.trim();
    if (owner.isEmpty) return;

    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final data = await _supabase
          .from(_tableName)
          .select()
          .eq('owner', owner)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _addEntry() async {
    final owner = widget.owner.trim();
    final ware = _wareCtrl.text.trim();
    final betragText = _betragCtrl.text.trim().replaceAll(',', '.');
    final betrag = double.tryParse(betragText);

    if (owner.isEmpty || ware.isEmpty || betrag == null || betrag <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bitte Ware und einen Betrag größer als 0 eingeben.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await _supabase.from(_tableName).insert({
        'owner': owner,
        'ware': ware,
        'typ': _typ,
        'betrag': betrag,
        'notiz': _notizCtrl.text.trim().isEmpty ? null : _notizCtrl.text.trim(),
      });

      _wareCtrl.clear();
      _betragCtrl.clear();
      _notizCtrl.clear();

      await _reloadEntries(silent: true); // NEU: Sofortiger Abgleich nach Insert
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Speichern fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteEntry(String id) async {
    final owner = widget.owner.trim();
    if (owner.isEmpty || id.isEmpty) return;

    final previousRows = List<Map<String, dynamic>>.from(_rows); // NEU: Rollback-Sicherung
    setState(() { // NEU: Sofort aus GUI entfernen
      _rows = _rows.where((r) => r['id'].toString() != id).toList(); // NEU
    }); // NEU

    try {
      await _supabase
          .from(_tableName)
          .delete()
          .eq('id', id)
          .eq('owner', owner);

      await _reloadEntries(silent: true); // NEU: Unabhängig von Realtime nachladen
    } catch (e) {
      if (!mounted) return;
      setState(() => _rows = previousRows); // NEU: Bei Fehler wiederherstellen
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Löschen fehlgeschlagen: $e')),
      );
    }
  }

  double _parseAmount(dynamic value) {
    if (value is num) return value.toDouble();
    if (value == null) return 0;
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? 0;
  }

  @override
  void dispose() {
    final ch = _channel; // NEU
    if (ch != null) { // NEU
      unawaited(_supabase.removeChannel(ch)); // NEU
    } // NEU
    _wareCtrl.dispose();
    _betragCtrl.dispose();
    _notizCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double einnahmen = 0;
    double ausgaben = 0;
    for (final r in _rows) { // GEÄNDERT: Nutzt _rows statt StreamBuilder-Snapshot
      final b = _parseAmount(r['betrag']);
      if (r['typ'] == 'Einnahme') {
        einnahmen += b;
      } else {
        ausgaben += b;
      }
    }
    final saldo = einnahmen - ausgaben;

    return Scaffold(
      appBar: AppBar(title: const Text('Ware & Einnahmen / Ausgaben'),
      actions: [ // NEU: Manueller Refresh-Button
          IconButton( // NEU
            icon: const Icon(Icons.refresh), // NEU
            tooltip: 'Aktualisieren', // NEU
            onPressed: () => _reloadEntries(), // NEU
          ), // NEU
        ], // NEU
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _wareCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ware / Posten',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _betragCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Betrag (€)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    DropdownButton<String>(
                      value: _typ,
                      items: const [
                        DropdownMenuItem(value: 'Ausgabe', child: Text('Ausgabe')),
                        DropdownMenuItem(
                          value: 'Einnahme',
                          child: Text('Einnahme'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _typ = val);
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _notizCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Notiz (optional)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _saving ? null : _addEntry,
                      child: Text(_saving ? '...' : 'Speichern'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding( // GEÄNDERT: Summenleiste direkt aus _rows (vorher im StreamBuilder)
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Einnahmen: ${einnahmen.toStringAsFixed(2)} €',
                  style: const TextStyle(color: Colors.green),
                ),
                Text(
                  'Ausgaben: ${ausgaben.toStringAsFixed(2)} €',
                  style: const TextStyle(color: Colors.red),
                ),
                Text(
                  'Saldo: ${saldo.toStringAsFixed(2)} €',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded( // GEÄNDERT: StreamBuilder entfernt, direkt _loading / _error / RefreshIndicator + _rows
            child: _loading // NEU
                ? const Center(child: CircularProgressIndicator()) // NEU
                : _error != null // NEU
                    ? Center(child: Text('Fehler: $_error')) // NEU
                    : RefreshIndicator( // NEU: Pull-to-Refresh
                        onRefresh: () => _reloadEntries(), // NEU
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(), // NEU: Erlaubt Pull-to-Refresh auch bei wenig Zeilen
                          scrollDirection: Axis.horizontal,
                          child: SingleChildScrollView(
                            child: DataTable(
                              columns: const [
                                DataColumn(label: Text('Ware')),
                                DataColumn(label: Text('Typ')),
                                DataColumn(label: Text('Betrag')),
                                DataColumn(label: Text('Notiz')),
                                DataColumn(label: Text('')),
                              ],
                              rows: _rows.map((r) { // GEÄNDERT: _rows statt snapshot.data!
                                final id = r['id']?.toString() ?? ''; // NEU: Null-sichere ID
                                final isEinnahme = r['typ'] == 'Einnahme';
                                final amount = _parseAmount(r['betrag']);
                                return DataRow(
                                  cells: [
                                    DataCell(Text((r['ware'] ?? '').toString())),
                                    DataCell(Text((r['typ'] ?? '').toString())),
                                    DataCell(
                                      Text(
                                        '${amount.toStringAsFixed(2)} €',
                                        style: TextStyle(
                                          color: isEinnahme
                                              ? Colors.green
                                              : Colors.red,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        (r['notiz'] ?? '').toString().isEmpty
                                            ? '-'
                                            : (r['notiz'] ?? '').toString(),
                                      ),
                                    ),
                                    DataCell(
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                        ),
                                        onPressed: id.isEmpty // GEÄNDERT: Guard bei leerer ID
                                            ? null
                                            : () => _deleteEntry(id),
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}