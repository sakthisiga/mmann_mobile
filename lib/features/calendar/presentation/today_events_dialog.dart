import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/network/dio_client.dart';
import '../../farm/state/farm_notifier.dart';
import '../../plot/state/plot_notifier.dart';
import '../../settings/state/autocomplete_settings_provider.dart';
import 'calendar_screen.dart';

class TodayEventsPopup {
  static const String _mutedDateKey = 'mmann_today_events_muted_date';
  static String? _shownForDate;
  static bool _checking = false;

  static void reset() {
    _shownForDate = null;
    _checking = false;
  }

  static String _localTodayIso() {
    final now = DateTime.now();
    final y = now.year.toString();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Color _parseColor(String? hex) {
    final clean = (hex ?? '#6366F1').replaceAll('#', '');
    if (clean.length == 6) {
      return Color(int.tryParse('FF$clean', radix: 16) ?? 0xFF6366F1);
    }
    return const Color(0xFF6366F1);
  }

  static Color _contrastText(Color bg) {
    return bg.computeLuminance() > 0.55 ? const Color(0xFF0F172A) : Colors.white;
  }

  static Future<void> checkAndShow(BuildContext context, WidgetRef ref) async {
    final todayIso = _localTodayIso();
    if (_checking || _shownForDate == todayIso) return;
    _checking = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_mutedDateKey) == todayIso) return;

      final dio = ref.read(dioProvider);
      final res = await dio.get('/v1/calendar/events');
      if (res.data is! List) return;
      final todays = (res.data as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((ev) {
        final dt = (ev['eventDate'] ?? '').toString();
        return dt.length >= 10 && dt.substring(0, 10) == todayIso;
      }).toList();

      if (todays.isEmpty || !context.mounted) return;
      _shownForDate = todayIso;

      var settings = ref.read(autocompleteSettingsProvider);
      if (settings.isEmpty) {
        try {
          settings = await ref.read(autocompleteSettingsProvider.notifier).load();
        } catch (_) {}
      }
      if (!context.mounted) return;
      final catColors = <String, Color>{};
      for (final item in settings) {
        if (item['section'] == 'calendar' && item['fieldKey'] == 'event_category') {
          final raw = (item['value'] ?? '').toString();
          final idx = raw.lastIndexOf('|');
          final name = (idx > 0 ? raw.substring(0, idx) : raw).trim().toLowerCase();
          final hex = idx > 0 ? raw.substring(idx + 1).trim() : '#6366F1';
          if (name.isNotEmpty) {
            catColors[name] = _parseColor(hex);
          }
        }
      }

      final farms = ref.read(farmNotifierProvider).farmsList;
      final plots = ref.read(plotNotifierProvider).plotsList;
      final farmMap = {for (final f in farms) f.id: f.name};
      final plotMap = {for (final p in plots) p.id: p.name};
      final locale = ref.read(localeProvider);
      final loc = AppLocalizations(locale);

      bool dontShowToday = false;

      Future<void> persistPref() async {
        if (dontShowToday) {
          await prefs.setString(_mutedDateKey, todayIso);
        } else if (prefs.getString(_mutedDateKey) == todayIso) {
          await prefs.remove(_mutedDateKey);
        }
      }

      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            return Dialog(
              insetPadding: const EdgeInsets.all(18),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 460,
                  maxHeight: MediaQuery.of(ctx).size.height * 0.78,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF143628), Color(0xFF1E4F3B)],
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.event_available_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        loc.tr('cal_today_events_title'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEAB955),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        '${todays.length}',
                                        style: const TextStyle(
                                          color: Color(0xFF143628),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$todayIso · ${loc.tr('cal_today_events_subtitle')}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.white70),
                            onPressed: () async {
                              await persistPref();
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(14),
                        itemCount: todays.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final ev = todays[i];
                          final cat = (ev['category'] ?? '').toString().trim();
                          final bg = catColors[cat.toLowerCase()] ??
                              _parseColor(ev['color']?.toString());
                          final fg = _contrastText(bg);
                          final fId = (ev['farmId'] ?? '').toString();
                          final pId = (ev['plotId'] ?? '').toString();
                          final parts = <String>[];
                          if (fId.isNotEmpty && farmMap[fId] != null) {
                            parts.add(farmMap[fId]!);
                          }
                          if (pId.isNotEmpty && plotMap[pId] != null) {
                            parts.add(plotMap[pId]!);
                          }
                          final notes = (ev['notes'] ?? '')
                            .toString()
                            .replaceAll(RegExp(r'\[rrule:[^\]]+\]', caseSensitive: false), '')
                            .trim();

                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1A2433) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF283549)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: 4.5,
                                    decoration: BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                (ev['title'] ?? '').toString(),
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            if (cat.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: bg,
                                                  borderRadius: BorderRadius.circular(99),
                                                ),
                                                child: Text(
                                                  cat,
                                                  style: TextStyle(
                                                    color: fg,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (parts.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            parts.join(' · '),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: isDark
                                                  ? Colors.white60
                                                  : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                        if (notes.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            notes,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white70
                                                  : const Color(0xFF334155),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 2, 14, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setDialogState(() => dontShowToday = !dontShowToday),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: dontShowToday,
                                  activeColor: const Color(0xFF143628),
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setDialogState(
                                    () => dontShowToday = v ?? false,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    loc.tr('cal_dont_show_today'),
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton(
                                onPressed: () async {
                                  await persistPref();
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                                child: Text(loc.tr('cal_dismiss')),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF143628),
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () async {
                                  await persistPref();
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (context.mounted) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const GlobalCalendarScreen(),
                                      ),
                                    );
                                  }
                                },
                                child: Text(loc.tr('cal_view_calendar')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      await persistPref();
    } catch (_) {
      // Silently ignore offline/transient errors during login popup check.
    } finally {
      _checking = false;
    }
  }
}
