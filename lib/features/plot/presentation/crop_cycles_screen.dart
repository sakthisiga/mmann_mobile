import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mmann_mobile/core/localization/app_localizations.dart';
import 'package:mmann_mobile/core/network/dio_client.dart';
import 'package:mmann_mobile/features/settings/state/autocomplete_settings_provider.dart';
import 'package:mmann_mobile/core/widgets/circle_add_button.dart';
import 'package:mmann_mobile/features/farm/state/farm_notifier.dart';
import 'package:mmann_mobile/features/plot/presentation/harvest_rounds_sheet.dart';
import 'package:mmann_mobile/features/plot/state/plot_notifier.dart';

class CropCyclesScreen extends ConsumerStatefulWidget {
  const CropCyclesScreen({super.key});

  /// Opens the Harvest Rounds bottom sheet directly for any crop cycle.
  static Future<void> showRoundsSheetFor(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> cycle,
  ) =>
      _CropCyclesScreenState._openRoundsSheet(context, ref, cycle);

  @override
  ConsumerState<CropCyclesScreen> createState() => _CropCyclesScreenState();
}

class _CropCyclesScreenState extends ConsumerState<CropCyclesScreen> {
  List<Map<String, dynamic>> _cycles = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCycles());
  }

  Future<void> _loadCycles() async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    setState(() => _loading = true);
    try {
      final resp = await ref.read(dioProvider).get('/v1/farms/$farmId/crop-cycles');
      if (mounted) {
        setState(() {
          _cycles = (resp.data as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load crop cycles: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteCycle(String id) async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    if (farmId == null) return;
    await ref.read(dioProvider).delete('/v1/farms/$farmId/crop-cycles/$id');
    setState(() => _cycles.removeWhere((c) => c['id'] == id));
  }

  Future<void> _showAddCycleDialog() async {
    final farmId = ref.read(farmNotifierProvider).activeFarm?.id;
    final plots = ref.read(plotNotifierProvider).plotsForFarm(farmId);
    if (farmId == null || plots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a plot first.')),
      );
      return;
    }

    String selectedPlotId = plots.first.id;
    String cropType = 'plantation_perennial';
    String seasonTag = 'perennial';
    String selectedCropName = '';
    String selectedParentCycleId = '';
    String startDate = DateTime.now().toIso8601String().substring(0, 10);
    String? cropError;
    List<String> cropOptions = [];
    try {
      final items = await ref.read(autocompleteSettingsProvider.notifier).load();
      cropOptions = items
          .where((i) => i['section'] == 'harvest_log' && i['fieldKey'] == 'crop')
          .map((i) => (i['value'] ?? '').toString())
          .where((v) => v.isNotEmpty)
          .toList();
    } catch (_) {}
    if (!mounted) return;
    final varietyCtrl = TextEditingController();
    final standingCtrl = TextEditingController(text: '0');
    final bearingCtrl = TextEditingController(text: '0');
    final juvenileCtrl = TextEditingController(text: '0');
    final spacingCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final parentCandidates = _cycles
              .where((c) => c['plotId'] == selectedPlotId)
              .toList();
          return AlertDialog(
            title: Text(
              AppLocalizations.of(ctx).tr('i18n_add_crop_cycle'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedPlotId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_plot')),
                    items: plots
                        .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDlgState(() {
                          selectedPlotId = v;
                          selectedParentCycleId = '';
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: cropOptions.contains(selectedCropName) && selectedCropName.isNotEmpty
                        ? selectedCropName
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Crop Name *',
                      hintText: 'Select Crop *',
                      errorText: cropError,
                    ),
                    items: cropOptions
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setDlgState(() {
                      selectedCropName = v ?? '';
                      if (cropError != null && selectedCropName.isNotEmpty) {
                        cropError = null;
                      }
                    }),
                  ),
                  if (cropOptions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'No crops in Settings (Harvest Log → Crop).',
                        style: TextStyle(fontSize: 11, color: Color(0xFFD97706)),
                      ),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: cropType,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Track Type'),
                    items: const [
                      DropdownMenuItem(
                        value: 'plantation_perennial',
                        child: Text('Perennial Plantation (Tree Census)', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'seasonal_crop',
                        child: Text('Seasonal Crop', overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => cropType = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: varietyCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Variety',
                      hintText: 'e.g. West Coast Tall, BPT 5204',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: seasonTag,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Season'),
                    items: const [
                      DropdownMenuItem(value: 'perennial', child: Text('Perennial (All Year)')),
                      DropdownMenuItem(value: 'kuruvai', child: Text('Kuruvai')),
                      DropdownMenuItem(value: 'samba', child: Text('Samba')),
                      DropdownMenuItem(value: 'thaladi', child: Text('Thaladi')),
                      DropdownMenuItem(value: 'mungaru', child: Text('Mungaru')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => seasonTag = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.tryParse(startDate) ?? DateTime.now(),
                        firstDate: DateTime(1990),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDlgState(() => startDate = picked.toIso8601String().substring(0, 10));
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Start Date',
                        suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                      ),
                      child: Text(
                        startDate,
                        style: Theme.of(ctx).textTheme.bodyLarge,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: parentCandidates.any((c) => c['id'].toString() == selectedParentCycleId)
                        ? selectedParentCycleId
                        : '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Intercrop Parent'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Primary Crop (No Parent)'),
                      ),
                      ...parentCandidates.map(
                        (c) => DropdownMenuItem(
                          value: c['id'].toString(),
                          child: Text(
                            (c['cropName'] ?? '').toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDlgState(() => selectedParentCycleId = v ?? ''),
                  ),
                  if (cropType == 'plantation_perennial') ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: standingCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_total_trees')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: bearingCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_yielding_trees')),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: juvenileCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: AppLocalizations.of(ctx).tr('i18n_young_saplings')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: spacingCtrl,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(ctx).tr('i18n_spacing_ft'),
                              hintText: 'e.g. 25×25 ft',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(ctx).tr('cancel'))),
              ElevatedButton(
                onPressed: () {
                  if (selectedCropName.trim().isEmpty) {
                    setDlgState(() => cropError = 'Please select a crop.');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: Text(AppLocalizations.of(ctx).tr('i18n_save_cycle')),
              ),
            ],
          );
        },
      ),
    );

    if (saved == true && selectedCropName.trim().isNotEmpty) {
      final resp = await ref.read(dioProvider).post('/v1/farms/$farmId/crop-cycles', data: {
        'plotId': selectedPlotId,
        'parentCycleId': selectedParentCycleId.isEmpty ? null : selectedParentCycleId,
        'cropName': selectedCropName.trim(),
        'cropType': cropType,
        'variety': varietyCtrl.text.trim(),
        'seasonTag': seasonTag,
        'startDate': startDate,
        'standingTrees': int.tryParse(standingCtrl.text.trim()) ?? 0,
        'bearingTrees': int.tryParse(bearingCtrl.text.trim()) ?? 0,
        'juvenileTrees': int.tryParse(juvenileCtrl.text.trim()) ?? 0,
        'spacingFt': spacingCtrl.text.trim(),
      });
      setState(() => _cycles = [Map<String, dynamic>.from(resp.data), ..._cycles]);
    }
  }

  Future<void> _showRoundsSheet(Map<String, dynamic> cycle) =>
      _openRoundsSheet(context, ref, cycle);

  static Future<void> _openRoundsSheet(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> cycle,
  ) =>
      HarvestRoundsSheet.show(context, cycle);


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).tr('i18n_crops_and_cycles')),
        actions: [
          IconButton(onPressed: _loadCycles, icon: const Icon(Icons.refresh)),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: CircleAddButton(
                tooltip: 'Add Cycle',
                onTap: _showAddCycleDialog,
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _cycles.isEmpty
              ? const Center(child: Text('No crop cycles recorded yet.'))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 126,
                  ),
                  itemCount: _cycles.length,
                  itemBuilder: (ctx, i) {
                    final c = _cycles[i];
                    final isDark =
                        Theme.of(ctx).brightness == Brightness.dark;
                    final isPerennial = c['cropType'] == 'plantation_perennial';
                    final cropName = (c['cropName'] ?? '').toString();
                    final variety = (c['variety'] ?? '').toString().trim();
                    final standing = c['standingTrees'] ?? 0;
                    final bearing = c['bearingTrees'] ?? 0;
                    final seasonTag = (c['seasonTag'] ?? '').toString().trim();
                    final primary = isDark
                        ? const Color(0xFF4F6BFF)
                        : const Color(0xFF1423C8);
                    final ink = isDark
                        ? const Color(0xFFF4F5F7)
                        : const Color(0xFF0D0E12);
                    final muted = isDark
                        ? const Color(0xFF9CA3AF)
                        : const Color(0xFF6B7280);

                    return InkWell(
                      onTap: () => _showRoundsSheet(c),
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF161A22)
                              : Colors.white,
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
                            // Top two-tone statement (matches reference card)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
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
                                      onTap: () =>
                                          _deleteCycle(c['id'].toString()),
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
                                  const SizedBox(height: 4),
                                  Text(
                                    variety,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Bottom label + bold figure + Rounds action
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isPerennial
                                      ? 'Perennial · Trees'
                                      : 'Seasonal Cycle',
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
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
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
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
