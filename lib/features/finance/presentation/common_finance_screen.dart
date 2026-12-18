import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/farm_activities.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../farm/state/farm_notifier.dart';
import '../../plot/state/plot_notifier.dart';

class _SelectableRound {
  final String key;
  final String plotId;
  final String cycleId;
  final String roundId;
  final String cropName;
  final String roundLabel;
  final String harvestDate;
  final String qtyUnit;
  final double saleAmount;
  final double balanceAmount;

  _SelectableRound({
    required this.key,
    required this.plotId,
    required this.cycleId,
    required this.roundId,
    required this.cropName,
    required this.roundLabel,
    required this.harvestDate,
    required this.qtyUnit,
    required this.saleAmount,
    required this.balanceAmount,
  });
}

class _SelectableCropNode {
  final String key;
  final String farmId;
  final String farmName;
  final String plotId;
  final String plotName;
  final String? cycleId;
  final String cropName;
  final List<_SelectableRound> rounds;

  _SelectableCropNode({
    required this.key,
    required this.farmId,
    required this.farmName,
    required this.plotId,
    required this.plotName,
    required this.cycleId,
    required this.cropName,
    required this.rounds,
  });
}

class _SelectablePlotOnly {
  final String key;
  final String farmId;
  final String farmName;
  final String plotId;
  final String plotName;

  _SelectablePlotOnly({
    required this.key,
    required this.farmId,
    required this.farmName,
    required this.plotId,
    required this.plotName,
  });
}

class CommonFinanceScreen extends ConsumerStatefulWidget {
  const CommonFinanceScreen({super.key});

  @override
  ConsumerState<CommonFinanceScreen> createState() => _CommonFinanceScreenState();
}

class _CommonFinanceScreenState extends ConsumerState<CommonFinanceScreen> {
  bool _loading = true;
  bool _submitting = false;
  String _entryType = 'expense';
  String _selectedCrop = 'ALL';
  String _date = DateTime.now().toIso8601String().substring(0, 10);
  String _selectedCatOrSource = '';
  String _selectedParty = '';

  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final Set<String> _selectedKeys = {};
  final Map<String, double> _manualOverrides = {};
  List<_SelectableCropNode> _nodes = [];
  List<_SelectablePlotOnly> _plotOnlyItems = [];
  List<Map<String, dynamic>> _settingsItems = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _formatRoundLabel(Map<String, dynamic> r) {
    final hDate = (r['harvestDate'] ?? '').toString();
    final roundNo = r['roundNo'] ?? 1;
    final parsed = DateTime.tryParse(hDate);
    if (parsed == null) return 'Batch #$roundNo';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[parsed.month - 1]}-${parsed.year} #$roundNo';
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final dio = ref.read(dioProvider);
      await ref.read(farmNotifierProvider.notifier).loadFarms();
      await ref.read(plotNotifierProvider.notifier).loadPlots();
      final farms = ref.read(farmNotifierProvider).farmsList;
      final plots = ref.read(plotNotifierProvider).plotsList;

      final Map<String, List<Map<String, dynamic>>> cyclesByPlot = {};
      final List<Map<String, dynamic>> allCycles = [];
      for (final f in farms) {
        try {
          final res = await dio.get('/v1/farms/${f.id}/crop-cycles');
          if (res.data is List) {
            for (final raw in res.data) {
              final cyc = Map<String, dynamic>.from(raw);
              final pid = cyc['plotId']?.toString();
              if (pid != null && cyc['id'] != null) {
                allCycles.add(cyc);
                cyclesByPlot.putIfAbsent(pid, () => []).add(cyc);
              }
            }
          }
        } catch (_) {}
      }

      final Map<String, List<Map<String, dynamic>>> incomesByPlot = {};
      for (final pid in allCycles.map((c) => c['plotId'].toString()).toSet()) {
        try {
          final actRes = await dio.get('/v1/plots/$pid/activities');
          if (actRes.data is Map && actRes.data['incomes'] is List) {
            incomesByPlot[pid] = List<Map<String, dynamic>>.from(actRes.data['incomes']);
          }
        } catch (_) {}
      }

