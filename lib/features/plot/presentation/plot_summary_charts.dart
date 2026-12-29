import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';

class PlotSummaryCharts extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> harvestLogs;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> incomes;
  final List<Map<String, dynamic>> activities;
  final List<Map<String, dynamic>> cropCycles;
  final List<Map<String, dynamic>>? rounds;
  final bool embedded;

  const PlotSummaryCharts({
    super.key,
    required this.harvestLogs,
    required this.expenses,
    required this.incomes,
    required this.activities,
    this.cropCycles = const [],
    this.rounds,
    this.embedded = false,
  });

  @override
  ConsumerState<PlotSummaryCharts> createState() => _PlotSummaryChartsState();
}

class _PlotSummaryChartsState extends ConsumerState<PlotSummaryCharts> {
  List<Map<String, dynamic>> _rounds = [];
  String _roundSearch = '';
  bool _showAllRounds = false;
  bool _loadingRounds = false;
  int _visibleRounds = 20;

  List<Map<String, dynamic>> get harvestLogs => widget.harvestLogs;
  List<Map<String, dynamic>> get expenses => widget.expenses;
  List<Map<String, dynamic>> get incomes => widget.incomes;
  List<Map<String, dynamic>> get activities => widget.activities;

  @override
  void initState() {
    super.initState();
    if (widget.rounds == null) _loadRounds();
  }

