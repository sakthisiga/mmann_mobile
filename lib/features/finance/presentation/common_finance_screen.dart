import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/farm_activities.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../document/data/document_model.dart';
import '../../document/presentation/receipt_preview_dialog.dart';
import '../../document/state/document_notifier.dart';
import '../../settings/state/autocomplete_settings_provider.dart';
import '../../../core/utils/formatters.dart';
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
  final String initialEntryType;
  const CommonFinanceScreen({super.key, this.initialEntryType = 'expense'});

  @override
  ConsumerState<CommonFinanceScreen> createState() => _CommonFinanceScreenState();
}

class _CommonFinanceScreenState extends ConsumerState<CommonFinanceScreen> {
  bool _loading = true;
  bool _submitting = false;
  late String _entryType = widget.initialEntryType;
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
  List<_SelectableRound> _allRounds = [];
  List<Map<String, dynamic>> _settingsItems = [];
  List<Map<String, dynamic>> _bulkEntries = [];
  String _historyRoundFilter = 'ALL';
  int _historyVisible = 20;
  bool _loadingEntries = false;
  Map<String, dynamic>? _pickedReceipt;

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

  Future<void> _pickReceipt() async {
    final r = await _pickReceiptFile();
    if (r != null && mounted) {
      setState(() => _pickedReceipt = r);
    }
  }

  FarmDocumentModel? _findReceiptForBatch(Map<String, dynamic> entry) {
    final docs = ref.read(documentNotifierProvider).documentsList;
    if (docs.isEmpty) return null;
    final batchId = (entry['batchId'] ?? '').toString();
    final isIncome = entry['type'] == 'income';
    final cat = isIncome ? 'Income Receipts' : 'Payment Receipts';
    if (batchId.isNotEmpty) {
      final tag = '[ref:batch:$batchId]';
      for (final d in docs) {
        if ((d.notes ?? '').contains(tag)) return d;
      }
    }
    final date = (entry['date'] ?? '').toString();
    final rawDate = date.length >= 10 ? date.substring(0, 10) : date;
    final amt = num.tryParse('${entry['totalAmount'] ?? ''}');
    final amtStr = amt != null
        ? '₹${amt % 1 == 0 ? amt.toInt() : amt}'
        : '';
    for (final d in docs) {
      if (d.category != cat) continue;
      final issue = (d.issueDate ?? '').length >= 10
          ? d.issueDate!.substring(0, 10)
          : (d.issueDate ?? '');
      if (rawDate.isNotEmpty && issue == rawDate && amtStr.isNotEmpty && d.title.contains(amtStr)) {
        return d;
      }
    }
    return null;
  }

  String _withBatchRefTag(String notes, String? batchId) {
    final trimmed = notes.trim();
    if (batchId == null || batchId.isEmpty) return trimmed;
    final tag = '[ref:batch:$batchId]';
    if (trimmed.contains(tag)) return trimmed;
    return trimmed.isEmpty ? tag : '$trimmed $tag';
  }

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  String _roundDetailForItem(Map<String, dynamic> it) {
    final src = (it['categoryOrSource'] ?? '').toString();
    if (src.isEmpty) return '';
    final plotId = (it['plotId'] ?? '').toString();
    for (final r in _allRounds) {
      if (plotId.isNotEmpty && r.plotId != plotId) continue;
      final token = '${r.cropName} — ${r.roundLabel}';
      if (src.contains(token) || src.contains(r.roundLabel)) {
        final parts = r.qtyUnit.trim().split(' ');
        final qty = double.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0;
        final unit = parts.length > 1 ? parts.sublist(1).join(' ') : '';
        if (qty > 0 && r.saleAmount > 0) {
          final perUnit = (r.saleAmount / qty).toStringAsFixed(r.saleAmount % qty == 0 ? 0 : 2);
          return '${r.qtyUnit} · @ ₹$perUnit/$unit';
        }
        if (qty > 0) return r.qtyUnit;
      }
    }
    return '';
  }

  double _roundBalanceForItem(Map<String, dynamic> it) {
    final src = (it['categoryOrSource'] ?? '').toString();
    if (src.isEmpty) return 0;
    final plotId = (it['plotId'] ?? '').toString();
    for (final r in _allRounds) {
      if (plotId.isNotEmpty && r.plotId != plotId) continue;
      final token = '${r.cropName} — ${r.roundLabel}';
      if (src.contains(token) || src.contains(r.roundLabel)) {
        return r.balanceAmount > 0.01 ? r.balanceAmount : 0;
      }
    }
    return 0;
  }

