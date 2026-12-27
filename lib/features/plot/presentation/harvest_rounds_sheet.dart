import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../settings/state/autocomplete_settings_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';

class HarvestRoundsSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> cycle;

  const HarvestRoundsSheet({super.key, required this.cycle});

  static Future<void> show(BuildContext context, Map<String, dynamic> cycle) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.92,
        child: HarvestRoundsSheet(cycle: cycle),
      ),
    );
  }

  @override
  ConsumerState<HarvestRoundsSheet> createState() => _HarvestRoundsSheetState();
}

class _HarvestRoundsSheetState extends ConsumerState<HarvestRoundsSheet> {
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  final _qtyCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _saleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  List<Map<String, dynamic>> _rounds = [];
  List<Map<String, dynamic>> _incomes = [];
  List<String> _unitOptions = ['Count', 'kg', 'nuts', 'bags', 'Quintal', 'Ton'];
  bool _loading = true;
  bool _saving = false;
  int _visibleCount = 20;

  String? _editingRoundId;
  String _harvestDate = DateTime.now().toIso8601String().substring(0, 10);
  String _saleDate = '';
  String _selectedUnit = '';
  String? _qtyError;
  String? _unitError;
  String? _saleDateError;

  String get _cycleId => widget.cycle['id'].toString();
  String get _cropName => (widget.cycle['cropName'] ?? 'Crop').toString();
  String get _plotId => (widget.cycle['plotId'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _saleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final dio = ref.read(dioProvider);
    try {
      final results = await Future.wait([
        dio.get('/v1/crop-cycles/$_cycleId/rounds'),
        ref
            .read(autocompleteSettingsProvider.notifier)
            .load()
            .catchError((_) => <Map<String, dynamic>>[]),
        if (_plotId.isNotEmpty)
          dio.get('/v1/plots/$_plotId/activities').catchError((_) => Response(
                requestOptions: RequestOptions(path: '/v1/plots/$_plotId/activities'),
                data: {},
              )),
      ]);

      final r0 = results[0] as Response;
      final rData = r0.data is List ? r0.data as List : [];
      final rounds = rData.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      rounds.sort((a, b) => (b['harvestDate'] ?? '')
          .toString()
          .compareTo((a['harvestDate'] ?? '').toString()));

      final sData = results[1] as List<Map<String, dynamic>>;
      final customUnits = sData
          .where((i) => i['section'] == 'harvest_log' && i['fieldKey'] == 'unit')
          .map((i) => (i['value'] ?? '').toString().trim())
          .where((v) => v.isNotEmpty)
          .toSet()
          .toList();

      final incs = <Map<String, dynamic>>[];
      if (results.length > 2) {
        final r2 = results[2] as Response;
        if (r2.data is Map) {
          final rawIncs = (r2.data as Map)['incomes'];
          if (rawIncs is List) {
            for (final item in rawIncs) {
              incs.add(Map<String, dynamic>.from(item as Map));
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _rounds = rounds;
          _incomes = incs;
          if (customUnits.isNotEmpty) _unitOptions = customUnits;
          if (_selectedUnit.isEmpty && _unitOptions.isNotEmpty) {
            _selectedUnit = _unitOptions.first;
          }
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _recalcSale() {
    final q = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final p = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    if (q > 0 && p > 0) {
      final total = q * p;
      _saleCtrl.text = total % 1 == 0 ? total.toStringAsFixed(0) : total.toStringAsFixed(2);
    }
  }

  String _roundLabel(Map<String, dynamic> r) {
    final rNo = r['roundNo'] ?? 1;
    final hDate = (r['harvestDate'] ?? '').toString();
    if (hDate.length >= 10) {
      final dt = DateTime.tryParse(hDate.substring(0, 10));
      if (dt != null) return '${_months[dt.month - 1]}-${dt.year} #$rNo';
    }
    return 'Batch #$rNo';
  }

  String _monthKey(Map<String, dynamic> r) {
    final hDate = (r['harvestDate'] ?? '').toString();
    if (hDate.length >= 10) {
      final dt = DateTime.tryParse(hDate.substring(0, 10));
      if (dt != null) return '${_months[dt.month - 1].toUpperCase()}-${dt.year}';
    }
    return 'OTHER';
  }

  String _formatDate(String raw) {
    if (raw.length < 10) return raw;
    final dt = DateTime.tryParse(raw.substring(0, 10));
    if (dt == null) return raw;
    return '${dt.day.toString().padLeft(2, '0')}-${_months[dt.month - 1]}-${dt.year}';
  }

  List<Map<String, dynamic>> _matchedPayments(Map<String, dynamic> r) {
    final label = _roundLabel(r);
    final token = '$_cropName — $label';
    final oldToken = '$_cropName — Round ${r['roundNo'] ?? 1}';
    return _incomes.where((i) {
      final src = (i['source'] ?? '').toString();
      return src.contains(token) || src.contains(label) || src.contains(oldToken);
    }).toList();
  }

  void _resetForm() {
    _qtyCtrl.clear();
    _priceCtrl.clear();
    _saleCtrl.clear();
    _notesCtrl.clear();
    setState(() {
      _editingRoundId = null;
      _harvestDate = DateTime.now().toIso8601String().substring(0, 10);
      _saleDate = '';
      _qtyError = null;
      _unitError = null;
      _saleDateError = null;
    });
  }

  Future<void> _saveRound() async {
    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final qtyErr = qty <= 0 ? 'Enter qty > 0' : null;
    final unitErr = _selectedUnit.trim().isEmpty ? 'Select unit' : null;
    final dateErr = (_saleDate.isNotEmpty && _saleDate.compareTo(_harvestDate) < 0)
        ? 'Sale Date must be on or after Harvest Date.'
        : null;

    if (qtyErr != null || unitErr != null || dateErr != null) {
      setState(() {
        _qtyError = qtyErr;
        _unitError = unitErr;
        _saleDateError = dateErr;
      });
      return;
    }

    setState(() {
      _saving = true;
      _qtyError = null;
      _unitError = null;
      _saleDateError = null;
    });

    try {
      final payload = {
        'roundNo': _editingRoundId != null
            ? (_rounds.firstWhere((r) => r['id']?.toString() == _editingRoundId, orElse: () => {})['roundNo'] ?? _rounds.length + 1)
            : _rounds.length + 1,
        'harvestDate': _harvestDate,
        'saleDate': _saleDate.isEmpty ? null : _saleDate,
        'quantity': qty,
        'unit': _selectedUnit,
        'climberWage': 0,
        'saleAmount': double.tryParse(_saleCtrl.text.trim()) ?? 0,
        'notes': _notesCtrl.text.trim(),
      };
      final dio = ref.read(dioProvider);
      if (_editingRoundId != null) {
        await dio.put('/v1/crop-cycles/$_cycleId/rounds/$_editingRoundId', data: payload);
      } else {
        await dio.post('/v1/crop-cycles/$_cycleId/rounds', data: payload);
      }
      _resetForm();
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save round: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addSaleDate(Map<String, dynamic> r) async {
    final hDate = (r['harvestDate'] ?? _harvestDate).toString();
    final minDate = DateTime.tryParse(hDate.substring(0, hDate.length.clamp(0, 10))) ?? DateTime(2000);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.isBefore(minDate) ? minDate : now,
      firstDate: minDate,
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final pickedStr = picked.toIso8601String().substring(0, 10);
    await ref.read(dioProvider).put(
      '/v1/crop-cycles/$_cycleId/rounds/${r['id']}',
      data: {
        'roundNo': r['roundNo'] ?? 1,
        'harvestDate': hDate,
        'saleDate': pickedStr,
        'quantity': r['quantity'],
        'unit': r['unit'] ?? _selectedUnit,
        'climberWage': r['climberWage'] ?? 0,
        'saleAmount': r['saleAmount'] ?? 0,
        'notes': r['notes'] ?? '',
      },
    );
    await _loadData();
  }

  Future<void> _deleteRound(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(ctx).tr('i18n_delete_round_q')),
        content: Text('${_formatDate((r['harvestDate'] ?? '').toString())} · ${r['quantity']} ${r['unit']}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.lightAccentCoral),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(dioProvider).delete('/v1/crop-cycles/$_cycleId/rounds/${r['id']}');
      await _loadData();
    }
  }

  void _showPaymentsDialog(Map<String, dynamic> r, List<Map<String, dynamic>> payments) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Payments · ${_roundLabel(r)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: payments.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = payments[i];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(formatInr(num.tryParse('${p['amount'] ?? 0}')), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${p['date'] ?? ''}${(p['receivedFrom'] ?? '').toString().isNotEmpty ? ' · ${p['receivedFrom']}' : ''}'),
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx).tr('i18n_close'))),
        ],
      ),
    );
  }

  Widget _dateField(String label, String value, ValueChanged<String> onPicked, {DateTime? minDate}) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final floor = minDate ?? DateTime(1990);
        final init = DateTime.tryParse(value);
        final picked = await showDatePicker(
          context: context,
          initialDate: (init != null && !init.isBefore(floor)) ? init : (DateTime.now().isBefore(floor) ? floor : DateTime.now()),
          firstDate: floor,
          lastDate: DateTime(2100),
        );
        if (picked != null) onPicked(picked.toIso8601String().substring(0, 10));
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 17),
        ),
        child: Text(
          value.isEmpty ? 'Optional' : value,
          style: TextStyle(
            fontSize: 13.5,
            color: value.isEmpty ? AppColors.lightTextMuted : null,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.white;
    final border = isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    final visibleRounds = _rounds.take(_visibleCount).toList();
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final r in visibleRounds) {
      grouped.putIfAbsent(_monthKey(r), () => []).add(r);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Harvest Rounds — $_cropName',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (_visibleCount < _rounds.length &&
                  n.metrics.pixels >= n.metrics.maxScrollExtent - 100) {
                setState(() => _visibleCount += 20);
              }
              return false;
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).viewPadding.bottom + 24,
              ),
              children: [
                // Form
                Row(
                  children: [
                    Expanded(
                      child: _dateField(
                        'Harvest Date *',
                        _harvestDate,
                        (v) => setState(() => _harvestDate = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _dateField(
                        'Sale Date (opt)',
                        _saleDate,
                        (v) => setState(() {
                          _saleDate = v;
                          _saleDateError = null;
                        }),
                        minDate: DateTime.tryParse(_harvestDate),
                      ),
                    ),
                  ],
                ),
                if (_saleDateError != null) ...[
                  const SizedBox(height: 4),
                  Text(_saleDateError!, style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626))),
                ],
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) {
                          if (_qtyError != null) setState(() => _qtyError = null);
                          _recalcSale();
                        },
                        decoration: InputDecoration(labelText: AppLocalizations.of(context).tr('i18n_qty_req'), errorText: _qtyError),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _unitOptions.contains(_selectedUnit) ? _selectedUnit : null,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: AppLocalizations.of(context).tr('i18n_unit_req'), errorText: _unitError),
                        items: _unitOptions
                            .map((u) => DropdownMenuItem(value: u, child: Text(u, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setState(() {
                          _selectedUnit = v ?? '';
                          _unitError = null;
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => _recalcSale(),
                        decoration: const InputDecoration(labelText: 'Price / unit'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _saleCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Sale ₹'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_editingRoundId != null) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _resetForm,
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: _saving ? null : _saveRound,
                        style: ElevatedButton.styleFrom(backgroundColor: primary),
                        icon: _saving
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.add_rounded, size: 18),
                        label: Text(_editingRoundId != null ? 'Save Round' : 'Log'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Month-Grouped Timeline Rounds List
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_rounds.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text('No harvest rounds recorded yet.', style: TextStyle(color: muted)),
                    ),
                  )
                else ...[
                  for (final entry in grouped.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: primary, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${entry.key} (${entry.value.length})',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...entry.value.map((r) {
                      final qty = double.tryParse('${r['quantity'] ?? 0}') ?? 0;
                      final unit = (r['unit'] ?? '').toString();
                      final saleAmt = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
                      final rate = qty > 0 && saleAmt > 0 ? saleAmt / qty : 0.0;
                      final payments = _matchedPayments(r);
                      final received = payments.fold<double>(
                        0,
                        (s, p) => s + ((p['amount'] as num?)?.toDouble() ?? 0),
                      );
                      final balance = (saleAmt - received) > 0 ? (saleAmt - received) : 0.0;
                      final isPaid = saleAmt > 0 && balance <= 0.01;
                      final sDate = (r['saleDate'] ?? '').toString();
                      final notes = (r['notes'] ?? '').toString().trim();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  _formatDate((r['harvestDate'] ?? '').toString()),
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink),
                                ),
                                Text(
                                  '— ${formatNum1(qty)} $unit${rate > 0 ? ' (@ ₹${formatNum1(rate)}/$unit)' : ''} · Sale ${formatInr(saleAmt)}',
                                  style: TextStyle(fontSize: 12, color: muted),
                                ),
                                if (sDate.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE0F2FE),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFF7DD3FC)),
                                    ),
                                    child: Text(
                                      'Sold: ${_formatDate(sDate)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0369A1),
                                      ),
                                    ),
                                  ),
                                if (isPaid)
                                  const Text(
                                    '· Paid',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                                  )
                                else if (balance > 0.01)
                                  Text(
                                    '· Balance: ${formatInr(balance)}',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFD97706)),
                                  ),
                              ],
                            ),
                            if (notes.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(notes, style: TextStyle(fontSize: 11.5, color: muted)),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (payments.isNotEmpty)
                                  InkWell(
                                    onTap: () => _showPaymentsDialog(r, payments),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEBF3FD),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'Payments (${payments.length})',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1423C8)),
                                      ),
                                    ),
                                  ),
                                if (sDate.isEmpty)
                                  InkWell(
                                    onTap: () => _addSaleDate(r),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        '+ Add Sale Date',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB45309)),
                                      ),
                                    ),
                                  ),
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _editingRoundId = r['id']?.toString();
                                      _harvestDate = (r['harvestDate'] ?? _harvestDate).toString().substring(0, (r['harvestDate'] ?? _harvestDate).toString().length.clamp(0, 10));
                                      _saleDate = sDate.isNotEmpty ? sDate.substring(0, sDate.length.clamp(0, 10)) : '';
                                      _qtyCtrl.text = '${r['quantity'] ?? ''}';
                                      _selectedUnit = _unitOptions.contains(unit) ? unit : _selectedUnit;
                                      _priceCtrl.text = rate > 0 ? formatNum1(rate) : '';
                                      _saleCtrl.text = '${r['saleAmount'] ?? ''}';
                                      _notesCtrl.text = notes;
                                    });
                                  },
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('Edit', style: TextStyle(fontSize: 11.5)),
                                ),
                                TextButton(
                                  onPressed: () => _deleteRound(r),
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFFDC2626),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('Delete', style: TextStyle(fontSize: 11.5)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  if (_visibleCount < _rounds.length)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
