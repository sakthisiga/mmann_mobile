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

  static const double _canvasWidth = 800;
  static const double _canvasHeight = 520;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
      if (farmId != null) {
        _loadLayout(farmId);
      }
    });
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

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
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
              children: [
                _toolChip('select', 'Select', Icons.touch_app),
                const SizedBox(width: 8),
                _toolChip('plot', 'Plot', Icons.crop_square),
                const SizedBox(width: 8),
                _toolChip('pipeline', 'Pipeline', Icons.timeline),
                const SizedBox(width: 8),
                _toolChip('road', 'Road', Icons.add_road),
                const SizedBox(width: 8),
                _toolChip('borewell', 'Borewell', Icons.water_drop),
                const SizedBox(width: 8),
                _toolChip('well', 'Well', Icons.circle_outlined),
                const SizedBox(width: 8),
                _toolChip('gatevalve', 'Gate Valve', Icons.tune),
                const SizedBox(width: 8),
                _toolChip('tree', 'Tree', Icons.park),
                const SizedBox(width: 8),
                _toolChip('crop', AppLocalizations.of(context).tr('i18n_crop'), Icons.eco),
                const SizedBox(width: 8),
                _toolChip('home', 'Home', Icons.home),
                const SizedBox(width: 8),
                _toolChip('label', 'Label', Icons.label_outline),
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
                : InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 3.0,
                    constrained: false,
                    child: GestureDetector(
                      onTapUp: (details) => _handleCanvasTap(details.localPosition),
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

    for (final item in items) {
      final isSelected = item.id == selectedId;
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
        } else {
          final center = Offset(
            (decoded['x'] as num?)?.toDouble() ?? 0,
            (decoded['y'] as num?)?.toDouble() ?? 0,
          );
          final color = _parseColor(item.color, const Color(0xFF2563EB));
          canvas.drawCircle(center, 12, Paint()..color = color);
          canvas.drawCircle(
            center,
            12,
            Paint()
              ..color = isSelected ? Colors.black : Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = isSelected ? 3 : 2,
          );
          _drawLabel(canvas, center + const Offset(0, 20), item.label);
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