      final Map<String, List<_SelectableRound>> roundsByCycle = {};
      for (final cyc in allCycles) {
        final cid = cyc['id'].toString();
        final pid = cyc['plotId'].toString();
        final cname = (cyc['cropName'] ?? 'Crop').toString();
        final plotIncomes = incomesByPlot[pid] ?? [];
        try {
          final rRes = await dio.get('/v1/crop-cycles/$cid/rounds');
          if (rRes.data is List) {
            roundsByCycle[cid] = (rRes.data as List).map((raw) {
              final r = Map<String, dynamic>.from(raw);
              final rLabel = _formatRoundLabel(r);
              final oldToken = '$cname — Round ${r['roundNo']}';
              final newToken = '$cname — $rLabel';
              double received = 0;
              for (final inc in plotIncomes) {
                final src = (inc['source'] ?? '').toString();
                if (src.contains(newToken) || src.contains(oldToken)) {
                  received += double.tryParse('${inc['amount'] ?? 0}') ?? 0;
                }
              }
              final saleAmt = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
              final balAmt = (saleAmt - received) > 0 ? (saleAmt - received) : 0.0;
              return _SelectableRound(
                key: 'round::${r['id']}',
                plotId: pid,
                cycleId: cid,
                roundId: r['id'].toString(),
                cropName: cname,
                roundLabel: rLabel,
                harvestDate: (r['harvestDate'] ?? '').toString(),
                qtyUnit: '${r['quantity'] ?? 0} ${r['unit'] ?? ''}',
                saleAmount: saleAmt,
                balanceAmount: balAmt,
              );
            }).where((r) => r.balanceAmount > 0).toList();
          }
        } catch (_) {}
      }

      List<Map<String, dynamic>> settings = [];
      try {
        final sRes = await dio.get('/v1/settings/autocomplete');
        if (sRes.data is List) {
          settings = List<Map<String, dynamic>>.from(sRes.data);
        }
      } catch (_) {}

      final farmMap = {for (final f in farms) f.id: f};
      final List<_SelectableCropNode> builtNodes = [];
      final List<_SelectablePlotOnly> builtPlots = [];
      for (final p in plots) {
        final farm = farmMap[p.farmId];
        if (farm == null) continue;
        builtPlots.add(_SelectablePlotOnly(
          key: 'exp_plot::${p.id}',
          farmId: farm.id,
          farmName: farm.name,
          plotId: p.id,
          plotName: p.name,
        ));
        final cycles = cyclesByPlot[p.id];
        if (cycles != null && cycles.isNotEmpty) {
          for (final cyc in cycles) {
            final cid = cyc['id'].toString();
            builtNodes.add(_SelectableCropNode(
              key: 'crop::$cid',
              farmId: farm.id,
              farmName: farm.name,
              plotId: p.id,
              plotName: p.name,
              cycleId: cid,
              cropName: (cyc['cropName'] ?? 'Crop').toString(),
              rounds: roundsByCycle[cid] ?? [],
            ));
          }
        } else {
          builtNodes.add(_SelectableCropNode(
            key: 'plot::${p.id}',
            farmId: farm.id,
            farmName: farm.name,
            plotId: p.id,
            plotName: p.name,
            cycleId: null,
            cropName: 'No Crop Cycle',
            rounds: [],
          ));
        }
      }

