import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/farm_activities.dart';
import '../../../core/network/dio_client.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String _selectedActivityForSettings = 'Watering';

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
      'label': 'Activity Log',
      'fields': [
        {'key': 'activity_type', 'label': 'Activity Types (1st Dropdown)'},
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
        {'key': 'bought_from', 'label': 'Bought From'},
      ],
    },
    {
      'section': 'income',
      'label': 'Income',
      'fields': [
        {'key': 'activity_type', 'label': 'Custom Activity Types'},
        {'key': 'source', 'label': 'Irrigation Source / Sub-Options'},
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
    String? errorText;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Option'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            onChanged: (_) {
              if (errorText != null) setDialogState(() => errorText = null);
            },
            decoration: InputDecoration(
              labelText: 'Value',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final val = ctrl.text.trim();
                if (val.isEmpty) {
                  setDialogState(() => errorText = 'Value is required');
                  return;
                }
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
      ),
    );
  }

  Future<void> _editItem(Map<String, dynamic> item) async {
    final ctrl = TextEditingController(text: (item['value'] ?? '').toString());
    String? errorText;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Option'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            onChanged: (_) {
              if (errorText != null) setDialogState(() => errorText = null);
            },
            decoration: InputDecoration(
              labelText: 'Value',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final val = ctrl.text.trim();
                if (val.isEmpty) {
                  setDialogState(() => errorText = 'Value is required');
                  return;
                }
                Navigator.pop(ctx);
                await ref.read(dioProvider).put(
                  '/v1/settings/autocomplete/${item['id']}',
                  data: {
                    'section': item['section'],
                    'fieldKey': item['fieldKey'],
                    'value': val,
                  },
                );
                _loadAll();
              },
              child: const Text('Save'),
            ),
          ],
        ),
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
                        if (section == 'irrigation_log') ...[
                          Builder(builder: (_) {
                            final activityItems = _items
                                .where((i) =>
                                    i['section'] == 'irrigation_log' &&
                                    i['fieldKey'] == 'activity_type')
                                .toList();
                            final activityTypes = getActivityTypesList(_items);
                            if (activityTypes.isNotEmpty &&
                                !activityTypes.contains(_selectedActivityForSettings)) {
                              _selectedActivityForSettings = activityTypes.contains('Watering')
                                  ? 'Watering'
                                  : activityTypes.first;
                            }
                            final subKey = activitySubFieldKey(_selectedActivityForSettings);
                            final subMatching = _items
                                .where((i) =>
                                    i['section'] == 'irrigation_log' &&
                                    i['fieldKey'] == subKey)
                                .toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '1st Dropdown · Activity Types (${activityItems.length})',
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => _addItem('irrigation_log', 'activity_type'),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Add'),
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: activityItems.map((item) {
                                    final val = (item['value'] ?? '').toString();
                                    final selected = val == _selectedActivityForSettings;
                                    final subCount = _items
                                        .where((i) =>
                                            i['section'] == 'irrigation_log' &&
                                            i['fieldKey'] == activitySubFieldKey(val))
                                        .length;
                                    return InputChip(
                                      selected: selected,
                                      label: Text(
                                        '$val ($subCount)',
                                        style: TextStyle(
                                          color: selected
                                              ? Colors.white
                                              : (Theme.of(context).brightness == Brightness.dark
                                                  ? const Color(0xFFF4F5F7)
                                                  : const Color(0xFF0D0E12)),
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      deleteIconColor: selected ? Colors.white : null,
                                      onSelected: (_) => setState(() => _selectedActivityForSettings = val),
                                      avatar: InkWell(
                                        onTap: () => _editItem(item),
                                        child: Icon(
                                          Icons.edit,
                                          size: 15,
                                          color: selected ? Colors.white : null,
                                        ),
                                      ),
                                      onDeleted: () => _deleteItem(item['id']),
                                    );
                                  }).toList(),
                                ),
                                const Divider(height: 24),
                                if (activityTypes.isEmpty)
                                  const Text(
                                    'Add Activity Types above first.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey),
                                  )
                                else ...[
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '2nd Dropdown · Options for $_selectedActivityForSettings (${subMatching.length})',
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () => _addItem('irrigation_log', subKey),
                                        icon: const Icon(Icons.add, size: 16),
                                        label: const Text('Add'),
                                      ),
                                    ],
                                  ),
                                  if (subMatching.isEmpty)
                                    const Text(
                                      'No options added yet.',
                                      style: TextStyle(fontSize: 12, color: Colors.grey),
                                    )
                                  else
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: subMatching
                                          .map((item) => InputChip(
                                                label: Text(item['value'] ?? ''),
                                                onPressed: () => _editItem(item),
                                                onDeleted: () => _deleteItem(item['id']),
                                              ))
                                          .toList(),
                                    ),
                                ],
                              ],
                            );
                          }),
                        ] else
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
                                      .map((item) => InputChip(
                                            label: Text(item['value'] ?? ''),
                                            onPressed: () => _editItem(item),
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
