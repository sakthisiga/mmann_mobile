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
import 'portfolio_analytics_widget.dart';
import 'farm_switcher_widget.dart';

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
                      // Primary solid black circular "+" action button (reference signature)
                      InkWell(
                        onTap: () => AddPlotModal.show(context),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark ? AppColors.darkPrimary : AppColors.navDark,
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 20,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                  // Active Farm Card Header with Add Farm Action
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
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
                      TextButton.icon(
                        onPressed: () => AddFarmModal.show(context),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(
                          loc.tr('add_new_farm'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          visualDensity: VisualDensity.compact,
                          foregroundColor: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildActiveFarmHoldingCard(
                    context,
                    farm: activeFarm,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 24),
                  // Quick Actions Bar
                  Text(
                    loc.tr('quick_actions'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildQuickActionButton(
                        icon: Icons.description_rounded,
                        label: loc.tr('document_vault'),
                        color: AppColors.lightPrimary,
                        isDark: isDark,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const DocumentsScreen(),
                          ),
                        ),
                      ),
                      _buildQuickActionButton(
                        icon: Icons.event_note_rounded,
                        label: 'Activity',
                        color: AppColors.lightPrimary,
                        isDark: isDark,
                        onTap: () => _openPlotTab(
                          context,
                          activeFarmPlots,
                          2,
                          'Activity Log',
                        ),
                      ),
                      _buildQuickActionButton(
                        icon: Icons.trending_down_rounded,
                        label: 'Expenses',
                        color: AppColors.lightPrimary,
                        isDark: isDark,
                        onTap: () => _openPlotTab(
                          context,
                          activeFarmPlots,
                          3,
                          'Expenses',
                        ),
                      ),
                      _buildQuickActionButton(
                        icon: Icons.trending_up_rounded,
                        label: 'Income',
                        color: AppColors.lightPrimary,
                        isDark: isDark,
                        onTap: () => _openPlotTab(
                          context,
                          activeFarmPlots,
                          4,
                          'Income',
                        ),
                      ),
                    ],
                  ),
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
        child: SafeArea(
          top: false,
          child: BottomNavigationBar(
            currentIndex: 0,
            backgroundColor: Colors.transparent,
            elevation: 0,
            selectedItemColor:
                isDark ? AppColors.white : AppColors.lightTextPrimary,
            unselectedItemColor:
                isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
            type: BottomNavigationBarType.fixed,
            onTap: (index) {
              if (index == 1) {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PlotsScreen()),
                );
              } else if (index == 2) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const CommonFinanceScreen()),
                );
              } else if (index == 3) {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DocumentsScreen()),
                );
              }
            },
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.home_rounded),
                label: loc.tr('dashboard'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.grid_view_outlined),
                activeIcon: const Icon(Icons.grid_view_rounded),
                label: loc.tr('plots'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.account_balance_wallet_outlined),
                activeIcon: const Icon(Icons.account_balance_wallet_rounded),
                label: loc.tr('common_finance'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.folder_outlined),
                activeIcon: const Icon(Icons.folder_rounded),
                label: loc.tr('document_vault'),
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

  Widget _buildActiveFarmHoldingCard(
    BuildContext context, {
    required dynamic farm,
    required bool isDark,
  }) {
    final loc = AppLocalizations(ref.watch(localeProvider));

    if (farm == null) {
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
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => AddFarmModal.show(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                loc.tr('add_your_first_farm'),
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                elevation: 0,
              ),
            ),
          ],
        ),
      );
    }

    final name = farm.name;
    final locationParts = [
      if (farm.village != null && (farm.village as String).isNotEmpty) farm.village,
      if (farm.district != null && (farm.district as String).isNotEmpty) farm.district,
    ];
    final locationText = locationParts.isNotEmpty
        ? locationParts.join(', ')
        : loc.tr('south_india');
    final unit = farm.enteredUnit != null
        ? loc.translateUnit(farm.enteredUnit)
        : loc.tr('unit_acre');
    final area = farm.enteredArea != null
        ? '${farm.enteredArea} $unit'
        : '0 $unit';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Reference-style cobalt & sky blue top ribbon
          Container(
            height: 5,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF1423C8),
                  Color(0xFF4F6BFF),
                  Color(0xFFC5E2FA),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      locationText,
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 19,
                      color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                    ),
                    tooltip: loc.tr('edit_farm'),
                    onPressed: () => AddFarmModal.show(context, farmToEdit: farm),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: AppColors.lightAccentCoral,
                    ),
                    tooltip: loc.tr('delete_farm'),
                    onPressed: () => _confirmDeleteFarm(context, farm.id, farm.name, loc),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkAccentCoral.withValues(alpha: 0.18)
                          : AppColors.lightAccentCoral.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.lightAccentCoral,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          loc.tr('status_active'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? AppColors.darkAccentCoral
                                : AppColors.lightAccentCoral,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Plot Status Box (Tappable to open PlotsScreen / AddPlotModal)
          InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PlotsScreen()),
            ),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkBackground
                    : AppColors.lightPillBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.grid_view_rounded,
                    size: 18,
                    color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ref.watch(plotNotifierProvider).plotsForFarm(farm.id).isEmpty
                          ? '${loc.tr('no_plots_configured')} • ${loc.tr('add_plot_hint')}'
                          : '${ref.watch(plotNotifierProvider).plotsForFarm(farm.id).length} ${loc.tr('plots_configured')} • ${loc.tr('manage_plots')}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      Icons.add_circle_rounded,
                      size: 20,
                      color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                    ),
                    tooltip: loc.tr('add_plot'),
                    onPressed: () => AddPlotModal.show(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Document Vault Box (Tappable to open DocumentsScreen / AddDocumentModal)
          InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DocumentsScreen()),
            ),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkBackground
                    : AppColors.lightPillBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_rounded,
                    size: 18,
                    color: Color(0xFF059669),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${ref.watch(documentNotifierProvider).documentsForFarm(farm.id).length} ${loc.tr('documents')} • ${loc.tr('manage_documents')}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const Icon(
                      Icons.add_circle_rounded,
                      size: 20,
                      color: Color(0xFF059669),
                    ),
                    tooltip: loc.tr('add_document'),
                    onPressed: () => AddDocumentModal.show(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${ref.watch(plotNotifierProvider).plotsForFarm(farm.id).length} ${loc.tr('plots_configured')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkPillBackground
                      : AppColors.lightPillBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  area,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? AppColors.darkPrimary
                        : AppColors.lightPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => AddFarmModal.show(context, farmToEdit: farm),
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                  ),
                  label: Text(
                    loc.tr('edit_farm'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    side: BorderSide(
                      color: (isDark ? AppColors.darkPrimary : AppColors.lightPrimary)
                          .withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _confirmDeleteFarm(context, farm.id, farm.name, loc),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: AppColors.lightAccentCoral,
                  ),
                  label: Text(
                    loc.tr('delete_farm'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.lightAccentCoral,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    side: BorderSide(
                      color: AppColors.lightAccentCoral.withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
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

  Future<void> _confirmDeleteFarm(
    BuildContext context,
    String farmId,
    String farmName,
    AppLocalizations loc,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: AppColors.lightAccentCoral),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                loc.tr('confirm_delete_farm_title'),
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              farmName,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.lightAccentCoral,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              loc.tr('confirm_delete_farm_desc'),
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(loc.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.lightAccentCoral,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              loc.tr('confirm_delete_btn'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(farmNotifierProvider.notifier).deleteFarm(farmId);
      await ref.read(plotNotifierProvider.notifier).loadPlots();
    }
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

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    VoidCallback? onTap,
  }) {
    final bg = isDark ? AppColors.darkSurface : AppColors.white;
    final tint = isDark ? AppColors.darkPrimarySoft : AppColors.lightPrimarySoft;
    final iconColor = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? AppColors.darkCardBorder
                    : AppColors.lightCardBorder,
              ),
            ),
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 19),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
        ],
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
