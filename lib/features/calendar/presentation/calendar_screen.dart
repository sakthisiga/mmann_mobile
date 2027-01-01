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

  static final RegExp _rruleRe = RegExp(r'\[rrule:([^\]]+)\]', caseSensitive: false);

  static String _stripRrule(String text) => text.replaceAll(_rruleRe, '').trim();

  static Map<String, dynamic>? _parseRrule(String text) {
    final m = _rruleRe.firstMatch(text);
    if (m == null) return null;
    final kv = <String, String>{};
    for (final part in m.group(1)!.split(';')) {
      final idx = part.indexOf('=');
      if (idx > 0) kv[part.substring(0, idx).trim()] = part.substring(idx + 1).trim();
    }
    return kv;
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
          final label = (e['category'] ?? 'Expense').toString();
          final amt = double.tryParse('${e['amount'] ?? 0}') ?? 0;
          if (dt.length >= 10) {
            merged.add({
              'date': dt.substring(0, 10),
              'type': 'expenses',
              'title': '$label · ${formatInr(amt)}',
              'subtitle': (e['notes'] ?? '').toString(),
              'farmId': p.farmId,
              'farmName': fName,
              'plotId': p.id,
              'plotName': p.name,
              'color': '#F59E0B',
              'commonLabel': label,
              'commonAmount': amt,
            });
          }
        }
        for (final i in (data['incomes'] ?? [])) {
          final dt = (i['date'] ?? '').toString();
          final label = (i['source'] ?? 'Income').toString();
          final amt = double.tryParse('${i['amount'] ?? 0}') ?? 0;
          if (dt.length >= 10) {
            merged.add({
              'date': dt.substring(0, 10),
              'type': 'income',
              'title': '$label · ${formatInr(amt)}',
              'subtitle': (i['notes'] ?? '').toString(),
              'farmId': p.farmId,
              'farmName': fName,
              'plotId': p.id,
              'plotName': p.name,
              'color': '#14B8A6',
              'commonLabel': label,
              'commonAmount': amt,
            });
          }
        }
      }

      for (final c in customList) {
        final dt = (c['eventDate'] ?? '').toString();
        final pid = c['plotId']?.toString();
        final fid = c['farmId']?.toString();
        final rawNotes = (c['notes'] ?? '').toString();
        merged.add({
          'id': c['id']?.toString(),
          'date': dt.length >= 10 ? dt.substring(0, 10) : dt,
          'type': 'custom',
          'title': (c['title'] ?? '').toString(),
          'subtitle': _stripRrule(rawNotes),
          'rawNotes': rawNotes,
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

  static final RegExp _commonSplitRe = RegExp(
    r'\[Common split across[^\]]*\]',
    caseSensitive: false,
  );

  List<Map<String, dynamic>> _groupCommonEvents(List<Map<String, dynamic>> events) {
    final loc = AppLocalizations.of(context);
    final out = <Map<String, dynamic>>[];
    final groups = <String, Map<String, dynamic>>{};

    for (final ev in events) {
      final type = ev['type']?.toString();
      final label = ev['commonLabel']?.toString();
      if ((type != 'expenses' && type != 'income') || label == null || label.isEmpty) {
        out.add(ev);
        continue;
      }
      final rawSub = (ev['subtitle'] ?? '').toString();
      final match = _commonSplitRe.firstMatch(rawSub);
      if (match == null) {
        out.add(ev);
        continue;
      }
      final tag = match.group(0)!.trim();
      final userNote = rawSub.replaceAll(_commonSplitRe, '').trim();
      final key = '${ev['date']}|$type|$label|$tag|$userNote';
      final amt = (ev['commonAmount'] as num?)?.toDouble() ?? 0;
      final share = <String, dynamic>{
        'farmName': (ev['farmName'] ?? '').toString(),
        'plotName': (ev['plotName'] ?? '').toString(),
        'amount': amt,
      };
      if (!groups.containsKey(key)) {
        final grouped = <String, dynamic>{
          ...ev,
          'isCommonGroup': true,
          'subtitle': userNote,
          'commonAmount': amt,
          'commonItems': <Map<String, dynamic>>[share],
        };
        groups[key] = grouped;
        out.add(grouped);
      } else {
        final existing = groups[key]!;
        final list = existing['commonItems'] as List<Map<String, dynamic>>;
        list.add(share);
        existing['commonAmount'] = ((existing['commonAmount'] as double) + amt);
      }
    }

    for (final g in groups.values) {
      final list = g['commonItems'] as List<Map<String, dynamic>>;
      final total = (((g['commonAmount'] as double) * 100).round()) / 100.0;
      g['title'] = '${g['commonLabel']} · ${formatInr(total)}';
      if (list.length > 1) {
        g['farmName'] = '${loc.tr('common_finance')} · ${list.length}';
        g['plotName'] = '';
      }
    }
    return out;
  }

  List<Map<String, dynamic>> get _filteredEvents {
    final catColorMap = {
      for (final c in _eventCategories)
        if (c['name'] != null && c['color'] != null) c['name']!: c['color']!,
    };
    final filtered = _events.where((e) {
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
    return _groupCommonEvents(filtered);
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

    final rawExistingNotes = (existing?['rawNotes'] ?? existing?['subtitle'] ?? '').toString();
    final parsedRule = _parseRrule(rawExistingNotes);
    final existingSeriesId = parsedRule?['series']?.toString();

    // Recurrence state (used when creating or editing an event)
    String recurrence = (parsedRule?['freq']?.toString().isNotEmpty ?? false)
        ? parsedRule!['freq'].toString()
        : 'none';
    int repeatInterval = int.tryParse(parsedRule?['interval']?.toString() ?? '1') ?? 1;
    String repeatUnit = (parsedRule?['unit']?.toString().isNotEmpty ?? false)
        ? parsedRule!['unit'].toString()
        : 'weeks';
    final parsedStart = DateTime.tryParse(date) ?? DateTime.now();
    final List<bool> repeatDays = List.generate(7, (i) => i == (parsedStart.weekday % 7));
    final savedDays = (parsedRule?['days']?.toString() ?? '')
        .split(',')
        .map((s) => int.tryParse(s))
        .whereType<int>()
        .where((n) => n >= 0 && n <= 6)
        .toList();
    if (savedDays.isNotEmpty) {
      for (int i = 0; i < 7; i++) {
        repeatDays[i] = savedDays.contains(i);
      }
    }
    String endMode = parsedRule?['endMode'] == 'date' ? 'date' : 'count';
    final intervalCtrl = TextEditingController(text: '$repeatInterval');
    final countCtrl = TextEditingController(
      text: '${(int.tryParse(parsedRule?['count']?.toString() ?? '6') ?? 6).clamp(1, 100)}',
    );
    final defaultEnd = DateTime(parsedStart.year, parsedStart.month + 3, parsedStart.day);
    String endDateStr = (parsedRule?['endDate']?.toString().isNotEmpty ?? false)
        ? parsedRule!['endDate'].toString()
        : '${defaultEnd.year}-${defaultEnd.month.toString().padLeft(2, '0')}-${defaultEnd.day.toString().padLeft(2, '0')}';

    const dayKeys = ['cal_sun', 'cal_mon', 'cal_tue', 'cal_wed', 'cal_thu', 'cal_fri', 'cal_sat'];

    String fmtIso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    String buildRruleTag(String seriesId) {
      final days = <int>[];
      for (int i = 0; i < 7; i++) {
        if (repeatDays[i]) days.add(i);
      }
      final iv = (int.tryParse(intervalCtrl.text.trim()) ?? repeatInterval).clamp(1, 365);
      final cnt = (int.tryParse(countCtrl.text.trim()) ?? 6).clamp(1, 100);
      return '[rrule:freq=$recurrence;interval=$iv;unit=$repeatUnit;days=${days.join(',')};endMode=$endMode;count=$cnt;endDate=$endDateStr;series=$seriesId]';
    }

    List<String> computeDates() {
      if (recurrence == 'none') return [date];
      final start = DateTime.tryParse(date) ?? DateTime.now();
      final sDate = DateTime(start.year, start.month, start.day);
      final parsedCount = int.tryParse(countCtrl.text.trim()) ?? 6;
      final maxCount = endMode == 'count' ? parsedCount.clamp(1, 100) : 100;
      final parsedEnd = DateTime.tryParse(endDateStr);
      final eDate = (endMode == 'date' && parsedEnd != null)
          ? DateTime(parsedEnd.year, parsedEnd.month, parsedEnd.day)
          : DateTime(sDate.year + 5, sDate.month, sDate.day);
      if (eDate.isBefore(sDate)) return [date];
      final interval = (int.tryParse(intervalCtrl.text.trim()) ?? repeatInterval).clamp(1, 365);
      final useWeekdays =
          recurrence == 'weekly' || (recurrence == 'custom' && repeatUnit == 'weeks');

      final out = <String>[];
      if (useWeekdays && repeatDays.any((v) => v)) {
        final stepWeeks = recurrence == 'weekly' ? 1 : interval;
        final startSunday = sDate.subtract(Duration(days: sDate.weekday % 7));
        for (int w = 0; w < 500 && out.length < maxCount; w++) {
          for (int d = 0; d < 7 && out.length < maxCount; d++) {
            if (!repeatDays[d]) continue;
            final cur = startSunday.add(Duration(days: w * stepWeeks * 7 + d));
            if (cur.isBefore(sDate)) continue;
            if (cur.isAfter(eDate)) return out.isNotEmpty ? out : [date];
            out.add(fmtIso(cur));
          }
        }
        return out.isNotEmpty ? out : [date];
      }

      for (int i = 0; i < 500 && out.length < maxCount; i++) {
        DateTime cur;
        if (recurrence == 'daily') {
          cur = DateTime(sDate.year, sDate.month, sDate.day + i);
        } else if (recurrence == 'biweekly') {
          cur = DateTime(sDate.year, sDate.month, sDate.day + i * 14);
        } else if (recurrence == 'monthly') {
          cur = DateTime(sDate.year, sDate.month + i, sDate.day);
        } else if (recurrence == 'quarterly') {
          cur = DateTime(sDate.year, sDate.month + i * 3, sDate.day);
        } else if (recurrence == 'yearly') {
          cur = DateTime(sDate.year + i, sDate.month, sDate.day);
        } else if (repeatUnit == 'days') {
          cur = DateTime(sDate.year, sDate.month, sDate.day + i * interval);
        } else if (repeatUnit == 'weeks') {
          cur = DateTime(sDate.year, sDate.month, sDate.day + i * interval * 7);
        } else if (repeatUnit == 'months') {
          cur = DateTime(sDate.year, sDate.month + i * interval, sDate.day);
        } else {
          cur = DateTime(sDate.year + i * interval, sDate.month, sDate.day);
        }
        if (cur.isAfter(eDate)) break;
        out.add(fmtIso(cur));
      }
      return out.isNotEmpty ? out : [date];
    }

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
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(ctx).dividerColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: recurrence,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: loc.tr('cal_repeat'),
                            isDense: true,
                          ),
                          items: [
                            DropdownMenuItem(value: 'none', child: Text(loc.tr('cal_repeat_none'))),
                            DropdownMenuItem(value: 'daily', child: Text(loc.tr('cal_repeat_daily'))),
                            DropdownMenuItem(value: 'weekly', child: Text(loc.tr('cal_repeat_weekly'))),
                            DropdownMenuItem(value: 'biweekly', child: Text(loc.tr('cal_repeat_biweekly'))),
                            DropdownMenuItem(value: 'monthly', child: Text(loc.tr('cal_repeat_monthly'))),
                            DropdownMenuItem(value: 'quarterly', child: Text(loc.tr('cal_repeat_quarterly'))),
                            DropdownMenuItem(value: 'yearly', child: Text(loc.tr('cal_repeat_yearly'))),
                            DropdownMenuItem(value: 'custom', child: Text(loc.tr('cal_repeat_custom'))),
                          ],
                          onChanged: (v) => setDlg(() => recurrence = v ?? 'none'),
                        ),
                        if (recurrence == 'custom') ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(loc.tr('cal_repeat_every'), style: const TextStyle(fontSize: 12)),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 58,
                                child: TextField(
                                  controller: intervalCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(isDense: true),
                                  onChanged: (v) => setDlg(() {
                                    repeatInterval = (int.tryParse(v) ?? 1).clamp(1, 365);
                                  }),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: repeatUnit,
                                  isExpanded: true,
                                  decoration: const InputDecoration(isDense: true),
                                  items: [
                                    DropdownMenuItem(value: 'days', child: Text(loc.tr('cal_unit_days'))),
                                    DropdownMenuItem(value: 'weeks', child: Text(loc.tr('cal_unit_weeks'))),
                                    DropdownMenuItem(value: 'months', child: Text(loc.tr('cal_unit_months'))),
                                    DropdownMenuItem(value: 'years', child: Text(loc.tr('cal_unit_years'))),
                                  ],
                                  onChanged: (v) => setDlg(() => repeatUnit = v ?? 'weeks'),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (recurrence == 'weekly' ||
                            (recurrence == 'custom' && repeatUnit == 'weeks')) ...[
                          const SizedBox(height: 8),
                          Text(
                            loc.tr('cal_repeat_on_days'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: List.generate(7, (i) {
                              final selected = repeatDays[i];
                              return FilterChip(
                                selected: selected,
                                label: Text(loc.tr(dayKeys[i]), style: const TextStyle(fontSize: 11)),
                                visualDensity: VisualDensity.compact,
                                onSelected: (val) => setDlg(() {
                                  if (!val && repeatDays.where((x) => x).length <= 1) return;
                                  repeatDays[i] = val;
                                }),
                              );
                            }),
                          ),
                        ],
                        if (recurrence != 'none') ...[
                          const SizedBox(height: 8),
                          Text(
                            loc.tr('cal_ends'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                          Row(
                            children: [
                              Radio<String>(
                                value: 'count',
                                groupValue: endMode,
                                visualDensity: VisualDensity.compact,
                                onChanged: (v) => setDlg(() => endMode = v ?? 'count'),
                              ),
                              Text(loc.tr('cal_ends_after'), style: const TextStyle(fontSize: 12)),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 54,
                                child: TextField(
                                  controller: countCtrl,
                                  enabled: endMode == 'count',
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(isDense: true),
                                  onChanged: (_) => setDlg(() {}),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(loc.tr('cal_occurrences'), style: const TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Radio<String>(
                                value: 'date',
                                groupValue: endMode,
                                visualDensity: VisualDensity.compact,
                                onChanged: (v) => setDlg(() => endMode = v ?? 'date'),
                              ),
                              Text(loc.tr('cal_ends_on_date'), style: const TextStyle(fontSize: 12)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: InkWell(
                                  onTap: endMode != 'date'
                                      ? null
                                      : () async {
                                          final picked = await showDatePicker(
                                            context: ctx,
                                            initialDate: DateTime.tryParse(endDateStr) ?? defaultEnd,
                                            firstDate: DateTime.tryParse(date) ?? DateTime(2020),
                                            lastDate: DateTime(2035),
                                          );
                                          if (picked != null) {
                                            setDlg(() => endDateStr = fmtIso(picked));
                                          }
                                        },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: Theme.of(ctx).dividerColor.withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Text(
                                      endDateStr,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: endMode == 'date' ? null : Colors.grey,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Builder(builder: (_) {
                            final preview = computeDates();
                            return Text(
                              '${preview.length} ${loc.tr('cal_occurrences')} · ${preview.first} → ${preview.last}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF4F46E5),
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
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
                  final cleanNote = _stripRrule(notesCtrl.text);
                  final isRecurring = recurrence != 'none';
                  final seriesId = isRecurring
                      ? (existingSeriesId ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36))
                      : null;
                  final notesWithRule = isRecurring && seriesId != null
                      ? (cleanNote.isNotEmpty
                          ? '$cleanNote ${buildRruleTag(seriesId)}'
                          : buildRruleTag(seriesId))
                      : cleanNote;
                  final payload = {
                    'farmId': farmId.isEmpty ? null : farmId,
                    'plotId': plotId.isEmpty ? null : plotId,
                    'eventDate': date,
                    'title': titleCtrl.text.trim(),
                    'category': category,
                    'color': color,
                    'notes': notesWithRule,
                  };
                  final dio = ref.read(dioProvider);
                  final dates = computeDates();
                  if (existing?['id'] != null) {
                    final currentId = existing!['id'].toString();
                    final futures = <Future<dynamic>>[];
                    if (existingSeriesId != null && existingSeriesId.isNotEmpty) {
                      for (final ev in _events) {
                        if (ev['type'] == 'custom' &&
                            ev['id'] != null &&
                            ev['id'].toString() != currentId &&
                            (ev['rawNotes'] ?? '').toString().contains('series=$existingSeriesId')) {
                          futures.add(dio
                              .delete('/v1/calendar/events/${ev['id']}')
                              .then<void>((_) {}, onError: (_) {}));
                        }
                      }
                    }
                    futures.add(
                      dio.put(
                        '/v1/calendar/events/$currentId',
                        data: {...payload, 'eventDate': isRecurring ? dates.first : date},
                      ),
                    );
                    if (isRecurring) {
                      for (final dt in dates.skip(1)) {
                        futures.add(dio.post('/v1/calendar/events', data: {...payload, 'eventDate': dt}));
                      }
                    }
                    await Future.wait(futures);
                  } else {
                    await Future.wait(
                      dates.map(
                        (dt) => dio.post('/v1/calendar/events', data: {...payload, 'eventDate': dt}),
                      ),
                    );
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
                                    if (e['commonItems'] is List && (e['commonItems'] as List).length > 1) ...[
                                      const Divider(height: 18),
                                      Text(
                                        '${loc.tr('common_finance')} (${(e['commonItems'] as List).length})',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 6),
                                      ...(e['commonItems'] as List).map((raw) {
                                        final it = raw as Map<String, dynamic>;
                                        final f = (it['farmName'] ?? '').toString();
                                        final p = (it['plotName'] ?? '').toString();
                                        final label = [f, if (p.isNotEmpty) p].join(' · ');
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  label,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 12),
                                                ),
                                              ),
                                              Text(
                                                formatInr(it['amount'] as num?),
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ],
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