      if (mounted) {
        setState(() {
          _nodes = builtNodes;
          _plotOnlyItems = builtPlots;
          _settingsItems = settings;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _distinctCrops {
    final set = <String>{};
    for (final n in _nodes) {
      if (n.cropName != 'No Crop Cycle') set.add(n.cropName);
    }
    return set.toList()..sort();
  }

  List<_SelectableCropNode> get _filteredNodes {
    if (_selectedCrop == 'ALL') return _nodes;
    return _nodes.where((n) => n.cropName == _selectedCrop).toList();
  }

  List<Map<String, dynamic>> get _selectedTargets {
    final List<Map<String, dynamic>> targets = [];
    if (_entryType == 'expense') {
      for (final p in _plotOnlyItems) {
        if (_selectedKeys.contains(p.key)) {
          targets.add({
            'key': p.key,
            'plotId': p.plotId,
            'cycleId': null,
            'roundId': null,
            'cropName': null,
            'roundLabel': null,
            'maxAmount': null,
          });
        }
      }
      return targets;
    }
    for (final node in _nodes) {
      if (node.rounds.isNotEmpty) {
        for (final r in node.rounds) {
          if (_selectedKeys.contains(r.key)) {
            targets.add({
              'key': r.key,
              'plotId': r.plotId,
              'cycleId': r.cycleId,
              'roundId': r.roundId,
              'cropName': r.cropName,
              'roundLabel': r.roundLabel,
              'maxAmount': r.balanceAmount,
            });
          }
        }
      } else if (_selectedKeys.contains(node.key)) {
        targets.add({
          'key': node.key,
          'plotId': node.plotId,
          'cycleId': node.cycleId,
          'roundId': null,
          'cropName': node.cropName,
          'roundLabel': null,
          'maxAmount': null,
        });
      }
    }
    return targets;
  }

  Map<String, double> _computeAllocations(List<Map<String, dynamic>> targets, double total) {
    final Map<String, double> map = {};
    if (targets.isEmpty || total <= 0) return map;
    final n = targets.length;
    final shares = List<double>.filled(n, 0);
    final fixed = List<bool>.filled(n, false);
    double remaining = (total * 100).round() / 100.0;
    int activeCount = n;

    for (int i = 0; i < n; i++) {
      final k = targets[i]['key'] as String;
      if (_manualOverrides.containsKey(k)) {
        double val = ((_manualOverrides[k] ?? 0) * 100).round() / 100.0;
        if (val < 0) val = 0;
        final cap = targets[i]['maxAmount'] as double?;
        if (cap != null && val > cap) {
          val = (cap * 100).round() / 100.0;
        }
        shares[i] = val;
        fixed[i] = true;
        remaining = ((remaining - val) * 100).round() / 100.0;
        activeCount--;
      }
    }

    while (activeCount > 0) {
      final evenShare = ((remaining / activeCount) * 100).floor() / 100.0;
      bool cappedAny = false;
      for (int i = 0; i < n; i++) {
        if (fixed[i]) continue;
        final cap = targets[i]['maxAmount'] as double?;
        if (cap != null && cap <= evenShare) {
          final clamped = cap < 0 ? 0.0 : ((cap * 100).round() / 100.0);
          shares[i] = clamped;
          fixed[i] = true;
          remaining = ((remaining - clamped) * 100).round() / 100.0;
          activeCount--;
          cappedAny = true;
        }
      }
      if (!cappedAny) break;
    }

    if (activeCount > 0) {
      final base = ((remaining / activeCount) * 100).floor() / 100.0;
      final rem = ((remaining - base * activeCount) * 100).round() / 100.0;
      int seen = 0;
      for (int i = 0; i < n; i++) {
        if (fixed[i]) continue;
        seen++;
        shares[i] = seen == activeCount ? ((base + rem) * 100).round() / 100.0 : base;
      }
    }

    for (int i = 0; i < n; i++) {
      map[targets[i]['key'] as String] = shares[i];
    }
    return map;
  }

  List<String> get _catOrSourceOptions {
    if (_entryType == 'expense') {
      return getActivityTypesList(_settingsItems);
    }
    return _settingsItems
        .where((i) => i['section'] == 'income' && i['fieldKey'] == 'source')
        .map((i) => (i['value'] ?? '').toString())
        .where((v) => v.isNotEmpty)
        .toList();
  }

  List<String> get _partyOptions {
    final section = _entryType == 'expense' ? 'expenses' : 'income';
    final fieldKey = _entryType == 'expense' ? 'bought_from' : 'received_from';
    return _settingsItems
        .where((i) => i['section'] == section && i['fieldKey'] == fieldKey)
        .map((i) => (i['value'] ?? '').toString())
        .where((v) => v.isNotEmpty)
        .toList();
  }

  Future<void> _adjustAllocation(String key, double currentVal, double? maxAmount) async {
    final ctrl = TextEditingController(text: currentVal.toStringAsFixed(2));
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Adjust Split Amount'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: maxAmount != null ? 'Amount (max ₹${maxAmount.toStringAsFixed(0)})' : 'Amount (₹)',
          ),
        ),
        actions: [
          if (_manualOverrides.containsKey(key))
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                setState(() => _manualOverrides.remove(key));
              },
              child: const Text('Auto'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              double val = double.tryParse(ctrl.text.trim()) ?? currentVal;
              if (val < 0) val = 0;
              if (maxAmount != null && val > maxAmount) val = maxAmount;
              Navigator.pop(ctx);
              setState(() => _manualOverrides[key] = (val * 100).round() / 100.0);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final loc = AppLocalizations.of(context);
    final targets = _selectedTargets;
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _entryType == 'income'
                ? loc.tr('cf_err_select_income')
                : loc.tr('cf_err_select_expense'),
          ),
        ),
      );
      return;
    }
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amt <= 0) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(loc.tr('cf_cannot_distribute')),
          content: Text(loc.tr('cf_err_enter_amount')),
          actions: [
            ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('ok'))),
          ],
        ),
      );
      return;
    }
    final allocMap = _computeAllocations(targets, amt);
    final allocatedTotal = allocMap.values.fold<double>(0, (s, v) => s + v);
    final diff = ((amt - allocatedTotal) * 100).round() / 100.0;
    if (diff.abs() > 0.01) {
      final msg = diff > 0
          ? '₹${diff.toStringAsFixed(2)} — ${loc.tr('cf_cannot_distribute')}'
          : '₹${(-diff).toStringAsFixed(2)}';
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(loc.tr('cf_cannot_distribute')),
          content: Text(msg),
          actions: [
            if (diff > 0 && allocatedTotal > 0)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  setState(() => _amountCtrl.text = allocatedTotal.toStringAsFixed(2));
                },
                child: Text('${loc.tr('cf_set_total_to')} ₹${allocatedTotal.toStringAsFixed(2)}'),
              ),
            ElevatedButton(onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('ok'))),
          ],
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final payloadTargets = targets.map((t) {
        final k = t['key'] as String;
        return {
          'plotId': t['plotId'],
          'cycleId': t['cycleId'],
          'roundId': t['roundId'],
          'cropName': t['cropName'],
          'roundLabel': t['roundLabel'],
          'maxAmount': t['maxAmount'],
          'customAmount': _manualOverrides.containsKey(k) ? _manualOverrides[k] : null,
        };
      }).toList();
      final res = await ref.read(dioProvider).post('/v1/finance/bulk-distribute', data: {
        'type': _entryType,
        'targets': payloadTargets,
        'date': _date,
        'amount': amt,
        'categoryOrSource': _selectedCatOrSource,
        'party': _selectedParty,
        'notes': _notesCtrl.text.trim(),
      });
      if (!mounted) return;
      final data = res.data as Map<String, dynamic>;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Distributed ₹${data['totalAmount']} across ${data['count']} item(s) (₹${data['perPlotAmount']}/item).',
          ),
        ),
      );
      _amountCtrl.clear();
      _notesCtrl.clear();
      setState(() {
        _selectedKeys.clear();
        _manualOverrides.clear();
        _submitting = false;
      });
      await _loadAll();
    } catch (_) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to distribute entry.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final targets = _selectedTargets;
    final count = targets.length;
    final allocMap = _computeAllocations(targets, amt);

    return Scaffold(
      appBar: AppBar(title: Text(loc.tr('common_finance'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'expense', label: Text(loc.tr('expenses'))),
                    ButtonSegment(value: 'income', label: Text(loc.tr('income'))),
                  ],
                  selected: {_entryType},
                  onSelectionChanged: (s) => setState(() {
                    _entryType = s.first;
                    _selectedKeys.clear();
                    _selectedCatOrSource = '';
                    _selectedParty = '';
                  }),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.event, size: 16),
                        label: Text('${loc.tr('date')}: $_date'),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setState(() => _date = picked.toIso8601String().substring(0, 10));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _amountCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: '${loc.tr('cf_total_amount')} *'),
                      ),
                    ),
                  ],
                ),
                if (_entryType == 'expense') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _catOrSourceOptions.contains(_selectedCatOrSource) ? _selectedCatOrSource : null,
                    decoration: InputDecoration(labelText: loc.tr('category')),
                    items: _catOrSourceOptions
                        .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedCatOrSource = v ?? ''),
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _partyOptions.contains(_selectedParty) ? _selectedParty : null,
                  decoration: InputDecoration(
                    labelText: _entryType == 'expense' ? loc.tr('cf_bought_from') : loc.tr('cf_received_from'),
                  ),
                  items: _partyOptions
                      .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedParty = v ?? ''),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: loc.tr('notes')),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _entryType == 'income'
                          ? '${loc.tr('cf_select_income_targets')} ($count)'
                          : '${loc.tr('cf_select_expense_targets')} ($count)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setState(() {
                            if (_entryType == 'expense') {
                              for (final p in _plotOnlyItems) {
                                _selectedKeys.add(p.key);
                              }
                            } else {
                              for (final n in _filteredNodes) {
                                if (n.rounds.isEmpty) {
                                  _selectedKeys.add(n.key);
                                } else {
                                  for (final r in n.rounds) {
                                    _selectedKeys.add(r.key);
                                  }
                                }
                              }
                            }
                          }),
                          child: Text(loc.tr('cf_select_all')),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _selectedKeys.clear()),
                          child: Text(loc.tr('cf_clear')),
                        ),
                      ],
                    ),
                  ],
                ),
                if (_entryType == 'income') ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(loc.tr('cf_all_crops')),
                            selected: _selectedCrop == 'ALL',
                            onSelected: (_) => setState(() => _selectedCrop = 'ALL'),
                          ),
                        ),
                        for (final c in _distinctCrops)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(c),
                              selected: _selectedCrop == c,
                              onSelected: (_) => setState(() => _selectedCrop = c),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._filteredNodes.map((node) {
                    if (node.rounds.isEmpty) {
                      final checked = _selectedKeys.contains(node.key);
                      return Card(
                        child: CheckboxListTile(
                          dense: true,
                          value: checked,
                          onChanged: (_) => setState(() {
                            if (checked) {
                              _selectedKeys.remove(node.key);
                            } else {
                              _selectedKeys.add(node.key);
                            }
                          }),
                          title: Text('${node.farmName} · ${node.plotName}'),
                          subtitle: Text(node.cropName),
                          secondary: (checked && (allocMap[node.key] ?? 0) > 0)
                              ? Text('₹${(allocMap[node.key] ?? 0).toStringAsFixed(2)}',
                                  style: const TextStyle(fontWeight: FontWeight.bold))
                              : null,
                        ),
                      );
                    }
                    final allRoundsChecked = node.rounds.every((r) => _selectedKeys.contains(r.key));
                    return Card(
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        leading: Checkbox(
                          value: allRoundsChecked,
                          onChanged: (_) => setState(() {
                            for (final r in node.rounds) {
                              if (allRoundsChecked) {
                                _selectedKeys.remove(r.key);
                              } else {
                                _selectedKeys.add(r.key);
                              }
                            }
                          }),
                        ),
                        title: Text('${node.farmName} · ${node.plotName}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        subtitle: Text('${node.cropName} (${node.rounds.length} rounds)',
                            style: const TextStyle(fontSize: 12)),
                        children: node.rounds.map((r) {
                          final rChecked = _selectedKeys.contains(r.key);
                          return CheckboxListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.only(left: 28, right: 16),
                            value: rChecked,
                            onChanged: (_) => setState(() {
                              if (rChecked) {
                                _selectedKeys.remove(r.key);
                              } else {
                                _selectedKeys.add(r.key);
                              }
                            }),
                            title: Text('${r.roundLabel} · ${r.harvestDate}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              (r.saleAmount > 0 || r.balanceAmount > 0)
                                  ? '${r.qtyUnit} · Balance: ₹${r.balanceAmount.toStringAsFixed(0)}'
                                  : r.qtyUnit,
                              style: const TextStyle(fontSize: 11),
                            ),
                            secondary: (rChecked && amt > 0)
                                ? ActionChip(
                                    label: Text(
                                      '₹${(allocMap[r.key] ?? 0).toStringAsFixed(2)} ✎',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                    onPressed: () => _adjustAllocation(
                                      r.key,
                                      allocMap[r.key] ?? 0,
                                      r.balanceAmount,
                                    ),
                                  )
                                : null,
                          );
                        }).toList(),
                      ),
                    );
                  }),
                ] else ...[
                  ..._plotOnlyItems.map((p) {
                    final checked = _selectedKeys.contains(p.key);
                    return Card(
                      child: CheckboxListTile(
                        dense: true,
                        value: checked,
                        onChanged: (_) => setState(() {
                          if (checked) {
                            _selectedKeys.remove(p.key);
                          } else {
                            _selectedKeys.add(p.key);
                          }
                        }),
                        title: Text(p.plotName, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(p.farmName, style: const TextStyle(fontSize: 12)),
                        secondary: (checked && (allocMap[p.key] ?? 0) > 0)
                            ? ActionChip(
                                label: Text(
                                  '₹${(allocMap[p.key] ?? 0).toStringAsFixed(2)} ✎',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                                onPressed: () => _adjustAllocation(
                                  p.key,
                                  allocMap[p.key] ?? 0,
                                  null,
                                ),
                              )
                            : null,
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 14),
                if (count > 0 && amt > 0)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.indigo.withAlpha(20),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '₹${amt.toStringAsFixed(2)} distributed across $count item(s) (capped at each round\'s balance)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  child: Text(_submitting
                      ? loc.tr('cf_distributing')
                      : (_entryType == 'expense'
                          ? loc.tr('cf_distribute_expense')
                          : loc.tr('cf_distribute_income'))),
                ),
              ],
            ),
    );
  }
}