  @override
  void didUpdateWidget(covariant PlotSummaryCharts oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rounds == null &&
        (oldWidget.cropCycles.length != widget.cropCycles.length ||
            oldWidget.incomes.length != widget.incomes.length)) {
      _loadRounds();
    }
  }

  Future<void> _loadRounds() async {
    if (widget.cropCycles.isEmpty) {
      if (mounted) setState(() => _rounds = []);
      return;
    }
    setState(() => _loadingRounds = true);
    final dio = ref.read(dioProvider);
    final responses = await Future.wait(widget.cropCycles.map((c) async {
      final cid = (c['id'] ?? '').toString();
      if (cid.isEmpty) return (cycle: c, list: const []);
      try {
        final res = await dio.get('/v1/crop-cycles/$cid/rounds');
        return (cycle: c, list: res.data is List ? res.data as List : const []);
      } catch (_) {
        return (cycle: c, list: const []);
      }
    }));

    final loaded = <Map<String, dynamic>>[];
    for (final entry in responses) {
      final c = entry.cycle;
      final cropName = (c['cropName'] ?? 'Crop').toString();
      for (final raw in entry.list) {
        final r = Map<String, dynamic>.from(raw as Map);
        final rNo = r['roundNo'] ?? 1;
        final hDate = (r['harvestDate'] ?? '').toString();
        String rLabel = 'Batch #$rNo';
        String displayDate = hDate;
        if (hDate.length >= 10) {
          final dt = DateTime.tryParse(hDate.substring(0, 10));
          if (dt != null) {
            rLabel = '${_months[dt.month - 1]}-${dt.year} #$rNo';
            displayDate = '${dt.day.toString().padLeft(2, '0')}-${_months[dt.month - 1]}-${dt.year}';
          }
        }
        final saleAmt = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
        final token = '$cropName — $rLabel';
        final oldToken = '$cropName — Round $rNo';
        // Match Web logic: match newToken or oldToken.
        final received = incomes
            .where((i) {
              final src = (i['source'] ?? '').toString();
              return src.contains(token) || src.contains(oldToken);
            })
            .fold<double>(0, (s, i) => s + ((i['amount'] as num?)?.toDouble() ?? 0));
        final balance = (saleAmt - received) > 0 ? (saleAmt - received) : 0.0;
        final status = saleAmt <= 0
            ? 'No Value'
            : (balance <= 0.01
                ? 'Paid'
                : (received > 0 ? 'Partial' : 'Pending Payment'));
        loaded.add({
          'date': displayDate,
          'rawDate': hDate,
          'crop': '$cropName ($rLabel)',
          'rawCropName': cropName,
          'rawQty': double.tryParse('${r['quantity'] ?? 0}') ?? 0.0,
          'rawUnit': (r['unit'] ?? '').toString(),
          'qty': '${r['quantity'] ?? ''} ${r['unit'] ?? ''}'.trim(),
          'saleAmount': saleAmt,
          'received': received,
          'balance': balance,
          'status': status,
        });
      }
    }
    loaded.sort((a, b) => (b['rawDate'] ?? '').toString().compareTo((a['rawDate'] ?? '').toString()));
    if (mounted) {
      setState(() {
        _rounds = loaded;
        _loadingRounds = false;
      });
    }
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const _palette = [
    Color(0xFF7366FF),
    Color(0xFF51BB25),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF0EA5E9),
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
  ];

  double _parseHours(dynamic duration) {
    final raw = (duration ?? '').toString().toLowerCase();
    final hrMatch = RegExp(r'(\d+(?:\.\d+)?)\s*h').firstMatch(raw);
    final minMatch = RegExp(r'(\d+(?:\.\d+)?)\s*m').firstMatch(raw);
    if (hrMatch != null || minMatch != null) {
      return (hrMatch != null ? double.tryParse(hrMatch.group(1)!) ?? 0 : 0) +
          (minMatch != null ? (double.tryParse(minMatch.group(1)!) ?? 0) / 60 : 0);
    }
    return double.tryParse(raw) ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.white;
    final border = isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    // Match Web: Harvest Value & Pending Balance come from Harvest Rounds
    // (sum of saleAmount and per-round balance), not legacy harvestLogs.
    final activeRounds = widget.rounds ?? _rounds;
    final totalHarv = activeRounds.fold<double>(
        0, (s, r) => s + (double.tryParse('${r['saleAmount'] ?? 0}') ?? 0));
    final pending = activeRounds.fold<double>(0, (s, r) {
      final bal = r['balance'];
      if (bal != null) return s + (double.tryParse('$bal') ?? 0);
      final sale = double.tryParse('${r['saleAmount'] ?? 0}') ?? 0;
      final rec = double.tryParse('${r['received'] ?? 0}') ?? 0;
      return s + ((sale - rec) > 0 ? (sale - rec) : 0.0);
    });
    final harvestReceived = (totalHarv - pending) > 0 ? (totalHarv - pending) : 0.0;
    final totalExp = expenses.fold<double>(
        0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final totalInc = incomes.fold<double>(
        0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final net = totalInc - totalExp;

    // 1. Monthly Income vs Expenses
    final monthKeys = <String>{};
    final monthlyInc = <String, double>{};
    final monthlyExp = <String, double>{};
    for (final inc in incomes) {
      final d = (inc['date'] ?? '').toString();
      if (d.length >= 7) {
        final k = d.substring(0, 7);
        monthKeys.add(k);
        monthlyInc[k] = (monthlyInc[k] ?? 0) + ((inc['amount'] as num?)?.toDouble() ?? 0);
      }
    }
    for (final exp in expenses) {
      final d = (exp['date'] ?? '').toString();
      if (d.length >= 7) {
        final k = d.substring(0, 7);
        monthKeys.add(k);
        monthlyExp[k] = (monthlyExp[k] ?? 0) + ((exp['amount'] as num?)?.toDouble() ?? 0);
      }
    }
    final sortedMonths = monthKeys.toList()..sort();
    final monthLabels = sortedMonths.map((ym) {
      final parts = ym.split('-');
      final m = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1;
      final yy = parts[0].length >= 4 ? parts[0].substring(2) : parts[0];
      return "${_months[(m - 1).clamp(0, 11)]} '$yy";
    }).toList();
    final incSeries = sortedMonths.map((k) => monthlyInc[k] ?? 0).toList();
    final expSeries = sortedMonths.map((k) => monthlyExp[k] ?? 0).toList();

    // 2. Expenses by Category
    final expByCat = <String, double>{};
    for (final e in expenses) {
      final cat = (e['category'] ?? 'Other').toString();
      expByCat[cat] = (expByCat[cat] ?? 0) + ((e['amount'] as num?)?.toDouble() ?? 0);
    }

    // 3. Activity Log by Type
    final actHrsByType = <String, double>{};
    final actCountByType = <String, int>{};
    for (final a in activities) {
      final type = (a['activityType'] ?? 'Watering').toString();
      actHrsByType[type] = (actHrsByType[type] ?? 0) + _parseHours(a['duration']);
      actCountByType[type] = (actCountByType[type] ?? 0) + 1;
    }
    final totalHrs = actHrsByType.values.fold<double>(0, (s, v) => s + v);

    // 4. Activity Hours vs Dates
    final hrsByDate = <String, double>{};
    for (final a in activities) {
      final d = (a['date'] ?? '').toString();
      if (d.length >= 10) {
        final key = d.substring(0, 10);
        hrsByDate[key] = (hrsByDate[key] ?? 0) + _parseHours(a['duration']);
      }
    }
    final sortedDates = hrsByDate.keys.toList()..sort();
    // Show ALL sorted dates to match Web's Irrigation Hours vs Dates chart.
    final datePoints = sortedDates;
    final dateLabels = datePoints.map((d) {
      final dt = DateTime.tryParse(d);
      if (dt == null) return d;
      return '${dt.day} ${_months[dt.month - 1]}';
    }).toList();
    final dateHrs = datePoints.map((d) => hrsByDate[d] ?? 0).toList();

    final isProfit = net >= 0;
    final profitPct = totalInc > 0 ? ((net.abs() / totalInc) * 100).round() : 0;

    return NotificationListener<ScrollNotification>(
      onNotification: (scroll) {
        if (!widget.embedded &&
            scroll.metrics.pixels >= scroll.metrics.maxScrollExtent - 160 &&
            _visibleRounds < _rounds.length) {
          setState(() => _visibleRounds += 20);
        }
        return false;
      },
      child: ListView(
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      padding: widget.embedded ? EdgeInsets.zero : const EdgeInsets.all(14),
      children: [
        // 5 KPI Summary Cards
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 66,
          children: [
            _kpiCard(loc.tr('i18n_harvest_value'), formatInr(totalHarv), const Color(0xFF64748B), cardBg, border, ink, muted),
            _kpiCard(loc.tr('i18n_total_income'), formatInr(totalInc), const Color(0xFF0D9488), cardBg, border, ink, muted),
            _kpiCard(loc.tr('i18n_total_expenses'), formatInr(totalExp), const Color(0xFFD97706), cardBg, border, ink, muted),
            _kpiCard(loc.tr('i18n_net_profit'), formatInr(net), net >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626), cardBg, border, ink, muted),
            _kpiCard(loc.tr('i18n_pending_balance'), formatInr(pending), const Color(0xFF1423C8), cardBg, border, ink, muted),
            ...() {
              bool isCoconut(String raw) {
                final n = raw.toLowerCase();
                return n.contains('coconut') ||
                    n.contains('தென்னை') ||
                    n.contains('కొబ్బరి') ||
                    n.contains('ತೆಂಗು') ||
                    n.contains('തെങ്ങ്');
              }

              int bearing = 0;
              for (final c in widget.cropCycles) {
                if (!isCoconut((c['cropName'] ?? '').toString())) continue;
                final rawB = c['bearingTrees'];
                bearing += rawB is num
                    ? rawB.toInt()
                    : (double.tryParse('${rawB ?? 0}')?.toInt() ?? 0);
              }
              if (bearing <= 0) return const <Widget>[];
              final perTree = (net + pending) / bearing;

              double totalCoconuts = 0;
              for (final r in activeRounds) {
                final rc = (r['rawCropName'] ?? r['crop'] ?? '').toString();
                if (!isCoconut(rc)) continue;
                final unit = (r['rawUnit'] ?? r['qty'] ?? '').toString().toLowerCase();
                if (unit.contains('kg') ||
                    unit.contains('ton') ||
                    unit.contains('quintal') ||
                    unit.contains('litre') ||
                    unit.contains('ml')) {
                  continue;
                }
                final rawQty = r['rawQty'];
                if (rawQty != null) {
                  totalCoconuts += double.tryParse('$rawQty') ?? 0;
                } else {
                  final match = RegExp(r'[\d.]+').firstMatch((r['qty'] ?? '').toString());
                  if (match != null) {
                    totalCoconuts += double.tryParse(match.group(0)!) ?? 0;
                  }
                }
              }
              final roundedTotal = totalCoconuts.round();
              final nutsPerTreeStr = '${(totalCoconuts / bearing).round()}';

              return [
                _kpiCard(
                  '${perTree >= 0 ? loc.tr('i18n_profit') : loc.tr('i18n_loss')} / Tree ($bearing)',
                  formatInr(perTree),
                  perTree >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626),
                  cardBg,
                  border,
                  ink,
                  muted,
                ),
                _kpiCard(
                  '${loc.tr('i18n_coconuts_per_tree')} ($roundedTotal / $bearing)',
                  nutsPerTreeStr,
                  const Color(0xFF0891B2),
                  cardBg,
                  border,
                  ink,
                  muted,
                ),
              ];
            }(),
          ],
        ),
        const SizedBox(height: 12),

        // Chart 1: Monthly Income vs Expenses (Dual Line)
        _chartCard(
          title: loc.tr('i18n_monthly_inc_vs_exp'),
          cardBg: cardBg,
          border: border,
          ink: ink,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _LegendDot(color: const Color(0xFF14B8A6), label: loc.tr('i18n_income')),
              const SizedBox(width: 8),
              _LegendDot(color: const Color(0xFFF59E0B), label: loc.tr('i18n_expenses')),
            ],
          ),
          child: sortedMonths.isEmpty
              ? _emptyText(loc.tr('i18n_no_monthly_tx'), muted)
              : SizedBox(
                  height: 170,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _DualLineChartPainter(
                      labels: monthLabels,
                      seriesA: incSeries,
                      seriesB: expSeries,
                      colorA: const Color(0xFF14B8A6),
                      colorB: const Color(0xFFF59E0B),
                      textColor: muted,
                      gridColor: border,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 12),

        // Chart 2: Expenses by Category (Bars + Donut)
        _chartCard(
          title: loc.tr('i18n_expenses_by_category'),
          cardBg: cardBg,
          border: border,
          ink: ink,
          child: expByCat.isEmpty
              ? _emptyText(loc.tr('i18n_no_expenses_yet'), muted)
              : _breakdownWithDonut(
                  entries: expByCat.entries.toList(),
                  total: totalExp,
                  centerTop: loc.tr('i18n_total'),
                  centerBottom: formatInr(totalExp),
                  valueFormatter: (v) {
                    final pct = totalExp > 0 ? ((v / totalExp) * 100).round() : 0;
                    return '${formatInr(v)} / $pct%';
                  },
                  ink: ink,
                  muted: muted,
                  cardBg: cardBg,
                ),
        ),
        const SizedBox(height: 12),

        // Chart 3: Activity Log by Type (Bars + Donut)
        _chartCard(
          title: loc.tr('i18n_activity_by_type'),
          cardBg: cardBg,
          border: border,
          ink: ink,
          child: actHrsByType.isEmpty
              ? _emptyText(loc.tr('i18n_no_activities_yet'), muted)
              : _breakdownWithDonut(
                  entries: actHrsByType.entries.toList(),
                  total: totalHrs,
                  centerTop: loc.tr('i18n_total'),
                  centerBottom: '${formatNum1(totalHrs)} hrs',
                  valueFormatter: (v) {
                    final pct = totalHrs > 0 ? ((v / totalHrs) * 100).round() : 0;
                    return '${formatNum1(v)} hrs / $pct%';
                  },
                  ink: ink,
                  muted: muted,
                  cardBg: cardBg,
                  counts: actCountByType,
                ),
        ),
        const SizedBox(height: 12),

        // Chart 4: Harvest Sale vs Received (Pie)
        _chartCard(
          title: loc.tr('i18n_harvest_sale_vs_received'),
          cardBg: cardBg,
          border: border,
          ink: ink,
          trailing: Text(loc.tr('i18n_received_pending'), style: TextStyle(fontSize: 10.5, color: muted)),
          child: Column(
            children: [
              SizedBox(
                width: 130,
                height: 130,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(130, 130),
                      painter: _PieChartPainter(
                        values: totalHarv <= 0
                            ? [1]
                            : [harvestReceived, pending],
                        colors: totalHarv <= 0
                            ? [border]
                            : const [Color(0xFF14B8A6), Color(0xFFF59E0B)],
                        isDonut: true,
                        holeColor: cardBg,
                      ),
                    ),
                    if (totalHarv > 0)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${((harvestReceived / totalHarv) * 100).round()}%',
                            style: TextStyle(
                              color: ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            loc.tr('i18n_received'),
                            style: TextStyle(
                              color: muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _LegendDot(color: const Color(0xFF14B8A6), label: loc.tr('i18n_received')),
                  const SizedBox(width: 14),
                  _LegendDot(color: const Color(0xFFF59E0B), label: loc.tr('i18n_pending')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Chart 5: Income vs Expenses Donut
        _chartCard(
          title: loc.tr('i18n_income_vs_expenses'),
          cardBg: cardBg,
          border: border,
          ink: ink,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (isProfit ? const Color(0xFF059669) : const Color(0xFFDC2626))
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${isProfit ? loc.tr('i18n_profit') : loc.tr('i18n_loss')}: ${formatInr(net.abs())}',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: isProfit ? const Color(0xFF059669) : const Color(0xFFDC2626),
              ),
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                width: 140,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(140, 140),
                      painter: _PieChartPainter(
                        values: totalInc <= 0 && totalExp <= 0
                            ? [1]
                            : [totalInc, totalExp],
                        colors: totalInc <= 0 && totalExp <= 0
                            ? [border]
                            : const [Color(0xFF7366FF), Color(0xFFEC4899)],
                        isDonut: true,
                        holeColor: cardBg,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${isProfit ? loc.tr('i18n_profit') : loc.tr('i18n_loss')} ($profitPct%)',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: isProfit ? const Color(0xFF059669) : const Color(0xFFDC2626),
                          ),
                        ),
                        Text(
                          formatInr(net.abs()),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _LegendDot(color: const Color(0xFF7366FF), label: loc.tr('i18n_income')),
                  const SizedBox(width: 14),
                  _LegendDot(color: const Color(0xFFEC4899), label: loc.tr('i18n_expenses')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Chart 6: Irrigation / Activity Hours vs Dates
        _chartCard(
          title: loc.tr('i18n_irr_hours_vs_dates'),
          cardBg: cardBg,
          border: border,
          ink: ink,
          trailing: Text('hrs', style: TextStyle(fontSize: 10.5, color: muted)),
          child: datePoints.isEmpty
              ? _emptyText(loc.tr('i18n_no_activity_logs'), muted)
              : SizedBox(
                  height: 165,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _SingleLineChartPainter(
                      labels: dateLabels,
                      values: dateHrs,
                      color: const Color(0xFF0EA5E9),
                      textColor: muted,
                      gridColor: border,
                    ),
                  ),
                ),
        ),
        if (!widget.embedded) ...[
          const SizedBox(height: 12),
          // Harvest & Payment Status Table
          _buildHarvestPaymentSection(cardBg, border, ink, muted),
          const SizedBox(height: 20),
        ],
      ],
    ),
    );
  }

  Widget _buildHarvestPaymentSection(
    Color cardBg,
    Color border,
    Color ink,
    Color muted,
  ) {
    final loc = AppLocalizations.of(context);
    final pendingCount = _rounds.where((r) => (r['balance'] as double) > 0.01).length;
    final q = _roundSearch.trim().toLowerCase();
    final filtered = _rounds.where((r) {
      if (!_showAllRounds && (r['balance'] as double) <= 0.01) return false;
      if (q.isEmpty) return true;
      return (r['crop'] ?? '').toString().toLowerCase().contains(q) ||
          (r['date'] ?? '').toString().toLowerCase().contains(q) ||
          (r['status'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loc.tr('i18n_harvest_payment_status'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total $pendingCount pending rounds · Activity Log: ${activities.length}',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _showAllRounds = !_showAllRounds;
                  _visibleRounds = 20;
                }),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  _showAllRounds ? loc.tr('i18n_pending_only') : loc.tr('i18n_view_all'),
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() {
              _roundSearch = v;
              _visibleRounds = 20;
            }),
            decoration: InputDecoration(
              hintText: loc.tr('i18n_search_crop_date_status'),
              prefixIcon: const Icon(Icons.search, size: 17),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
          const SizedBox(height: 10),
          if (_loadingRounds)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (filtered.isEmpty)
            _emptyText(
              _showAllRounds ? loc.tr('i18n_no_harvest_rounds') : loc.tr('i18n_no_pending_rounds'),
              muted,
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 16,
                headingRowHeight: 34,
                dataRowMinHeight: 38,
                dataRowMaxHeight: 46,
                horizontalMargin: 4,
                headingTextStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: muted,
                ),
                dataTextStyle: TextStyle(fontSize: 11.5, color: ink),
                columns: [
                  DataColumn(label: Text(loc.tr('i18n_date'))),
                  DataColumn(label: Text(loc.tr('i18n_crop'))),
                  DataColumn(label: Text(loc.tr('i18n_qty'))),
                  DataColumn(label: Text(loc.tr('i18n_harvest_value'))),
                  DataColumn(label: Text(loc.tr('i18n_received'))),
                  DataColumn(label: Text(loc.tr('i18n_balance'))),
                  DataColumn(label: Text(loc.tr('i18n_status'))),
                ],
                rows: filtered.take(_visibleRounds).map((r) {
                  final status = (r['status'] ?? '').toString();
                  final isPaid = status == 'Paid';
                  final statusColor = isPaid
                      ? const Color(0xFF059669)
                      : const Color(0xFFD97706);
                  return DataRow(
                    cells: [
                      DataCell(Text((r['date'] ?? '').toString())),
                      DataCell(Text(
                        (r['crop'] ?? '').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text((r['qty'] ?? '').toString())),
                      DataCell(Text(
                        formatInr(r['saleAmount'] as num?),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text(
                        formatInr(r['received'] as num?),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0D9488),
                        ),
                      )),
                      DataCell(Text(
                        formatInr(r['balance'] as num?),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD97706),
                        ),
                      )),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kpiCard(
    String label,
    String value,
    Color accent,
    Color bg,
    Color border,
    Color ink,
    Color muted,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: muted,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartCard({
    required String title,
    required Color cardBg,
    required Color border,
    required Color ink,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: ink,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _emptyText(String msg, Color muted) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(msg, style: TextStyle(fontSize: 12, color: muted)),
        ),
      );

  Widget _breakdownWithDonut({
    required List<MapEntry<String, double>> entries,
    required double total,
    required String centerTop,
    required String centerBottom,
    required String Function(double) valueFormatter,
    required Color ink,
    required Color muted,
    required Color cardBg,
    Map<String, int>? counts,
  }) {
    entries.sort((a, b) => b.value.compareTo(a.value));
    final colors = List.generate(entries.length, (i) => _palette[i % _palette.length]);
    return Column(
      children: [
        Center(
          child: SizedBox(
            width: 132,
            height: 132,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(132, 132),
                  painter: _PieChartPainter(
                    values: entries.map((e) => e.value).toList(),
                    colors: colors,
                    isDonut: true,
                    holeColor: cardBg,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(centerTop, style: TextStyle(fontSize: 10, color: muted)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          centerBottom,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...entries.asMap().entries.map((e) {
          final i = e.key;
          final k = e.value.key;
          final v = e.value.value;
          final pct = total > 0 ? (v / total).clamp(0.0, 1.0) : 0.0;
          final countStr = counts != null ? ' (${counts[k] ?? 0})' : '';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '$k$countStr',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: ink),
                      ),
                    ),
                    Text(
                      valueFormatter(v),
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct,
                    color: colors[i],
                    backgroundColor: colors[i].withValues(alpha: 0.14),
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 10.5)),
      ],
    );
  }
}

class _PieChartPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  final bool isDonut;
  final Color holeColor;

  _PieChartPainter({
    required this.values,
    required this.colors,
    required this.isDonut,
    required this.holeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (s, v) => s + (v > 0 ? v : 0));
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (total <= 0) {
      final p = Paint()..color = colors.first;
      canvas.drawCircle(center, radius, p);
      if (isDonut) {
        canvas.drawCircle(center, radius * 0.62, Paint()..color = holeColor);
      }
      return;
    }

    double startAngle = -math.pi / 2;
    final borderPaint = Paint()
      ..color = holeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (var i = 0; i < values.length; i++) {
      final v = values[i] > 0 ? values[i] : 0.0;
      if (v <= 0) continue;
      final sweep = (v / total) * 2 * math.pi;
      canvas.drawArc(rect, startAngle, sweep, true, Paint()..color = colors[i % colors.length]);
      if (values.where((x) => x > 0).length > 1) {
        canvas.drawArc(rect, startAngle, sweep, true, borderPaint);
      }
      startAngle += sweep;
    }

    if (isDonut) {
      canvas.drawCircle(center, radius * 0.62, Paint()..color = holeColor);
    }
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter old) =>
      old.isDonut != isDonut ||
      old.holeColor != holeColor ||
      old.values.length != values.length ||
      !_listEq(old.values, values) ||
      !_colorListEq(old.colors, colors);

  static bool _listEq(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _colorListEq(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _DualLineChartPainter extends CustomPainter {
  final List<String> labels;
  final List<double> seriesA;
  final List<double> seriesB;
  final Color colorA;
  final Color colorB;
  final Color textColor;
  final Color gridColor;

  _DualLineChartPainter({
    required this.labels,
    required this.seriesA,
    required this.seriesB,
    required this.colorA,
    required this.colorB,
    required this.textColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0;
    const bottomPad = 24.0;
    const topPad = 8.0;
    final chartW = size.width - leftPad - 8;
    final chartH = size.height - bottomPad - topPad;

    double maxVal = 0;
    for (final v in seriesA) {
      if (v > maxVal) maxVal = v;
    }
    for (final v in seriesB) {
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) maxVal = 100;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (var i = 0; i <= 4; i++) {
      final y = topPad + (chartH * i / 4);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      final val = maxVal * (1 - i / 4);
      final lbl = val >= 1000 ? '${(val / 1000).toStringAsFixed(0)}k' : val.toStringAsFixed(0);
      final tp = TextPainter(
        text: TextSpan(text: '₹$lbl', style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    void drawLine(List<double> series, Color c) {
      if (series.isEmpty) return;
      final path = Path();
      final p = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (var i = 0; i < series.length; i++) {
        final x = series.length == 1
            ? leftPad + chartW / 2
            : leftPad + (chartW * i / (series.length - 1));
        final y = topPad + chartH * (1 - (series[i] / maxVal));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, p);
    }

    drawLine(seriesA, colorA);
    drawLine(seriesB, colorB);

    final step = labels.length > 6 ? (labels.length / 5).ceil() : 1;
    for (var i = 0; i < labels.length; i += step) {
      final x = labels.length == 1
          ? leftPad + chartW / 2
          : leftPad + (chartW * i / (labels.length - 1));
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((x - tp.width / 2).clamp(leftPad, size.width - tp.width), size.height - 16));
    }
  }

  @override
  bool shouldRepaint(covariant _DualLineChartPainter old) =>
      old.colorA != colorA ||
      old.colorB != colorB ||
      old.textColor != textColor ||
      old.gridColor != gridColor ||
      !_PieChartPainter._listEq(old.seriesA, seriesA) ||
      !_PieChartPainter._listEq(old.seriesB, seriesB) ||
      old.labels.join('|') != labels.join('|');
}

class _SingleLineChartPainter extends CustomPainter {
  final List<String> labels;
  final List<double> values;
  final Color color;
  final Color textColor;
  final Color gridColor;

  _SingleLineChartPainter({
    required this.labels,
    required this.values,
    required this.color,
    required this.textColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 28.0;
    const bottomPad = 26.0;
    const topPad = 10.0;
    final chartW = size.width - leftPad - 10;
    final chartH = size.height - bottomPad - topPad;

    double maxVal = values.fold<double>(0, (m, v) => v > m ? v : m);
    if (maxVal <= 0) maxVal = 5;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (var i = 0; i <= 4; i++) {
      final y = topPad + (chartH * i / 4);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      final val = maxVal * (1 - i / 4);
      final tp = TextPainter(
        text: TextSpan(text: formatNum1(val), style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 5, y - tp.height / 2));
    }

    final path = Path();
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? leftPad + chartW / 2
          : leftPad + (chartW * i / (values.length - 1));
      final y = topPad + chartH * (1 - (values[i] / maxVal));
      points.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );

    final dotFill = Paint()..color = color;
    final dotStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final pt in points) {
      canvas.drawCircle(pt, 3.5, dotFill);
      canvas.drawCircle(pt, 3.5, dotStroke);
    }

    final step = labels.length > 6 ? (labels.length / 5).ceil() : 1;
    for (var i = 0; i < labels.length; i += step) {
      final x = points[i].dx;
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: TextStyle(fontSize: 8.5, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((x - tp.width / 2).clamp(leftPad, size.width - tp.width), size.height - 16));
    }
  }

  @override
  bool shouldRepaint(covariant _SingleLineChartPainter old) =>
      old.color != color ||
      old.textColor != textColor ||
      old.gridColor != gridColor ||
      !_PieChartPainter._listEq(old.values, values) ||
      old.labels.join('|') != labels.join('|');
}
