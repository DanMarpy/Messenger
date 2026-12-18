import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ExcelListPage extends StatefulWidget {
  const ExcelListPage({super.key});

  @override
  State<ExcelListPage> createState() => _ExcelListPageState();
}

class _ExcelListPageState extends State<ExcelListPage> {
  static final _supabase = Supabase.instance.client;
  final _wareCtrl = TextEditingController();
  final _betragCtrl = TextEditingController();
  final _notizCtrl = TextEditingController();
  String _typ = 'Ausgabe';

  final _stream = _supabase
      .from('excel_liste')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: false);

  Future<void> _addEntry() async {
    final ware = _wareCtrl.text.trim();
    final betragText = _betragCtrl.text.trim().replaceAll(',', '.');
    final betrag = double.tryParse(betragText);

    if (ware.isEmpty || betrag == null) return;

    await _supabase.from('excel_liste').insert({
      'ware': ware,
      'typ': _typ,
      'betrag': betrag,
      'notiz': _notizCtrl.text.trim().isEmpty ? null : _notizCtrl.text.trim(),
    });

    _wareCtrl.clear();
    _betragCtrl.clear();
    _notizCtrl.clear();
  }

  Future<void> _deleteEntry(String id) async {
    await _supabase.from('excel_liste').delete().eq('id', id);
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
                      onPressed: _addEntry,
                      child: const Text('Speichern'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder(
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
                  final b = (r['betrag'] as num).toDouble();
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
                              return DataRow(
                                cells: [
                                  DataCell(Text(r['ware'] ?? '')),
                                  DataCell(Text(r['typ'] ?? '')),
                                  DataCell(
                                    Text(
                                      '${(r['betrag'] as num).toStringAsFixed(2)} €',
                                      style: TextStyle(
                                        color: isEinnahme
                                            ? Colors.green
                                            : Colors.red,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  DataCell(Text(r['notiz'] ?? '-')),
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