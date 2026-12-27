import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/circle_add_button.dart';
import '../../farm/state/farm_notifier.dart';
import '../../plot/state/plot_notifier.dart';
import '../../settings/state/autocomplete_settings_provider.dart';

class GlobalCalendarScreen extends ConsumerStatefulWidget {
  const GlobalCalendarScreen({super.key});

  @override
  ConsumerState<GlobalCalendarScreen> createState() =>
      _GlobalCalendarScreenState();
}

class _GlobalCalendarScreenState extends ConsumerState<GlobalCalendarScreen> {
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String _selectedDate = DateTime.now().toIso8601String().substring(0, 10);
  String _farmFilter = 'ALL';
  String _plotFilter = 'ALL';
  String _typeFilter = 'all';
  bool _loading = true;

  List<Map<String, dynamic>> _events = [];
  List<Map<String, String>> _eventCategories = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Color _parseColor(String? hex) {
    final clean = (hex ?? '#6366F1').replaceAll('#', '');
    if (clean.length == 6) {
      return Color(int.tryParse('FF$clean', radix: 16) ?? 0xFF6366F1);
    }
    return const Color(0xFF6366F1);
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final dio = ref.read(dioProvider);
    final farms = ref.read(farmNotifierProvider).farmsList;
    final plots = ref.read(plotNotifierProvider).plotsList;
    final farmMap = {for (final f in farms) f.id: f.name};
    final plotMap = {for (final p in plots) p.id: p};

    try {
      final settingsFuture = ref
          .read(autocompleteSettingsProvider.notifier)
          .load()
          .catchError((_) => <Map<String, dynamic>>[]);

      final customFuture = dio
          .get('/v1/calendar/events')
          .then((r) => r.data is List ? r.data as List : const [])
          .catchError((_) => const []);

      final actFuture = Future.wait(plots.map((p) async {
        try {
          final res = await dio.get('/v1/plots/${p.id}/activities');
          return (plot: p, data: res.data is Map ? res.data as Map : const {});
        } catch (_) {
          return (plot: p, data: const {});
        }
      }));

      final cycFuture = Future.wait(farms.map((f) async {
        try {
          final res = await dio.get('/v1/farms/${f.id}/crop-cycles');
          return res.data is List ? res.data as List : const [];
        } catch (_) {
          return const [];
        }
      }));

      final phase1 = await Future.wait([settingsFuture, customFuture, actFuture, cycFuture]);
      final settings = phase1[0] as List<Map<String, dynamic>>;
      final customList = phase1[1];
      final actResults = phase1[2];
      final cycLists = phase1[3];

      final cats = settings
          .where((i) =>
              i['section'] == 'calendar' && i['fieldKey'] == 'event_category')
          .map((i) {
        final raw = (i['value'] ?? '').toString();
        final idx = raw.lastIndexOf('|');
        return {
          'name': idx > 0 ? raw.substring(0, idx) : raw,
          'color': idx > 0 ? raw.substring(idx + 1) : '#6366F1',
        };
      }).toList();

      final merged = <Map<String, dynamic>>[];
      for (final entry in actResults) {
        final p = entry.plot;
        final data = entry.data;
        final fName = farmMap[p.farmId] ?? '';
        for (final a in (data['irrigation'] ?? [])) {
          final dt = (a['date'] ?? '').toString();
          if (dt.length >= 10) {
            merged.add({
              'date': dt.substring(0, 10),
              'type': 'irrigation',
              'title': '${a['activityType'] ?? a['source'] ?? 'Activity'}',
              'subtitle': '${a['source'] ?? ''} ${a['duration'] ?? ''}'.trim(),
              'farmId': p.farmId,
              'farmName': fName,
              'plotId': p.id,
              'plotName': p.name,
              'color': '#06B6D4',
            });
          }
        }
        for (final e in (data['expenses'] ?? [])) {
          final dt = (e['date'] ?? '').toString();
          if (dt.length >= 10) {
            merged.add({
              'date': dt.substring(0, 10),
              'type': 'expenses',
              'title': '${e['category'] ?? 'Expense'} · ${formatInr(e['amount'] as num?)}',
              'subtitle': (e['notes'] ?? '').toString(),
              'farmId': p.farmId,
              'farmName': fName,
              'plotId': p.id,
              'plotName': p.name,
              'color': '#F59E0B',
            });
          }
        }
        for (final i in (data['incomes'] ?? [])) {
          final dt = (i['date'] ?? '').toString();
          if (dt.length >= 10) {
            merged.add({
              'date': dt.substring(0, 10),
              'type': 'income',
              'title': '${i['source'] ?? 'Income'} · ${formatInr(i['amount'] as num?)}',
              'subtitle': (i['notes'] ?? '').toString(),
              'farmId': p.farmId,
              'farmName': fName,
              'plotId': p.id,
              'plotName': p.name,
              'color': '#14B8A6',
            });
          }
        }
      }

      for (final c in customList) {
        final dt = (c['eventDate'] ?? '').toString();
        final pid = c['plotId']?.toString();
        final fid = c['farmId']?.toString();
        merged.add({
          'id': c['id']?.toString(),
          'date': dt.length >= 10 ? dt.substring(0, 10) : dt,
          'type': 'custom',
          'title': (c['title'] ?? '').toString(),
          'subtitle': (c['notes'] ?? '').toString(),
          'farmId': fid,
          'farmName': fid != null ? farmMap[fid] : null,
          'plotId': pid,
          'plotName': pid != null ? plotMap[pid]?.name : null,
          'category': (c['category'] ?? 'General').toString(),
          'color': (c['color'] ?? '#6366F1').toString(),
        });
      }

      final allCycles = <Map<String, dynamic>>[];
      for (final l in cycLists) {
        for (final c in l) {
          allCycles.add(Map<String, dynamic>.from(c as Map));
        }
      }

      final roundLists = await Future.wait(allCycles.map((c) async {
        try {
          final rRes = await dio.get('/v1/crop-cycles/${c['id']}/rounds');
          return (cycle: c, list: rRes.data is List ? rRes.data as List : const []);
        } catch (_) {
          return (cycle: c, list: const []);
        }
      }));

      for (final entry in roundLists) {
        final c = entry.cycle;
        final pid = c['plotId']?.toString();
        final fid = c['farmId']?.toString();
        for (final r in entry.list) {
          final dt = (r['harvestDate'] ?? '').toString();
          if (dt.length >= 10) {
            merged.add({
              'date': dt.substring(0, 10),
              'type': 'harvest',
              'title': '${c['cropName'] ?? 'Harvest'} · ${r['quantity'] ?? 0} ${r['unit'] ?? ''}'.trim(),
              'subtitle': (r['saleAmount'] ?? 0) > 0 ? formatInr(r['saleAmount'] as num?) : '',
              'farmId': fid,
              'farmName': fid != null ? farmMap[fid] : null,
              'plotId': pid,
              'plotName': pid != null ? plotMap[pid]?.name : null,
              'color': '#10B981',
            });
          }
        }
      }

      if (mounted) {
        setState(() {
          _eventCategories = cats;
          _events = merged;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredEvents {
    final catColorMap = {
      for (final c in _eventCategories)
        if (c['name'] != null && c['color'] != null) c['name']!: c['color']!,
    };
    return _events.where((e) {
      if (_farmFilter != 'ALL' && e['farmId'] != _farmFilter) return false;
      if (_plotFilter != 'ALL' && e['plotId'] != _plotFilter) return false;
      if (_typeFilter != 'all' && e['type'] != _typeFilter) return false;
      return true;
    }).map((e) {
      // Always reflect the latest category color from Settings for custom events.
      final cat = e['category']?.toString();
      if (e['type'] == 'custom' && cat != null && catColorMap.containsKey(cat)) {
        return {...e, 'color': catColorMap[cat]!};
      }
      return e;
    }).toList();
  }

  Future<void> _showEventDialog({Map<String, dynamic>? existing, String? initialDate}) async {
    final loc = AppLocalizations.of(context);
    final farms = ref.read(farmNotifierProvider).farmsList;
    final allPlots = ref.read(plotNotifierProvider).plotsList;

    final titleCtrl = TextEditingController(text: existing?['title']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['subtitle']?.toString() ?? '');
    String date = existing?['date']?.toString() ?? initialDate ?? _selectedDate;
    String category = existing?['category']?.toString() ??
        (_eventCategories.isNotEmpty ? _eventCategories.first['name']! : '');
    if (!_eventCategories.any((c) => c['name'] == category)) {
      category = _eventCategories.isNotEmpty ? _eventCategories.first['name']! : '';
    }
    String color = existing?['color']?.toString() ??
        (_eventCategories.isNotEmpty ? _eventCategories.first['color']! : '#6366F1');
    String farmId = existing?['farmId']?.toString() ?? (_farmFilter != 'ALL' ? _farmFilter : '');
    String plotId = existing?['plotId']?.toString() ?? (_plotFilter != 'ALL' ? _plotFilter : '');
    String? titleError;
    String? categoryError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final plotOpts = farmId.isEmpty
              ? allPlots
              : allPlots.where((p) => p.farmId == farmId).toList();
          return AlertDialog(
            title: Text(existing != null ? loc.tr('cal_edit_event') : loc.tr('cal_add_event_title')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: titleCtrl,
                    onChanged: (_) {
                      if (titleError != null) setDlg(() => titleError = null);
                    },
                    decoration: InputDecoration(
                      labelText: loc.tr('cal_title_req'),
                      hintText: loc.tr('cal_title_hint'),
                      errorText: titleError,
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.tryParse(date) ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDlg(() => date = picked.toIso8601String().substring(0, 10));
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(labelText: loc.tr('i18n_date')),
                      child: Text(date),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _eventCategories.any((c) => c['name'] == category) ? category : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: '${loc.tr('cal_event_category')} *',
                      errorText: categoryError,
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: _parseColor(color),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    items: _eventCategories
                        .map((c) => DropdownMenuItem(
                              value: c['name'],
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: _parseColor(c['color']),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(c['name'] ?? ''),
                                ],
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      final match = _eventCategories.where((c) => c['name'] == v).toList();
                      setDlg(() {
                        category = v;
                        categoryError = null;
                        if (match.isNotEmpty) color = match.first['color']!;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: farmId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: loc.tr('cal_farm_opt')),
                    items: [
                      DropdownMenuItem(value: '', child: Text(loc.tr('cal_all_none'))),
                      ...farms.map((f) => DropdownMenuItem(value: f.id, child: Text(f.name))),
                    ],
                    onChanged: (v) => setDlg(() {
                      farmId = v ?? '';
                      plotId = '';
                    }),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: plotOpts.any((p) => p.id == plotId) ? plotId : '',
                    isExpanded: true,
                    decoration: InputDecoration(labelText: loc.tr('cal_plot_opt')),
                    items: [
                      DropdownMenuItem(value: '', child: Text(loc.tr('cal_all_none'))),
                      ...plotOpts.map((p) => DropdownMenuItem(value: p.id, child: Text(p.name))),
                    ],
                    onChanged: (v) => setDlg(() => plotId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: loc.tr('i18n_notes')),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(loc.tr('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final tErr = titleCtrl.text.trim().isEmpty
                      ? loc.tr('cal_title_err')
                      : null;
                  final cErr = category.trim().isEmpty
                      ? '${loc.tr('cal_event_category')} is required'
                      : null;
                  if (tErr != null || cErr != null) {
                    setDlg(() {
                      titleError = tErr;
                      categoryError = cErr;
                    });
                    return;
                  }
                  Navigator.pop(ctx);
                  final payload = {
                    'farmId': farmId.isEmpty ? null : farmId,
                    'plotId': plotId.isEmpty ? null : plotId,
                    'eventDate': date,
                    'title': titleCtrl.text.trim(),
                    'category': category,
                    'color': color,
                    'notes': notesCtrl.text.trim(),
                  };
                  final dio = ref.read(dioProvider);
                  if (existing?['id'] != null) {
                    await dio.put('/v1/calendar/events/${existing!['id']}', data: payload);
                  } else {
                    await dio.post('/v1/calendar/events', data: payload);
                  }
                  _loadAll();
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
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final farms = ref.watch(farmNotifierProvider).farmsList;
    final allPlots = ref.watch(plotNotifierProvider).plotsList;
    final plotOpts = _farmFilter == 'ALL'
        ? allPlots
        : allPlots.where((p) => p.farmId == _farmFilter).toList();

    final first = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final startOffset = first.weekday % 7;
    final gridStart = first.subtract(Duration(days: startOffset));
    final evs = _filteredEvents;
    final byDate = <String, List<Map<String, dynamic>>>{};
    for (final e in evs) {
      final d = (e['date'] ?? '').toString();
      byDate.putIfAbsent(d, () => []).add(e);
    }
    final selectedEvents = byDate[_selectedDate] ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.tr('calendar')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: CircleAddButton(
                tooltip: loc.tr('cal_add_event'),
                onTap: () => _showEventDialog(initialDate: _selectedDate),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Cascading Farm -> Plot filter row
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _farmFilter,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: loc.tr('cal_farm'), isDense: true),
                        items: [
                          DropdownMenuItem(value: 'ALL', child: Text(loc.tr('cal_all_farms'))),
                          ...farms.map((f) => DropdownMenuItem(value: f.id, child: Text(f.name, overflow: TextOverflow.ellipsis))),
                        ],
                        onChanged: (v) => setState(() {
                          _farmFilter = v ?? 'ALL';
                          _plotFilter = 'ALL';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: plotOpts.any((p) => p.id == _plotFilter) ? _plotFilter : 'ALL',
                        isExpanded: true,
                        decoration: InputDecoration(labelText: loc.tr('cal_plot'), isDense: true),
                        items: [
                          DropdownMenuItem(value: 'ALL', child: Text(loc.tr('cal_all_plots'))),
                          ...plotOpts.map((p) => DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis))),
                        ],
                        onChanged: (v) => setState(() => _plotFilter = v ?? 'ALL'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Type filter chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final chip in [
                        ('all', loc.tr('i18n_all')),
                        ('irrigation', loc.tr('cal_activity')),
                        ('harvest', loc.tr('cal_harvest')),
                        ('expenses', loc.tr('i18n_expenses')),
                        ('income', loc.tr('i18n_income')),
                        ('custom', loc.tr('cal_custom_events')),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            selected: _typeFilter == chip.$1,
                            label: Text(
                              chip.$2,
                              style: TextStyle(
                                fontSize: 11,
                                color: _typeFilter == chip.$1
                                    ? Colors.white
                                    : (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary),
                              ),
                            ),
                            onSelected: (_) => setState(() => _typeFilter = chip.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Month header with Today button
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1);
                      }),
                    ),
                    Expanded(
                      child: Text(
                        '${_months[_focusedMonth.month - 1]} ${_focusedMonth.year}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1);
                      }),
                    ),
                    TextButton(
                      onPressed: () {
                        final now = DateTime.now();
                        setState(() {
                          _focusedMonth = DateTime(now.year, now.month);
                          _selectedDate = now.toIso8601String().substring(0, 10);
                        });
                      },
                      child: Text(loc.tr('i18n_today'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                // Localized weekday header row
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      for (final wk in const ['cal_sun', 'cal_mon', 'cal_tue', 'cal_wed', 'cal_thu', 'cal_fri', 'cal_sat'])
                        Expanded(
                          child: Text(
                            loc.tr(wk),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.grey),
                          ),
                        ),
                    ],
                  ),
                ),
                // Day grid
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 42,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 5,
                    crossAxisSpacing: 5,
                    childAspectRatio: 0.78,
                  ),
                  itemBuilder: (_, idx) {
                    final dt = gridStart.add(Duration(days: idx));
                    final ds = dt.toIso8601String().substring(0, 10);
                    final inMonth = dt.month == _focusedMonth.month;
                    final dayEvs = byDate[ds] ?? const [];
                    final selected = ds == _selectedDate;
                    return InkWell(
                      onTap: () => setState(() => _selectedDate = ds),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: selected
                              ? AppColors.lightPrimary.withValues(alpha: 0.12)
                              : (isDark ? AppColors.darkSurface : AppColors.white),
                          border: Border.all(
                            color: selected
                                ? AppColors.lightPrimary
                                : (isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder),
                          ),
                        ),
                        padding: const EdgeInsets.all(2),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(left: 2),
                                  child: Text(
                                    '${dt.day}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                                      color: inMonth ? null : Colors.grey,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    setState(() => _selectedDate = ds);
                                    _showEventDialog(initialDate: ds);
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: const Icon(Icons.add, size: 14, color: Color(0xFF059669)),
                                ),
                              ],
                            ),
                            if (dayEvs.isNotEmpty)
                              Wrap(
                                spacing: 2,
                                alignment: WrapAlignment.center,
                                children: dayEvs
                                    .take(3)
                                    .map((e) => Container(
                                          width: 5,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: _parseColor(e['color']?.toString()),
                                            shape: BoxShape.circle,
                                          ),
                                        ))
                                    .toList(),
                              )
                            else
                              const SizedBox(height: 5),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${loc.tr('cal_events_on')} $_selectedDate (${selectedEvents.length})',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    TextButton.icon(
                      onPressed: () => _showEventDialog(initialDate: _selectedDate),
                      icon: const Icon(Icons.add, size: 15, color: Color(0xFF059669)),
                      label: Text(
                        loc.tr('cal_add_event_here'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (selectedEvents.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: Text(loc.tr('cal_no_events_date'), style: const TextStyle(fontSize: 12, color: Colors.grey))),
                  )
                else
                  ...selectedEvents.map((e) {
                    final isCustom = e['type'] == 'custom' && e['id'] != null;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () {
                          if (isCustom) {
                            _showEventDialog(existing: e);
                          } else {
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: _parseColor(e['color']?.toString()),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        (e['title'] ?? '').toString(),
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${loc.tr('i18n_date')}: ${e['date'] ?? ''}'),
                                    if (e['farmName'] != null && e['farmName'].toString().isNotEmpty)
                                      Text('${loc.tr('cal_farm')}: ${e['farmName']}'),
                                    if (e['plotName'] != null && e['plotName'].toString().isNotEmpty)
                                      Text('${loc.tr('cal_plot')}: ${e['plotName']}'),
                                    if (e['subtitle'] != null && e['subtitle'].toString().isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(e['subtitle'].toString()),
                                      ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: Text(loc.tr('i18n_close')),
                                  ),
                                ],
                              ),
                            );
                          }
                        },
                        leading: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _parseColor(e['color']?.toString()),
                            shape: BoxShape.circle,
                          ),
                        ),
                        title: Text(
                          (e['title'] ?? '').toString(),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            if (e['farmName'] != null && e['farmName'].toString().isNotEmpty) e['farmName'],
                            if (e['plotName'] != null && e['plotName'].toString().isNotEmpty) e['plotName'],
                            if (e['subtitle'] != null && e['subtitle'].toString().isNotEmpty) e['subtitle'],
                          ].join(' · '),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: isCustom
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    onPressed: () => _showEventDialog(existing: e),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                    onPressed: () async {
                                      await ref.read(dioProvider).delete('/v1/calendar/events/${e['id']}');
                                      _loadAll();
                                    },
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
