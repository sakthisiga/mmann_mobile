import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../document/presentation/documents_screen.dart';
import '../../plot/data/plot_model.dart';
import '../../plot/presentation/crop_cycles_screen.dart';
import '../../plot/presentation/plot_detail_sheet.dart';
import '../../plot/presentation/plots_screen.dart';
import '../data/farm_model.dart';

class ActiveFarmOverviewCard extends ConsumerStatefulWidget {
  final Farm farm;
  final List<PlotModel> plots;
  final VoidCallback onOpenActivityLog;

  const ActiveFarmOverviewCard({
    super.key,
    required this.farm,
    required this.plots,
    required this.onOpenActivityLog,
  });

  @override
  ConsumerState<ActiveFarmOverviewCard> createState() =>
      _ActiveFarmOverviewCardState();
}

class _ActiveFarmOverviewCardState
    extends ConsumerState<ActiveFarmOverviewCard> {
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  bool _loading = false;
  List<Map<String, dynamic>> _recentActivities = [];
  List<Map<String, dynamic>> _recentRounds = [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void didUpdateWidget(covariant ActiveFarmOverviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.farm.id != widget.farm.id ||
        oldWidget.plots.length != widget.plots.length) {
      _loadRecent();
    }
  }

  String _formatDate(dynamic raw) {
    final s = (raw ?? '').toString();
    if (s.length < 10) return s;
    final dt = DateTime.tryParse(s.substring(0, 10));
    if (dt == null) return s;
    return '${dt.day.toString().padLeft(2, '0')}-${_months[dt.month - 1]}-${dt.year}';
  }

  Future<void> _loadRecent() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final dio = ref.read(dioProvider);
    final opts = Options(extra: {'skipGlobalLoader': true});

    try {
      final actFuture = Future.wait(widget.plots.map((p) async {
        try {
          final res = await dio.get('/v1/plots/${p.id}/activities', options: opts);
          if (res.data is Map && res.data['irrigation'] is List) {
            return (res.data['irrigation'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
        } catch (_) {}
        return <Map<String, dynamic>>[];
      }));

      final cyclesFuture = dio
          .get('/v1/farms/${widget.farm.id}/crop-cycles', options: opts)
          .then((r) => r.data is List ? r.data as List : const [])
          .catchError((_) => const []);

      final phase1 = await Future.wait([actFuture, cyclesFuture]);
      final allActs = <Map<String, dynamic>>[];
      for (final list in (phase1[0] as List<List<Map<String, dynamic>>>)) {
        allActs.addAll(list);
      }
      allActs.sort((a, b) =>
          (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()));

      final cycles = phase1[1];
      final roundLists = await Future.wait(cycles.map((c) async {
        final cid = (c is Map ? c['id'] : null)?.toString() ?? '';
        if (cid.isEmpty) return <Map<String, dynamic>>[];
        try {
          final rRes = await dio.get('/v1/crop-cycles/$cid/rounds', options: opts);
          if (rRes.data is List) {
            return (rRes.data as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
        } catch (_) {}
        return <Map<String, dynamic>>[];
      }));

      final allRounds = <Map<String, dynamic>>[];
      for (final list in roundLists) {
        allRounds.addAll(list);
      }
      allRounds.sort((a, b) => (b['harvestDate'] ?? '')
          .toString()
          .compareTo((a['harvestDate'] ?? '').toString()));

      if (mounted) {
        setState(() {
          _recentActivities = allActs.take(3).toList();
          _recentRounds = allRounds.take(3).toList();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final farm = widget.farm;
    final plots = widget.plots;

    final cardBg = isDark ? AppColors.darkSurface : AppColors.white;
    final border = isDark ? AppColors.darkCardBorder : const Color(0xFFE2E8F0);
    final innerBorder = isDark ? AppColors.darkBorder : const Color(0xFFE8ECF2);
    final ink = isDark ? AppColors.darkTextPrimary : const Color(0xFF0F172A);
    final muted = isDark ? AppColors.darkTextSecondary : const Color(0xFF64748B);
    final indigo = isDark ? AppColors.darkPrimary : const Color(0xFF4F46E5);

    final unit = loc.translateUnit(farm.enteredUnit);
    final areaText = farm.enteredArea != null
        ? '${formatNum1(farm.enteredArea!)} $unit'
        : '0 $unit';

    final locParts = <String>[
      if (farm.village != null && farm.village!.isNotEmpty) farm.village!,
      if (farm.district != null && farm.district!.isNotEmpty) farm.district!,
    ];
    String locationText = locParts.isNotEmpty
        ? locParts.join(', ')
        : loc.tr('south_india');
    if (farm.pincode != null && farm.pincode!.isNotEmpty) {
      locationText = '$locationText · PIN ${farm.pincode}';
    }

    final ownedCount = plots.where((p) => p.tenure.tenureType == 'owned').length;
    final leasedCount = plots.length - ownedCount;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top multi-color gradient ribbon matching Web dashboard
          Container(
            height: 5,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF10B981),
                  Color(0xFF06B6D4),
                  Color(0xFF6366F1),
                  Color(0xFFF59E0B),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: circular emerald badge + Farm Name + Purple area pill + Location
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF0D9488)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Icon(
                        Icons.eco_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                farm.name,
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6366F1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  areaText,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(Icons.location_on_outlined,
                                  size: 13, color: muted),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  locationText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, color: muted),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Plots summary box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkBackground.withValues(alpha: 0.5)
                        : const Color(0xFFFAFBFD),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: innerBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.grid_view_rounded, size: 15, color: indigo),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$ownedCount ${loc.tr('i18n_owned_plots')} · $leasedCount ${loc.tr('i18n_leased_plots_short')}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const PlotsScreen()),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 2),
                              child: Text(
                                '${plots.length} ${loc.tr('i18n_plots_suffix')} →',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: indigo,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (plots.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: plots.map((p) {
                            final pUnit = p.enteredUnit != null
                                ? loc.translateUnit(p.enteredUnit!)
                                : loc.tr('unit_cent');
                            final pArea = p.enteredArea != null
                                ? '${p.enteredArea} $pUnit'
                                : '';
                            return InkWell(
                              onTap: () => PlotDetailSheet.show(context, p),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? indigo.withValues(alpha: 0.18)
                                      : const Color(0xFFEEF2FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  pArea.isNotEmpty
                                      ? '${p.name} · $pArea'
                                      : p.name,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: indigo,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Recent Activities box (Activity Logs + Harvest Rounds)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkBackground.withValues(alpha: 0.5)
                        : const Color(0xFFFAFBFD),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: innerBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            loc.tr('i18n_recent_activities'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: ink,
                            ),
                          ),
                          InkWell(
                            onTap: widget.onOpenActivityLog,
                            child: Text(
                              '${loc.tr('i18n_view_all')} →',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: indigo,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_loading &&
                          _recentActivities.isEmpty &&
                          _recentRounds.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      else ...[
                        // Activity Logs sub-section
                        Text(
                          loc.tr('i18n_activity_logs'),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: Color(0xFF0891B2),
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (_recentActivities.isEmpty)
                          Text(loc.tr('i18n_no_activity_logs'),
                              style: TextStyle(fontSize: 11, color: muted))
                        else
                          ..._recentActivities.map((a) {
                            final src = (a['source'] ?? a['activityType'] ?? '')
                                .toString();
                            final dur = (a['duration'] ?? '').toString();
                            final label =
                                dur.isNotEmpty ? '$src · $dur' : src;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '•  $label',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatDate(a['date']),
                                    style:
                                        TextStyle(fontSize: 10.5, color: muted),
                                  ),
                                ],
                              ),
                            );
                          }),
                        const SizedBox(height: 10),
                        // Harvest Rounds sub-section
                        Text(
                          loc.tr('i18n_harvest_rounds'),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: Color(0xFF059669),
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (_recentRounds.isEmpty)
                          Text(loc.tr('i18n_no_harvest_rounds'),
                              style: TextStyle(fontSize: 11, color: muted))
                        else
                          ..._recentRounds.map((r) {
                            final qty = r['quantity'] ?? 0;
                            final rUnit = (r['unit'] ?? '').toString();
                            final sale =
                                double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
                            final label =
                                '$qty $rUnit · ${formatInr(sale)}'.trim();
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '•  $label',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatDate(r['harvestDate']),
                                    style:
                                        TextStyle(fontSize: 10.5, color: muted),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Bottom 3 Action Pills matching Web dashboard
                Row(
                  children: [
                    Expanded(
                      child: _actionPill(
                        label: loc.tr('document_vault'),
                        icon: Icons.description_outlined,
                        bg: isDark
                            ? const Color(0xFF332610)
                            : const Color(0xFFFFFBEB),
                        borderColor: isDark
                            ? const Color(0xFF6B4F1D)
                            : const Color(0xFFFDE68A),
                        fg: isDark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFB45309),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const DocumentsScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionPill(
                        label: loc.tr('activity_log'),
                        icon: Icons.water_drop_outlined,
                        bg: isDark
                            ? const Color(0xFF0E2B33)
                            : const Color(0xFFECFEFF),
                        borderColor: isDark
                            ? const Color(0xFF1A5A6A)
                            : const Color(0xFFA5F3FC),
                        fg: isDark
                            ? const Color(0xFF22D3EE)
                            : const Color(0xFF0E7490),
                        onTap: widget.onOpenActivityLog,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionPill(
                        label: loc.tr('i18n_harvest_yield'),
                        icon: Icons.eco_outlined,
                        bg: isDark
                            ? const Color(0xFF0F2D22)
                            : const Color(0xFFECFDF5),
                        borderColor: isDark
                            ? const Color(0xFF1D6249)
                            : const Color(0xFFA7F3D0),
                        fg: isDark
                            ? const Color(0xFF34D399)
                            : const Color(0xFF047857),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const CropCyclesScreen()),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionPill({
    required String label,
    required IconData icon,
    required Color bg,
    required Color borderColor,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13.5, color: fg),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
