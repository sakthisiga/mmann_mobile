import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  static const _groups = [
    {
      'section': 'document_vault',
      'label': 'Document Vault',
      'fields': [
        {'key': 'category', 'label': 'Category'},
      ],
    },
    {
      'section': 'irrigation_log',
      'label': 'Irrigation Log',
      'fields': [
        {'key': 'source', 'label': 'Source'},
        {'key': 'duration', 'label': 'Duration'},
      ],
    },
    {
      'section': 'harvest_log',
      'label': 'Harvest Log',
      'fields': [
        {'key': 'crop', 'label': 'Crop'},
        {'key': 'quantity_type', 'label': 'Quantity Type'},
      ],
    },
    {
      'section': 'expenses',
      'label': 'Expenses',
      'fields': [
        {'key': 'category', 'label': 'Category'},
        {'key': 'bought_from', 'label': 'Bought From'},
      ],
    },
    {
      'section': 'income',
      'label': 'Income',
      'fields': [
        {'key': 'source', 'label': 'Source'},
        {'key': 'received_from', 'label': 'Received From'},
      ],
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/v1/settings/autocomplete');
      if (mounted && res.data is List) {
        setState(() {
          _items = List<Map<String, dynamic>>.from(res.data);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addItem(String section, String fieldKey) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Option'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Value'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final val = ctrl.text.trim();
              if (val.isEmpty) return;
              Navigator.pop(ctx);
              await ref.read(dioProvider).post('/v1/settings/autocomplete', data: {
                'section': section,
                'fieldKey': fieldKey,
                'value': val,
              });
              _loadAll();
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteItem(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: const Text('Are you sure you want to delete this option?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(dioProvider).delete('/v1/settings/autocomplete/$id');
    _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Autocomplete Settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: _groups.map((g) {
                final section = g['section'] as String;
                final label = g['label'] as String;
                final fields = g['fields'] as List<Map<String, String>>;
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        const Divider(),
                        ...fields.map((f) {
                          final key = f['key']!;
                          final fLabel = f['label']!;
                          final matching = _items
                              .where((i) =>
                                  i['section'] == section &&
                                  i['fieldKey'] == key)
                              .toList();
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(fLabel,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    TextButton.icon(
                                      onPressed: () => _addItem(section, key),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Add'),
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: matching
                                      .map((item) => Chip(
                                            label: Text(item['value'] ?? ''),
                                            onDeleted: () =>
                                                _deleteItem(item['id']),
                                          ))
                                      .toList(),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}
