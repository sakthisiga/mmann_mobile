import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/farm_activities.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../state/autocomplete_settings_provider.dart';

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
    {
      'section': 'calendar',
      'label': 'Calendar Events',
      'fields': [
        {'key': 'event_category', 'label': 'Event Categories & Color'},
      ],
    },
  ];

  static const _eventColorSwatches = [
    '#6366F1',
    '#10B981',
    '#06B6D4',
    '#F59E0B',
    '#EC4899',
    '#EF4444',
    '#8B5CF6',
    '#14B8A6',
  ];

  String _eventName(String raw) {
    final idx = raw.lastIndexOf('|');
    return idx > 0 ? raw.substring(0, idx) : raw;
  }

  String _eventColorHex(String raw) {
    final idx = raw.lastIndexOf('|');
    return idx > 0 ? raw.substring(idx + 1) : '#6366F1';
  }

  Color _parseColor(String hex) {
    final clean = hex.replaceAll('#', '');
    if (clean.length == 6) {
      return Color(int.tryParse('FF$clean', radix: 16) ?? 0xFF6366F1);
    }
    return const Color(0xFF6366F1);
  }

  Future<void> _addEventCategory() async {
    final ctrl = TextEditingController();
    String selectedColor = _eventColorSwatches.first;
    String? errorText;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final loc = AppLocalizations.of(ctx);
          return AlertDialog(
            title: Text(loc.tr('i18n_add_option')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  onChanged: (_) {
                    if (errorText != null) setDialogState(() => errorText = null);
                  },
                  decoration: InputDecoration(
                    labelText: loc.tr('i18n_value'),
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _eventColorSwatches.map((hex) {
                    final sel = selectedColor == hex;
                    return InkWell(
                      onTap: () => setDialogState(() => selectedColor = hex),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: _parseColor(hex),
                          shape: BoxShape.circle,
                          border: sel ? Border.all(color: Colors.black, width: 2.5) : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final val = ctrl.text.trim();
                  if (val.isEmpty) {
                    setDialogState(() => errorText = loc.tr('i18n_value_required'));
                    return;
                  }
                  Navigator.pop(ctx);
                  await ref.read(dioProvider).post('/v1/settings/autocomplete', data: {
                    'section': 'calendar',
                    'fieldKey': 'event_category',
                    'value': '$val|$selectedColor',
                  });
                  _loadAll(forceRefresh: true);
                },
                child: Text(loc.tr('i18n_add')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editEventCategory(Map<String, dynamic> item) async {
    final raw = (item['value'] ?? '').toString();
    final ctrl = TextEditingController(text: _eventName(raw));
    String selectedColor = _eventColorHex(raw);
    String? errorText;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final loc = AppLocalizations.of(ctx);
          return AlertDialog(
            title: Text(loc.tr('i18n_edit_option')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  onChanged: (_) {
                    if (errorText != null) setDialogState(() => errorText = null);
                  },
                  decoration: InputDecoration(
                    labelText: loc.tr('i18n_value'),
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _eventColorSwatches.map((hex) {
                    final sel = selectedColor.toUpperCase() == hex.toUpperCase();
                    return InkWell(
                      onTap: () => setDialogState(() => selectedColor = hex),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: _parseColor(hex),
                          shape: BoxShape.circle,
                          border: sel ? Border.all(color: Colors.black, width: 2.5) : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final val = ctrl.text.trim();
                  if (val.isEmpty) {
                    setDialogState(() => errorText = loc.tr('i18n_value_required'));
                    return;
                  }
                  Navigator.pop(ctx);
                  await ref.read(dioProvider).put(
                    '/v1/settings/autocomplete/${item['id']}',
                    data: {
                      'section': 'calendar',
                      'fieldKey': 'event_category',
                      'value': '$val|$selectedColor',
                    },
                  );
                  _loadAll(forceRefresh: true);
                },
                child: Text(loc.tr('i18n_save')),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll({bool forceRefresh = false}) async {
    try {
      final items = await ref
          .read(autocompleteSettingsProvider.notifier)
          .load(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _items = items;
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
        builder: (ctx, setDialogState) {
          final loc = AppLocalizations.of(ctx);
          return AlertDialog(
          title: Text(loc.tr('i18n_add_option')),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            onChanged: (_) {
              if (errorText != null) setDialogState(() => errorText = null);
            },
            decoration: InputDecoration(
              labelText: loc.tr('i18n_value'),
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final val = ctrl.text.trim();
                if (val.isEmpty) {
                  setDialogState(() => errorText = loc.tr('i18n_value_required'));
                  return;
                }
                Navigator.pop(ctx);
                await ref.read(dioProvider).post('/v1/settings/autocomplete', data: {
                  'section': section,
                  'fieldKey': fieldKey,
                  'value': val,
                });
                _loadAll(forceRefresh: true);
              },
              child: Text(loc.tr('i18n_add')),
            ),
          ],
        );
        },
      ),
    );
  }

  Future<void> _editItem(Map<String, dynamic> item) async {
    final ctrl = TextEditingController(text: (item['value'] ?? '').toString());
    String? errorText;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final loc = AppLocalizations.of(ctx);
          return AlertDialog(
          title: Text(loc.tr('i18n_edit_option')),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            onChanged: (_) {
              if (errorText != null) setDialogState(() => errorText = null);
            },
            decoration: InputDecoration(
              labelText: loc.tr('i18n_value'),
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final val = ctrl.text.trim();
                if (val.isEmpty) {
                  setDialogState(() => errorText = loc.tr('i18n_value_required'));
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
                _loadAll(forceRefresh: true);
              },
              child: Text(loc.tr('i18n_save')),
            ),
          ],
        );
        },
      ),
    );
  }

  Future<void> _deleteItem(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return AlertDialog(
          title: Text(loc.tr('i18n_confirm_delete')),
          content: Text(loc.tr('i18n_confirm_delete_option')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(loc.tr('cancel'))),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(loc.tr('i18n_delete'))),
          ],
        );
      },
    );
    if (ok != true) return;
    await ref.read(dioProvider).delete('/v1/settings/autocomplete/$id');
    _loadAll(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(loc.tr('i18n_autocomplete_settings'))),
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
                        if (section == 'calendar') ...[
                          Builder(builder: (_) {
                            final catItems = _items
                                .where((i) =>
                                    i['section'] == 'calendar' &&
                                    i['fieldKey'] == 'event_category')
                                .toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Event Categories & Color (${catItems.length})',
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    TextButton.icon(
                                      onPressed: _addEventCategory,
                                      icon: const Icon(Icons.add, size: 16),
                                      label: Text(loc.tr('i18n_add')),
                                    ),
                                  ],
                                ),
                                if (catItems.isEmpty)
                                  Text(loc.tr('i18n_no_options_yet'),
                                      style: const TextStyle(fontSize: 12, color: Colors.grey))
                                else
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: catItems.map((item) {
                                      final raw = (item['value'] ?? '').toString();
                                      final c = _parseColor(_eventColorHex(raw));
                                      return InputChip(
                                        avatar: Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: c,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        label: Text(_eventName(raw)),
                                        onPressed: () => _editEventCategory(item),
                                        onDeleted: () => _deleteItem(item['id']),
                                      );
                                    }).toList(),
                                  ),
                              ],
                            );
                          }),
                        ] else if (section == 'irrigation_log') ...[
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
