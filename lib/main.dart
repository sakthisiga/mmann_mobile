import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/localization/app_localizations.dart';
import 'core/localization/locale_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/network/loading_provider.dart';
import 'features/auth/presentation/phone_login_screen.dart';
import 'features/auth/state/auth_notifier.dart';
import 'features/farm/presentation/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final prefs = await SharedPreferences.getInstance();
  final savedLang = prefs.getString('selected_language');
  final initialLocale =
      (savedLang != null && ['ta', 'te', 'kn', 'ml', 'en'].contains(savedLang))
          ? Locale(savedLang)
          : const Locale('ta');
  final savedTheme = prefs.getString('selected_theme_mode');
  final initialThemeMode = switch (savedTheme) {
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.light,
  };

  runApp(
    ProviderScope(
      overrides: [
        initialLocaleProvider.overrideWithValue(initialLocale),
        initialThemeModeProvider.overrideWithValue(initialThemeMode),
      ],
      child: const MaruthamannApp(),
    ),
  );
}

class MaruthamannApp extends ConsumerWidget {
  const MaruthamannApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(localeProvider);
    final currentThemeMode = ref.watch(themeModeProvider);
    final authState = ref.watch(authNotifierProvider);

    return MaterialApp(
      title: 'Maruthamann',
      debugShowCheckedModeBanner: false,
      locale: currentLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: currentThemeMode,
      builder: (context, child) => GlobalLoadingOverlay(
        // Ensure every screen stays above the phone's native bottom nav/gesture bar.
        child: ColoredBox(
          color: currentThemeMode == ThemeMode.dark
              ? const Color(0xFF0D0F14)
              : Colors.white,
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            bottom: true,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      home: authState.isAuthenticated
          ? const DashboardScreen()
          : const PhoneLoginScreen(),
    );
  }
}
