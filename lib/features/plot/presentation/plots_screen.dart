import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/circle_add_button.dart';
import '../../farm/state/farm_notifier.dart';
import '../data/plot_model.dart';
import '../state/plot_notifier.dart';
import 'add_plot_modal.dart';
import 'plot_detail_sheet.dart';

class PlotsScreen extends ConsumerWidget {
  const PlotsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = AppLocalizations(ref.watch(localeProvider));
    final farmState = ref.watch(farmNotifierProvider);
    final plotState = ref.watch(plotNotifierProvider);
    final activeFarm = farmState.activeFarm;
    final plots = plotState.plotsForFarm(activeFarm?.id);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          loc.tr('plots_page_title'),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: CircleAddButton(
                tooltip: loc.tr('add_plot'),
                onTap: () => AddPlotModal.show(context),
              ),
            ),
          ),
        ],
      ),
      body: plots.isEmpty
          ? ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : AppColors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark
                          ? AppColors.darkCardBorder
                          : AppColors.lightCardBorder,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.grid_view_rounded,
                        size: 42,
                        color: isDark
                            ? AppColors.darkPrimary
                            : AppColors.lightPrimary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        loc.tr('no_plots_configured'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        loc.tr('add_plot_hint'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              itemCount: plots.length,
              itemBuilder: (ctx, idx) => _buildPlotCard(
                ctx,
                ref,
                plots[idx],
                idx,
                loc,
                isDark,
              ),
            ),
    );
  }

  Widget _buildPlotCard(
    BuildContext context,
    WidgetRef ref,
    PlotModel plot,
    int index,
    AppLocalizations loc,
    bool isDark,
  ) {
    final unit = plot.enteredUnit != null
        ? loc.translateUnit(plot.enteredUnit!)
        : loc.tr('unit_cent');
    final tenureKey = 'tenure_${plot.tenure.tenureType}';
    const headerGradients = <List<Color>>[
      [Color(0xFF1423C8), Color(0xFF93C5FD)], // Royal Cobalt -> Sky
      [Color(0xFF059669), Color(0xFF6EE7B7)], // Emerald -> Mint
      [Color(0xFFD97706), Color(0xFFFCD34D)], // Amber -> Gold
      [Color(0xFF7C3AED), Color(0xFFC4B5FD)], // Violet -> Lavender
      [Color(0xFF0D9488), Color(0xFF5EEAD4)], // Teal -> Aqua
      [Color(0xFFE11D48), Color(0xFFFDA4AF)], // Rose -> Soft Pink
    ];
    final grad = headerGradients[index % headerGradients.length];
    final accentColor = grad.first;

    return GestureDetector(
      onTap: () => PlotDetailSheet.show(context, plot),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 5,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: grad),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          plot.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                            onPressed: () =>
                                AddPlotModal.show(context, plotToEdit: plot),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.lightAccentCoral,
                            ),
                            onPressed: () => ref
                                .read(plotNotifierProvider.notifier)
                                .deletePlot(plot.id),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _chip(loc.tr(tenureKey), accentColor, isDark),
                      if (plot.surveyNumber != null &&
                          plot.surveyNumber!.isNotEmpty)
                        _chip(
                          '${loc.tr('survey_number')}: ${plot.surveyNumber}${plot.subDivisionNumber != null && plot.subDivisionNumber!.isNotEmpty ? '/${plot.subDivisionNumber}' : ''}',
                          accentColor,
                          isDark,
                        ),
                      if (plot.pattaNumber != null &&
                          plot.pattaNumber!.isNotEmpty)
                        _chip(
                          '${loc.tr('patta_number')}: ${plot.pattaNumber}',
                          accentColor,
                          isDark,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    [
                      if (plot.soilType != null)
                        loc.tr('soil_${plot.soilType}'),
                      if (plot.irrigationSource != null &&
                          plot.irrigationSource!.isNotEmpty)
                        plot.irrigationSource!
                            .split(',')
                            .map((s) => loc.tr('irr_${s.trim()}'))
                            .join(', '),
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: isDark ? 0.22 : 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${plot.enteredArea ?? 0} $unit (${((plot.areaSqm ?? 0) / 40.4686).toStringAsFixed(2)} ${loc.translateUnit('cent')} · ${((plot.areaSqm ?? 0) * 10.76391).toStringAsFixed(0)} sq ft)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.20 : 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

