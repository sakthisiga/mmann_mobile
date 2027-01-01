import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/farm_activities.dart';
import '../../../core/network/dio_client.dart';
import '../../settings/state/autocomplete_settings_provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../document/data/document_model.dart';
import '../../document/presentation/add_document_modal.dart';
import '../../document/presentation/receipt_preview_dialog.dart';
import '../../document/state/document_notifier.dart';
import 'crop_cycles_screen.dart';
import 'plot_summary_charts.dart';
import '../data/plot_model.dart';

class PlotDetailSheet extends ConsumerStatefulWidget {
  final PlotModel plot;
  final int initialTabIndex;

  const PlotDetailSheet({
    super.key,
    required this.plot,
    this.initialTabIndex = 0,
  });

  static Future<void> show(
    BuildContext context,
    PlotModel plot, {
    int initialTabIndex = 0,
  }) {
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
        child: PlotDetailSheet(plot: plot, initialTabIndex: initialTabIndex),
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
  List<Map<String, dynamic>> _cropCycles = [];
  List<Map<String, dynamic>> _farmLinks = [];
  DateTime _calendarMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _selectedCalendarDate;
  String _calendarFilter = 'all';
  int _activityVisible = 20;
  int _expenseVisible = 20;
  int _incomeVisible = 20;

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
    _tabController = TabController(
      length: 6,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 5),
    );
    _loadLocalLogs();
    _loadAutocompleteSettings();
    _loadCalendarColors();
    _loadCropCycles();
    _loadFarmLinks();
  }

  Future<void> _loadCropCycles() async {
    final farmId = widget.plot.farmId;
    if (farmId.isEmpty) return;
    try {
      final res = await ref.read(dioProvider).get('/v1/farms/$farmId/crop-cycles');
      if (mounted && res.data is List) {
        setState(() {
          _cropCycles = (res.data as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .where((c) => c['plotId']?.toString() == widget.plot.id)
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadFarmLinks() async {
    final farmId = widget.plot.farmId;
    if (farmId.isEmpty) return;
    try {
      final res = await ref.read(dioProvider).get('/v1/farms/$farmId/links');
      if (mounted && res.data is List) {
        setState(() {
          _farmLinks = (res.data as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      }
    } catch (_) {}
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
      final items = await ref.read(autocompleteSettingsProvider.notifier).load();
      if (mounted) {
        setState(() {
          _autocompleteSettings = items;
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

  bool _isSavingLog = false;
  String? _lastSavedLogId;

  Future<bool> _persistLog(
    String kind,
    Map<String, dynamic> entry, {
    String? existingId,
  }) async {
    if (_isSavingLog) return false;
    _isSavingLog = true;
    _lastSavedLogId = null;
    try {
      final dio = ref.read(dioProvider);
      final plotId = widget.plot.id;
      if (existingId != null && existingId.isNotEmpty) {
        await dio.put('/v1/plots/$plotId/$kind/$existingId', data: entry);
        _lastSavedLogId = existingId;
      } else {
        final res = await dio.post('/v1/plots/$plotId/$kind', data: entry);
        if (res.data is Map && res.data['id'] != null) {
          _lastSavedLogId = res.data['id'].toString();
        }
      }
      await _loadLocalLogs();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save: $e')),
        );
      }
      return false;
    } finally {
      _isSavingLog = false;
    }
  }

  Future<void> _deleteLog(String kind, Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    if (id.isEmpty) return;
    try {
      await ref.read(dioProvider).delete('/v1/plots/${widget.plot.id}/$kind/$id');
      await _loadLocalLogs();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(documentNotifierProvider);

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
                        fontWeight: FontWeight.w700,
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
            Tab(text: 'Crop Cycles (${_cropCycles.length})'),
            Tab(text: 'Activity Log (${_irrigationLogs.length})'),
            Tab(text: 'Expenses (${_expenses.length})'),
            Tab(text: 'Income (${_incomes.length})'),
            Tab(text: 'Links (${_farmLinks.length})'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildSummaryTab(),
              _buildCropCyclesTab(),
              _buildIrrigationTab(),
              _buildExpensesTab(),
              _buildIncomeTab(),
              _buildLinksTab(),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openRoundDetailForIncome(String source) async {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    Map<String, dynamic>? matchedRound;
    String matchedLabel = '';
    String matchedCrop = '';

    for (final c in _cropCycles) {
      final cid = (c['id'] ?? '').toString();
      if (cid.isEmpty) continue;
      final cropName = (c['cropName'] ?? 'Crop').toString();
      try {
        final rRes = await ref.read(dioProvider).get('/v1/crop-cycles/$cid/rounds');
        if (rRes.data is List) {
          for (final raw in rRes.data) {
            final r = Map<String, dynamic>.from(raw as Map);
            final rNo = r['roundNo'] ?? 1;
            final hDate = (r['harvestDate'] ?? '').toString();
            String rLabel = 'Batch #$rNo';
            if (hDate.length >= 10) {
              final dt = DateTime.tryParse(hDate.substring(0, 10));
              if (dt != null) rLabel = '${months[dt.month - 1]}-${dt.year} #$rNo';
            }
            final token = '$cropName — $rLabel';
            if (source.contains(token) || source.contains(rLabel)) {
              matchedRound = r;
              matchedLabel = rLabel;
              matchedCrop = cropName;
              break;
            }
          }
        }
      } catch (_) {}
      if (matchedRound != null) break;
    }

    if (!mounted) return;
    if (matchedRound == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Harvest round details not found.')),
      );
      return;
    }

    final qty = double.tryParse('${matchedRound['quantity'] ?? 0}') ?? 0;
    final unit = (matchedRound['unit'] ?? '').toString();
    final saleAmt = double.tryParse('${matchedRound['saleAmount'] ?? 0}') ?? 0;
    final rate = qty > 0 && saleAmt > 0 ? saleAmt / qty : 0.0;
    final hDate = (matchedRound['harvestDate'] ?? '').toString();
    final sDate = (matchedRound['saleDate'] ?? '').toString();
    final notes = (matchedRound['notes'] ?? '').toString().trim();
    final token = '$matchedCrop — $matchedLabel';
    final payments = _incomes.where((i) {
      final s = (i['source'] ?? '').toString();
      return s.contains(token) || s.contains(matchedLabel);
    }).toList();
    final received = payments.fold<double>(0, (s, p) => s + ((p['amount'] as num?)?.toDouble() ?? 0));
    final balance = (saleAmt - received) > 0 ? (saleAmt - received) : 0.0;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '$matchedCrop — $matchedLabel',
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Harvest Date: $hDate', style: const TextStyle(fontSize: 12.5)),
              if (sDate.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Sale Date: $sDate', style: const TextStyle(fontSize: 12.5)),
              ],
              const SizedBox(height: 4),
              Text(
                'Quantity: ${formatNum1(qty)} $unit${rate > 0 ? ' (@ ₹${formatNum1(rate)}/$unit)' : ''}',
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 6),
              Text('Sale Value: ${formatInr(saleAmt)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              Text('Received: ${formatInr(received)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0D9488))),
              Text(
                balance <= 0.01 ? 'Status: Paid' : 'Balance: ${formatInr(balance)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: balance <= 0.01 ? const Color(0xFF059669) : const Color(0xFFD97706),
                ),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Notes: $notes', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
              if (payments.isNotEmpty) ...[
                const Divider(height: 18),
                Text(
                  'Payments (${payments.length})',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                ...payments.map((p) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${p['date'] ?? ''}${(p['receivedFrom'] ?? '').toString().isNotEmpty ? ' · ${p['receivedFrom']}' : ''}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          Text(
                            formatInr(num.tryParse('${p['amount'] ?? 0}')),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    )),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('i18n_close'))),
        ],
      ),
    );
  }

  Widget _buildSummaryTab() {
    return PlotSummaryCharts(
      harvestLogs: _harvestLogs,
      expenses: _expenses,
      incomes: _incomes,
      activities: _irrigationLogs,
      cropCycles: _cropCycles,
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
                  label: Text(
                    'All',
                    style: TextStyle(
                      color: _calendarFilter == 'all'
                          ? Colors.white
                          : (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFFF4F5F7)
                              : const Color(0xFF0D0E12)),
                      fontWeight: _calendarFilter == 'all'
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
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
                    label: Text(
                      leg['label']!,
                      style: TextStyle(
                        color: _calendarFilter == leg['id']
                            ? Colors.white
                            : (Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFF4F5F7)
                                : const Color(0xFF0D0E12)),
                        fontWeight: _calendarFilter == leg['id']
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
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
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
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

  Widget _buildCropCyclesTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary =
        isDark ? const Color(0xFF4F6BFF) : const Color(0xFF1423C8);
    final ink = isDark ? const Color(0xFFF4F5F7) : const Color(0xFF0D0E12);
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CropCyclesScreen()),
            );
            _loadCropCycles();
          },
          icon: const Icon(Icons.spa_rounded, size: 18),
          label: const Text('Manage Crop Cycles & Rounds'),
        ),
        const SizedBox(height: 12),
        if (_cropCycles.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No crop cycles recorded for this plot yet.'),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 126,
            ),
            itemCount: _cropCycles.length,
            itemBuilder: (ctx, i) {
              final c = _cropCycles[i];
              final isPerennial = c['cropType'] == 'plantation_perennial';
              final cropName = (c['cropName'] ?? 'Crop').toString();
              final variety = (c['variety'] ?? '').toString().trim();
              final standing = c['standingTrees'] ?? 0;
              final bearing = c['bearingTrees'] ?? 0;
              final seasonTag = (c['seasonTag'] ?? '').toString().trim();

              return InkWell(
                onTap: () async {
                  await CropCyclesScreen.showRoundsSheetFor(
                    context,
                    ref,
                    c,
                  );
                  _loadCropCycles();
                },
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF161A22) : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF252B37)
                          : const Color(0xFFE9ECF1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.3,
                                  fontWeight: FontWeight.w600,
                                ),
                                children: [
                                  TextSpan(
                                    text: '$cropName ',
                                    style: TextStyle(color: ink),
                                  ),
                                  TextSpan(
                                    text: isPerennial
                                        ? 'has $bearing bearing trees.'
                                        : (seasonTag.isNotEmpty
                                            ? '$seasonTag season.'
                                            : 'is active.'),
                                    style: TextStyle(color: primary),
                                  ),
                                ],
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          InkWell(
                            onTap: () async {
                              final farmId = widget.plot.farmId;
                              final id = c['id'].toString();
                              await ref
                                  .read(dioProvider)
                                  .delete('/v1/farms/$farmId/crop-cycles/$id');
                              _loadCropCycles();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (variety.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          variety,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        isPerennial ? 'Perennial · Trees' : 'Seasonal Cycle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            isPerennial ? '$standing' : 'Active',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: ink,
                            ),
                          ),
                          Text(
                            'Rounds ›',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildLinksTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          onPressed: _showAddLinkDialog,
          icon: const Icon(Icons.add_link_rounded, size: 18),
          label: const Text('Add Link'),
        ),
        const SizedBox(height: 12),
        if (_farmLinks.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No links saved yet.'),
            ),
          )
        else
          ..._farmLinks.map((lnk) {
            final title = (lnk['title'] ?? 'Link').toString();
            final url = (lnk['url'] ?? '').toString();
            final id = (lnk['id'] ?? '').toString();
            return Card(
              child: ListTile(
                leading: const Icon(Icons.link_rounded),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                  onPressed: () async {
                    try {
                      await ref.read(dioProvider).delete('/v1/farms/${widget.plot.farmId}/links/$id');
                      _loadFarmLinks();
                    } catch (_) {}
                  },
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _showAddLinkDialog() async {
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    String? inlineError;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Link'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  onChanged: (_) {
                    if (inlineError != null) setDialogState(() => inlineError = null);
                  },
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  keyboardType: TextInputType.url,
                  onChanged: (_) {
                    if (inlineError != null) setDialogState(() => inlineError = null);
                  },
                  decoration: const InputDecoration(labelText: 'URL (https://...)'),
                ),
                if (inlineError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    inlineError!,
                    style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626), fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final url = urlCtrl.text.trim();
                final errors = <String>[];
                if (title.isEmpty) errors.add('Title is required.');
                if (url.isEmpty) errors.add('URL is required.');
                if (errors.isNotEmpty) {
                  setDialogState(() => inlineError = errors.join('\n'));
                  return;
                }
                try {
                  await ref.read(dioProvider).post(
                    '/v1/farms/${widget.plot.farmId}/links',
                    data: {'title': title, 'url': url},
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadFarmLinks();
                } catch (_) {}
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    urlCtrl.dispose();
  }

  Widget _buildIrrigationTab() {
    return _buildGenericLogTab(
      items: _irrigationLogs,
      addLabel: 'Add Activity Log',
      emptyText: 'No irrigation logs recorded yet.',
      titleBuilder: (m) => '${m['activityType'] ?? 'Watering'}${((m['source'] ?? '').toString().isNotEmpty) ? ' · ${m['source']}' : ''} · ${m['duration']}',
      subtitleBuilder: (m) => '${m['date']} ${m['notes'] ?? ''}',
      onAddOrEdit: ([existing, idx]) => _showIrrigationDialog(existing, idx),
      onDelete: (idx) => _deleteLog('irrigation', _irrigationLogs[idx]),
      visibleCount: _activityVisible,
      onLoadMore: () => setState(() => _activityVisible += 20),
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
                      fontSize: 14, fontWeight: FontWeight.w700)),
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
            onDelete: (idx) => _deleteLog('expenses', _expenses[idx]),
            visibleCount: _expenseVisible,
            onLoadMore: () => setState(() => _expenseVisible += 20),
            extraActionBuilder: (item) {
              final rec = _findReceiptFor('expense', item);
              if (rec == null) return null;
              return IconButton(
                tooltip: 'View Receipt',
                icon: const Icon(
                  Icons.receipt_long_outlined,
                  size: 19,
                  color: Color(0xFF0F766E),
                ),
                onPressed: () => showReceiptPreviewDialog(context, rec),
              );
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
    int visibleCount = 20,
    VoidCallback? onLoadMore,
    Widget? Function(Map<String, dynamic> item)? extraActionBuilder,
  }) {
    final hasMore = items.length > visibleCount;
    final visibleEntries = items.asMap().entries.take(visibleCount);

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (hasMore &&
            onLoadMore != null &&
            n.metrics.pixels >= n.metrics.maxScrollExtent - 100) {
          onLoadMore();
        }
        return false;
      },
      child: ListView(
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
                  title: Text(
                    titleBuilder(item),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    subtitleBuilder(item),
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (extraActionBuilder != null)
                        if (extraActionBuilder(item) != null)
                          extraActionBuilder(item)!,
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        onPressed: () => onAddOrEdit(item, idx),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            size: 19, color: Colors.redAccent),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Confirm Delete'),
                              content: const Text('Are you sure you want to delete this entry?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
                                ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppLocalizations.of(ctx).tr('i18n_delete'))),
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
            if (hasMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildDateField(
    BuildContext ctx,
    String label,
    String value,
    ValueChanged<String> onPicked,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final picked = await showDatePicker(
          context: ctx,
          initialDate: DateTime.tryParse(value) ?? DateTime.now(),
          firstDate: DateTime(1990),
          lastDate: DateTime(2100),
        );
        if (picked != null) {
          onPicked(picked.toIso8601String().substring(0, 10));
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(
          value,
          style: Theme.of(ctx).textTheme.bodyLarge,
        ),
      ),
    );
  }

  Future<void> _showIrrigationDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final loc = AppLocalizations.of(context);
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    String date = (existing?['date'] ?? DateTime.now().toIso8601String()).toString().substring(0, 10);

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
    String? inlineError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Activity Log' : 'Edit Activity Log'),
          content: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDateField(
                ctx,
                'Date',
                date,
                (v) => setDialogState(() => date = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: activityTypes.contains(selectedActivity) && selectedActivity.isNotEmpty
                    ? selectedActivity
                    : null,
                isExpanded: true,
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
              const SizedBox(height: 12),
              Builder(builder: (_) {
                final subOpts = getActivitySubOptions(_autocompleteSettings, selectedActivity);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: subOpts.contains(selectedSubOption) && selectedSubOption.isNotEmpty
                          ? selectedSubOption
                          : null,
                      isExpanded: true,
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
                      initialValue: selectedHours,
                      isExpanded: true,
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
                      initialValue: selectedMinutes,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Minutes'),
                      items: [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55]
                          .map((m) => DropdownMenuItem(value: m, child: Text('$m ${loc.tr(m == 1 ? 'min' : 'mins')}')))
                          .toList(),
                      onChanged: (v) => setDialogState(() => selectedMinutes = v ?? 0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
              if (inlineError != null) ...[
                const SizedBox(height: 8),
                Text(
                  inlineError!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626), fontWeight: FontWeight.w500),
                ),
              ],
            ],
          ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final errors = <String>[];
                if (selectedActivity.trim().isEmpty) {
                  errors.add('Please select an activity type.');
                }
                if (selectedSubOption.trim().isEmpty) {
                  errors.add('Please select an option for this activity.');
                }
                if (selectedHours == 0 && selectedMinutes == 0) {
                  errors.add('Duration must be greater than 0.');
                }
                if (errors.isNotEmpty) {
                  setDialogState(() => inlineError = errors.join('\n'));
                  return;
                }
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
                final ok = await _persistLog(
                  'irrigation',
                  entry,
                  existingId: existing?['id']?.toString(),
                );
                if (ok && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _settingsOptions(String section, String fieldKey) {
    return _autocompleteSettings
        .where((i) => i['section'] == section && i['fieldKey'] == fieldKey)
        .map((i) => (i['value'] ?? '').toString().trim())
        .where((v) => v.isNotEmpty)
        .toList();
  }

  Future<void> _showHarvestDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final cropOpts = _settingsOptions('harvest', 'crop');
    final unitOpts = _settingsOptions('harvest', 'unit');
    String selectedCrop = (existing?['crop'] ?? '').toString().trim();
    if (selectedCrop.isNotEmpty && !cropOpts.contains(selectedCrop)) {
      cropOpts.insert(0, selectedCrop);
    } else if (selectedCrop.isEmpty && cropOpts.isNotEmpty) {
      selectedCrop = cropOpts.first;
    }
    String selectedUnit = (existing?['unit'] ?? '').toString().trim();
    if (selectedUnit.isNotEmpty && !unitOpts.contains(selectedUnit)) {
      unitOpts.insert(0, selectedUnit);
    } else if (selectedUnit.isEmpty) {
      selectedUnit = unitOpts.isNotEmpty ? unitOpts.first : 'kg';
      if (!unitOpts.contains(selectedUnit)) unitOpts.insert(0, selectedUnit);
    }
    final cropCtrl = TextEditingController(text: selectedCrop);
    final qtyCtrl = TextEditingController(text: existing?['quantity']?.toString() ?? '');
    final unitCtrl = TextEditingController(text: selectedUnit);
    final valCtrl = TextEditingController(text: existing?['estimatedValue']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date = existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);
    String? inlineError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Harvest Log' : 'Edit Harvest Log'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cropOpts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: cropOpts.contains(selectedCrop) ? selectedCrop : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Crop'),
                    items: cropOpts
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setDialogState(() {
                      selectedCrop = v ?? '';
                      cropCtrl.text = selectedCrop;
                    }),
                  )
                else
                  TextField(controller: cropCtrl, decoration: const InputDecoration(labelText: 'Crop')),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Quantity'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: unitOpts.contains(selectedUnit) ? selectedUnit : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: unitOpts
                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: (v) => setDialogState(() {
                    selectedUnit = v ?? '';
                    unitCtrl.text = selectedUnit;
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: valCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Value (₹)'),
                ),
                const SizedBox(height: 12),
                TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
                if (inlineError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    inlineError!,
                    style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626), fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final cropVal = cropOpts.isNotEmpty ? selectedCrop.trim() : cropCtrl.text.trim();
                final errors = <String>[];
                if (cropVal.isEmpty) errors.add('Crop is required.');
                final qty = double.tryParse(qtyCtrl.text.trim());
                if (qtyCtrl.text.trim().isNotEmpty && (qty == null || qty <= 0)) {
                  errors.add('Quantity must be a positive number.');
                }
                final val = double.tryParse(valCtrl.text.trim());
                if (valCtrl.text.trim().isNotEmpty && (val == null || val < 0)) {
                  errors.add('Value must be a valid non-negative amount.');
                }
                if (errors.isNotEmpty) {
                  setDialogState(() => inlineError = errors.join('\n'));
                  return;
                }
                final entry = {
                  'date': date,
                  'crop': cropVal,
                  'quantity': qtyCtrl.text.trim(),
                  'unit': selectedUnit.trim(),
                  'estimatedValue': double.tryParse(valCtrl.text.trim()) ?? 0,
                  'notes': notesCtrl.text.trim(),
                };
                final ok = await _persistLog(
                  'harvest',
                  entry,
                  existingId: existing?['id']?.toString(),
                );
                if (ok && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _pickReceiptFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final f = result.files.first;
    final bytes = f.bytes;
    if (bytes == null) return null;
    if (bytes.length > 600 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Receipt file must be under 600 KB.')),
        );
      }
      return null;
    }
    final ext = (f.extension ?? '').toLowerCase();
    final mime = ext == 'pdf'
        ? 'application/pdf'
        : (ext == 'jpg' || ext == 'jpeg')
            ? 'image/jpeg'
            : ext == 'webp'
                ? 'image/webp'
                : 'image/png';
    return {
      'fileName': f.name,
      'mimeType': mime,
      'fileSizeBytes': bytes.length,
      'fileDataUrl': 'data:$mime;base64,${base64Encode(bytes)}',
    };
  }

  FarmDocumentModel? _findReceiptFor(String kind, Map<String, dynamic> item) {
    final docs = ref.read(documentNotifierProvider).documentsList;
    if (docs.isEmpty) return null;
    final id = (item['id'] ?? '').toString();
    final cat = kind == 'income' ? 'Income Receipts' : 'Payment Receipts';
    if (id.isNotEmpty) {
      final tag = '[ref:$kind:$id]';
      for (final d in docs) {
        if ((d.notes ?? '').contains(tag)) return d;
      }
    }
    final date = (item['date'] ?? '').toString();
    final rawDate = date.length >= 10 ? date.substring(0, 10) : date;
    final amt = num.tryParse('${item['amount'] ?? ''}');
    final amtStr = amt != null
        ? '₹${amt % 1 == 0 ? amt.toInt() : amt}'
        : '';
    for (final d in docs) {
      if (d.category != cat) continue;
      if (d.plotId != null && d.plotId!.isNotEmpty && d.plotId != widget.plot.id) {
        continue;
      }
      final issue = (d.issueDate ?? '').length >= 10
          ? d.issueDate!.substring(0, 10)
          : (d.issueDate ?? '');
      if (rawDate.isNotEmpty && issue == rawDate && amtStr.isNotEmpty && d.title.contains(amtStr)) {
        return d;
      }
    }
    return null;
  }

  String _withRefTag(String notes, String kind, String? recordId) {
    final trimmed = notes.trim();
    if (recordId == null || recordId.isEmpty) return trimmed;
    final tag = '[ref:$kind:$recordId]';
    if (trimmed.contains(tag)) return trimmed;
    return trimmed.isEmpty ? tag : '$trimmed $tag';
  }

  Future<void> _showExpenseDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final activityTypes = List<String>.from(getActivityTypesList(_autocompleteSettings));
    String selectedCategory = (existing?['category'] ?? '').toString().trim();
    if (selectedCategory.isNotEmpty && !activityTypes.contains(selectedCategory)) {
      activityTypes.insert(0, selectedCategory);
    } else if (selectedCategory.isEmpty && activityTypes.isNotEmpty) {
      selectedCategory = activityTypes.first;
    }
    final boughtOpts = _settingsOptions('expenses', 'bought_from');
    String selectedBought = (existing?['boughtFrom'] ?? '').toString().trim();
    if (selectedBought.isNotEmpty && !boughtOpts.contains(selectedBought)) {
      boughtOpts.insert(0, selectedBought);
    }
    final amtCtrl = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final boughtCtrl = TextEditingController(text: selectedBought);
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    String date = (existing?['date'] ?? DateTime.now().toIso8601String()).toString().substring(0, 10);
    String? inlineError;
    final FarmDocumentModel? existingReceipt =
        existing != null ? _findReceiptFor('expense', existing) : null;
    Map<String, dynamic>? pickedReceipt;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Expense' : 'Edit Expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDateField(
                  ctx,
                  'Date',
                  date,
                  (v) => setDialogState(() => date = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: activityTypes.contains(selectedCategory) && selectedCategory.isNotEmpty
                      ? selectedCategory
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category (Activity Type)'),
                  items: activityTypes
                      .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => selectedCategory = v ?? ''),
                ),
                const SizedBox(height: 12),
                if (boughtOpts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: boughtOpts.contains(selectedBought) ? selectedBought : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Bought From (Shop / Vendor)'),
                    items: boughtOpts
                        .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                        .toList(),
                    onChanged: (v) => setDialogState(() {
                      selectedBought = v ?? '';
                      boughtCtrl.text = selectedBought;
                    }),
                  )
                else
                  TextField(
                    controller: boughtCtrl,
                    decoration: const InputDecoration(labelText: 'Bought From (Shop / Vendor)'),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (₹)'),
                ),
                const SizedBox(height: 12),
                TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (existingReceipt != null)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.visibility_outlined, size: 16),
                          label: const Text('View Receipt', style: TextStyle(fontSize: 12)),
                          onPressed: () => showReceiptPreviewDialog(ctx, existingReceipt),
                        ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.attach_file, size: 16),
                        label: Text(
                          existingReceipt != null ? 'Replace Receipt' : 'Attach Payment Receipt',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final r = await _pickReceiptFile();
                          if (r != null) setDialogState(() => pickedReceipt = r);
                        },
                      ),
                      if (pickedReceipt != null)
                        Chip(
                          label: Text('${pickedReceipt!['fileName']}', style: const TextStyle(fontSize: 11)),
                          onDeleted: () => setDialogState(() => pickedReceipt = null),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
                if (inlineError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    inlineError!,
                    style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626), fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text.trim());
                final errors = <String>[];
                if (selectedCategory.trim().isEmpty) {
                  errors.add('Category is required.');
                }
                if (amt == null || amt <= 0) {
                  errors.add('Please enter a valid positive amount.');
                }
                if (errors.isNotEmpty) {
                  setDialogState(() => inlineError = errors.join('\n'));
                  return;
                }
                final entry = {
                  'date': date,
                  'category': selectedCategory.trim(),
                  'amount': amt,
                  'boughtFrom': boughtOpts.isNotEmpty ? selectedBought.trim() : boughtCtrl.text.trim(),
                  'notes': notesCtrl.text.trim(),
                };
                final ok = await _persistLog(
                  'expenses',
                  entry,
                  existingId: existing?['id']?.toString(),
                );
                if (ok && pickedReceipt != null) {
                  final savedId = _lastSavedLogId ?? existing?['id']?.toString();
                  final taggedNotes = _withRefTag(notesCtrl.text, 'expense', savedId);
                  if (existingReceipt != null) {
                    await ref.read(documentNotifierProvider.notifier).updateDocument(
                          id: existingReceipt.id,
                          plotId: widget.plot.id,
                          title: '${selectedCategory.trim()} — ₹$amt',
                          category: 'Payment Receipts',
                          issueDate: date,
                          fileName: pickedReceipt!['fileName'] as String?,
                          mimeType: pickedReceipt!['mimeType'] as String?,
                          fileSizeBytes: pickedReceipt!['fileSizeBytes'] as int?,
                          fileDataUrl: pickedReceipt!['fileDataUrl'] as String?,
                          notes: taggedNotes,
                        );
                  } else {
                    await ref.read(documentNotifierProvider.notifier).createDocument(
                          farmId: widget.plot.farmId,
                          plotId: widget.plot.id,
                          title: '${selectedCategory.trim()} — ₹$amt',
                          category: 'Payment Receipts',
                          issueDate: date,
                          fileName: pickedReceipt!['fileName'] as String?,
                          mimeType: pickedReceipt!['mimeType'] as String?,
                          fileSizeBytes: pickedReceipt!['fileSizeBytes'] as int?,
                          fileDataUrl: pickedReceipt!['fileDataUrl'] as String?,
                          notes: taggedNotes,
                        );
                  }
                }
                if (ok && ctx.mounted) Navigator.pop(ctx);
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
                      fontSize: 14, fontWeight: FontWeight.w700)),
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
      onDelete: (idx) => _deleteLog('incomes', _incomes[idx]),
            visibleCount: _incomeVisible,
            onLoadMore: () => setState(() => _incomeVisible += 20),
            extraActionBuilder: (item) {
              final rec = _findReceiptFor('income', item);
              final src = (item['source'] ?? '').toString();
              final hasRound = RegExp(r'[A-Z][a-z]{2}-\d{4}\s+#\d+').hasMatch(src);
              if (rec == null && !hasRound) return null;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (rec != null)
                    IconButton(
                      tooltip: 'View Receipt',
                      icon: const Icon(
                        Icons.receipt_long_outlined,
                        size: 19,
                        color: Color(0xFF0F766E),
                      ),
                      onPressed: () => showReceiptPreviewDialog(context, rec),
                    ),
                  if (hasRound)
                    IconButton(
                      tooltip: 'View Round Details',
                      icon: const Icon(
                        Icons.info_outline_rounded,
                        size: 19,
                        color: Color(0xFF1423C8),
                      ),
                      onPressed: () => _openRoundDetailForIncome(src),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showIncomeDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final sourceOpts = _settingsOptions('income', 'source');
    final roundsByCrop = <String, List<Map<String, dynamic>>>{};
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    for (final c in _cropCycles) {
      final cid = (c['id'] ?? '').toString();
      if (cid.isEmpty) continue;
      final cropName = (c['cropName'] ?? 'Crop').toString().trim();
      if (cropName.isEmpty) continue;
      roundsByCrop.putIfAbsent(cropName, () => []);
      try {
        final rRes = await ref.read(dioProvider).get('/v1/crop-cycles/$cid/rounds');
        if (rRes.data is List) {
          for (final raw in rRes.data) {
            final r = Map<String, dynamic>.from(raw as Map);
            final rNo = r['roundNo'] ?? 1;
            final hDate = (r['harvestDate'] ?? '').toString();
            String rLabel = 'Batch #$rNo';
            if (hDate.length >= 10) {
              final dt = DateTime.tryParse(hDate.substring(0, 10));
              if (dt != null) rLabel = '${months[dt.month - 1]}-${dt.year} #$rNo';
            }
            final qty = r['quantity'] ?? '';
            final unit = (r['unit'] ?? '').toString();
            final saleAmt = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
            final token = '$cropName — $rLabel';
            final display = '$rLabel ($qty $unit${hDate.isNotEmpty ? ' · ${hDate.substring(0, hDate.length.clamp(0, 10))}' : ''}${saleAmt > 0 ? ' · ${formatInr(saleAmt)}' : ''})';
            roundsByCrop[cropName]!.add({
              'token': token,
              'rLabel': rLabel,
              'display': display,
              'saleAmount': saleAmt,
            });
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    final FarmDocumentModel? existingIncomeReceipt =
        existing != null ? _findReceiptFor('income', existing) : null;
    Map<String, dynamic>? pickedIncomeReceipt;
    final cropSources = <String>{
      ...roundsByCrop.keys,
      ...sourceOpts,
    }.toList();
    final receivedOpts = _settingsOptions('income', 'received_from');
    String selectedReceived = (existing?['receivedFrom'] ?? '').toString().trim();
    if (selectedReceived.isNotEmpty && !receivedOpts.contains(selectedReceived)) {
      receivedOpts.insert(0, selectedReceived);
    }
    final existingSource = existing?['source']?.toString() ?? '';
    String selectedCrop = '';
    String selectedRoundToken = '';
    if (existingSource.contains(' — ')) {
      final prefix = existingSource.split(' — ').first.trim();
      if (cropSources.contains(prefix)) {
        selectedCrop = prefix;
        final matches = (roundsByCrop[selectedCrop] ?? [])
            .where((r) => existingSource.contains(r['token'].toString()) || existingSource.contains(r['rLabel'].toString()));
        if (matches.isNotEmpty) {
          selectedRoundToken = matches.first['token'].toString();
        }
      } else {
        selectedCrop = '__others__';
      }
    } else if (cropSources.contains(existingSource)) {
      selectedCrop = existingSource;
    } else if (existingSource.isNotEmpty) {
      selectedCrop = '__others__';
    } else {
      selectedCrop = cropSources.isNotEmpty ? cropSources.first : '__others__';
    }
    final srcCtrl = TextEditingController(
        text: selectedCrop == '__others__' ? existingSource : '');
    final amtCtrl =
        TextEditingController(text: existing?['amount']?.toString() ?? '');
    final receivedCtrl = TextEditingController(text: selectedReceived);
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    String date =
        (existing?['date'] ?? DateTime.now().toIso8601String()).toString().substring(0, 10);
    String? inlineError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cropRounds = roundsByCrop[selectedCrop] ?? [];
          return AlertDialog(
            title: Text(existing == null ? 'Add Income' : 'Edit Income'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildDateField(
                    ctx,
                    'Date',
                    date,
                    (v) => setDialogState(() => date = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCrop,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Crop / Source'),
                    items: [
                      ...cropSources.map(
                        (o) => DropdownMenuItem(
                          value: o,
                          child: Text(o, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: '__others__',
                        child: Text('Others'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() {
                          selectedCrop = v;
                          selectedRoundToken = '';
                          inlineError = null;
                        });
                      }
                    },
                  ),
                  if (selectedCrop == '__others__') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: srcCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Specify Other Source',
                      ),
                    ),
                  ],
                  if (selectedCrop != '__others__' && cropRounds.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('inc-round-$selectedCrop-$selectedRoundToken'),
                      initialValue: cropRounds.any((r) => r['token'] == selectedRoundToken)
                          ? selectedRoundToken
                          : '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Harvest Round'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('All / General (No Round)'),
                        ),
                        ...cropRounds.map(
                          (r) => DropdownMenuItem(
                            value: r['token'].toString(),
                            child: Text(
                              r['display'].toString(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        setDialogState(() {
                          selectedRoundToken = v ?? '';
                          if (existing == null && selectedRoundToken.isNotEmpty) {
                            final match = cropRounds.firstWhere(
                              (r) => r['token'] == selectedRoundToken,
                              orElse: () => {},
                            );
                            final sale = (match['saleAmount'] as num?)?.toDouble() ?? 0;
                            if (sale > 0 && amtCtrl.text.trim().isEmpty) {
                              amtCtrl.text = sale.toStringAsFixed(sale % 1 == 0 ? 0 : 2);
                            }
                          }
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (receivedOpts.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: receivedOpts.contains(selectedReceived)
                          ? selectedReceived
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Received From (Buyer / Trader)',
                      ),
                      items: receivedOpts
                          .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                          .toList(),
                      onChanged: (v) => setDialogState(() {
                        selectedReceived = v ?? '';
                        receivedCtrl.text = selectedReceived;
                      }),
                    )
                  else
                    TextField(
                      controller: receivedCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Received From (Buyer / Trader)',
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amtCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Notes'),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (existingIncomeReceipt != null)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('View Receipt', style: TextStyle(fontSize: 12)),
                            onPressed: () => showReceiptPreviewDialog(ctx, existingIncomeReceipt),
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: Text(
                            existingIncomeReceipt != null ? 'Replace Receipt' : 'Attach Income Receipt',
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final r = await _pickReceiptFile();
                            if (r != null) setDialogState(() => pickedIncomeReceipt = r);
                          },
                        ),
                        if (pickedIncomeReceipt != null)
                          Chip(
                            label: Text('${pickedIncomeReceipt!['fileName']}', style: const TextStyle(fontSize: 11)),
                            onDeleted: () => setDialogState(() => pickedIncomeReceipt = null),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ),
                  if (inlineError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      inlineError!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFDC2626),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final resolved = selectedCrop == '__others__'
                      ? srcCtrl.text.trim()
                      : (selectedRoundToken.isNotEmpty
                          ? selectedRoundToken
                          : selectedCrop);
                  final amt = double.tryParse(amtCtrl.text.trim());
                  final errors = <String>[];
                  if (resolved.isEmpty) {
                    errors.add('Income source is required.');
                  }
                  if (amt == null || amt <= 0) {
                    errors.add('Please enter a valid positive amount.');
                  }
                  if (errors.isNotEmpty) {
                    setDialogState(() => inlineError = errors.join('\n'));
                    return;
                  }
                  final entry = {
                    'date': date,
                    'source': resolved,
                    'amount': amt,
                    'receivedFrom': receivedOpts.isNotEmpty
                        ? selectedReceived.trim()
                        : receivedCtrl.text.trim(),
                    'notes': notesCtrl.text.trim(),
                  };
                  final ok = await _persistLog(
                    'incomes',
                    entry,
                    existingId: existing?['id']?.toString(),
                  );
                  if (ok && pickedIncomeReceipt != null) {
                    final savedId = _lastSavedLogId ?? existing?['id']?.toString();
                    final taggedNotes = _withRefTag(notesCtrl.text, 'income', savedId);
                    if (existingIncomeReceipt != null) {
                      await ref.read(documentNotifierProvider.notifier).updateDocument(
                            id: existingIncomeReceipt.id,
                            plotId: widget.plot.id,
                            title: '$resolved — ₹$amt',
                            category: 'Income Receipts',
                            issueDate: date,
                            fileName: pickedIncomeReceipt!['fileName'] as String?,
                            mimeType: pickedIncomeReceipt!['mimeType'] as String?,
                            fileSizeBytes: pickedIncomeReceipt!['fileSizeBytes'] as int?,
                            fileDataUrl: pickedIncomeReceipt!['fileDataUrl'] as String?,
                            notes: taggedNotes,
                          );
                    } else {
                      await ref.read(documentNotifierProvider.notifier).createDocument(
                            farmId: widget.plot.farmId,
                            plotId: widget.plot.id,
                            title: '$resolved — ₹$amt',
                            category: 'Income Receipts',
                            issueDate: date,
                            fileName: pickedIncomeReceipt!['fileName'] as String?,
                            mimeType: pickedIncomeReceipt!['mimeType'] as String?,
                            fileSizeBytes: pickedIncomeReceipt!['fileSizeBytes'] as int?,
                            fileDataUrl: pickedIncomeReceipt!['fileDataUrl'] as String?,
                            notes: taggedNotes,
                          );
                    }
                  }
                  if (ok && ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }
}
