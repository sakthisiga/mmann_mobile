import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/formatters.dart';
import '../../plot/presentation/plot_summary_charts.dart';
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
  bool _autoReloadedOnce = false;
  String _progressView = 'farm';
  String _farmFilter = 'ALL';
  final Set<String> _selectedYears = {};
  String _selectedCrop = 'ALL';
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

      // Fetch plot activities and farm crop cycles in parallel.
      final plotActivitiesFutures = plots.map((p) async {
        try {
          final res = await dio.get('/v1/plots/${p['id']}/activities');
          return (plot: p, data: res.data is Map ? Map<String, dynamic>.from(res.data) : null);
        } catch (_) {
          return (plot: p, data: null);
        }
      }).toList();

      final farmCyclesFutures = farms.map((f) async {
        try {
          final cRes = await dio.get('/v1/farms/${f['id']}/crop-cycles');
          return (farm: f, list: cRes.data is List ? cRes.data as List : const []);
        } catch (_) {
          return (farm: f, list: const []);
        }
      }).toList();

      final phase1 = await Future.wait([
        Future.wait(plotActivitiesFutures),
        Future.wait(farmCyclesFutures),
      ]);

      final plotActResults = phase1[0] as List<({Map<String, dynamic> plot, Map<String, dynamic>? data})>;
      final farmCycleResults = phase1[1] as List<({Map<String, dynamic> farm, List list})>;

      final acts = <Map<String, dynamic>>[];
      final exps = <Map<String, dynamic>>[];
      final incs = <Map<String, dynamic>>[];
      for (final entry in plotActResults) {
        final data = entry.data;
        if (data == null) continue;
        final p = entry.plot;
        for (final a in (data['irrigation'] ?? [])) {
          acts.add({...Map<String, dynamic>.from(a), 'plotId': p['id'], 'farmId': p['farmId'], 'plotName': p['name']});
        }
        for (final e in (data['expenses'] ?? [])) {
          exps.add({...Map<String, dynamic>.from(e), 'plotId': p['id'], 'farmId': p['farmId'], 'plotName': p['name']});
        }
        for (final i in (data['incomes'] ?? [])) {
          incs.add({...Map<String, dynamic>.from(i), 'plotId': p['id'], 'farmId': p['farmId'], 'plotName': p['name']});
        }
      }

      final cycles = <Map<String, dynamic>>[];
      for (final entry in farmCycleResults) {
        for (final c in entry.list) {
          cycles.add({...Map<String, dynamic>.from(c), 'farmName': entry.farm['name']});
        }
      }

      // Fetch harvest rounds for all cycles in parallel.
      final roundResults = await Future.wait(cycles.map((c) async {
        try {
          final rRes = await dio.get('/v1/crop-cycles/${c['id']}/rounds');
          return (cycle: c, list: rRes.data is List ? rRes.data as List : const []);
        } catch (_) {
          return (cycle: c, list: const []);
        }
      }));

      final rounds = <Map<String, dynamic>>[];
      for (final entry in roundResults) {
        final c = entry.cycle;
        for (final raw in entry.list) {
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
          final balance = (sale - received) > 0 ? (sale - received) : 0.0;
          rounds.add({
            ...r,
            'plotId': c['plotId'],
            'farmId': c['farmId'],
            'cropName': c['cropName'],
            'saleAmount': sale,
            'received': received,
            'balance': balance,
          });
        }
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
    final farmState = ref.watch(farmNotifierProvider);
    ref.listen(farmNotifierProvider, (prev, next) {
      if ((prev?.farmsList.length ?? 0) != next.farmsList.length && !_loading) {
        _load();
      }
    });
    final loc = AppLocalizations.of(context);

    final header = Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              loc.tr('i18n_portfolio_title'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load),
        ],
      ),
    );

    if (_loading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    if (_farms.isEmpty) {
      if (farmState.farmsList.isNotEmpty && !_autoReloadedOnce) {
        _autoReloadedOnce = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_loading && _farms.isEmpty) _load();
        });
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      loc.tr('i18n_analytics_not_loaded'),
                      style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(loc.tr('i18n_reload')),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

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

    final cropMap = <String, String>{};
    void addCrop(dynamic raw) {
      final name = (raw ?? '').toString().trim();
      if (name.isEmpty) return;
      final key = name.toLowerCase();
      cropMap.putIfAbsent(key, () => name);
    }

    for (final c in _cycles) {
      addCrop(c['cropName']);
    }
    for (final r in _rounds) {
      addCrop(r['cropName']);
    }
    final availableCrops = cropMap.values.toList()..sort((a, b) => a.compareTo(b));

    bool matchesCropName(dynamic raw) {
      if (_selectedCrop == 'ALL') return true;
      return (raw ?? '').toString().trim().toLowerCase() == _selectedCrop.trim().toLowerCase();
    }

    Set<dynamic>? activeCropPlotIds;
    if (_selectedCrop != 'ALL') {
      activeCropPlotIds = <dynamic>{};
      for (final c in _cycles) {
        if (matchesCropName(c['cropName']) && c['plotId'] != null) {
          activeCropPlotIds.add(c['plotId']);
        }
      }
      for (final r in _rounds) {
        if (matchesCropName(r['cropName']) && r['plotId'] != null) {
          activeCropPlotIds.add(r['plotId']);
        }
      }
    }

    bool matchesYear(dynamic d) {
      if (_selectedYears.isEmpty) return true;
      final s = (d ?? '').toString();
      return s.length >= 4 && _selectedYears.contains(s.substring(0, 4));
    }

    final fActivities = _activities
        .where((a) =>
            matchesYear(a['date']) &&
            (activeCropPlotIds == null || activeCropPlotIds.contains(a['plotId'])))
        .toList();
    final fExpenses = _expenses
        .where((e) =>
            matchesYear(e['date']) &&
            (activeCropPlotIds == null || activeCropPlotIds.contains(e['plotId'])))
        .toList();
    final fIncomes = _incomes
        .where((i) =>
            matchesYear(i['date']) &&
            (activeCropPlotIds == null || activeCropPlotIds.contains(i['plotId'])))
        .toList();
    final fRounds = _rounds
        .where((r) => matchesYear(r['harvestDate']) && matchesCropName(r['cropName']))
        .toList();

    final visiblePlots = (_farmFilter == 'ALL'
            ? _plots
            : _plots.where((p) => p['farmId'] == _farmFilter))
        .where((p) => activeCropPlotIds == null || activeCropPlotIds.contains(p['id']))
        .toList();
    final visibleFarms = _farms
        .where((f) =>
            (_farmFilter == 'ALL' || f['id'] == _farmFilter) &&
            (activeCropPlotIds == null ||
                _plots.any((p) => p['farmId'] == f['id'] && activeCropPlotIds!.contains(p['id']))))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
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
        if (availableCrops.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${loc.tr('pa_crops')}:',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              FilterChip(
                label: Text(
                  loc.tr('pa_all_crops'),
                  style: TextStyle(
                    fontSize: 11,
                    color: _selectedCrop == 'ALL' ? Colors.white : null,
                  ),
                ),
                selected: _selectedCrop == 'ALL',
                selectedColor: const Color(0xFF059669),
                onSelected: (_) => setState(() => _selectedCrop = 'ALL'),
                visualDensity: VisualDensity.compact,
              ),
              ...availableCrops.map((crop) {
                final selected = _selectedCrop == crop;
                return FilterChip(
                  label: Text(
                    crop,
                    style: TextStyle(
                      fontSize: 11,
                      color: selected ? Colors.white : null,
                    ),
                  ),
                  selected: selected,
                  selectedColor: const Color(0xFF059669),
                  onSelected: (_) => setState(() => _selectedCrop = crop),
                  visualDensity: VisualDensity.compact,
                );
              }),
            ],
          ),
        ],
        const SizedBox(height: 10),
        ...() {
          bool isCoconut(String raw) {
            final n = raw.toLowerCase();
            return n.contains('coconut') ||
                n.contains('தென்னை') ||
                n.contains('కొబ్బరి') ||
                n.contains('ತೆಂಗು') ||
                n.contains('തെങ്ങ്');
          }

          final plotIds = <dynamic>{};
          int trees = 0;
          for (final c in _cycles) {
            if (!isCoconut((c['cropName'] ?? '').toString())) continue;
            if (_selectedCrop != 'ALL' && !matchesCropName(c['cropName'])) continue;
            if (activeCropPlotIds != null && !activeCropPlotIds.contains(c['plotId'])) continue;
            final rawB = c['bearingTrees'];
            final b = rawB is num
                ? rawB.toInt()
                : (double.tryParse('${rawB ?? 0}')?.toInt() ?? 0);
            if (b > 0 && c['plotId'] != null) {
              trees += b;
              plotIds.add(c['plotId']);
            }
          }
          if (trees <= 0 || plotIds.isEmpty) return const <Widget>[];

          final cocoInc = fIncomes
              .where((i) => plotIds.contains(i['plotId']))
              .fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
          final cocoPending = fRounds
              .where((r) => plotIds.contains(r['plotId']))
              .fold<double>(0, (s, r) => s + (double.tryParse('${r['balance'] ?? 0}') ?? 0));
          final cocoExp = fExpenses
              .where((e) => plotIds.contains(e['plotId']))
              .fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
          final perTree = (cocoInc + cocoPending - cocoExp) / trees;

          double coconuts = 0;
          for (final r in fRounds) {
            if (!plotIds.contains(r['plotId'])) continue;
            if (!isCoconut((r['cropName'] ?? '').toString())) continue;
            final unit = (r['unit'] ?? '').toString().toLowerCase();
            if (unit.contains('kg') ||
                unit.contains('ton') ||
                unit.contains('quintal') ||
                unit.contains('litre') ||
                unit.contains('ml')) {
              continue;
            }
            coconuts += double.tryParse('${r['quantity'] ?? 0}') ?? 0;
          }
          final roundedCoconuts = coconuts.round();
          final nutsPerTree = (roundedCoconuts / trees).round();

          final isDark = Theme.of(context).brightness == Brightness.dark;
          final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
          final isProfit = perTree >= 0;
          final profitColor = isProfit ? const Color(0xFF059669) : const Color(0xFFDC2626);
          final profitBg = isProfit
              ? (isDark ? const Color(0xFF052E16).withValues(alpha: 0.45) : const Color(0xFFECFDF5))
              : (isDark ? const Color(0xFF450A0A).withValues(alpha: 0.45) : const Color(0xFFFFF1F2));
          final profitBorder = isProfit
              ? (isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0))
              : (isDark ? const Color(0xFF991B1B) : const Color(0xFFFECDD3));
          const cyanColor = Color(0xFF0891B2);
          final cyanBg = isDark ? const Color(0xFF083344).withValues(alpha: 0.45) : const Color(0xFFECFEFF);
          final cyanBorder = isDark ? const Color(0xFF155E75) : const Color(0xFFA5F3FC);

          return [
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: profitBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: profitBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${isProfit ? loc.tr('i18n_profit') : loc.tr('i18n_loss')} / Tree',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: profitColor),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatInr(perTree),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: profitColor),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$trees trees · ${plotIds.length} ${plotIds.length == 1 ? 'plot' : 'plots'}',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: muted),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cyanBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cyanBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.tr('i18n_coconuts_per_tree'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: cyanColor),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$nutsPerTree',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: cyanColor),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$roundedCoconuts / $trees trees',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ];
        }(),
        PlotSummaryCharts(
          harvestLogs: fRounds
              .map((r) => {
                    'estimatedValue': r['saleAmount'],
                    'date': r['harvestDate'],
                  })
              .toList(),
          rounds: fRounds,
          expenses: fExpenses,
          incomes: fIncomes,
          activities: fActivities,
          embedded: true,
        ),
        const SizedBox(height: 12),
        ...() {
          final statusFarms = visibleFarms;
          final grouped = <String, Map<String, dynamic>>{};
          for (final r in fRounds) {
            final hDate = (r['harvestDate'] ?? '').toString();
            final hKey = hDate.length >= 10 ? hDate.substring(0, 10) : hDate;
            final sDate = (r['saleDate'] ?? '').toString();
            final sKey = sDate.length >= 10 ? sDate.substring(0, 10) : sDate;
            final unitRaw = (r['unit'] ?? '').toString().trim();
            final unit = unitRaw.isEmpty ? 'Count' : unitRaw;
            final key = '$hKey||$sKey||${unit.toLowerCase()}';
            final row = grouped.putIfAbsent(key, () => {
              'harvestDate': hKey,
              'saleDate': sKey,
              'unit': unit,
              'farmCounts': <String, double>{},
              'totalCount': 0.0,
              'saleAmount': 0.0,
              'received': 0.0,
              'balance': 0.0,
            });
            final qty = double.tryParse('${r['quantity'] ?? 0}') ?? 0;
            final sale = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
            final rec = double.tryParse('${r['received'] ?? 0}') ?? 0;
            final bal = double.tryParse('${r['balance'] ?? 0}') ?? 0;
            final fid = (r['farmId'] ?? '').toString();
            if (fid.isNotEmpty) {
              final fc = row['farmCounts'] as Map<String, double>;
              fc[fid] = (fc[fid] ?? 0) + qty;
            }
            row['totalCount'] = (row['totalCount'] as double) + qty;
            row['saleAmount'] = (row['saleAmount'] as double) + sale;
            row['received'] = (row['received'] as double) + rec;
            row['balance'] = (row['balance'] as double) + bal;
          }

          final rows = grouped.values.toList()
            ..sort((a, b) {
              final da = (a['harvestDate'] as String).isNotEmpty ? a['harvestDate'] as String : a['saleDate'] as String;
              final db = (b['harvestDate'] as String).isNotEmpty ? b['harvestDate'] as String : b['saleDate'] as String;
              return db.compareTo(da);
            });

          String fmtDate(String raw) {
            if (raw.isEmpty) return '—';
            final dt = DateTime.tryParse(raw);
            if (dt == null) return raw;
            const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
            return '${dt.day.toString().padLeft(2, '0')}-${months[dt.month - 1]}-${dt.year}';
          }

          String fmtNum(double v) {
            return v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
          }

          return [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              loc.tr('hs_title'),
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _selectedCrop == 'ALL' ? loc.tr('pa_all_crops') : _selectedCrop,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${rows.length} ${rows.length == 1 ? loc.tr('hs_row') : loc.tr('hs_rows')}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.grey),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: Text(loc.tr('hs_no_records'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        ),
                      )
                    else
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowHeight: 36,
                          dataRowMinHeight: 36,
                          dataRowMaxHeight: 46,
                          horizontalMargin: 10,
                          columnSpacing: 16,
                          headingTextStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                          dataTextStyle: const TextStyle(fontSize: 11.5),
                          columns: [
                            DataColumn(label: Text(loc.tr('hs_harvest_date'))),
                            DataColumn(label: Text(loc.tr('hs_sale_date'))),
                            ...statusFarms.map((f) => DataColumn(numeric: true, label: Text('${f['name']}'))),
                            DataColumn(numeric: true, label: Text(loc.tr('hs_total_count'))),
                            DataColumn(numeric: true, label: Text(loc.tr('hs_price_per_unit'))),
                            DataColumn(numeric: true, label: Text(loc.tr('hs_sale_amount'))),
                            DataColumn(numeric: true, label: Text(loc.tr('hs_payment_received'))),
                            DataColumn(numeric: true, label: Text(loc.tr('hs_balance'))),
                            DataColumn(label: Text(loc.tr('hs_status'))),
                          ],
                          rows: [
                            ...rows.map((row) {
                              final fc = row['farmCounts'] as Map<String, double>;
                              final totalCnt = row['totalCount'] as double;
                              final saleAmt = row['saleAmount'] as double;
                              final recAmt = row['received'] as double;
                              final balAmt = row['balance'] as double;
                              final unit = row['unit'] as String;
                              final pricePer = totalCnt > 0 && saleAmt > 0 ? saleAmt / totalCnt : 0.0;
                              final statusKey = saleAmt > 0 && balAmt <= 0.01
                                  ? 'hs_paid'
                                  : (recAmt > 0.01 ? 'hs_partial_paid' : 'hs_not_paid');
                              final statusBg = statusKey == 'hs_paid'
                                  ? const Color(0xFFECFDF5)
                                  : (statusKey == 'hs_partial_paid' ? const Color(0xFFFFFBEB) : const Color(0xFFFFF1F2));
                              final statusFg = statusKey == 'hs_paid'
                                  ? const Color(0xFF047857)
                                  : (statusKey == 'hs_partial_paid' ? const Color(0xFFB45309) : const Color(0xFFBE123C));

                              return DataRow(
                                cells: [
                                  DataCell(Text(fmtDate(row['harvestDate'] as String))),
                                  DataCell(Text(fmtDate(row['saleDate'] as String))),
                                  ...statusFarms.map((f) {
                                    final cnt = fc['${f['id']}'] ?? 0;
                                    return DataCell(Text(cnt > 0 ? fmtNum(cnt) : '—'));
                                  }),
                                  DataCell(Text('${fmtNum(totalCnt)} $unit', style: const TextStyle(fontWeight: FontWeight.w700))),
                                  DataCell(Text(pricePer > 0 ? '₹${pricePer.toStringAsFixed(pricePer == pricePer.roundToDouble() ? 0 : 2)}/$unit' : '—')),
                                  DataCell(Text(formatInr(saleAmt), style: const TextStyle(fontWeight: FontWeight.w600))),
                                  DataCell(Text(formatInr(recAmt), style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0D9488)))),
                                  DataCell(Text(
                                    formatInr(balAmt),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: balAmt > 0.01 ? const Color(0xFFD97706) : Colors.grey,
                                    ),
                                  )),
                                  DataCell(Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: statusBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      loc.tr(statusKey),
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: statusFg),
                                    ),
                                  )),
                                ],
                              );
                            }),
                            ...() {
                              final farmTotals = <String, double>{};
                              double grandCount = 0;
                              double grandSale = 0;
                              double grandRec = 0;
                              double grandBal = 0;
                              for (final row in rows) {
                                final fc = row['farmCounts'] as Map<String, double>;
                                for (final e in fc.entries) {
                                  farmTotals[e.key] = (farmTotals[e.key] ?? 0) + e.value;
                                }
                                grandCount += row['totalCount'] as double;
                                grandSale += row['saleAmount'] as double;
                                grandRec += row['received'] as double;
                                grandBal += row['balance'] as double;
                              }
                              final avgPrice = grandCount > 0 && grandSale > 0 ? grandSale / grandCount : 0.0;
                              final totStatusKey = grandSale > 0 && grandBal <= 0.01
                                  ? 'hs_paid'
                                  : (grandRec > 0.01 ? 'hs_partial_paid' : 'hs_not_paid');
                              final totBg = totStatusKey == 'hs_paid'
                                  ? const Color(0xFFD1FAE5)
                                  : (totStatusKey == 'hs_partial_paid' ? const Color(0xFFFEF3C7) : const Color(0xFFFFE4E6));
                              final totFg = totStatusKey == 'hs_paid'
                                  ? const Color(0xFF065F46)
                                  : (totStatusKey == 'hs_partial_paid' ? const Color(0xFF92400E) : const Color(0xFF9F1239));
                              final isDark = Theme.of(context).brightness == Brightness.dark;
                              return [
                                DataRow(
                                  color: WidgetStatePropertyAll(
                                    isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                  ),
                                  cells: [
                                    DataCell(Text(
                                      loc.tr('i18n_total').toUpperCase(),
                                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                                    )),
                                    const DataCell(Text('')),
                                    ...statusFarms.map((f) {
                                      final cnt = farmTotals['${f['id']}'] ?? 0;
                                      return DataCell(Text(
                                        cnt > 0 ? fmtNum(cnt) : '—',
                                        style: const TextStyle(fontWeight: FontWeight.w800),
                                      ));
                                    }),
                                    DataCell(Text(fmtNum(grandCount), style: const TextStyle(fontWeight: FontWeight.w900))),
                                    DataCell(Text(
                                      avgPrice > 0 ? '₹${avgPrice.toStringAsFixed(avgPrice == avgPrice.roundToDouble() ? 0 : 2)}' : '—',
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    )),
                                    DataCell(Text(formatInr(grandSale), style: const TextStyle(fontWeight: FontWeight.w900))),
                                    DataCell(Text(
                                      formatInr(grandRec),
                                      style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                                    )),
                                    DataCell(Text(
                                      formatInr(grandBal),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: grandBal > 0.01 ? const Color(0xFFD97706) : Colors.grey,
                                      ),
                                    )),
                                    DataCell(Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: totBg,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        loc.tr(totStatusKey),
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: totFg),
                                      ),
                                    )),
                                  ],
                                ),
                              ];
                            }(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ];
        }(),
        Builder(builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final gridColor = isDark ? const Color(0xFF252B37) : const Color(0xFFE9ECF1);
          final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
          final labels = _farms.map((f) => (f['name'] ?? '').toString()).toList();
          final incs = _farms
              .map((f) => fIncomes
                  .where((i) => i['farmId'] == f['id'])
                  .fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0)))
              .toList();
          final exps = _farms
              .map((f) => fExpenses
                  .where((e) => e['farmId'] == f['id'])
                  .fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0)))
              .toList();

          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          loc.tr('pa_income_vs_exp_farm').toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF14B8A6), shape: BoxShape.circle)),
                          const SizedBox(width: 4),
                          Text(loc.tr('income'), style: const TextStyle(fontSize: 10.5)),
                          const SizedBox(width: 8),
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle)),
                          const SizedBox(width: 4),
                          Text(loc.tr('expenses'), style: const TextStyle(fontSize: 10.5)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 185,
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _GroupedBarChartPainter(
                        labels: labels,
                        incomes: incs,
                        expenses: exps,
                        gridColor: gridColor,
                        textColor: muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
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
                const SizedBox(height: 12),
                if (_progressView == 'farm')
                  ...visibleFarms.map((f) {
                    final fid = f['id'];
                    final pCount = _plots
                        .where((p) =>
                            p['farmId'] == fid &&
                            (activeCropPlotIds == null || activeCropPlotIds.contains(p['id'])))
                        .length;
                    final cCount = _cycles
                        .where((c) => c['farmId'] == fid && matchesCropName(c['cropName']))
                        .length;
                    final exp = fExpenses
                        .where((e) => e['farmId'] == fid)
                        .fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
                    final inc = fIncomes
                        .where((i) => i['farmId'] == fid)
                        .fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
                    return _buildProgressRowCard(
                      title: '${f['name']}',
                      meta: '$pCount plots · $cCount cycles',
                      income: inc,
                      expense: exp,
                      loc: loc,
                      onTap: () => setState(() {
                        _farmFilter = '$fid';
                        _progressView = 'plot';
                      }),
                    );
                  })
                else
                  ...visiblePlots.map((p) {
                    final pid = p['id'];
                    final hrs = fActivities
                        .where((a) => a['plotId'] == pid)
                        .fold<double>(0, (s, a) => s + _parseHours(a['duration']));
                    final exp = fExpenses
                        .where((e) => e['plotId'] == pid)
                        .fold<double>(0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
                    final inc = fIncomes
                        .where((i) => i['plotId'] == pid)
                        .fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
                    return _buildProgressRowCard(
                      title: '${p['name']}',
                      meta: '${formatNum1(hrs)} hrs',
                      income: inc,
                      expense: exp,
                      loc: loc,
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 90),
      ],
    );
  }

  Widget _buildProgressRowCard({
    required String title,
    required String meta,
    required double income,
    required double expense,
    required AppLocalizations loc,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final net = income - expense;
    final isProfit = net >= 0;
    final total = (income + expense).clamp(1.0, double.infinity);
    final incRatio = (income / total).clamp(0.0, 1.0);
    final border = isDark ? const Color(0xFF252B37) : const Color(0xFFE9ECF1);
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final ink = isDark ? const Color(0xFFF4F5F7) : const Color(0xFF0D0E12);
    final netColor = isProfit ? const Color(0xFF059669) : const Color(0xFFDC2626);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E2430) : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: netColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${isProfit ? '+' : ''}${formatInr(net)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: netColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 6,
                child: Row(
                  children: [
                    if (income > 0)
                      Expanded(
                        flex: (incRatio * 1000).round().clamp(1, 1000),
                        child: Container(color: const Color(0xFF14B8A6)),
                      ),
                    if (expense > 0)
                      Expanded(
                        flex: ((1 - incRatio) * 1000).round().clamp(1, 1000),
                        child: Container(color: const Color(0xFFF59E0B)),
                      ),
                    if (income == 0 && expense == 0)
                      Expanded(child: Container(color: border)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${loc.tr('income')}: ${formatInr(income)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0D9488),
                  ),
                ),
                Text(
                  '${loc.tr('expenses')}: ${formatInr(expense)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFD97706),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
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

class _GroupedBarChartPainter extends CustomPainter {
  final List<String> labels;
  final List<double> incomes;
  final List<double> expenses;
  final Color gridColor;
  final Color textColor;

  _GroupedBarChartPainter({
    required this.labels,
    required this.incomes,
    required this.expenses,
    required this.gridColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (labels.isEmpty) return;
    const leftPad = 42.0;
    const bottomPad = 28.0;
    const topPad = 10.0;
    final chartW = size.width - leftPad - 8;
    final chartH = size.height - bottomPad - topPad;

    double maxVal = 0;
    for (final v in incomes) {
      if (v > maxVal) maxVal = v;
    }
    for (final v in expenses) {
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) maxVal = 100;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (var i = 0; i <= 4; i++) {
      final y = topPad + (chartH * i / 4);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      final val = maxVal * (1 - i / 4);
      final lbl = val >= 1000 ? '${(val / 1000).toStringAsFixed(0)}k' : val.toStringAsFixed(0);
      final tp = TextPainter(
        text: TextSpan(text: '₹$lbl', style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    final groupW = chartW / labels.length;
    final barW = (groupW * 0.28).clamp(6.0, 20.0);
    const gap = 3.0;
    final incPaint = Paint()..color = const Color(0xFF14B8A6);
    final expPaint = Paint()..color = const Color(0xFFF59E0B);

    for (var i = 0; i < labels.length; i++) {
      final cx = leftPad + groupW * i + groupW / 2;
      final incH = (incomes[i] / maxVal) * chartH;
      final expH = (expenses[i] / maxVal) * chartH;

      if (incH > 0) {
        final r = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW - gap / 2, topPad + chartH - incH, barW, incH),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
        );
        canvas.drawRRect(r, incPaint);
      }
      if (expH > 0) {
        final r = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx + gap / 2, topPad + chartH - expH, barW, expH),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
        );
        canvas.drawRRect(r, expPaint);
      }

      final shortName = labels[i].length > 8 ? '${labels[i].substring(0, 7)}…' : labels[i];
      final tp = TextPainter(
        text: TextSpan(text: shortName, style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((cx - tp.width / 2).clamp(leftPad, size.width - tp.width), size.height - 18));
    }
  }

  @override
  bool shouldRepaint(covariant _GroupedBarChartPainter old) {
    if (old.gridColor != gridColor ||
        old.textColor != textColor ||
        old.labels.length != labels.length ||
        old.incomes.length != incomes.length ||
        old.expenses.length != expenses.length) {
      return true;
    }
    for (var i = 0; i < labels.length; i++) {
      if (old.labels[i] != labels[i]) return true;
    }
    for (var i = 0; i < incomes.length; i++) {
      if (old.incomes[i] != incomes[i]) return true;
    }
    for (var i = 0; i < expenses.length; i++) {
      if (old.expenses[i] != expenses[i]) return true;
    }
    return false;
  }
}
