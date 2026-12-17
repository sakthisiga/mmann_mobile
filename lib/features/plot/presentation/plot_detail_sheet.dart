import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/localization/app_localizations.dart';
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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadLocalLogs();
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
            Tab(text: 'Irrigation (${_irrigationLogs.length})'),
            Tab(text: 'Harvest (${_harvestLogs.length})'),
            Tab(text: 'Expenses (${_expenses.length})'),
            Tab(text: 'Income (${_incomes.length})'),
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
            _kpiTile('Harvest Value', '₹${totalHarvVal.toStringAsFixed(0)}', Colors.indigo),
            _kpiTile('Total Income', '₹${totalInc.toStringAsFixed(0)}', Colors.teal),
            _kpiTile('Total Expenses', '₹${totalExp.toStringAsFixed(0)}', Colors.amber),
            _kpiTile('Net Profit', '₹${net.toStringAsFixed(0)}', net >= 0 ? Colors.green : Colors.red),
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
      titleBuilder: (m) => '${m['source']} · ${m['duration']}',
      subtitleBuilder: (m) => '${m['date']} ${m['notes'] ?? ''}',
      onAddOrEdit: ([existing, idx]) => _showIrrigationDialog(existing, idx),
      onDelete: (idx) {
        setState(() => _irrigationLogs.removeAt(idx));
        _saveLocalLogs();
      },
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
        final fin = val > 0 ? ' · Value: ₹${val.toStringAsFixed(0)} · Rec: ₹${rec.toStringAsFixed(0)} · Bal: ₹${bal.toStringAsFixed(0)}' : '';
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
              Text('₹${total.toStringAsFixed(0)}',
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
            titleBuilder: (m) => '${m['category']} · ₹${m['amount']}',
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
  }) {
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
        else
          ...items.asMap().entries.map((entry) {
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
      ],
    );
  }

  Future<void> _showIrrigationDialog(
      Map<String, dynamic>? existing, int? idx) async {
    final loc = AppLocalizations.of(context);
    final sourceCtrl = TextEditingController(text: existing?['source'] ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date = existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);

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
          title: Text(existing == null ? 'Add Irrigation Log' : 'Edit Irrigation Log'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: sourceCtrl, decoration: const InputDecoration(labelText: 'Source (e.g. Borewell, Drip)')),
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
                if (sourceCtrl.text.trim().isEmpty) return;
                if (selectedHours == 0 && selectedMinutes == 0) return;
                final parts = <String>[];
                if (selectedHours > 0) parts.add('$selectedHours ${selectedHours == 1 ? 'hr' : 'hrs'}');
                if (selectedMinutes > 0) parts.add('$selectedMinutes ${selectedMinutes == 1 ? 'min' : 'mins'}');
                final entry = {
                  'date': date,
                  'source': sourceCtrl.text.trim(),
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
    final catCtrl = TextEditingController(text: existing?['category'] ?? '');
    final amtCtrl = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final boughtCtrl = TextEditingController(text: existing?['boughtFrom'] ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes'] ?? '');
    final date = existing?['date'] ?? DateTime.now().toIso8601String().substring(0, 10);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Expense' : 'Edit Expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category (Labor, Fertilizer...)')),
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
              if (catCtrl.text.trim().isEmpty || amt == null) return;
              final entry = {
                'date': date,
                'category': catCtrl.text.trim(),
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
              Text('₹${total.toStringAsFixed(0)}',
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
            titleBuilder: (m) => '${m['source']} · ₹${m['amount']}',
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
