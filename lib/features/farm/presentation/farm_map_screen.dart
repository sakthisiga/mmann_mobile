import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mmann_mobile/core/localization/app_localizations.dart';
import 'package:mmann_mobile/core/localization/locale_provider.dart';
import 'package:mmann_mobile/core/network/dio_client.dart';
import 'package:mmann_mobile/features/farm/state/farm_notifier.dart';

class FarmLayoutItem {
  final String id;
  final String farmId;
  final String itemType; // plot | pipeline | borewell | well | gatevalve
  final String label;
  final String? crop;
  final String geometryJson;
  final String? color;
  final String? notes;

  FarmLayoutItem({
    required this.id,
    required this.farmId,
    required this.itemType,
    required this.label,
    this.crop,
    required this.geometryJson,
    this.color,
    this.notes,
  });

  factory FarmLayoutItem.fromJson(Map<String, dynamic> json) {
    return FarmLayoutItem(
      id: json['id']?.toString() ?? '',
      farmId: json['farmId']?.toString() ?? '',
      itemType: json['itemType']?.toString() ?? 'plot',
      label: json['label']?.toString() ?? '',
      crop: json['crop']?.toString(),
      geometryJson: json['geometryJson']?.toString() ?? '{}',
      color: json['color']?.toString(),
      notes: json['notes']?.toString(),
    );
  }
}

class FarmMapScreen extends ConsumerStatefulWidget {
  const FarmMapScreen({super.key});

  @override
  ConsumerState<FarmMapScreen> createState() => _FarmMapScreenState();
}

class _FarmMapScreenState extends ConsumerState<FarmMapScreen> {
  String _activeTool = 'select'; // select | plot | pipeline | road | borewell | well | gatevalve | tree | crop | label
  String _pipeSize = 'sub_2_5in'; // main_4in | sub_2_5in | lateral_1in | drip_16mm
  List<FarmLayoutItem> _items = [];
  List<Offset> _draftPoints = [];
  FarmLayoutItem? _selectedItem;
  bool _loading = false;
  String? _loadedFarmId;
  final TransformationController _transformCtrl = TransformationController();
  double _zoom = 1.0;

