import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/formatters.dart';
import '../state/farm_notifier.dart';

class PortfolioAnalyticsWidget extends ConsumerStatefulWidget {
  const PortfolioAnalyticsWidget({super.key});

  @override
  ConsumerState<PortfolioAnalyticsWidget> createState() =>
      _PortfolioAnalyticsWidgetState();
}

class _PortfolioAnalyticsWidgetState
    extends ConsumerState<PortfolioAnalyticsWidget> {
  bool _loading = true;
  String _progressView = 'farm';
  String _farmFilter = 'ALL';
  final Set<String> _selectedYears = {};
  List<Map<String, dynamic>> _farms = [];
  List<Map<String, dynamic>> _plots = [];
  List<Map<String, dynamic>> _activities = [];
  List<Map<String, dynamic>> _expenses = [];
  List<Map<String, dynamic>> _incomes = [];
  List<Map<String, dynamic>> _cycles = [];
  List<Map<String, dynamic>> _rounds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  double _parseHours(dynamic duration) {
    final raw = (duration ?? '').toString().toLowerCase();
    final h = RegExp(r'(\d+(?:\.\d+)?)\s*h').firstMatch(raw);
    final m = RegExp(r'(\d+(?:\.\d+)?)\s*m').firstMatch(raw);
    if (h != null || m != null) {
      return (h != null ? double.tryParse(h.group(1)!) ?? 0 : 0) +
          (m != null ? (double.tryParse(m.group(1)!) ?? 0) / 60 : 0);
    }
    return double.tryParse(raw) ?? 0;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final dio = ref.read(dioProvider);
      final farmModels = ref.read(farmNotifierProvider).farmsList;
      final farms = farmModels
          .map((f) => {
                'id': f.id,
                'name': f.name,
                'acres': (f.totalAreaSqm ?? 0) / 4046.8564224,
              })
          .toList();
      final pRes = await dio.get('/v1/plots');
      final plots = pRes.data is List
          ? List<Map<String, dynamic>>.from(pRes.data)
          : <Map<String, dynamic>>[];

      final acts = <Map<String, dynamic>>[];
      final exps = <Map<String, dynamic>>[];
      final incs = <Map<String, dynamic>>[];
      for (final p in plots) {
        try {
          final res = await dio.get('/v1/plots/${p['id']}/activities');
          if (res.data is Map) {
            for (final a in (res.data['irrigation'] ?? [])) {
              acts.add({...Map<String, dynamic>.from(a), 'plotId': p['id'], 'farmId': p['farmId'], 'plotName': p['name']});
            }
            for (final e in (res.data['expenses'] ?? [])) {
              exps.add({...Map<String, dynamic>.from(e), 'plotId': p['id'], 'farmId': p['farmId'], 'plotName': p['name']});
            }
            for (final i in (res.data['incomes'] ?? [])) {
              incs.add({...Map<String, dynamic>.from(i), 'plotId': p['id'], 'farmId': p['farmId'], 'plotName': p['name']});
            }
          }
        } catch (_) {}
      }

      final cycles = <Map<String, dynamic>>[];
      for (final f in farms) {
        try {
          final cRes = await dio.get('/v1/farms/${f['id']}/crop-cycles');
          if (cRes.data is List) {
            for (final c in cRes.data) {
              cycles.add({...Map<String, dynamic>.from(c), 'farmName': f['name']});
            }
          }
        } catch (_) {}
      }

      final rounds = <Map<String, dynamic>>[];
      for (final c in cycles) {
        try {
          final rRes = await dio.get('/v1/crop-cycles/${c['id']}/rounds');
          if (rRes.data is List) {
            for (final raw in rRes.data) {
              final r = Map<String, dynamic>.from(raw);
              final sale = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
              final roundNo = r['roundNo'] ?? 1;
              final cropName = (c['cropName'] ?? '').toString();
              final oldToken = '$cropName — Round $roundNo';
              final hDate = (r['harvestDate'] ?? '').toString();
              String rLabel = 'Batch #$roundNo';
              if (hDate.length >= 10) {
                final dt = DateTime.tryParse(hDate.substring(0, 10));
                if (dt != null) {
                  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
                  rLabel = '${months[dt.month - 1]}-${dt.year} #$roundNo';
                }
              }
              final newToken = '$cropName — $rLabel';
              final received = incs
                  .where((i) =>
                      i['plotId'] == c['plotId'] &&
                      ((i['source'] ?? '').toString().contains(newToken) ||
                          (i['source'] ?? '').toString().contains(oldToken)))
                  .fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
              rounds.add({
                ...r,
                'plotId': c['plotId'],
                'farmId': c['farmId'],
                'cropName': c['cropName'],
                'saleAmount': sale,
                'received': received,
              });
            }
          }
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _farms = farms;
          _plots = plots;
          _activities = acts;
          _expenses = exps;
          _incomes = incs;
          _cycles = cycles;
          _rounds = rounds;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_farms.isEmpty) return const SizedBox.shrink();

    final yearSet = <String>{};
    void addYear(dynamic d) {
      final s = (d ?? '').toString();
      if (s.length >= 4 && RegExp(r'^\d{4}$').hasMatch(s.substring(0, 4))) {
        yearSet.add(s.substring(0, 4));
      }
    }

    for (final a in _activities) {
      addYear(a['date']);
    }
    for (final e in _expenses) {
      addYear(e['date']);
    }
    for (final i in _incomes) {
      addYear(i['date']);
    }
    for (final r in _rounds) {
      addYear(r['harvestDate']);
    }
    final availableYears = yearSet.toList()..sort((a, b) => b.compareTo(a));

    bool matchesYear(dynamic d) {
      if (_selectedYears.isEmpty) return true;
      final s = (d ?? '').toString();
      return s.length >= 4 && _selectedYears.contains(s.substring(0, 4));
    }

    final fActivities = _activities.where((a) => matchesYear(a['date'])).toList();
    final fExpenses = _expenses.where((e) => matchesYear(e['date'])).toList();
    final fIncomes = _incomes.where((i) => matchesYear(i['date'])).toList();
    final fRounds = _rounds.where((r) => matchesYear(r['harvestDate'])).toList();

    final totalHarv = fRounds.fold<double>(0, (s, r) => s + ((r['saleAmount'] as num?)?.toDouble() ?? 0));
    final totalHarvReceived = fRounds.fold<double>(0, (s, r) => s + ((r['received'] as num?)?.toDouble() ?? 0));
    final totalInc = fIncomes.fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
    final totalExp = fExpenses.fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final net = totalInc - totalExp;
    final totalHrs = fActivities.fold<double>(0, (s, a) => s + _parseHours(a['duration']));

    final Map<String, double> expByCat = {};
    for (final e in fExpenses) {
      final cat = (e['category'] ?? 'Other').toString();
      expByCat[cat] = (expByCat[cat] ?? 0) + ((e['amount'] as num?)?.toDouble() ?? 0);
    }

    final Map<String, double> hrsByAct = {};
    for (final a in fActivities) {
      final type = (a['activityType'] ?? 'Watering').toString();
      hrsByAct[type] = (hrsByAct[type] ?? 0) + _parseHours(a['duration']);
    }

    final visiblePlots = _farmFilter == 'ALL'
        ? _plots
        : _plots.where((p) => p['farmId'] == _farmFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                loc.tr('pa_all_farms_overview'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1),
              ),
            ),
            IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load),
          ],
        ),
        if (availableYears.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${loc.tr('pa_years')}:',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              FilterChip(
                label: Text(
                  loc.tr('pa_all_years'),
                  style: TextStyle(
                    fontSize: 11,
                    color: _selectedYears.isEmpty ? Colors.white : null,
                  ),
                ),
                selected: _selectedYears.isEmpty,
                onSelected: (_) => setState(() => _selectedYears.clear()),
                visualDensity: VisualDensity.compact,
              ),
              ...availableYears.map((yr) {
                final selected = _selectedYears.contains(yr);
                return FilterChip(
                  label: Text(
                    yr,
                    style: TextStyle(
                      fontSize: 11,
                      color: selected ? Colors.white : null,
                    ),
                  ),
                  selected: selected,
                  onSelected: (val) => setState(() {
                    if (val) {
                      _selectedYears.add(yr);
                    } else {
                      _selectedYears.remove(yr);
                    }
                  }),
                  visualDensity: VisualDensity.compact,
                );
              }),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _kpi(loc.tr('pa_harvest_value'), formatInr(totalHarv), const Color(0xFF1423C8)),
            _kpi(loc.tr('pa_total_income'), formatInr(totalInc), const Color(0xFF0F9D58)),
            _kpi(loc.tr('pa_total_expenses'), formatInr(totalExp), const Color(0xFF6B7280)),
            _kpi(loc.tr('pa_net_profit'), formatInr(net), net >= 0 ? const Color(0xFF1423C8) : const Color(0xFFDC2626)),
            _kpi(loc.tr('pa_activity_hours'), '${formatNum1(totalHrs)} hrs', const Color(0xFF0D0E12)),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.tr('harvest_sale_vs_received'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 12),
                if (totalHarv <= 0)
                  const Text('-', style: TextStyle(color: Colors.grey))
                else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(loc.tr('pa_harvest_value'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                      Text(formatInr(totalHarv), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: const LinearProgressIndicator(
                      value: 1.0,
                      color: Color(0xFF1423C8),
                      backgroundColor: Color(0xFFEBF3FD),
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(loc.tr('pa_received_lbl'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                      Text(formatInr(totalHarvReceived), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (totalHarvReceived / totalHarv).clamp(0.0, 1.0),
                      color: const Color(0xFF0D0E12),
                      backgroundColor: const Color(0xFFD6E8FA),
                      minHeight: 8,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.tr('pa_income_vs_exp_farm'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                ..._farms.map((f) {
                  final fid = f['id'];
                  final inc = fIncomes.where((i) => i['farmId'] == fid).fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
                  final exp = fExpenses.where((e) => e['farmId'] == fid).fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
                  final maxVal = (inc > exp ? inc : exp).clamp(1.0, double.infinity);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${f['name']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            Text('${loc.tr('income')} ${formatInr(inc)} · ${loc.tr('expenses')} ${formatInr(exp)}', style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(value: inc / maxVal, color: Colors.teal, minHeight: 6),
                        const SizedBox(height: 3),
                        LinearProgressIndicator(value: exp / maxVal, color: Colors.amber, minHeight: 6),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.tr('pa_exp_by_cat'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (expByCat.isEmpty)
                  const Text('-', style: TextStyle(color: Colors.grey))
                else
                  ...expByCat.entries.map((e) {
                    final pct = totalExp > 0 ? e.value / totalExp : 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(e.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              Text('${formatInr(e.value)} (${(pct * 100).round()}%)', style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                          const SizedBox(height: 3),
                          LinearProgressIndicator(value: pct, color: Colors.indigo, minHeight: 6),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.tr('pa_act_by_type'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (hrsByAct.isEmpty)
                  const Text('-', style: TextStyle(color: Colors.grey))
                else
                  ...hrsByAct.entries.map((e) {
                    final pct = totalHrs > 0 ? e.value / totalHrs : 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(e.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              Text('${formatNum1(e.value)} hrs (${(pct * 100).round()}%)', style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                          const SizedBox(height: 3),
                          LinearProgressIndicator(value: pct, color: Colors.cyan, minHeight: 6),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Combined Interactive Farm & Plot Progress Table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.tr('pa_combined_progress'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'farm', label: Text(loc.tr('pa_by_farm'))),
                    ButtonSegment(value: 'plot', label: Text(loc.tr('pa_by_plot'))),
                  ],
                  selected: {_progressView},
                  onSelectionChanged: (s) => setState(() => _progressView = s.first),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _farmFilter,
                  decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                  items: [
                    DropdownMenuItem(value: 'ALL', child: Text(loc.tr('pa_all_farms'))),
                    ..._farms.map((f) => DropdownMenuItem(value: '${f['id']}', child: Text('${f['name']}'))),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _farmFilter = v ?? 'ALL';
                      if (_farmFilter != 'ALL') _progressView = 'plot';
                    });
                  },
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: _progressView == 'farm'
                      ? DataTable(
                          columnSpacing: 16,
                          columns: [
                            DataColumn(label: Text(loc.tr('pa_col_farm'))),
                            DataColumn(label: Text(loc.tr('pa_col_plots')), numeric: true),
                            DataColumn(label: Text(loc.tr('pa_col_cycles')), numeric: true),
                            DataColumn(label: Text(loc.tr('expenses')), numeric: true),
                            DataColumn(label: Text(loc.tr('income')), numeric: true),
                            DataColumn(label: Text(loc.tr('pa_col_net_profit')), numeric: true),
                          ],
                          rows: _farms
                              .where((f) => _farmFilter == 'ALL' || f['id'] == _farmFilter)
                              .map((f) {
                            final fid = f['id'];
                            final pCount = _plots.where((p) => p['farmId'] == fid).length;
                            final cCount = _cycles.where((c) => c['farmId'] == fid).length;
                            final exp = fExpenses.where((e) => e['farmId'] == fid).fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
                            final inc = fIncomes.where((i) => i['farmId'] == fid).fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
                            final fNet = inc - exp;
                            return DataRow(
                              onSelectChanged: (_) => setState(() {
                                _farmFilter = '$fid';
                                _progressView = 'plot';
                              }),
                              cells: [
                                DataCell(Text('${f['name']}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                DataCell(Text('$pCount')),
                                DataCell(Text('$cCount')),
                                DataCell(Text(formatInr(exp))),
                                DataCell(Text(formatInr(inc))),
                                DataCell(Text(formatInr(fNet))),
                              ],
                            );
                          }).toList(),
                        )
                      : DataTable(
                          columnSpacing: 16,
                          columns: [
                            DataColumn(label: Text(loc.tr('pa_col_plot'))),
                            DataColumn(label: Text(loc.tr('pa_col_act_hrs')), numeric: true),
                            DataColumn(label: Text(loc.tr('expenses')), numeric: true),
                            DataColumn(label: Text(loc.tr('income')), numeric: true),
                            DataColumn(label: Text(loc.tr('pa_col_net_profit')), numeric: true),
                          ],
                          rows: visiblePlots.map((p) {
                            final pid = p['id'];
                            final hrs = fActivities.where((a) => a['plotId'] == pid).fold<double>(0, (s, a) => s + _parseHours(a['duration']));
                            final exp = fExpenses.where((e) => e['plotId'] == pid).fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
                            final inc = fIncomes.where((i) => i['plotId'] == pid).fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
                            final pNet = inc - exp;
                            return DataRow(cells: [
                              DataCell(Text('${p['name']}')),
                              DataCell(Text(formatNum1(hrs))),
                              DataCell(Text(formatInr(exp))),
                              DataCell(Text(formatInr(inc))),
                              DataCell(Text(formatInr(pNet))),
                            ]);
                          }).toList(),
                        ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 90),
      ],
    );
  }

  Widget _kpi(String label, String val, Color color) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 3),
          Text(val, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}
