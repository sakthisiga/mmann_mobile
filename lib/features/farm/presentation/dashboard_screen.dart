import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_provider.dart';
import '../../auth/presentation/edit_profile_sheet.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../auth/presentation/phone_login_screen.dart';
import '../../auth/state/auth_notifier.dart';
import '../../document/presentation/add_document_modal.dart';
import '../../document/presentation/documents_screen.dart';
import '../../document/state/document_notifier.dart';
import '../../plot/presentation/add_plot_modal.dart';
import '../../plot/presentation/plot_detail_sheet.dart';
import '../../plot/presentation/plots_screen.dart';
import '../../plot/state/plot_notifier.dart';
import '../state/farm_notifier.dart';
import 'add_farm_modal.dart';
import 'farm_map_screen.dart';
import '../../plot/presentation/crop_cycles_screen.dart';
import '../../finance/presentation/common_finance_screen.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../calendar/presentation/today_events_dialog.dart';
import 'portfolio_analytics_widget.dart';
import 'farm_switcher_widget.dart';
import 'active_farm_overview_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(farmNotifierProvider.notifier).loadFarms();
      ref.read(plotNotifierProvider.notifier).loadPlots();
      ref.read(documentNotifierProvider.notifier).loadDocuments();
      TodayEventsPopup.checkAndShow(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final farmState = ref.watch(farmNotifierProvider);
    final plotState = ref.watch(plotNotifierProvider);
    final activeFarm = farmState.activeFarm;
    final activeFarmPlots = plotState.plotsForFarm(activeFarm?.id);
    final currentLocale = ref.watch(localeProvider);
    final loc = AppLocalizations(currentLocale);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final user = authState.currentUser;
    final farmerName = user?.displayName ?? loc.tr('farmer');

    return Scaffold(
      key: _scaffoldKey,
      drawer: _buildAppDrawer(
        context,
        isDark: isDark,
        loc: loc,
        farmerName: farmerName,
        mobile: user?.mobile ?? '',
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(
            left: 18,
            right: 18,
            top: 12,
            bottom: 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Navigation Bar (Minimalist Fintech Style)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => _scaffoldKey.currentState?.openDrawer(),
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark ? AppColors.darkSurface : AppColors.white,
                            border: Border.all(
                              color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
                            ),
                          ),
                          child: Icon(
                            Icons.menu_rounded,
                            size: 20,
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const FarmSwitcherWidget(),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Outlined circular secondary button (theme toggle)
                      InkWell(
                        onTap: () => ref
                            .read(themeModeProvider.notifier)
                            .toggleDarkLight(isDark),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? AppColors.darkSurface
                                : AppColors.white,
                            border: Border.all(
                              color: isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder,
                            ),
                          ),
                          child: Icon(
                            isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_outlined,
                            size: 18,
                            color: isDark
                                ? const Color(0xFFFBBF24)
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => _showProfileMenu(context),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? AppColors.darkPrimarySoft
                                : AppColors.lightPrimarySoft,
                            border: Border.all(
                              color: isDark
                                  ? AppColors.darkPrimary
                                  : AppColors.lightPrimary.withValues(alpha: 0.25),
                              width: 1.2,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              farmerName.isNotEmpty
                                  ? farmerName[0].toUpperCase()
                                  : 'F',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: isDark
                                    ? AppColors.darkPrimary
                                    : AppColors.lightPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 22),
              // Two-tone Fintech Display Headline
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.tr('operations'),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.4,
                            height: 1.15,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${farmState.farmsList.length} ${loc.tr('active_holdings')}',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.3,
                            height: 1.18,
                            color: isDark
                                ? AppColors.darkTextMuted
                                : AppColors.lightTextMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => FarmSwitcherWidget.showSheet(context, ref),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? AppColors.darkSurface
                            : AppColors.white,
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkCardBorder
                              : AppColors.lightCardBorder,
                        ),
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
                  // 3 Stat Metric Cards (Multi-color themed)
                  Row(
                    children: [
                      // Stat 1: Total Farms (Emerald - tappable to open Farm Switcher)
                      Expanded(
                        child: InkWell(
                          onTap: () => FarmSwitcherWidget.showSheet(context, ref),
                          borderRadius: BorderRadius.circular(20),
                          child: _buildMetricCard(
                            context,
                            value: '${farmState.farmsList.length}',
                            label: loc.tr('active_farms'),
                            accentColor: AppColors.lightPrimary,
                            isDark: isDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Stat 2: Total Cultivable Area
                      Expanded(
                        child: _buildMetricCard(
                          context,
                          value: farmState.totalCultivableAcres.toStringAsFixed(1),
                          label: loc.tr('acres_total'),
                          accentColor: AppColors.navDark,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Stat 3: Active Plots
                      Expanded(
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PlotsScreen(),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(20),
                          child: _buildMetricCard(
                            context,
                            value: '${activeFarmPlots.length}',
                            label: loc.tr('active_plots'),
                            accentColor: const Color(0xFF4F6BFF),
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // 2 Quick Navigation Cards
                  Row(
                    children: [
                      // Farm Map
                      Expanded(
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const FarmMapScreen(),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(20),
                          child: _buildMetricCard(
                            context,
                            value: '🗺️',
                            label: loc.tr('farm_map'),
                            accentColor: AppColors.lightPrimary,
                            isDark: isDark,
                            isHorizontal: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Crops & Cycles
                      Expanded(
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const CropCyclesScreen(),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(20),
                          child: _buildMetricCard(
                            context,
                            value: '🌱',
                            label: loc.tr('crop_cycles'),
                            accentColor: AppColors.navDark,
                            isDark: isDark,
                            isHorizontal: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  // Active Farm Card Header
                  Text(
                    loc.tr('active_farms_header'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (activeFarm != null)
                    ActiveFarmOverviewCard(
                      farm: activeFarm,
                      plots: activeFarmPlots,
                      onOpenActivityLog: () => _openPlotTab(
                        context,
                        activeFarmPlots,
                        2,
                        loc.tr('activity_log'),
                      ),
                    )
                  else
                    _buildEmptyFarmsCard(context, isDark: isDark, loc: loc),
                  const PortfolioAnalyticsWidget(),
                ],
              ),
            ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.white,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? AppColors.darkCardBorder
                  : AppColors.lightCardBorder,
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            _buildBottomNavItem(
              icon: Icons.home_rounded,
              label: loc.tr('dashboard'),
              isActive: true,
              isDark: isDark,
              onTap: () {},
            ),
            _buildBottomNavItem(
              icon: Icons.grid_view_outlined,
              label: loc.tr('plots'),
              isActive: false,
              isDark: isDark,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PlotsScreen()),
              ),
            ),
            _buildBottomNavItem(
              icon: Icons.account_balance_wallet_outlined,
              label: loc.tr('common_finance'),
              isActive: false,
              isDark: isDark,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CommonFinanceScreen()),
              ),
            ),
            _buildBottomNavItem(
              icon: Icons.calendar_month_outlined,
              label: loc.tr('calendar'),
              isActive: false,
              isDark: isDark,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GlobalCalendarScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNavItem({
    required IconData icon,
    required String label,
    required bool isActive,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final color = isActive
        ? (isDark ? AppColors.white : AppColors.lightTextPrimary)
        : (isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppDrawer(
    BuildContext context, {
    required bool isDark,
    required AppLocalizations loc,
    required String farmerName,
    required String mobile,
  }) {
    final activeBg = isDark ? AppColors.darkPrimarySoft : AppColors.lightPrimarySoft;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final secondaryText = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    Widget navTile({
      required IconData icon,
      required String label,
      bool isActive = false,
      required VoidCallback onTap,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          tileColor: isActive ? activeBg : Colors.transparent,
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isActive
                  ? (isDark ? AppColors.darkPrimary : AppColors.lightPrimary)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 19,
              color: isActive ? AppColors.white : secondaryText,
            ),
          ),
          title: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive ? primaryText : secondaryText,
            ),
          ),
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
        ),
      );
    }

    return Drawer(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.white,
      child: SafeArea(
        child: Column(
          children: [
            // Brand + Farmer Header (Royal Cobalt Hero Card)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.tr('app_name'),
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          farmerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.lightPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (mobile.isNotEmpty)
                          Text(
                            mobile,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Main Navigation Items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  navTile(
                    icon: Icons.home_rounded,
                    label: loc.tr('dashboard'),
                    isActive: true,
                    onTap: () {},
                  ),
                  navTile(
                    icon: Icons.grid_view_rounded,
                    label: loc.tr('plots'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PlotsScreen()),
                    ),
                  ),
                  navTile(
                    icon: Icons.spa_rounded,
                    label: loc.tr('crop_cycles'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CropCyclesScreen()),
                    ),
                  ),
                  navTile(
                    icon: Icons.account_balance_wallet_rounded,
                    label: loc.tr('common_finance'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CommonFinanceScreen()),
                    ),
                  ),
                  navTile(
                    icon: Icons.calendar_month_rounded,
                    label: loc.tr('calendar'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const GlobalCalendarScreen()),
                    ),
                  ),
                  navTile(
                    icon: Icons.map_rounded,
                    label: loc.tr('farm_map'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FarmMapScreen()),
                    ),
                  ),
                  navTile(
                    icon: Icons.folder_rounded,
                    label: loc.tr('document_vault'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DocumentsScreen()),
                    ),
                  ),
                  navTile(
                    icon: Icons.settings_rounded,
                    label: loc.tr('settings'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
                    child: Text(
                      'QUICK ACTIONS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: secondaryText,
                      ),
                    ),
                  ),
                  navTile(
                    icon: Icons.add_home_work_rounded,
                    label: loc.tr('add_farm'),
                    onTap: () => AddFarmModal.show(context),
                  ),
                  navTile(
                    icon: Icons.add_box_rounded,
                    label: loc.tr('add_plot'),
                    onTap: () => AddPlotModal.show(context),
                  ),
                  navTile(
                    icon: Icons.upload_file_rounded,
                    label: loc.tr('upload_document'),
                    onTap: () => AddDocumentModal.show(context),
                  ),
                ],
              ),
            ),

            // Footer: Theme, Edit Profile, Logout
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: Icon(
                      isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                      size: 20,
                      color: AppColors.lightPrimary,
                    ),
                    title: Text(
                      isDark ? 'Light Mode' : 'Dark Mode',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primaryText),
                    ),
                    onTap: () => ref.read(themeModeProvider.notifier).toggleDarkLight(isDark),
                  ),
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: Icon(Icons.person_outline_rounded, size: 20, color: secondaryText),
                    title: Text(
                      loc.tr('edit_profile_details'),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primaryText),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      EditProfileSheet.show(context);
                    },
                  ),
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: const Icon(Icons.logout_rounded, size: 20, color: AppColors.lightAccentCoral),
                    title: Text(
                      loc.tr('logout'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.lightAccentCoral,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      ref.read(authNotifierProvider.notifier).logout();
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const PhoneLoginScreen()),
                        (route) => false,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String value,
    required String label,
    required Color accentColor,
    required bool isDark,
    bool isHorizontal = false,
  }) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
          width: 1,
        ),
        boxShadow: !isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                )
              ]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: isHorizontal
            ? Row(
                children: [
                  Container(
                    width: 4,
                    height: 28,
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    value,
                    style: const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 4,
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildEmptyFarmsCard(
    BuildContext context, {
    required bool isDark,
    required AppLocalizations loc,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
          width: 1,
        ),
        boxShadow: !isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                )
              ]
            : null,
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: (isDark ? AppColors.darkPrimary : AppColors.lightPrimary)
                  .withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.landscape_rounded,
              size: 28,
              color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            loc.tr('no_farms_yet'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            loc.tr('add_first_farm_desc'),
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
    );
  }

  void _openPlotTab(
    BuildContext context,
    List<dynamic> plots,
    int tabIndex,
    String tabTitle,
  ) {
    if (plots.isEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PlotsScreen()),
      );
      return;
    }
    if (plots.length == 1) {
      PlotDetailSheet.show(context, plots.first, initialTabIndex: tabIndex);
      return;
    }
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                'Select Plot · $tabTitle',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: plots.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final p = plots[i];
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: Theme.of(ctx).dividerColor,
                      ),
                    ),
                    leading: const Icon(
                      Icons.grid_view_rounded,
                      color: AppColors.lightPrimary,
                    ),
                    title: Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.pop(ctx);
                      PlotDetailSheet.show(
                        context,
                        p,
                        initialTabIndex: tabIndex,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showProfileMenu(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.read(authNotifierProvider);
    final user = authState.currentUser;
    final org = authState.activeOrg;
    final mobile = user?.mobile ?? '';
    final role = org?.role ?? 'owner';

    const languages = [
      {'code': 'ta', 'native': 'தமிழ்', 'english': 'Tamil'},
      {'code': 'en', 'native': 'English', 'english': 'English'},
      {'code': 'te', 'native': 'తెలుగు', 'english': 'Telugu'},
      {'code': 'kn', 'native': 'ಕನ್ನಡ', 'english': 'Kannada'},
      {'code': 'ml', 'native': 'മലയാളം', 'english': 'Malayalam'},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (bottomCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final currentLang = ref.watch(localeProvider).languageCode;
            final loc = AppLocalizations(Locale(currentLang));
            final farmerName = user?.displayName ?? loc.tr('farmer');
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Handle pill
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[700] : Colors.grey[300],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // User Header
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? AppColors.darkPrimary.withValues(alpha: 0.25)
                                : AppColors.lightPrimary.withValues(alpha: 0.12),
                            border: Border.all(
                              color: isDark
                                  ? AppColors.darkPrimary
                                  : AppColors.lightPrimary,
                              width: 2,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              farmerName.isNotEmpty
                                  ? farmerName[0].toUpperCase()
                                  : 'F',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                                color: isDark
                                    ? AppColors.darkPrimary
                                    : AppColors.lightPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                farmerName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.white : AppColors.darkSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                mobile,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lightAccentMint.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: AppColors.lightAccentMint.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            role.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.lightAccentMint,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 10),

                    // Option to Edit Registration Details
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkBackground
                              : Colors.grey[100],
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                          child: Icon(Icons.edit_note_rounded, size: 22),
                        ),
                      ),
                      title: Text(
                        loc.tr('edit_profile_details'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        loc.tr('edit_profile_subtitle'),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.pop(bottomCtx);
                        EditProfileSheet.show(context);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.account_balance_wallet_outlined),
                      title: const Text('Common Finance'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.pop(bottomCtx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CommonFinanceScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(loc.tr('settings')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.pop(bottomCtx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 12),

                    // Theme / Appearance Selection
                    Row(
                      children: [
                        Icon(
                          isDark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          loc.tr('theme_appearance'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(ThemeMode.light);
                              setModalState(() {});
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: !isDark
                                    ? AppColors.lightPrimary.withValues(alpha: 0.12)
                                    : AppColors.darkBackground,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: !isDark
                                      ? AppColors.lightPrimary
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.light_mode_rounded,
                                    size: 16,
                                    color: !isDark
                                        ? AppColors.lightPrimary
                                        : AppColors.darkTextSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      loc.tr('light_mode'),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: !isDark
                                            ? AppColors.lightPrimary
                                            : AppColors.darkTextSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(ThemeMode.dark);
                              setModalState(() {});
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkPrimary.withValues(alpha: 0.25)
                                    : Colors.grey[100],
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDark
                                      ? AppColors.darkPrimary
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.dark_mode_rounded,
                                    size: 16,
                                    color: isDark
                                        ? AppColors.darkPrimary
                                        : AppColors.lightTextSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      loc.tr('dark_mode'),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? AppColors.darkPrimary
                                            : AppColors.lightTextSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const SizedBox(height: 12),

                    // Language Selection
                    Row(
                      children: [
                        const Icon(Icons.language_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          loc.tr('select_language'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: languages.map((lang) {
                        final isSelected = currentLang == lang['code'];
                        return InkWell(
                          onTap: () {
                            final chosenLang = lang['code']!;
                            ref
                                .read(localeProvider.notifier)
                                .setLocale(Locale(chosenLang));
                            setModalState(() {});
                            final currentUser = ref.read(authNotifierProvider).currentUser;
                            if (currentUser != null) {
                              ref.read(authNotifierProvider.notifier).updateProfile(
                                    displayName: currentUser.displayName ?? '',
                                    language: chosenLang,
                                  );
                            }
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (isDark
                                      ? AppColors.darkPrimary.withValues(alpha: 0.25)
                                      : AppColors.lightPrimary.withValues(alpha: 0.12))
                                  : (isDark
                                      ? AppColors.darkBackground
                                      : Colors.grey[100]),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? (isDark
                                        ? AppColors.darkPrimary
                                        : AppColors.lightPrimary)
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  lang['native']!,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    fontSize: 13,
                                    color: isSelected
                                        ? (isDark
                                            ? AppColors.darkPrimary
                                            : AppColors.lightPrimary)
                                        : (isDark
                                            ? AppColors.darkTextSecondary
                                            : AppColors.lightTextSecondary),
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 14,
                                    color: isDark
                                        ? AppColors.darkPrimary
                                        : AppColors.lightPrimary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const SizedBox(height: 10),

                    // Logout
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.lightAccentCoral.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.logout_rounded,
                            size: 20,
                            color: AppColors.lightAccentCoral,
                          ),
                        ),
                      ),
                      title: Text(
                        loc.tr('logout'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.lightAccentCoral,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(bottomCtx);
                        ref.read(authNotifierProvider.notifier).logout();
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (_) => const PhoneLoginScreen(),
                          ),
                          (route) => false,
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 18,
                              height: 18,
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (AppLocalizations.of(context).locale.languageCode == 'en')
                            Image.asset(
                              isDark
                                  ? 'assets/images/wordmark-light.png'
                                  : 'assets/images/wordmark-dark.png',
                              height: 10,
                              fit: BoxFit.contain,
                            )
                          else
                            Text(
                              AppLocalizations.of(context).tr('app_name'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.lightTextSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
