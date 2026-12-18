import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/farm_activities.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../document/data/document_model.dart';
import '../../document/presentation/add_document_modal.dart';
import '../../document/state/document_notifier.dart';
import '../data/plot_model.dart';

class PlotDetailSheet extends ConsumerStatefulWidget {
  final PlotModel plot;

  const PlotDetailSheet({super.key, required this.plot});

  static Future<void> show(BuildContext context, PlotModel plot) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: PlotDetailSheet(plot: plot),
      ),
    );
  }

  @override
  ConsumerState<PlotDetailSheet> createState() => _PlotDetailSheetState();
}

class _PlotDetailSheetState extends ConsumerState<PlotDetailSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  List<Map<String, dynamic>> _irrigationLogs = [];
  List<Map<String, dynamic>> _harvestLogs = [];
  List<Map<String, dynamic>> _expenses = [];
  List<Map<String, dynamic>> _incomes = [];
  List<Map<String, dynamic>> _autocompleteSettings = [];
  DateTime _calendarMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _selectedCalendarDate;
  String _calendarFilter = 'all';
  int _irrPage = 1;

  static const Map<String, Color> _defaultCalendarColors = {
    'irrigation': Color(0xFF06B6D4),
    'harvest': Color(0xFF6366F1),
    'expenses': Color(0xFFF59E0B),
    'income': Color(0xFF10B981),
  };

  Map<String, Color> _calendarColors = Map<String, Color>.from(_defaultCalendarColors);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadLocalLogs();
    _loadAutocompleteSettings();
    _loadCalendarColors();
  }

  Future<void> _loadCalendarColors() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('mmann_calendar_colors');
      if (raw != null && mounted) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        setState(() {
          for (final entry in decoded.entries) {
            if (_calendarColors.containsKey(entry.key) && entry.value is int) {
              _calendarColors[entry.key] = Color(entry.value as int);
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _setCalendarColor(String type, Color color) async {
    setState(() => _calendarColors[type] = color);
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = _calendarColors.map((k, v) => MapEntry(k, v.toARGB32()));
      await prefs.setString('mmann_calendar_colors', jsonEncode(map));
    } catch (_) {}
  }

  Future<void> _resetCalendarColors() async {
    setState(() => _calendarColors = Map<String, Color>.from(_defaultCalendarColors));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('mmann_calendar_colors');
    } catch (_) {}
  }

  Future<void> _loadAutocompleteSettings() async {
    try {
      final res = await ref.read(dioProvider).get('/v1/settings/autocomplete');
      if (mounted && res.data is List) {
        setState(() {
          _autocompleteSettings = List<Map<String, dynamic>>.from(res.data);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalLogs() async {
    try {
      final res = await ref
          .read(dioProvider)
          .get('/v1/plots/${widget.plot.id}/activities');
      if (mounted && res.data is Map) {
        final data = Map<String, dynamic>.from(res.data);
        setState(() {
          _irrigationLogs =
              List<Map<String, dynamic>>.from(data['irrigation'] ?? []);
          _harvestLogs =
              List<Map<String, dynamic>>.from(data['harvest'] ?? []);
          _expenses = List<Map<String, dynamic>>.from(data['expenses'] ?? []);
          _incomes = List<Map<String, dynamic>>.from(data['incomes'] ?? []);
        });
      }
    } catch (_) {}
  }

  Future<void> _saveLocalLogs() async {}

  @override
  Widget build(BuildContext context) {

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.plot.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (widget.plot.surveyNumber != null &&
                        widget.plot.surveyNumber!.isNotEmpty)
                      Text(
                        'Survey: ${widget.plot.surveyNumber}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: [
            const Tab(text: 'Summary'),
            Tab(text: 'Activity (${_irrigationLogs.length})'),
            Tab(text: 'Harvest (${_harvestLogs.length})'),
            Tab(text: 'Expenses (${_expenses.length})'),
            Tab(text: 'Income (${_incomes.length})'),
            const Tab(text: 'Calendar'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildSummaryTab(),
              _buildIrrigationTab(),
              _buildHarvestTab(),
              _buildExpensesTab(),
              _buildIncomeTab(),
              _buildCalendarTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryTab() {
    final totalHarvVal = _harvestLogs.fold<double>(
        0, (s, e) => s + ((e['estimatedValue'] as num?)?.toDouble() ?? 0));
    final totalExp = _expenses.fold<double>(
        0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final totalInc = _incomes.fold<double>(
        0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final net = totalInc - totalExp;
    final maxBar = (totalInc > totalExp ? totalInc : totalExp).clamp(1.0, double.infinity);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _kpiTile('Harvest Value', formatInr(totalHarvVal), Colors.indigo),
            _kpiTile('Total Income', formatInr(totalInc), Colors.teal),
            _kpiTile('Total Expenses', formatInr(totalExp), Colors.amber),
            _kpiTile('Net Profit', formatInr(net), net >= 0 ? Colors.green : Colors.red),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Income vs Expenses', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: totalInc / maxBar, color: Colors.teal, minHeight: 10),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: totalExp / maxBar, color: Colors.amber, minHeight: 10),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Builder(builder: (_) {
          final Map<String, double> byTypeHours = {};
          final Map<String, int> byTypeCount = {};
          for (final log in _irrigationLogs) {
            final type = (log['activityType'] ?? 'Watering').toString();
            final raw = (log['duration'] ?? '').toString().toLowerCase();
            final hrMatch = RegExp(r'(\d+(?:\.\d+)?)\s*h').firstMatch(raw);
            final minMatch = RegExp(r'(\d+(?:\.\d+)?)\s*m').firstMatch(raw);
            double hrs = 0;
            if (hrMatch != null || minMatch != null) {
              hrs = (hrMatch != null ? double.tryParse(hrMatch.group(1)!) ?? 0 : 0) +
                  (minMatch != null ? (double.tryParse(minMatch.group(1)!) ?? 0) / 60 : 0);
            } else {
              hrs = double.tryParse(raw) ?? 0;
            }
            byTypeHours[type] = (byTypeHours[type] ?? 0) + hrs;
            byTypeCount[type] = (byTypeCount[type] ?? 0) + 1;
          }
          final totalHrs = byTypeHours.values.fold<double>(0, (s, v) => s + v);
          const palette = [
            Color(0xFF7366FF),
            Color(0xFF51BB25),
            Color(0xFFF8A623),
            Color(0xFFEC4899),
            Color(0xFF0EA5E9),
          ];
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Activity Log by Type', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  if (byTypeHours.isEmpty)
                    const Text('No activities recorded yet.', style: TextStyle(color: Colors.grey))
                  else
                    ...byTypeHours.entries.toList().asMap().entries.map((entry) {
                      final idx = entry.key;
                      final type = entry.value.key;
                      final hrs = entry.value.value;
                      final count = byTypeCount[type] ?? 0;
                      final pct = totalHrs > 0 ? (hrs / totalHrs) : 0.0;
                      final color = palette[idx % palette.length];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(type, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                Text(
                                  '${formatNum1(hrs)} hrs ($count) / ${(pct * 100).round()}%',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(value: pct, color: color, minHeight: 8),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Future<void> _pickCalendarColor(String type, String label) async {
    const palette = [
      Color(0xFF06B6D4),
      Color(0xFF6366F1),
      Color(0xFFF59E0B),
      Color(0xFF10B981),
      Color(0xFFEF4444),
      Color(0xFFEC4899),
      Color(0xFF8B5CF6),
      Color(0xFF3B82F6),
      Color(0xFF14B8A6),
      Color(0xFF84CC16),
      Color(0xFFF97316),
      Color(0xFF64748B),
    ];
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Color for $label'),
        content: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: palette.map((c) {
            final selected = _calendarColors[type]?.toARGB32() == c.toARGB32();
            return InkWell(
              onTap: () {
                _setCalendarColor(type, c);
                Navigator.pop(ctx);
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(color: Colors.black, width: 3)
                      : null,
                ),
                child: selected
                    ? const Icon(Icons.check, color: Colors.white, size: 18)
                    : null,
              ),
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _calendarEvents() {
    final events = <Map<String, dynamic>>[];
    for (final log in _irrigationLogs) {
      final raw = (log['date'] ?? '').toString();
      final date = raw.substring(0, raw.length.clamp(0, 10));
      if (date.isNotEmpty) {
        events.add({
          'date': date,
          'type': 'irrigation',
          'title': '${log['source'] ?? log['activityType'] ?? 'Activity'} · ${log['duration'] ?? ''}',
          'subtitle': (log['notes'] ?? '').toString(),
        });
      }
    }
    for (final r in _harvestLogs) {
      final raw = (r['harvestDate'] ?? r['date'] ?? '').toString();
      final date = raw.substring(0, raw.length.clamp(0, 10));
      if (date.isNotEmpty) {
        events.add({
          'date': date,
          'type': 'harvest',
          'title': '${r['quantity'] ?? ''} ${r['unit'] ?? ''} · ${formatInr(num.tryParse('${r['saleAmount'] ?? r['estimatedValue'] ?? 0}'))}',
          'subtitle': (r['cropName'] ?? '').toString(),
        });
      }
    }
    for (final e in _expenses) {
      final raw = (e['date'] ?? '').toString();
      final date = raw.substring(0, raw.length.clamp(0, 10));
      if (date.isNotEmpty) {
        events.add({
          'date': date,
          'type': 'expenses',
          'title': '${e['category'] ?? 'Expense'} · ${formatInr(num.tryParse('${e['amount'] ?? 0}'))}',
          'subtitle': (e['boughtFrom'] ?? e['notes'] ?? '').toString(),
        });
      }
    }
    for (final inc in _incomes) {
      final raw = (inc['date'] ?? '').toString();
      final date = raw.substring(0, raw.length.clamp(0, 10));
      if (date.isNotEmpty) {
        events.add({
          'date': date,
          'type': 'income',
          'title': formatInr(num.tryParse('${inc['amount'] ?? 0}')),
          'subtitle': (inc['receivedFrom'] ?? inc['source'] ?? '').toString(),
        });
      }
    }
    return events;
  }

  Widget _buildCalendarTab() {
    const legends = [
      {'id': 'irrigation', 'label': 'Activity Log'},
      {'id': 'harvest', 'label': 'Harvest'},
      {'id': 'expenses', 'label': 'Expenses'},
      {'id': 'income', 'label': 'Income'},
    ];
    final hasCustom = _defaultCalendarColors.entries
        .any((e) => _calendarColors[e.key]?.toARGB32() != e.value.toARGB32());
    final allEvents = _calendarEvents()
        .where((e) => _calendarFilter == 'all' || e['type'] == _calendarFilter)
        .toList();

    final firstDay = DateTime(_calendarMonth.year, _calendarMonth.month, 1);
    final startOffset = firstDay.weekday % 7;
    final gridStart = DateTime(_calendarMonth.year, _calendarMonth.month, 1 - startOffset);
    final monthNames = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final monthLabel = '${monthNames[_calendarMonth.month - 1]} ${_calendarMonth.year}';
    final selectedEvents = _selectedCalendarDate == null
        ? <Map<String, dynamic>>[]
        : allEvents.where((e) => e['date'] == _selectedCalendarDate).toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() {
                    _calendarMonth = DateTime(_calendarMonth.year, _calendarMonth.month - 1, 1);
                  }),
                ),
                Text(monthLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() {
                    _calendarMonth = DateTime(_calendarMonth.year, _calendarMonth.month + 1, 1);
                  }),
                ),
              ],
            ),
            TextButton(
              onPressed: () {
                final now = DateTime.now();
                setState(() {
                  _calendarMonth = DateTime(now.year, now.month, 1);
                  _selectedCalendarDate = now.toIso8601String().substring(0, 10);
                });
              },
              child: const Text('Today'),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('All'),
                  selected: _calendarFilter == 'all',
                  onSelected: (_) => setState(() => _calendarFilter = 'all'),
                ),
              ),
              for (final leg in legends)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    avatar: GestureDetector(
                      onTap: () => _pickCalendarColor(leg['id']!, leg['label']!),
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: _calendarColors[leg['id']] ?? Colors.grey,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black26),
                        ),
                      ),
                    ),
                    label: Text(leg['label']!),
                    selected: _calendarFilter == leg['id'],
                    onSelected: (_) => setState(() => _calendarFilter = leg['id']!),
                  ),
                ),
              if (hasCustom)
                TextButton(
                  onPressed: _resetCalendarColors,
                  child: const Text('Reset', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 0.9,
          ),
          itemCount: 42,
          itemBuilder: (_, idx) {
            final d = DateTime(gridStart.year, gridStart.month, gridStart.day + idx);
            final dateStr =
                '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
            final inMonth = d.month == _calendarMonth.month;
            final dayEvents = allEvents.where((e) => e['date'] == dateStr).toList();
            final isSelected = _selectedCalendarDate == dateStr;
            return InkWell(
              onTap: () => setState(() => _selectedCalendarDate = dateStr),
              child: Container(
                margin: const EdgeInsets.all(2),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? Colors.indigo : Colors.grey.withAlpha(45),
                    width: isSelected ? 2 : 1,
                  ),
                  color: inMonth ? null : Colors.grey.withAlpha(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d.day}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: inMonth ? null : Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 2,
                      runSpacing: 2,
                      children: dayEvents.take(4).map((ev) {
                        final c = _calendarColors[ev['type']] ?? Colors.grey;
                        return Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (_selectedCalendarDate != null) ...[
          const SizedBox(height: 12),
          Text('Events on $_selectedCalendarDate', style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          if (selectedEvents.isEmpty)
            const Text('No events recorded on this date.', style: TextStyle(color: Colors.grey))
          else
            ...selectedEvents.map((ev) {
              final c = _calendarColors[ev['type']] ?? Colors.grey;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: c, radius: 7),
                  title: Text(ev['title'] ?? ''),
                  subtitle: (ev['subtitle'] ?? '').toString().isNotEmpty ? Text(ev['subtitle']) : null,
                ),
              );
            }),
        ],
      ],
    );
  }

  Widget _kpiTile(String label, String value, Color color) {
    return Container(
      width: 155,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _buildDocumentsTab(List<FarmDocumentModel> docs) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          onPressed: () => AddDocumentModal.show(context),
          icon: const Icon(Icons.add),
          label: const Text('Add Document'),
        ),
        const SizedBox(height: 12),
        if (docs.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No documents linked to this plot yet.'),
            ),
          )
        else
          ...docs.map(
            (d) => Card(
              child: ListTile(
                title: Text(d.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(d.category),
                trailing: IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => AddDocumentModal.show(context, docToEdit: d),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildIrrigationTab() {
    return _buildGenericLogTab(
      items: _irrigationLogs,
      addLabel: 'Add Irrigation Log',
      emptyText: 'No irrigation logs recorded yet.',
      titleBuilder: (m) => '${m['activityType'] ?? 'Watering'}${((m['source'] ?? '').toString().isNotEmpty) ? ' · ${m['source']}' : ''} · ${m['duration']}',
      subtitleBuilder: (m) => '${m['date']} ${m['notes'] ?? ''}',
      onAddOrEdit: ([existing, idx]) => _showIrrigationDialog(existing, idx),
      onDelete: (idx) {
        setState(() => _irrigationLogs.removeAt(idx));
        _saveLocalLogs();
      },
      currentPage: _irrPage,
      pageSize: 10,
      onPageChanged: (p) => setState(() => _irrPage = p),
    );
  }

  Widget _buildHarvestTab() {
    return _buildGenericLogTab(
      items: _harvestLogs,
      addLabel: 'Add Harvest Log',
      emptyText: 'No harvest logs recorded yet.',
      titleBuilder: (m) => '${m['crop']} · ${m['quantity']} ${m['unit']}',
      subtitleBuilder: (m) {
        final val = (m['estimatedValue'] as num?)?.toDouble() ?? 0;
        final rec = (m['receivedAmount'] as num?)?.toDouble() ?? 0;
        final bal = val - rec;
        final fin = val > 0 ? ' · Value: ${formatInr(val)} · Rec: ${formatInr(rec)} · Bal: ${formatInr(bal)}' : '';
        return '${m['date']}$fin ${m['notes'] ?? ''}';
      },
      onAddOrEdit: ([existing, idx]) => _showHarvestDialog(existing, idx),
      onDelete: (idx) {
        setState(() => _harvestLogs.removeAt(idx));
        _saveLocalLogs();
      },
    );
  }

  Widget _buildExpensesTab() {
    final total = _expenses.fold<double>(
        0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0));
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Plot Expenses',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Text(formatInr(total),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
        Expanded(
          child: _buildGenericLogTab(
            items: _expenses,
            addLabel: 'Add Expense',
            emptyText: 'No expenses recorded yet.',
            titleBuilder: (m) => '${m['category']} · ${formatInr(num.tryParse('${m['amount'] ?? 0}'))}',
            subtitleBuilder: (m) => '${m['date']}${m['boughtFrom'] != null && m['boughtFrom'].toString().isNotEmpty ? ' · ${m['boughtFrom']}' : ''} ${m['notes'] ?? ''}',
            onAddOrEdit: ([existing, idx]) => _showExpenseDialog(existing, idx),
            onDelete: (idx) {
              setState(() => _expenses.removeAt(idx));
              _saveLocalLogs();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGenericLogTab({
    required List<Map<String, dynamic>> items,
    required String addLabel,
    required String emptyText,
    required String Function(Map<String, dynamic>) titleBuilder,
    required String Function(Map<String, dynamic>) subtitleBuilder,
    required void Function([Map<String, dynamic>? existing, int? idx]) onAddOrEdit,
    required void Function(int idx) onDelete,
    int? currentPage,
    int pageSize = 10,
    ValueChanged<int>? onPageChanged,
  }) {
    final usePagination = currentPage != null && onPageChanged != null;
    final totalPages = usePagination
        ? (items.isEmpty ? 1 : (items.length / pageSize).ceil())
        : 1;
    final safePage = usePagination ? currentPage.clamp(1, totalPages) : 1;
    final visibleEntries = usePagination
        ? items
            .asMap()
            .entries
            .skip((safePage - 1) * pageSize)
            .take(pageSize)
        : items.asMap().entries;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          onPressed: () => onAddOrEdit(),
          icon: const Icon(Icons.add),
          label: Text(addLabel),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(emptyText),
            ),
          )
        else ...[
          ...visibleEntries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            return Card(
              child: ListTile(
                title: Text(titleBuilder(item),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(subtitleBuilder(item)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () => onAddOrEdit(item, idx),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          size: 20, color: Colors.redAccent),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Confirm Delete'),
                            content: const Text('Are you sure you want to delete this entry?'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                            ],
                          ),
                        );
                        if (ok == true) onDelete(idx);
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
          if (usePagination && totalPages > 1)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    onPressed: safePage > 1 ? () => onPageChanged(safePage - 1) : null,
                    icon: const Icon(Icons.chevron_left, size: 18),
                    label: const Text('Prev'),
                  ),
                  Text(
                    'Page $safePage / $totalPages (${items.length})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  OutlinedButton.icon(
                    onPressed: safePage < totalPages ? () => onPageChanged(safePage + 1) : null,
                    icon: const Icon(Icons.chevron_right, size: 18),
                    label: const Text('Next'),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _showIrrigationDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final loc = AppLocalizations.of(context);
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date = existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);

    final activityTypes = getActivityTypesList(_autocompleteSettings);
    String selectedActivity = (existing?['activityType'] ?? '').toString();
    if (!activityTypes.contains(selectedActivity)) {
      selectedActivity = activityTypes.contains('Watering')
          ? 'Watering'
          : (activityTypes.isNotEmpty ? activityTypes.first : '');
    }
    String selectedSubOption = (existing?['source'] ?? '').toString();
    final initialSubOpts = getActivitySubOptions(_autocompleteSettings, selectedActivity);
    if (!initialSubOpts.contains(selectedSubOption)) {
      selectedSubOption = '';
    }

    final rawDur = (existing?['duration'] ?? '').toString().toLowerCase();
    final hrMatch = RegExp(r'(\d+(?:\.\d+)?)\s*h').firstMatch(rawDur);
    final minMatch = RegExp(r'(\d+(?:\.\d+)?)\s*m').firstMatch(rawDur);
    int selectedHours = hrMatch != null ? (double.tryParse(hrMatch.group(1)!)?.floor() ?? 0) : 0;
    int selectedMinutes = minMatch != null ? ((double.tryParse(minMatch.group(1)!)?.round() ?? 0) ~/ 5) * 5 : 0;
    if (selectedHours > 12) selectedHours = 12;
    if (selectedMinutes > 55) selectedMinutes = 55;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Activity Log' : 'Edit Activity Log'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: activityTypes.contains(selectedActivity) && selectedActivity.isNotEmpty
                    ? selectedActivity
                    : null,
                decoration: const InputDecoration(labelText: 'Activity Type'),
                items: activityTypes
                    .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                    .toList(),
                onChanged: (v) => setDialogState(() {
                  selectedActivity = v ?? '';
                  selectedSubOption = '';
                }),
              ),
              if (activityTypes.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'No activity types in Settings.',
                      style: TextStyle(fontSize: 11, color: Colors.amber),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Builder(builder: (_) {
                final subOpts = getActivitySubOptions(_autocompleteSettings, selectedActivity);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      value: subOpts.contains(selectedSubOption) && selectedSubOption.isNotEmpty
                          ? selectedSubOption
                          : null,
                      decoration: InputDecoration(
                        labelText: selectedActivity == 'Watering' ? 'Irrigation Source' : 'Option',
                      ),
                      items: subOpts
                          .map((opt) => DropdownMenuItem(value: opt, child: Text(opt)))
                          .toList(),
                      onChanged: (v) => setDialogState(() => selectedSubOption = v ?? ''),
                    ),
                    if (subOpts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'No options in Settings for this activity.',
                          style: TextStyle(fontSize: 11, color: Colors.amber),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: selectedHours,
                      decoration: const InputDecoration(labelText: 'Hours'),
                      items: List.generate(
                        13,
                        (h) => DropdownMenuItem(value: h, child: Text('$h ${loc.tr(h == 1 ? 'hr' : 'hrs')}')),
                      ),
                      onChanged: (v) => setDialogState(() => selectedHours = v ?? 0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: selectedMinutes,
                      decoration: const InputDecoration(labelText: 'Minutes'),
                      items: [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55]
                          .map((m) => DropdownMenuItem(value: m, child: Text('$m ${loc.tr(m == 1 ? 'min' : 'mins')}')))
                          .toList(),
                      onChanged: (v) => setDialogState(() => selectedMinutes = v ?? 0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (selectedActivity.trim().isEmpty) return;
                if (selectedSubOption.trim().isEmpty) return;
                if (selectedHours == 0 && selectedMinutes == 0) return;
                final parts = <String>[];
                if (selectedHours > 0) parts.add('$selectedHours ${selectedHours == 1 ? 'hr' : 'hrs'}');
                if (selectedMinutes > 0) parts.add('$selectedMinutes ${selectedMinutes == 1 ? 'min' : 'mins'}');
                final entry = {
                  'date': date,
                  'activityType': selectedActivity,
                  'source': selectedSubOption.trim(),
                  'duration': parts.join(' '),
                  'notes': notesCtrl.text.trim(),
                };
                setState(() {
                  if (idx != null) {
                    _irrigationLogs[idx] = entry;
                  } else {
                    _irrigationLogs.insert(0, entry);
                  }
                });
                _saveLocalLogs();
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showHarvestDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final cropCtrl = TextEditingController(text: existing?['crop'] ?? '');
    final qtyCtrl = TextEditingController(text: existing?['quantity'] ?? '');
    final unitCtrl = TextEditingController(text: existing?['unit'] ?? 'kg');
    final valCtrl = TextEditingController(text: existing?['estimatedValue']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date = existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Harvest Log' : 'Edit Harvest Log'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: cropCtrl, decoration: const InputDecoration(labelText: 'Crop')),
            TextField(controller: qtyCtrl, decoration: const InputDecoration(labelText: 'Quantity')),
            TextField(controller: unitCtrl, decoration: const InputDecoration(labelText: 'Unit (kg, bags, nuts)')),
            TextField(controller: valCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Value (₹)')),
            TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (cropCtrl.text.trim().isEmpty) return;
              final entry = {
                'date': date,
                'crop': cropCtrl.text.trim(),
                'quantity': qtyCtrl.text.trim(),
                'unit': unitCtrl.text.trim(),
                'estimatedValue': double.tryParse(valCtrl.text.trim()) ?? 0,
                'notes': notesCtrl.text.trim(),
              };
              setState(() {
                if (idx != null) {
                  _harvestLogs[idx] = entry;
                } else {
                  _harvestLogs.insert(0, entry);
                }
              });
              _saveLocalLogs();
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showExpenseDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final activityTypes = getActivityTypesList(_autocompleteSettings);
    String selectedCategory = (existing?['category'] ?? '').toString();
    if (!activityTypes.contains(selectedCategory)) {
      selectedCategory = activityTypes.isNotEmpty ? activityTypes.first : '';
    }
    final amtCtrl = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final boughtCtrl = TextEditingController(text: existing?['boughtFrom'] ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date = existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Expense' : 'Edit Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: activityTypes.contains(selectedCategory) && selectedCategory.isNotEmpty
                    ? selectedCategory
                    : null,
                decoration: const InputDecoration(labelText: 'Category (Activity Type)'),
                items: activityTypes
                    .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                    .toList(),
                onChanged: (v) => setDialogState(() => selectedCategory = v ?? ''),
              ),
              TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
              TextField(controller: boughtCtrl, decoration: const InputDecoration(labelText: 'Bought From (Shop / Vendor)')),
              TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final amt = double.tryParse(amtCtrl.text.trim());
                if (selectedCategory.trim().isEmpty || amt == null) return;
                final entry = {
                  'date': date,
                  'category': selectedCategory.trim(),
                  'amount': amt,
                  'boughtFrom': boughtCtrl.text.trim(),
                  'notes': notesCtrl.text.trim(),
                };
                setState(() {
                  if (idx != null) {
                    _expenses[idx] = entry;
                  } else {
                    _expenses.insert(0, entry);
                  }
                });
                _saveLocalLogs();
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIncomeTab() {
    final total = _incomes.fold<double>(
        0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0));
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Plot Income',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Text(formatInr(total),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
        Expanded(
          child: _buildGenericLogTab(
            items: _incomes,
            addLabel: 'Add Income',
            emptyText: 'No income recorded yet.',
            titleBuilder: (m) => '${m['source']} · ${formatInr(num.tryParse('${m['amount'] ?? 0}'))}',
            subtitleBuilder: (m) => '${m['date']}${m['receivedFrom'] != null && m['receivedFrom'].toString().isNotEmpty ? ' · ${m['receivedFrom']}' : ''} ${m['notes'] ?? ''}',
            onAddOrEdit: ([existing, idx]) => _showIncomeDialog(existing, idx),
            onDelete: (idx) {
              setState(() => _incomes.removeAt(idx));
              _saveLocalLogs();
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showIncomeDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final harvestOptions = _harvestLogs
        .map((h) => '${h['crop']} (${h['quantity']} ${h['unit']} · ${h['date']})')
        .toList();
    final existingSource = existing?['source']?.toString() ?? '';
    String selectedOption = harvestOptions.contains(existingSource)
        ? existingSource
        : (existingSource.isNotEmpty ? '__others__' : (harvestOptions.isNotEmpty ? harvestOptions.first : '__others__'));
    final srcCtrl = TextEditingController(
        text: selectedOption == '__others__' ? existingSource : '');
    final amtCtrl =
        TextEditingController(text: existing?['amount']?.toString() ?? '');
    final receivedCtrl =
        TextEditingController(text: existing?['receivedFrom'] ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date =
        existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Income' : 'Edit Income'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedOption,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Harvested Item / Source'),
                items: [
                  ...harvestOptions.map((o) => DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis))),
                  const DropdownMenuItem(value: '__others__', child: Text('Others')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedOption = v);
                },
              ),
              if (selectedOption == '__others__')
                TextField(
                    controller: srcCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Specify Other Source')),
              TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (₹)')),
              TextField(
                  controller: receivedCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Received From (Buyer / Trader)')),
              TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final resolved = selectedOption == '__others__'
                    ? srcCtrl.text.trim()
                    : selectedOption;
                final amt = double.tryParse(amtCtrl.text.trim());
                if (resolved.isEmpty || amt == null) return;
                final entry = {
                  'date': date,
                  'source': resolved,
                  'amount': amt,
                  'receivedFrom': receivedCtrl.text.trim(),
                  'notes': notesCtrl.text.trim(),
                };
                setState(() {
                  if (idx != null) {
                    _incomes[idx] = entry;
                  } else {
                    _incomes.insert(0, entry);
                  }
                });
                _saveLocalLogs();
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
