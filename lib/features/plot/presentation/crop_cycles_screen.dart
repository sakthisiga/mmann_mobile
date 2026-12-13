import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mmann_mobile/core/network/dio_client.dart';
import 'package:mmann_mobile/features/farm/state/farm_notifier.dart';
import 'package:mmann_mobile/features/plot/state/plot_notifier.dart';

class CropCyclesScreen extends ConsumerStatefulWidget {
  const CropCyclesScreen({super.key});

  @override
  ConsumerState<CropCyclesScreen> createState() => _CropCyclesScreenState();
}

class _CropCyclesScreenState extends ConsumerState<CropCyclesScreen> {
  List<Map<String, dynamic>> _cycles = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCycles());
  }

  Future<void> _loadCycles() async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    setState(() => _loading = true);
    try {
      final resp = await ref.read(dioProvider).get('/v1/farms/$farmId/crop-cycles');
      if (mounted) {
        setState(() {
          _cycles = (resp.data as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load crop cycles: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteCycle(String id) async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    await ref.read(dioProvider).delete('/v1/farms/$farmId/crop-cycles/$id');
    setState(() => _cycles.removeWhere((c) => c['id'] == id));
  }

  Future<void> _showAddCycleDialog() async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    final plots = ref.read(plotNotifierProvider).plotsForFarm(farmId);
    if (farmId == null || plots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a plot first.')),
      );
      return;
    }

    String selectedPlotId = plots.first.id;
    String cropType = 'plantation_perennial';
    String seasonTag = 'perennial';
    final cropCtrl = TextEditingController();
    final varietyCtrl = TextEditingController();
    final standingCtrl = TextEditingController();
    final bearingCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Add Crop Cycle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedPlotId,
                  decoration: const InputDecoration(labelText: 'Plot'),
                  items: plots
                      .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => selectedPlotId = v);
                  },
                ),
                TextField(
                  controller: cropCtrl,
                  decoration: const InputDecoration(labelText: 'Crop Name *'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: cropType,
                  decoration: const InputDecoration(labelText: 'Track Type'),
                  items: const [
                    DropdownMenuItem(value: 'plantation_perennial', child: Text('Perennial Plantation')),
                    DropdownMenuItem(value: 'seasonal_crop', child: Text('Seasonal Crop')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => cropType = v);
                  },
                ),
                DropdownButtonFormField<String>(
                  initialValue: seasonTag,
                  decoration: const InputDecoration(labelText: 'Season'),
                  items: const [
                    DropdownMenuItem(value: 'perennial', child: Text('Perennial')),
                    DropdownMenuItem(value: 'kuruvai', child: Text('Kuruvai')),
                    DropdownMenuItem(value: 'samba', child: Text('Samba')),
                    DropdownMenuItem(value: 'thaladi', child: Text('Thaladi')),
                    DropdownMenuItem(value: 'mungaru', child: Text('Mungaru')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => seasonTag = v);
                  },
                ),
                TextField(
                  controller: varietyCtrl,
                  decoration: const InputDecoration(labelText: 'Variety'),
                ),
                if (cropType == 'plantation_perennial') ...[
                  TextField(
                    controller: standingCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Total Trees'),
                  ),
                  TextField(
                    controller: bearingCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Yielding Trees'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    if (saved == true && cropCtrl.text.trim().isNotEmpty) {
      final resp = await ref.read(dioProvider).post('/v1/farms/$farmId/crop-cycles', data: {
        'plotId': selectedPlotId,
        'cropName': cropCtrl.text.trim(),
        'cropType': cropType,
        'variety': varietyCtrl.text.trim(),
        'seasonTag': seasonTag,
        'startDate': DateTime.now().toIso8601String().substring(0, 10),
        'standingTrees': int.tryParse(standingCtrl.text) ?? 0,
        'bearingTrees': int.tryParse(bearingCtrl.text) ?? 0,
      });
      setState(() => _cycles = [Map<String, dynamic>.from(resp.data), ..._cycles]);
    }
  }

  Future<void> _showRoundsSheet(Map<String, dynamic> cycle) async {
    final cycleId = cycle['id'].toString();
    final resp = await ref.read(dioProvider).get('/v1/crop-cycles/$cycleId/rounds');
    List<Map<String, dynamic>> rounds = (resp.data as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (!mounted) return;

    final qtyCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final saleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? editingRoundId;

    void recalcSale() {
      final q = double.tryParse(qtyCtrl.text) ?? 0;
      final p = double.tryParse(priceCtrl.text) ?? 0;
      if (q > 0 && p > 0) {
        saleCtrl.text = (q * p).toStringAsFixed(2);
      }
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
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Harvest Rounds — ${cycle['cropName']}',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: qtyCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => recalcSale(),
                      decoration: const InputDecoration(labelText: 'Qty *'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => recalcSale(),
                      decoration: const InputDecoration(labelText: 'Price/unit'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: saleCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Sale ₹'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Notes'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final qty = double.tryParse(qtyCtrl.text) ?? 0;
                      if (qty <= 0) return;
                      final payload = {
                        'roundNo': rounds.length + 1,
                        'harvestDate': DateTime.now().toIso8601String().substring(0, 10),
                        'quantity': qty,
                        'unit': 'kg',
                        'climberWage': 0,
                        'saleAmount': double.tryParse(saleCtrl.text) ?? 0,
                        'notes': notesCtrl.text.trim(),
                      };
                      final resp = editingRoundId != null
                          ? await ref.read(dioProvider).put('/v1/crop-cycles/$cycleId/rounds/$editingRoundId', data: payload)
                          : await ref.read(dioProvider).post('/v1/crop-cycles/$cycleId/rounds', data: payload);
                      final saved = Map<String, dynamic>.from(resp.data);
                      qtyCtrl.clear();
                      priceCtrl.clear();
                      saleCtrl.clear();
                      notesCtrl.clear();
                      setSheetState(() {
                        if (editingRoundId != null) {
                          rounds = rounds.map((r) => r['id'] == editingRoundId ? saved : r).toList();
                          editingRoundId = null;
                        } else {
                          rounds = [saved, ...rounds];
                        }
                      });
                    },
                    child: Text(editingRoundId != null ? 'Save' : 'Log'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...rounds.take(5).map(
                    (r) => ListTile(
                      dense: true,
                      title: Text('${r['harvestDate']} • ${r['quantity']} ${r['unit']}'),
                      subtitle: Text('Sale ₹${r['saleAmount']}${r['notes'] != null && r['notes'].toString().isNotEmpty ? ' • ${r['notes']}' : ''}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () {
                          setSheetState(() {
                            editingRoundId = r['id']?.toString();
                            qtyCtrl.text = '${r['quantity'] ?? ''}';
                            saleCtrl.text = '${r['saleAmount'] ?? ''}';
                            notesCtrl.text = '${r['notes'] ?? ''}';
                          });
                        },
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crops & Cycles'),
        actions: [
          IconButton(onPressed: _loadCycles, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddCycleDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Cycle'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _cycles.isEmpty
              ? const Center(child: Text('No crop cycles recorded yet.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _cycles.length,
                  itemBuilder: (ctx, i) {
                    final c = _cycles[i];
                    final isPerennial = c['cropType'] == 'plantation_perennial';
                    return Card(
                      child: ListTile(
                        title: Text('${c['cropName']} ${c['variety'] != null && c['variety'].toString().isNotEmpty ? '(${c['variety']})' : ''}'),
                        subtitle: Text(
                          isPerennial
                              ? 'Perennial • ${c['standingTrees'] ?? 0} trees (${c['bearingTrees'] ?? 0} bearing)'
                              : 'Seasonal • ${c['seasonTag'] ?? ''}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => _showRoundsSheet(c),
                              child: const Text('Rounds'),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () => _deleteCycle(c['id'].toString()),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