  Future<void> _loadBulkEntries() async {
    setState(() => _loadingEntries = true);
    try {
      final res = await ref.read(dioProvider).get('/v1/finance/bulk-entries');
      if (mounted && res.data is List) {
        setState(() {
          _bulkEntries = List<Map<String, dynamic>>.from(
            (res.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
          );
          _loadingEntries = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEntries = false);
    }
  }

  Future<void> _showEditBatchDialog(Map<String, dynamic> entry) async {
    final loc = AppLocalizations.of(context);
    final isExpense = entry['type'] == 'expense';
    final dateCtrl = TextEditingController(text: (entry['date'] ?? '').toString());
    String selectedCat = (entry['categoryOrSource'] ?? '').toString();
    String selectedParty = (entry['party'] ?? '').toString();
    final notesCtrl = TextEditingController(text: (entry['notes'] ?? '').toString());

    final catOpts = isExpense
        ? List<String>.from(getActivityTypesList(_settingsItems))
        : _settingsItems
            .where((i) => i['section'] == 'income' && i['fieldKey'] == 'source')
            .map((i) => (i['value'] ?? '').toString())
            .where((v) => v.isNotEmpty)
            .toList();
    if (selectedCat.isNotEmpty && !catOpts.contains(selectedCat)) {
      catOpts.insert(0, selectedCat);
    }

    final partySection = isExpense ? 'expenses' : 'income';
    final partyField = isExpense ? 'bought_from' : 'received_from';
    final partyOpts = _settingsItems
        .where((i) => i['section'] == partySection && i['fieldKey'] == partyField)
        .map((i) => (i['value'] ?? '').toString())
        .where((v) => v.isNotEmpty)
        .toList();
    if (selectedParty.isNotEmpty && !partyOpts.contains(selectedParty)) {
      partyOpts.insert(0, selectedParty);
    }

    final rawItems = (entry['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final itemCtrls = rawItems
        .map((it) => TextEditingController(text: '${it['amount'] ?? 0}'))
        .toList();
    final List<double?> itemMaxCaps = rawItems.map((it) {
      if (isExpense) return null;
      final plotId = (it['plotId'] ?? '').toString();
      final src = (it['categoryOrSource'] ?? '').toString();
      final orig = ((double.tryParse('${it['amount'] ?? 0}') ?? 0) * 100).round() / 100.0;
      for (final r in _allRounds) {
        if (r.plotId == plotId) {
          final token = '${r.cropName} — ${r.roundLabel}';
          if (src.contains(token) || src.contains(r.roundLabel)) {
            return (((r.balanceAmount < 0 ? 0.0 : r.balanceAmount) + orig) * 100).round() / 100.0;
          }
        }
      }
      return null;
    }).toList();
    final initTotal = rawItems.fold<double>(
      0,
      (s, it) => s + (double.tryParse('${it['amount'] ?? 0}') ?? 0),
    );
    final totalCtrl = TextEditingController(text: initTotal.toStringAsFixed(2));
    final FarmDocumentModel? existingReceipt = _findReceiptForBatch(entry);
    Map<String, dynamic>? editPickedReceipt;
    String? dialogError;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(loc.tr('cf_edit_entry')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: dateCtrl,
                  decoration: InputDecoration(
                    labelText: loc.tr('date'),
                    suffixIcon: const Icon(Icons.calendar_today, size: 16),
                  ),
                  onTap: () async {
                    final initial = DateTime.tryParse(dateCtrl.text) ?? DateTime.now();
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: initial,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setDialogState(() {
                        dateCtrl.text = picked.toIso8601String().substring(0, 10);
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: totalCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: '${loc.tr('cf_total_amount')} *'),
                  onChanged: (val) {
                    final total = (double.tryParse(val.trim()) ?? 0).clamp(0.0, double.infinity);
                    if (itemCtrls.isEmpty) return;
                    final n = itemCtrls.length;
                    setDialogState(() {
                      dialogError = null;
                      if (!isExpense) {
                        double remaining = (total * 100).round() / 100.0;
                        for (int i = 0; i < n; i++) {
                          final cap = itemMaxCaps[i];
                          final double take;
                          if (cap != null) {
                            take = remaining > 0 ? (remaining < cap ? remaining : cap) : 0.0;
                          } else {
                            take = remaining > 0 ? remaining : 0.0;
                          }
                          final roundedTake = (take * 100).round() / 100.0;
                          itemCtrls[i].text = roundedTake.toStringAsFixed(2);
                          remaining = ((remaining - roundedTake) * 100).round() / 100.0;
                        }
                      } else {
                        final base = ((total / n) * 100).floor() / 100;
                        final rem = ((total - base * n) * 100).round() / 100;
                        for (int i = 0; i < n; i++) {
                          final share = i == n - 1 ? base + rem : base;
                          itemCtrls[i].text = share.toStringAsFixed(2);
                        }
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: catOpts.contains(selectedCat) ? selectedCat : null,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: isExpense ? loc.tr('category') : 'Source'),
                  items: catOpts
                      .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => selectedCat = v ?? ''),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: partyOpts.contains(selectedParty) ? selectedParty : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: isExpense ? loc.tr('cf_bought_from') : loc.tr('cf_received_from'),
                  ),
                  items: partyOpts
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => selectedParty = v ?? ''),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(labelText: loc.tr('map_notes')),
                ),
                const SizedBox(height: 12),
                ...() {
                  final groupedIndices = <String, List<int>>{};
                  for (int i = 0; i < rawItems.length; i++) {
                    final fName = (rawItems[i]['farmName'] ?? 'Farm').toString();
                    groupedIndices.putIfAbsent(fName, () => []).add(i);
                  }
                  final widgets = <Widget>[];
                  groupedIndices.forEach((farmName, idxs) {
                    if (idxs.length > 1) {
                      final fTotal = idxs.fold<double>(
                        0,
                        (s, idx) => s + (double.tryParse(itemCtrls[idx].text.trim()) ?? 0),
                      );
                      widgets.add(
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('$farmName (${idxs.length})',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                              Text(formatInr(fTotal),
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      );
                    }
                    for (final i in idxs) {
                      final it = rawItems[i];
                      final cap = itemMaxCaps[i];
                      widgets.add(
                        Padding(
                          padding: EdgeInsets.only(bottom: 8, left: idxs.length > 1 ? 12 : 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: itemCtrls[i],
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (val) {
                                  double parsed = ((double.tryParse(val.trim()) ?? 0) * 100).round() / 100.0;
                                  if (parsed < 0) parsed = 0;
                                  if (cap != null && parsed > cap) {
                                    parsed = cap;
                                    itemCtrls[i].text = cap.toStringAsFixed(2);
                                    itemCtrls[i].selection = TextSelection.fromPosition(
                                      TextPosition(offset: itemCtrls[i].text.length),
                                    );
                                  }
                                  if (isExpense && itemCtrls.length > 1) {
                                    final total = ((double.tryParse(totalCtrl.text.trim()) ?? 0) * 100).round() / 100.0;
                                    if (parsed > total) {
                                      parsed = total;
                                      itemCtrls[i].text = total.toStringAsFixed(2);
                                      itemCtrls[i].selection = TextSelection.fromPosition(
                                        TextPosition(offset: itemCtrls[i].text.length),
                                      );
                                    }
                                    final otherIdxs = [
                                      for (int j = 0; j < itemCtrls.length; j++)
                                        if (j != i) j
                                    ];
                                    final remaining = ((total - parsed) * 100).round() / 100.0;
                                    final safeRem = remaining > 0 ? remaining : 0.0;
                                    final base = ((safeRem / otherIdxs.length) * 100).floor() / 100.0;
                                    final rem = ((safeRem - base * otherIdxs.length) * 100).round() / 100.0;
                                    for (int k = 0; k < otherIdxs.length; k++) {
                                      final share = k == otherIdxs.length - 1 ? base + rem : base;
                                      itemCtrls[otherIdxs[k]].text = share.toStringAsFixed(2);
                                    }
                                  }
                                  setDialogState(() => dialogError = null);
                                },
                                decoration: InputDecoration(
                                  labelText: idxs.length > 1
                                      ? '${it['plotName']} (₹)'
                                      : '${it['plotName']} · $farmName (₹)',
                                  isDense: true,
                                ),
                              ),
                              if (!isExpense && cap != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2, left: 4),
                                  child: Text.rich(
                                    TextSpan(
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                                      children: [
                                        const TextSpan(
                                          text: 'Max Balance: ',
                                          style: TextStyle(color: Color(0xFFB45309)),
                                        ),
                                        TextSpan(
                                          text: formatInr(cap),
                                          style: const TextStyle(color: Color(0xFF1423C8)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }
                  });
                  return widgets;
                }(),
                ...() {
                  final targetTotal = ((double.tryParse(totalCtrl.text.trim()) ?? 0) * 100).round() / 100.0;
                  final sum = itemCtrls.fold<double>(
                    0,
                    (s, c) => s + ((double.tryParse(c.text.trim()) ?? 0) * 100).round() / 100.0,
                  );
                  final unalloc = ((targetTotal - sum) * 100).round() / 100.0;
                  if (unalloc > 0 && sum > 0) {
                    return <Widget>[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => setDialogState(() {
                            totalCtrl.text = sum.toStringAsFixed(2);
                            dialogError = null;
                          }),
                          child: Text('${loc.tr('cf_set_total_to')} ${formatInr(sum)}'),
                        ),
                      ),
                    ];
                  }
                  return <Widget>[];
                }(),
                if (dialogError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      dialogError!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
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
                          existingReceipt != null
                              ? 'Replace Receipt'
                              : (isExpense ? 'Attach Payment Receipt' : 'Attach Income Receipt'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final r = await _pickReceiptFile();
                          if (r != null) setDialogState(() => editPickedReceipt = r);
                        },
                      ),
                      if (editPickedReceipt != null)
                        Chip(
                          label: Text('${editPickedReceipt!['fileName']}', style: const TextStyle(fontSize: 11)),
                          onDeleted: () => setDialogState(() => editPickedReceipt = null),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
            ElevatedButton(
              onPressed: () {
                final targetTotal = ((double.tryParse(totalCtrl.text.trim()) ?? 0) * 100).round() / 100.0;
                final sum = itemCtrls.fold<double>(
                  0,
                  (s, c) => s + ((double.tryParse(c.text.trim()) ?? 0) * 100).round() / 100.0,
                );
                final diff = ((sum - targetTotal) * 100).round() / 100.0;
                if (diff > 0) {
                  setDialogState(() => dialogError = 'Split items exceed Total Amount by ₹${diff.toStringAsFixed(2)}.');
                  return;
                }
                if (diff < 0) {
                  setDialogState(() => dialogError = '₹${(-diff).toStringAsFixed(2)} is unallocated. Adjust items or Total Amount.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(loc.tr('cf_save_changes')),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      try {
        await ref.read(dioProvider).put('/v1/finance/bulk-entries/${entry['batchId']}', data: {
          'type': entry['type'],
          'date': dateCtrl.text.trim(),
          'categoryOrSource': selectedCat,
          'party': selectedParty,
          'notes': notesCtrl.text.trim(),
          'items': List.generate(rawItems.length, (i) => {
                'id': rawItems[i]['id'],
                'amount': double.tryParse(itemCtrls[i].text.trim()) ?? 0,
              }),
        });
        if (editPickedReceipt != null) {
          final batchId = entry['batchId']?.toString();
          final cat = isExpense ? 'Payment Receipts' : 'Income Receipts';
          final newTotal = itemCtrls.fold<double>(
            0,
            (s, c) => s + (double.tryParse(c.text.trim()) ?? 0),
          );
          final recTitle =
              '${isExpense ? 'Common Expense' : 'Common Income'}${selectedCat.isNotEmpty ? ' — $selectedCat' : ''} (₹${newTotal % 1 == 0 ? newTotal.toInt() : newTotal})';
          final taggedNotes = _withBatchRefTag(notesCtrl.text, batchId);
          final firstPlotId = rawItems.isNotEmpty ? rawItems.first['plotId']?.toString() : null;
          if (existingReceipt != null) {
            await ref.read(documentNotifierProvider.notifier).updateDocument(
                  id: existingReceipt.id,
                  plotId: existingReceipt.plotId ?? firstPlotId,
                  title: recTitle,
                  category: cat,
                  issueDate: dateCtrl.text.trim(),
                  fileName: editPickedReceipt!['fileName'] as String?,
                  mimeType: editPickedReceipt!['mimeType'] as String?,
                  fileSizeBytes: editPickedReceipt!['fileSizeBytes'] as int?,
                  fileDataUrl: editPickedReceipt!['fileDataUrl'] as String?,
                  notes: taggedNotes,
                );
          } else {
            final plots = ref.read(plotNotifierProvider).plotsList;
            String? recFarmId;
            for (final p in plots) {
              if (p.id == firstPlotId) {
                recFarmId = p.farmId;
                break;
              }
            }
            recFarmId ??= ref.read(farmNotifierProvider).activeFarm?.id;
            if (recFarmId != null) {
              await ref.read(documentNotifierProvider.notifier).createDocument(
                    farmId: recFarmId,
                    plotId: firstPlotId,
                    title: recTitle,
                    category: cat,
                    issueDate: dateCtrl.text.trim(),
                    fileName: editPickedReceipt!['fileName'] as String?,
                    mimeType: editPickedReceipt!['mimeType'] as String?,
                    fileSizeBytes: editPickedReceipt!['fileSizeBytes'] as int?,
                    fileDataUrl: editPickedReceipt!['fileDataUrl'] as String?,
                    notes: taggedNotes,
                  );
            }
          }
        }
        if (mounted) {
          await _loadBulkEntries();
          await _loadAll();
        }
      } catch (_) {}
    }
    dateCtrl.dispose();
    totalCtrl.dispose();
    notesCtrl.dispose();
    for (final c in itemCtrls) {
      c.dispose();
    }
  }

  Future<void> _deleteBatch(Map<String, dynamic> entry) async {
    final loc = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(ctx).tr('i18n_delete')),
        content: Text(loc.tr('cf_delete_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocalizations.of(ctx).tr('i18n_delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final itemIds = (entry['items'] as List? ?? [])
            .map((e) => ((e as Map)['id'] ?? '').toString())
            .where((s) => s.isNotEmpty)
            .toList();
        await ref.read(dioProvider).delete(
          '/v1/finance/bulk-entries/${entry['batchId']}',
          queryParameters: {
            'type': entry['type'],
            if (itemIds.isNotEmpty) 'itemIds': itemIds.join(','),
          },
        );
        if (mounted) {
          await _loadBulkEntries();
          await _loadAll();
        }
      } catch (_) {}
    }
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

  Future<void> _loadAll({bool forceRefreshFarmsPlots = false}) async {
    try {
      final dio = ref.read(dioProvider);

      // Start fetching autocomplete settings immediately in parallel (cached).
      final settingsFuture = ref
          .read(autocompleteSettingsProvider.notifier)
          .load()
          .catchError((_) => <Map<String, dynamic>>[]);

      // Reuse already-loaded farms & plots when available to avoid an extra
      // blocking network roundtrip on page open.
      var farms = ref.read(farmNotifierProvider).farmsList;
      var plots = ref.read(plotNotifierProvider).plotsList;
      if (forceRefreshFarmsPlots || farms.isEmpty || plots.isEmpty) {
        if (mounted) setState(() => _loading = true);
        await Future.wait([
          if (forceRefreshFarmsPlots || farms.isEmpty)
            ref.read(farmNotifierProvider.notifier).loadFarms(),
          if (forceRefreshFarmsPlots || plots.isEmpty)
            ref.read(plotNotifierProvider.notifier).loadPlots(),
        ]);
        farms = ref.read(farmNotifierProvider).farmsList;
        plots = ref.read(plotNotifierProvider).plotsList;
      }

      // Immediately render farm/plot list so the page opens instantaneously
      // while crop cycles & harvest rounds finish loading in parallel.
      final farmMap = {for (final f in farms) f.id: f};
      final List<_SelectablePlotOnly> initialPlots = [];
      for (final p in plots) {
        final farm = farmMap[p.farmId];
        if (farm == null) continue;
        initialPlots.add(_SelectablePlotOnly(
          key: 'exp_plot::${p.id}',
          farmId: farm.id,
          farmName: farm.name,
          plotId: p.id,
          plotName: p.name,
        ));
      }
      if (mounted && _plotOnlyItems.isEmpty) {
        setState(() {
          _plotOnlyItems = initialPlots;
          _loading = false;
        });
      }

      // Single batched bootstrap request instead of 3-wave N+1 HTTP waterfalls
      final bootstrapFuture = dio
          .get('/v1/finance/bootstrap')
          .then((res) => res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{})
          .catchError((_) => <String, dynamic>{});

      final results = await Future.wait([bootstrapFuture, settingsFuture]);
      final bootstrap = results[0] as Map<String, dynamic>;
      final List<Map<String, dynamic>> settings = results[1] as List<Map<String, dynamic>>;

      final rawCycles = (bootstrap['cycles'] is List ? bootstrap['cycles'] as List : const []);
      final rawRounds = (bootstrap['rounds'] is List ? bootstrap['rounds'] as List : const []);
      final rawIncomes = (bootstrap['incomes'] is List ? bootstrap['incomes'] as List : const []);
      final rawBulkEntries = (bootstrap['bulkEntries'] is List ? bootstrap['bulkEntries'] as List : const []);

      final Map<String, List<Map<String, dynamic>>> cyclesByPlot = {};
      final List<Map<String, dynamic>> allCycles = [];
      for (final raw in rawCycles) {
        final cyc = Map<String, dynamic>.from(raw as Map);
        final pid = cyc['plotId']?.toString();
        if (pid != null && cyc['id'] != null) {
          allCycles.add(cyc);
          cyclesByPlot.putIfAbsent(pid, () => []).add(cyc);
        }
      }

      final Map<String, List<Map<String, dynamic>>> incomesByPlot = {};
      for (final raw in rawIncomes) {
        final inc = Map<String, dynamic>.from(raw as Map);
        final pid = inc['plotId']?.toString();
        if (pid != null) {
          incomesByPlot.putIfAbsent(pid, () => []).add(inc);
        }
      }

      final Map<String, List<Map<String, dynamic>>> rawRoundsByCycle = {};
      for (final raw in rawRounds) {
        final r = Map<String, dynamic>.from(raw as Map);
        final cid = r['cycleId']?.toString();
        if (cid != null) {
          rawRoundsByCycle.putIfAbsent(cid, () => []).add(r);
        }
      }

      final List<Map<String, dynamic>> loadedBulkEntries = rawBulkEntries
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final Map<String, List<_SelectableRound>> roundsByCycle = {};
      final List<_SelectableRound> allRoundsFlat = [];
      for (final cyc in allCycles) {
        final cid = cyc['id'].toString();
        final pid = cyc['plotId'].toString();
        final cname = (cyc['cropName'] ?? 'Crop').toString();
        final plotIncomes = incomesByPlot[pid] ?? [];
        final rawList = rawRoundsByCycle[cid] ?? const [];
        roundsByCycle[cid] = rawList.map((raw) {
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
        }).toList();
        allRoundsFlat.addAll(roundsByCycle[cid]!);
        roundsByCycle[cid] = roundsByCycle[cid]!.where((r) => r.balanceAmount > 0).toList();
      }

      final List<_SelectableCropNode> builtNodes = [];
      for (final p in plots) {
        final farm = farmMap[p.farmId];
        if (farm == null) continue;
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
          _plotOnlyItems = initialPlots;
          _allRounds = allRoundsFlat;
          _settingsItems = settings;
          _bulkEntries = loadedBulkEntries;
          _loading = false;
          _loadingEntries = false;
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

    if (_entryType == 'income') {
      // Sequential (waterfall) settlement: complete each selected harvest round's balance in order
      for (int i = 0; i < n; i++) {
        if (fixed[i]) continue;
        final cap = targets[i]['maxAmount'] as double?;
        if (cap != null) {
          final clampedCap = cap < 0 ? 0.0 : ((cap * 100).round() / 100.0);
          final take = remaining > 0
              ? (remaining < clampedCap ? remaining : clampedCap)
              : 0.0;
          shares[i] = (take * 100).round() / 100.0;
          fixed[i] = true;
          remaining = ((remaining - shares[i]) * 100).round() / 100.0;
          activeCount--;
        }
      }
    } else {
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
        title: Text(AppLocalizations.of(ctx).tr('i18n_adjust_split_amount')),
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
              child: Text(AppLocalizations.of(ctx).tr('i18n_auto')),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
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
      if (_pickedReceipt != null) {
        final firstPlotId = targets.first['plotId']?.toString();
        final plots = ref.read(plotNotifierProvider).plotsList;
        String? recFarmId;
        for (final p in plots) {
          if (p.id == firstPlotId) {
            recFarmId = p.farmId;
            break;
          }
        }
        recFarmId ??= ref.read(farmNotifierProvider).activeFarm?.id;
        if (recFarmId != null) {
          await ref.read(documentNotifierProvider.notifier).createDocument(
                farmId: recFarmId,
                plotId: firstPlotId,
                title:
                    '${_entryType == 'income' ? 'Common Income' : 'Common Expense'}${_selectedCatOrSource.isNotEmpty ? ' — $_selectedCatOrSource' : ''} (₹$amt)',
                category: _entryType == 'income' ? 'Income Receipts' : 'Payment Receipts',
                issueDate: _date,
                fileName: _pickedReceipt!['fileName'] as String?,
                mimeType: _pickedReceipt!['mimeType'] as String?,
                fileSizeBytes: _pickedReceipt!['fileSizeBytes'] as int?,
                fileDataUrl: _pickedReceipt!['fileDataUrl'] as String?,
                notes: _withBatchRefTag(_notesCtrl.text, data['batchId']?.toString()),
              );
        }
      }
      if (!mounted) return;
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
        _pickedReceipt = null;
        _submitting = false;
      });
      await _loadAll();
      await _loadBulkEntries();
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
    ref.watch(documentNotifierProvider);
    final loc = AppLocalizations.of(context);
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final targets = _selectedTargets;
    final count = targets.length;
    final allocMap = _computeAllocations(targets, amt);

    return Scaffold(
      appBar: AppBar(title: Text(loc.tr('common_finance'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels >= n.metrics.maxScrollExtent - 100 &&
                    _historyVisible < _bulkEntries.length) {
                  setState(() => _historyVisible += 20);
                }
                return false;
              },
              child: ListView(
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
                    _historyRoundFilter = 'ALL';
                    _historyVisible = 20;
                    _selectedKeys.clear();
                    _manualOverrides.clear();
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
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.attach_file, size: 16),
                      label: Text(
                        _entryType == 'income'
                            ? 'Attach Income Receipt (PDF / Image)'
                            : 'Attach Payment Receipt (PDF / Image)',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: _pickReceipt,
                    ),
                    if (_pickedReceipt != null)
                      Chip(
                        label: Text(
                          '${_pickedReceipt!['fileName']}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onDeleted: () => setState(() => _pickedReceipt = null),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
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
                            label: Text(
                              loc.tr('cf_all_crops'),
                              style: TextStyle(
                                color: _selectedCrop == 'ALL'
                                    ? Colors.white
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? const Color(0xFFF4F5F7)
                                        : const Color(0xFF0D0E12)),
                                fontWeight: _selectedCrop == 'ALL'
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                            selected: _selectedCrop == 'ALL',
                            onSelected: (_) => setState(() => _selectedCrop = 'ALL'),
                          ),
                        ),
                        for (final c in _distinctCrops)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(
                                c,
                                style: TextStyle(
                                  color: _selectedCrop == c
                                      ? Colors.white
                                      : (Theme.of(context).brightness == Brightness.dark
                                          ? const Color(0xFFF4F5F7)
                                          : const Color(0xFF0D0E12)),
                                  fontWeight: _selectedCrop == c
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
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
                            subtitle: (r.saleAmount > 0 || r.balanceAmount > 0)
                                ? Text.rich(
                                    TextSpan(
                                      style: const TextStyle(fontSize: 11.5),
                                      children: [
                                        TextSpan(
                                          text: '${r.qtyUnit} · ',
                                          style: const TextStyle(color: Color(0xFF6B7280)),
                                        ),
                                        const TextSpan(
                                          text: 'Balance: ',
                                          style: TextStyle(
                                            color: Color(0xFFD97706),
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        TextSpan(
                                          text: formatInr(r.balanceAmount),
                                          style: const TextStyle(
                                            color: Color(0xFF1423C8),
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : Text(
                                    r.qtyUnit,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                            secondary: (rChecked && amt > 0)
                                ? ActionChip(
                                    backgroundColor: const Color(0xFFEBF3FD),
                                    side: const BorderSide(color: Color(0xFFC5E2FA)),
                                    label: Text(
                                      '₹${(allocMap[r.key] ?? 0).toStringAsFixed(2)} ✎',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF1423C8),
                                      ),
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
                const SizedBox(height: 24),
                Text(
                  '${_entryType == 'income' ? loc.tr('income') : loc.tr('expenses')} · ${loc.tr('cf_history_title')}',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                if (_entryType == 'income') ...() {
                  final roundSet = <String>{};
                  for (final e in _bulkEntries) {
                    if (e['type'] != 'income') continue;
                    for (final raw in (e['items'] as List? ?? [])) {
                      final src = ((raw as Map)['categoryOrSource'] ?? '').toString().trim();
                      if (src.isNotEmpty) roundSet.add(src);
                    }
                  }
                  final rounds = roundSet.toList()..sort();
                  if (rounds.isEmpty) return <Widget>[];
                  return <Widget>[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: rounds.contains(_historyRoundFilter) ? _historyRoundFilter : 'ALL',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Round Filter',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(value: 'ALL', child: Text('All Rounds')),
                        ...rounds.map((r) => DropdownMenuItem(value: r, child: Text(r))),
                      ],
                      onChanged: (v) => setState(() {
                        _historyRoundFilter = v ?? 'ALL';
                        _historyVisible = 20;
                      }),
                    ),
                  ];
                }(),
                const SizedBox(height: 10),
                if (_loadingEntries)
                  const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                else ...() {
                  final entries = _bulkEntries.where((e) {
                    if (e['type'] != _entryType) return false;
                    if (_entryType == 'income' && _historyRoundFilter != 'ALL') {
                      final match = (e['items'] as List? ?? []).any(
                        (raw) => ((raw as Map)['categoryOrSource'] ?? '').toString().trim() == _historyRoundFilter,
                      );
                      if (!match) return false;
                    }
                    return true;
                  }).toList();
                  if (entries.isEmpty) {
                    return [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(loc.tr('cf_no_entries'), style: const TextStyle(color: Colors.grey)),
                      ),
                    ];
                  }
                  final hasMore = entries.length > _historyVisible;
                  final paged = entries.take(_historyVisible).toList();
                  return <Widget>[
                    ...paged.map((entry) {
                      final isIncome = entry['type'] == 'income';
                      final totalAmt = num.tryParse('${entry['totalAmount'] ?? 0}') ?? 0;
                      final items = (entry['items'] as List? ?? []);
                      return Card(
                        child: ExpansionTile(
                          title: Text(
                            '${formatInr(totalAmt)} · ${entry['categoryOrSource'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          subtitle: Text(
                            '${isIncome ? loc.tr('income') : loc.tr('expenses')} · ${entry['date'] ?? ''} · ${entry['itemCount'] ?? 0} item(s)',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_findReceiptForBatch(entry) != null)
                                IconButton(
                                  tooltip: 'View Receipt',
                                  icon: const Icon(
                                    Icons.receipt_long_outlined,
                                    size: 19,
                                    color: Color(0xFF0F766E),
                                  ),
                                  onPressed: () => showReceiptPreviewDialog(
                                    context,
                                    _findReceiptForBatch(entry)!,
                                  ),
                                ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 19),
                                onPressed: () => _showEditBatchDialog(entry),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                                onPressed: () => _deleteBatch(entry),
                              ),
                            ],
                          ),
                          children: () {
                            final grouped = <String, List<Map<String, dynamic>>>{};
                            for (final raw in items) {
                              final it = Map<String, dynamic>.from(raw as Map);
                              final fName = (it['farmName'] ?? 'Farm').toString();
                              grouped.putIfAbsent(fName, () => []).add(it);
                            }
                            final widgets = <Widget>[];
                            grouped.forEach((farmName, grpItems) {
                              if (grpItems.length > 1) {
                                final fTotal = grpItems.fold<double>(
                                  0,
                                  (s, x) => s + (double.tryParse('${x['amount'] ?? 0}') ?? 0),
                                );
                                widgets.add(
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '$farmName (${grpItems.length})',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                        ),
                                        Text(
                                          formatInr(fTotal),
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                for (final it in grpItems) {
                                  widgets.add(
                                    ListTile(
                                      dense: true,
                                      contentPadding: const EdgeInsets.only(left: 32, right: 16),
                                      title: Text(
                                        (it['plotName'] ?? '').toString(),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      subtitle: isIncome && (it['categoryOrSource'] ?? '').toString().isNotEmpty
                                          ? Text.rich(
                                              TextSpan(
                                                style: const TextStyle(fontSize: 11),
                                                children: [
                                                  TextSpan(
                                                    text: () {
                                                      final src = (it['categoryOrSource'] ?? '').toString();
                                                      final rd = _roundDetailForItem(it);
                                                      return rd.isNotEmpty ? '$src ($rd)' : src;
                                                    }(),
                                                  ),
                                                  if (_roundBalanceForItem(it) > 0)
                                                    TextSpan(
                                                      text: ' · Balance: ${formatInr(_roundBalanceForItem(it))}',
                                                      style: const TextStyle(
                                                        color: Color(0xFFD97706),
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            )
                                          : null,
                                      trailing: Text(
                                        formatInr(num.tryParse('${it['amount'] ?? 0}')),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                      ),
                                    ),
                                  );
                                }
                              } else {
                                final it = grpItems.first;
                                widgets.add(
                                  ListTile(
                                    dense: true,
                                    title: Text('${it['plotName']} · $farmName'),
                                    subtitle: isIncome && (it['categoryOrSource'] ?? '').toString().isNotEmpty
                                        ? Text.rich(
                                            TextSpan(
                                              style: const TextStyle(fontSize: 11),
                                              children: [
                                                TextSpan(
                                                  text: () {
                                                    final src = (it['categoryOrSource'] ?? '').toString();
                                                    final rd = _roundDetailForItem(it);
                                                    return rd.isNotEmpty ? '$src ($rd)' : src;
                                                  }(),
                                                ),
                                                if (_roundBalanceForItem(it) > 0)
                                                  TextSpan(
                                                    text: ' · Balance: ${formatInr(_roundBalanceForItem(it))}',
                                                    style: const TextStyle(
                                                      color: Color(0xFFD97706),
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          )
                                        : null,
                                    trailing: Text(
                                      formatInr(num.tryParse('${it['amount'] ?? 0}')),
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                );
                              }
                            });
                            return widgets;
                          }(),
                        ),
                      );
                    }),
                    if (hasMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                  ];
                }(),
                const SizedBox(height: 24),
              ],
            ),
            ),
    );
  }
}
