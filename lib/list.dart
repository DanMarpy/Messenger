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

  late final Stream<List> _stream = _supabase
      .from('Messengerapp_List')
      .stream(primaryKey: ['id'])
      .eq('owner', widget.owner)
      .order('created_at', ascending: false);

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

    try {
      await _supabase
          .from('_tableName')
          .delete()
          .eq('id', id)
          .eq('owner', owner);
    } catch (e) {
      if (!mounted) return;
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
    _wareCtrl.dispose();
    _betragCtrl.dispose();
    _notizCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ware & Einnahmen / Ausgaben')),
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
          Expanded(
            child: StreamBuilder<List>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Fehler: ${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final rows = snapshot.data!;
                double einnahmen = 0;
                double ausgaben = 0;
                for (final r in rows) {
                  final b = _parseAmount(r['betrag']);
                  if (r['typ'] == 'Einnahme') {
                    einnahmen += b;
                  } else {
                    ausgaben += b;
                  }
                }
                final saldo = einnahmen - ausgaben;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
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
                    Expanded(
                      child: SingleChildScrollView(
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
                            rows: rows.map((r) {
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
                                      onPressed: () =>
                                          _deleteEntry(r['id'].toString()),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}