  static const double _canvasWidth = 800;
  static const double _canvasHeight = 520;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(() {
      final s = _transformCtrl.value.getMaxScaleOnAxis();
      if ((s - _zoom).abs() > 0.01 && mounted) {
        setState(() => _zoom = s);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
      if (farmId != null) {
        _loadLayout(farmId);
      }
    });
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _setZoom(double next) {
    final clamped = next.clamp(0.25, 4.0);
    final current = _transformCtrl.value;
    final tx = current.storage[12];
    final ty = current.storage[13];
    _transformCtrl.value = Matrix4.identity()
      ..setTranslationRaw(tx, ty, 0)
      ..scaleByDouble(clamped, clamped, 1.0, 1.0);
    setState(() => _zoom = clamped);
  }

  void _fitToContent(Size viewport) {
    if (_items.isEmpty) {
      _transformCtrl.value = Matrix4.identity();
      setState(() => _zoom = 1.0);
      return;
    }
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    for (final item in _items) {
      try {
        final decoded = jsonDecode(item.geometryJson) as Map<String, dynamic>;
        if (decoded['points'] is List) {
          for (final p in decoded['points'] as List) {
            final x = (p['x'] as num).toDouble();
            final y = (p['y'] as num).toDouble();
            minX = min(minX, x);
            minY = min(minY, y);
            maxX = max(maxX, x);
            maxY = max(maxY, y);
          }
        } else {
          final x = (decoded['x'] as num?)?.toDouble() ?? 0;
          final y = (decoded['y'] as num?)?.toDouble() ?? 0;
          minX = min(minX, x - 35);
          minY = min(minY, y - 35);
          maxX = max(maxX, x + 35);
          maxY = max(maxY, y + 35);
        }
      } catch (_) {}
    }
    if (!minX.isFinite || !maxX.isFinite) {
      _transformCtrl.value = Matrix4.identity();
      setState(() => _zoom = 1.0);
      return;
    }
    const pad = 60.0;
    final cw = max(maxX - minX + pad * 2, 160.0);
    final ch = max(maxY - minY + pad * 2, 160.0);
    final scale = min(viewport.width / cw, viewport.height / ch).clamp(0.25, 2.0);
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    final tx = viewport.width / 2 - cx * scale;
    final ty = viewport.height / 2 - cy * scale;
    _transformCtrl.value = Matrix4.identity()
      ..setTranslationRaw(tx, ty, 0)
      ..scaleByDouble(scale, scale, 1.0, 1.0);
    setState(() => _zoom = scale);
  }

  String? _getGroupId(String geometryJson) {
    try {
      final decoded = jsonDecode(geometryJson) as Map<String, dynamic>;
      final gid = decoded['groupId']?.toString().trim();
      return (gid != null && gid.isNotEmpty) ? gid : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _setGroupIdOnItem(FarmLayoutItem item, String? groupId) async {
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(item.geometryJson) as Map);
      if (groupId != null && groupId.isNotEmpty) {
        decoded['groupId'] = groupId;
      } else {
        decoded.remove('groupId');
      }
      await _updateItem(
        item,
        label: item.label,
        crop: item.crop,
        notes: item.notes,
        geometryJson: jsonEncode(decoded),
        color: item.color,
      );
    } catch (_) {}
  }

  Future<void> _showGroupPickerSheet(FarmLayoutItem seed) async {
    final existingGid = _getGroupId(seed.geometryJson);
    final selected = <String>{
      seed.id,
      if (existingGid != null)
        ..._items.where((i) => _getGroupId(i.geometryJson) == existingGid).map((i) => i.id),
    };

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Group Items with "${seed.label}"',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView(
                    shrinkWrap: true,
                    children: _items.map((it) {
                      final checked = selected.contains(it.id);
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text(it.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text(it.itemType.toUpperCase(), style: const TextStyle(fontSize: 10)),
                        onChanged: it.id == seed.id
                            ? null
                            : (val) => setSheetState(() {
                                  if (val == true) {
                                    selected.add(it.id);
                                  } else {
                                    selected.remove(it.id);
                                  }
                                }),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (existingGid != null)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            final members = _items.where((i) => _getGroupId(i.geometryJson) == existingGid).toList();
                            for (final m in members) {
                              await _setGroupIdOnItem(m, null);
                            }
                          },
                          child: const Text('Ungroup'),
                        ),
                      ),
                    if (existingGid != null) const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: selected.length < 2
                            ? null
                            : () async {
                                Navigator.pop(ctx);
                                final gid = existingGid ?? 'grp_${DateTime.now().millisecondsSinceEpoch}';
                                final targets = _items.where((i) => selected.contains(i.id)).toList();
                                for (final t in targets) {
                                  await _setGroupIdOnItem(t, gid);
                                }
                              },
                        child: Text('Group (${selected.length})'),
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

  Future<void> _duplicateItem(FarmLayoutItem item) async {
    String nextGeom = item.geometryJson;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(item.geometryJson) as Map);
      if (decoded['points'] is List) {
        decoded['points'] = (decoded['points'] as List)
            .map((p) => {
                  'x': ((p['x'] as num).toDouble() + 30).round(),
                  'y': ((p['y'] as num).toDouble() + 30).round(),
                })
            .toList();
      } else {
        decoded['x'] = ((decoded['x'] as num?)?.toDouble() ?? 0) + 30;
        decoded['y'] = ((decoded['y'] as num?)?.toDouble() ?? 0) + 30;
      }
      nextGeom = jsonEncode(decoded);
    } catch (_) {}
    await _createItem(
      itemType: item.itemType,
      label: '${item.label} Copy',
      crop: item.crop,
      geometryJson: nextGeom,
      color: item.color ?? '#22C55E',
      notes: item.notes,
    );
  }

  Future<void> _loadLayout(String farmId) async {
    setState(() {
      _loading = true;
      _loadedFarmId = farmId;
    });
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.get('/v1/farms/$farmId/layout');
      final list = (resp.data as List<dynamic>? ?? [])
          .map((e) => FarmLayoutItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (mounted) {
        setState(() {
          _items = list;
          _selectedItem = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load farm map: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _createItem({
    required String itemType,
    required String label,
    String? crop,
    required String geometryJson,
    required String color,
    String? notes,
  }) async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.post('/v1/farms/$farmId/layout', data: {
        'itemType': itemType,
        'label': label,
        'crop': crop,
        'geometryJson': geometryJson,
        'color': color,
        'notes': notes,
      });
      final created = FarmLayoutItem.fromJson(Map<String, dynamic>.from(resp.data));
      if (mounted) {
        setState(() {
          _items = [..._items, created];
          _selectedItem = created;
          _draftPoints = [];
          if (itemType != 'label') {
            _activeTool = 'select';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save item: $e')),
        );
      }
    }
  }

  Future<void> _updateItem(
    FarmLayoutItem item, {
    required String label,
    String? crop,
    String? notes,
    String? geometryJson,
    String? color,
  }) async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.put('/v1/farms/$farmId/layout/${item.id}', data: {
        'itemType': item.itemType,
        'label': label,
        'crop': crop,
        'geometryJson': geometryJson ?? item.geometryJson,
        'color': color ?? item.color,
        'notes': notes,
      });
      final updated = FarmLayoutItem.fromJson(Map<String, dynamic>.from(resp.data));
      if (mounted) {
        setState(() {
          _items = _items.map((e) => e.id == updated.id ? updated : e).toList();
          _selectedItem = updated;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update item: $e')),
        );
      }
    }
  }

  Future<void> _deleteItem(FarmLayoutItem item) async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    try {
      final dio = ref.read(dioProvider);
      await dio.delete('/v1/farms/$farmId/layout/${item.id}');
      if (mounted) {
        setState(() {
          _items = _items.where((e) => e.id != item.id).toList();
          if (_selectedItem?.id == item.id) _selectedItem = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete item: $e')),
        );
      }
    }
  }

  String _defaultColor(String type) {
    switch (type) {
      case 'plot':
        return '#22c55e';
      case 'pipeline':
        return '#0ea5e9';
      case 'borewell':
        return '#2563eb';
      case 'well':
        return '#0d9488';
      case 'gatevalve':
        return '#f59e0b';
      case 'road':
        return '#64748b';
      case 'tree':
        return '#15803d';
      case 'crop':
        return '#16a34a';
      case 'home':
        return '#7c3aed';
      default:
        return '#22c55e';
    }
  }

  String _defaultLabel(String type) {
    switch (type) {
      case 'plot':
        return 'Plot ${_items.where((e) => e.itemType == 'plot').length + 1}';
      case 'pipeline':
        return 'Pipeline ${_items.where((e) => e.itemType == 'pipeline').length + 1}';
      case 'borewell':
        return 'Borewell ${_items.where((e) => e.itemType == 'borewell').length + 1}';
      case 'well':
        return 'Well ${_items.where((e) => e.itemType == 'well').length + 1}';
      case 'gatevalve':
        return 'Gate Valve ${_items.where((e) => e.itemType == 'gatevalve').length + 1}';
      case 'road':
        return 'Road ${_items.where((e) => e.itemType == 'road').length + 1}';
      case 'tree':
        return 'Tree ${_items.where((e) => e.itemType == 'tree').length + 1}';
      case 'crop':
        return 'Crop ${_items.where((e) => e.itemType == 'crop').length + 1}';
      case 'home':
        return 'Home ${_items.where((e) => e.itemType == 'home').length + 1}';
      case 'label':
        return 'Custom Label';
      default:
        return 'Item';
    }
  }

  void _handleCanvasTap(Offset localPosition) {
    if (_activeTool == 'select') {
      final hit = _hitTest(localPosition);
      setState(() => _selectedItem = hit);
      if (hit != null) {
        _showInspectorSheet(hit);
      }
      return;
    }

    if (_activeTool == 'plot' || _activeTool == 'pipeline' || _activeTool == 'road') {
      setState(() {
        _draftPoints = [..._draftPoints, localPosition];
      });
      return;
    }

    // Point item: borewell, well, gatevalve
    final geom = jsonEncode({'x': localPosition.dx.round(), 'y': localPosition.dy.round()});
    _promptAndCreate(
      itemType: _activeTool,
      geometryJson: geom,
    );
  }

  void _finishDraft() {
    if (_activeTool == 'plot' && _draftPoints.length < 3) return;
    if (_activeTool == 'pipeline' && _draftPoints.length < 2) return;
    if (_activeTool == 'road' && _draftPoints.length < 2) return;
    final geom = jsonEncode({
      'points': _draftPoints.map((p) => {'x': p.dx.round(), 'y': p.dy.round()}).toList(),
      if (_activeTool == 'pipeline') 'pipeSize': _pipeSize,
    });
    _promptAndCreate(
      itemType: _activeTool,
      geometryJson: geom,
    );
  }

  Future<void> _promptAndCreate({
    required String itemType,
    required String geometryJson,
  }) async {
    final labelCtrl = TextEditingController(text: _defaultLabel(itemType));
    final cropCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add ${itemType[0].toUpperCase()}${itemType.substring(1)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_label_req')),
            ),
            if (itemType == 'plot')
              TextField(
                controller: cropCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_crop_hint')),
              ),
            TextField(
              controller: notesCtrl,
              decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_notes')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppLocalizations.of(ctx).tr('i18n_save'))),
        ],
      ),
    );

    if (confirmed == true && labelCtrl.text.trim().isNotEmpty) {
      await _createItem(
        itemType: itemType,
        label: labelCtrl.text.trim(),
        crop: itemType == 'plot' && cropCtrl.text.trim().isNotEmpty ? cropCtrl.text.trim() : null,
        geometryJson: geometryJson,
        color: _defaultColor(itemType),
        notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
      );
    }
  }

  Future<void> _showInspectorSheet(FarmLayoutItem item) async {
    final labelCtrl = TextEditingController(text: item.label);
    final cropCtrl = TextEditingController(text: item.crop ?? '');
    final notesCtrl = TextEditingController(text: item.notes ?? '');
    String editPipeSize = 'sub_2_5in';
    if (item.itemType == 'pipeline') {
      try {
        final decoded = jsonDecode(item.geometryJson) as Map<String, dynamic>;
        editPipeSize = decoded['pipeSize']?.toString() ?? 'sub_2_5in';
      } catch (_) {}
    }

    final isPointOrLabel = item.itemType != 'plot' && item.itemType != 'pipeline' && item.itemType != 'road';
    double editScale = 1.0;
    double editRotation = 0.0;
    if (isPointOrLabel) {
      try {
        final decoded = jsonDecode(item.geometryJson) as Map<String, dynamic>;
        final rawS = decoded['scale'];
        if (rawS is num) editScale = rawS.toDouble().clamp(0.5, 3.0);
        final rawR = decoded['rotation'];
        if (rawR is num) editRotation = rawR.toDouble().clamp(-180.0, 180.0);
      } catch (_) {}
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).viewPadding.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${item.itemType.toUpperCase()} — ${item.label}',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _showGroupPickerSheet(item);
                  },
                  icon: const Icon(Icons.workspaces_outline, size: 16),
                  label: Text(_getGroupId(item.geometryJson) != null ? 'Group / Ungroup' : 'Group'),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _duplicateItem(item);
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Duplicate'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: labelCtrl,
              maxLines: item.itemType == 'label' ? 4 : 1,
              decoration: InputDecoration(
                labelText: item.itemType == 'label' ? 'Text Box (Multi-line)' : 'Label',
              ),
            ),
            if (item.itemType == 'plot')
              TextField(
                controller: cropCtrl,
                decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_crop')),
              ),
            if (item.itemType == 'pipeline')
              DropdownButtonFormField<String>(
                initialValue: editPipeSize,
                decoration: const InputDecoration(labelText: 'Pipeline Size'),
                items: const [
                  DropdownMenuItem(value: 'main_4in', child: Text('4" Main')),
                  DropdownMenuItem(value: 'sub_2_5in', child: Text('2.5" Sub')),
                  DropdownMenuItem(value: 'lateral_1in', child: Text('1" Lateral')),
                  DropdownMenuItem(value: 'drip_16mm', child: Text('16mm Drip')),
                ],
                onChanged: (val) {
                  if (val != null) editPipeSize = val;
                },
              ),
            TextField(
              controller: notesCtrl,
              decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_notes')),
            ),
            if (isPointOrLabel) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Size', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  Text('${(editScale * 100).round()}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                ],
              ),
              Slider(
                value: editScale,
                min: 0.5,
                max: 3.0,
                divisions: 25,
                onChanged: (v) => setSheetState(() => editScale = v),
              ),
            ],
            if (item.itemType == 'label') ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Rotation', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  Text('${editRotation.round()}°', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [0, 90, -90, 180].map((deg) {
                  final active = editRotation.round() == deg;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          backgroundColor: active ? Theme.of(ctx).colorScheme.primary : null,
                          foregroundColor: active ? Colors.white : null,
                        ),
                        onPressed: () => setSheetState(() => editRotation = deg.toDouble()),
                        child: Text('$deg°', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  );
                }).toList(),
              ),
              Slider(
                value: editRotation,
                min: -180,
                max: 180,
                divisions: 72,
                onChanged: (v) => setSheetState(() => editRotation = v),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (_activeTool == 'pipeline')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  _pipeChip('main_4in', '4" Main'),
                  const SizedBox(width: 6),
                  _pipeChip('sub_2_5in', '2.5" Sub'),
                  const SizedBox(width: 6),
                  _pipeChip('lateral_1in', '1" Lateral'),
                  const SizedBox(width: 6),
                  _pipeChip('drip_16mm', '16mm Drip'),
                ],
              ),
            ),
          Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _deleteItem(item);
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: const Text('Delete', style: TextStyle(color: Colors.red)),
                  ),
                ),
                const SizedBox(width: 12),
                if (_activeTool == 'pipeline')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  _pipeChip('main_4in', '4" Main'),
                  const SizedBox(width: 6),
                  _pipeChip('sub_2_5in', '2.5" Sub'),
                  const SizedBox(width: 6),
                  _pipeChip('lateral_1in', '1" Lateral'),
                  const SizedBox(width: 6),
                  _pipeChip('drip_16mm', '16mm Drip'),
                ],
              ),
            ),
          Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      String? updatedGeom;
                      String? updatedColor;
                      if (item.itemType == 'pipeline') {
                        try {
                          final decoded = jsonDecode(item.geometryJson) as Map<String, dynamic>;
                          decoded['pipeSize'] = editPipeSize;
                          updatedGeom = jsonEncode(decoded);
                          updatedColor = editPipeSize == 'main_4in'
                              ? '#1D4ED8'
                              : editPipeSize == 'lateral_1in'
                                  ? '#0EA5E9'
                                  : editPipeSize == 'drip_16mm'
                                      ? '#14B8A6'
                                      : '#0284C7';
                        } catch (_) {}
                      }
                      if (isPointOrLabel) {
                        try {
                          final decoded = Map<String, dynamic>.from(jsonDecode(item.geometryJson) as Map);
                          decoded['scale'] = double.parse(editScale.toStringAsFixed(2));
                          if (item.itemType == 'label') {
                            decoded['rotation'] = editRotation.round();
                          }
                          updatedGeom = jsonEncode(decoded);
                        } catch (_) {}
                      }
                      await _updateItem(
                        item,
                        label: labelCtrl.text.trim().isEmpty ? item.label : labelCtrl.text.trim(),
                        crop: item.itemType == 'plot' && cropCtrl.text.trim().isNotEmpty
                            ? cropCtrl.text.trim()
                            : null,
                        notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
                        geometryJson: updatedGeom,
                        color: updatedColor,
                      );
                    },
                    icon: const Icon(Icons.check),
                    label: Text(AppLocalizations.of(context).tr('i18n_save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  FarmLayoutItem? _hitTest(Offset point) {
    for (final item in _items.reversed) {
      try {
        final decoded = jsonDecode(item.geometryJson) as Map<String, dynamic>;
        if (item.itemType == 'plot' || item.itemType == 'pipeline') {
          final pts = (decoded['points'] as List<dynamic>? ?? [])
              .map((p) => Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble()))
              .toList();
          for (final p in pts) {
            if ((p - point).distance <= 24) return item;
          }
          if (item.itemType == 'plot' && pts.length >= 3 && _pointInPolygon(point, pts)) {
            return item;
          }
        } else {
          final center = Offset(
            (decoded['x'] as num?)?.toDouble() ?? 0,
            (decoded['y'] as num?)?.toDouble() ?? 0,
          );
          if ((center - point).distance <= 24) return item;
        }
      } catch (_) {}
    }
    return null;
  }

  bool _pointInPolygon(Offset p, List<Offset> poly) {
    bool inside = false;
    for (int i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      if (((poly[i].dy > p.dy) != (poly[j].dy > p.dy)) &&
          (p.dx < (poly[j].dx - poly[i].dx) * (p.dy - poly[i].dy) / (poly[j].dy - poly[i].dy) + poly[i].dx)) {
        inside = !inside;
      }
    }
    return inside;
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final loc = AppLocalizations(locale);
    final activeFarm = ref.watch(farmNotifierProvider).activeFarm;

    if (activeFarm != null && activeFarm.id != _loadedFarmId && !_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadLayout(activeFarm.id);
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.tr('farm_map')),
        actions: [
          if (_draftPoints.isNotEmpty) ...[
            TextButton(
              onPressed: () => setState(() => _draftPoints = []),
              child: const Text('Clear'),
            ),
            if ((_activeTool == 'plot' && _draftPoints.length >= 3) ||
                (_activeTool == 'pipeline' && _draftPoints.length >= 2))
              TextButton(
                onPressed: _finishDraft,
                child: const Text('Finish', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
          ],
          IconButton(
            onPressed: activeFarm != null ? () => _loadLayout(activeFarm.id) : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _toolGroup('NAV', [
                  _toolChip('select', 'Select', Icons.touch_app),
                  _toolChip('pan', 'Pan', Icons.pan_tool_outlined),
                ]),
                const SizedBox(width: 8),
                _toolGroup('LAND', [
                  _toolChip('plot', 'Plot', Icons.crop_square),
                  _toolChip('road', 'Road', Icons.add_road),
                ]),
                const SizedBox(width: 8),
                _toolGroup('WATER', [
                  _toolChip('pipeline', 'Pipeline', Icons.timeline),
                  _toolChip('borewell', 'Borewell', Icons.water_drop),
                  _toolChip('well', 'Well', Icons.circle_outlined),
                  _toolChip('gatevalve', 'Gate Valve', Icons.tune),
                ]),
                const SizedBox(width: 8),
                _toolGroup('ITEMS', [
                  _toolChip('tree', 'Tree', Icons.park),
                  _toolChip('crop', AppLocalizations.of(context).tr('i18n_crop'), Icons.eco),
                  _toolChip('home', 'Home', Icons.home),
                  _toolChip('label', 'Label', Icons.label_outline),
                ]),
              ],
            ),
          ),
          if (_activeTool == 'pipeline')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  _pipeChip('main_4in', '4" Main'),
                  const SizedBox(width: 6),
                  _pipeChip('sub_2_5in', '2.5" Sub'),
                  const SizedBox(width: 6),
                  _pipeChip('lateral_1in', '1" Lateral'),
                  const SizedBox(width: 6),
                  _pipeChip('drip_16mm', '16mm Drip'),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(
                    builder: (ctx, constraints) {
                      final viewport = Size(constraints.maxWidth, constraints.maxHeight);
                      return Stack(
                        children: [
                          InteractiveViewer(
                            transformationController: _transformCtrl,
                            boundaryMargin: const EdgeInsets.all(2000),
                            minScale: 0.25,
                            maxScale: 4.0,
                            constrained: false,
                            child: GestureDetector(
                              onTapUp: _activeTool == 'pan'
                                  ? null
                                  : (details) => _handleCanvasTap(details.localPosition),
                              child: Container(
                                width: _canvasWidth,
                                height: _canvasHeight,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: CustomPaint(
                                  painter: _FarmMapPainter(
                                    items: _items,
                                    draftPoints: _draftPoints,
                                    activeTool: _activeTool,
                                    selectedId: _selectedItem?.id,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 12,
                            bottom: 16,
                            child: Material(
                              elevation: 4,
                              borderRadius: BorderRadius.circular(16),
                              color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Zoom Out',
                                      onPressed: _zoom > 0.25 ? () => _setZoom(_zoom / 1.25) : null,
                                      icon: const Icon(Icons.remove, size: 18),
                                    ),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => _setZoom(1.0),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                        child: Text(
                                          '${(_zoom * 100).round()}%',
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Zoom In',
                                      onPressed: _zoom < 4.0 ? () => _setZoom(_zoom * 1.25) : null,
                                      icon: const Icon(Icons.add, size: 18),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Fit All',
                                      onPressed: () => _fitToContent(viewport),
                                      icon: const Icon(Icons.fit_screen, size: 18),
                                    ),
                                  ],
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

  Widget _pipeChip(String id, String label) {
    final isSelected = _pipeSize == id;
    return ChoiceChip(
      selected: isSelected,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: isSelected ? Colors.white : null,
        ),
      ),
      onSelected: (_) => setState(() => _pipeSize = id),
    );
  }

  Widget _toolGroup(String title, List<Widget> chips) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 2),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < chips.length; i++) ...[
                chips[i],
                if (i < chips.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _toolChip(String tool, String label, IconData icon) {
    final selected = _activeTool == tool;
    return ChoiceChip(
      selected: selected,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: selected ? Colors.white : null,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: selected ? Colors.white : null),
          ),
        ],
      ),
      onSelected: (_) {
        setState(() {
          _activeTool = tool;
          _draftPoints = [];
        });
      },
    );
  }
}

class _FarmMapPainter extends CustomPainter {
  final List<FarmLayoutItem> items;
  final List<Offset> draftPoints;
  final String activeTool;
  final String? selectedId;

  _FarmMapPainter({
    required this.items,
    required this.draftPoints,
    required this.activeTool,
    this.selectedId,
  });

  Color _parseColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    final clean = hex.replaceAll('#', '');
    if (clean.length == 6) {
      return Color(int.parse('FF$clean', radix: 16));
    }
    return fallback;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Grid
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    String? selectedGroupId;
    if (selectedId != null) {
      for (final it in items) {
        if (it.id == selectedId) {
          try {
            final d = jsonDecode(it.geometryJson) as Map<String, dynamic>;
            selectedGroupId = d['groupId']?.toString();
          } catch (_) {}
          break;
        }
      }
    }

    for (final item in items) {
      String? itemGroupId;
      try {
        final d = jsonDecode(item.geometryJson) as Map<String, dynamic>;
        itemGroupId = d['groupId']?.toString();
      } catch (_) {}
      final isSelected = item.id == selectedId ||
          (selectedGroupId != null && selectedGroupId.isNotEmpty && itemGroupId == selectedGroupId);
      try {
        final decoded = jsonDecode(item.geometryJson) as Map<String, dynamic>;
        if (item.itemType == 'plot') {
          final pts = (decoded['points'] as List<dynamic>? ?? [])
              .map((p) => Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble()))
              .toList();
          if (pts.length >= 3) {
            final path = Path()..addPolygon(pts, true);
            final baseColor = _parseColor(item.color, const Color(0xFF22C55E));
            canvas.drawPath(path, Paint()..color = baseColor.withValues(alpha: 0.25));
            canvas.drawPath(
              path,
              Paint()
                ..color = isSelected ? Colors.black : baseColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = isSelected ? 3 : 2,
            );
            final center = pts.reduce((a, b) => a + b) / pts.length.toDouble();
            _drawLabel(canvas, center, '${item.label}${item.crop != null ? '\n(${item.crop})' : ''}');
          }
        } else if (item.itemType == 'pipeline' || item.itemType == 'road') {
          final isRoad = item.itemType == 'road';
          final pipeSize = decoded['pipeSize']?.toString() ?? 'sub_2_5in';
          final pipeWidth = pipeSize == 'main_4in'
              ? 6.5
              : pipeSize == 'lateral_1in'
                  ? 3.0
                  : pipeSize == 'drip_16mm'
                      ? 2.0
                      : 4.5;
          final pts = (decoded['points'] as List<dynamic>? ?? [])
              .map((p) => Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble()))
              .toList();
          if (pts.length >= 2) {
            final path = Path()..addPolygon(pts, false);
            canvas.drawPath(
              path,
              Paint()
                ..color = isSelected ? Colors.black : _parseColor(item.color, isRoad ? const Color(0xFF64748B) : const Color(0xFF0EA5E9))
                ..style = PaintingStyle.stroke
                ..strokeWidth = isSelected ? (isRoad ? 9 : pipeWidth + 2) : (isRoad ? 7 : pipeWidth),
            );
            _drawLabel(canvas, pts[pts.length ~/ 2], item.label);
          }
        } else if (item.itemType == 'label') {
          final center = Offset(
            (decoded['x'] as num?)?.toDouble() ?? 0,
            (decoded['y'] as num?)?.toDouble() ?? 0,
          );
          final rawScale = decoded['scale'];
          final scale = rawScale is num ? rawScale.toDouble().clamp(0.5, 4.0) : 1.0;
          final rawRot = decoded['rotation'];
          final rotDeg = rawRot is num ? rawRot.toDouble() : 0.0;
          canvas.save();
          canvas.translate(center.dx, center.dy);
          canvas.rotate(rotDeg * pi / 180);
          canvas.scale(scale, scale);
          _drawLabel(canvas, Offset.zero, item.label);
          canvas.restore();
        } else {
          final center = Offset(
            (decoded['x'] as num?)?.toDouble() ?? 0,
            (decoded['y'] as num?)?.toDouble() ?? 0,
          );
          final rawScale = decoded['scale'];
          final scale = rawScale is num ? rawScale.toDouble().clamp(0.5, 4.0) : 1.0;
          final radius = 12 * scale;
          final color = _parseColor(item.color, const Color(0xFF2563EB));
          canvas.drawCircle(center, radius, Paint()..color = color);
          canvas.drawCircle(
            center,
            radius,
            Paint()
              ..color = isSelected ? Colors.black : Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = isSelected ? 3 : 2,
          );
          _drawLabel(canvas, center + Offset(0, radius + 10), item.label);
        }
      } catch (_) {}
    }

    // Draft polygon/polyline
    if (draftPoints.isNotEmpty) {
      final draftPaint = Paint()
        ..color = activeTool == 'plot' ? const Color(0xFF16A34A) : const Color(0xFF0284C7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      if (draftPoints.length >= 2) {
        final path = Path()..addPolygon(draftPoints, activeTool == 'plot' && draftPoints.length >= 3);
        canvas.drawPath(path, draftPaint);
      }
      for (final p in draftPoints) {
        canvas.drawCircle(p, 5, Paint()..color = Colors.deepOrange);
      }
    }
  }

  void _drawLabel(Canvas canvas, Offset center, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 11, fontWeight: FontWeight.w600),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 140);
    tp.paint(canvas, center - Offset(tp.width / 2, max(0, tp.height / 2)));
  }

  @override
  bool shouldRepaint(covariant _FarmMapPainter oldDelegate) =>
      oldDelegate.items != items ||
      oldDelegate.draftPoints != draftPoints ||
      oldDelegate.activeTool != activeTool ||
      oldDelegate.selectedId != selectedId;
}
