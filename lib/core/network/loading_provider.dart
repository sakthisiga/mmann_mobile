import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../localization/app_localizations.dart';
import '../localization/locale_provider.dart';
import '../theme/app_colors.dart';

class LoadingState {
  final int readCount;
  final int writeCount;
  final bool visible;

  const LoadingState({
    this.readCount = 0,
    this.writeCount = 0,
    this.visible = false,
  });

  bool get isReading => readCount > 0;
  bool get isWriting => writeCount > 0;
  bool get isLoading => visible;
}

class GlobalLoadingNotifier extends StateNotifier<LoadingState> {
  Timer? _hideTimer;

  GlobalLoadingNotifier() : super(const LoadingState());

  void _safeUpdate(VoidCallback fn) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fn();
      });
    } else {
      if (mounted) fn();
    }
  }

  void begin({required bool isWrite}) {
    _hideTimer?.cancel();
    _hideTimer = null;
    _safeUpdate(() {
      state = LoadingState(
        readCount: isWrite ? state.readCount : state.readCount + 1,
        writeCount: isWrite ? state.writeCount + 1 : state.writeCount,
        visible: true,
      );
    });
  }

  void end({required bool isWrite}) {
    _safeUpdate(() {
      final nextRead = isWrite
          ? state.readCount
          : (state.readCount > 0 ? state.readCount - 1 : 0);
      final nextWrite = isWrite
          ? (state.writeCount > 0 ? state.writeCount - 1 : 0)
          : state.writeCount;
      final stillActive = nextRead > 0 || nextWrite > 0;

      if (stillActive) {
        state = LoadingState(
          readCount: nextRead,
          writeCount: nextWrite,
          visible: true,
        );
      } else {
        state = LoadingState(
          readCount: 0,
          writeCount: 0,
          visible: state.visible,
        );
        // Short hide debounce prevents flickering between back-to-back requests.
        _hideTimer?.cancel();
        _hideTimer = Timer(const Duration(milliseconds: 220), () {
          if (mounted && state.readCount == 0 && state.writeCount == 0) {
            state = const LoadingState();
          }
        });
      }
    });
  }

  void reset() {
    _hideTimer?.cancel();
    _hideTimer = null;
    _safeUpdate(() {
      state = const LoadingState();
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }
}

final globalLoadingProvider =
    StateNotifierProvider<GlobalLoadingNotifier, LoadingState>((ref) {
  return GlobalLoadingNotifier();
});

class LoadingInterceptor extends Interceptor {
  final GlobalLoadingNotifier _loading;
  static const _isWriteKey = '_mmann_is_write_req';
  static const _trackedKey = '_mmann_loading_tracked';

  LoadingInterceptor(this._loading);

  bool _shouldSkip(RequestOptions options) {
    if (options.extra['skipGlobalLoader'] == true) return true;
    final path = options.path;
    // Skip token refresh calls so they don't flicker the UI.
    if (path.contains('/auth/refresh')) return true;
    return false;
  }

  bool _isWriteMethod(String method) {
    final m = method.toUpperCase();
    return m == 'POST' || m == 'PUT' || m == 'PATCH' || m == 'DELETE';
  }

  void _finish(RequestOptions options) {
    if (options.extra[_trackedKey] != true) return;
    options.extra[_trackedKey] = false;
    final isWrite = options.extra[_isWriteKey] == true;
    _loading.end(isWrite: isWrite);
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_shouldSkip(options)) {
      final isWrite = _isWriteMethod(options.method);
      options.extra[_isWriteKey] = isWrite;
      options.extra[_trackedKey] = true;
      _loading.begin(isWrite: isWrite);
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _finish(response.requestOptions);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _finish(err.requestOptions);
    handler.next(err);
  }
}

/// Global overlay placed in `MaterialApp.builder` so it covers pages, dialogs,
/// and bottom sheets consistently.
///
/// Whenever any request is in progress (`GET`, `POST`, `PUT`, `PATCH`,
/// `DELETE`), shields the entire screen with a frosted dimmed barrier and an
/// animated modern dual-ring loader card to block interaction and prevent
/// duplicate actions.
class GlobalLoadingOverlay extends ConsumerWidget {
  final Widget child;

  const GlobalLoadingOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(globalLoadingProvider);
    final locale = ref.watch(localeProvider);
    final loc = AppLocalizations(locale);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      children: [
        child,
        if (loading.isLoading) ...[
          Positioned.fill(
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 4.0, sigmaY: 4.0),
                child: const ModalBarrier(
                  dismissible: false,
                  color: Color(0x660B1220),
                ),
              ),
            ),
          ),
          Center(
            child: _ModernLoaderCard(
              isDark: isDark,
              isWriting: loading.isWriting,
              title: loading.isWriting
                  ? loc.tr('loader_processing')
                  : loc.tr('loader_loading'),
              subtitle: loading.isWriting
                  ? loc.tr('loader_please_wait')
                  : loc.tr('loader_syncing_data'),
            ),
          ),
        ],
      ],
    );
  }
}

class _ModernLoaderCard extends StatefulWidget {
  final bool isDark;
  final bool isWriting;
  final String title;
  final String subtitle;

  const _ModernLoaderCard({
    required this.isDark,
    required this.isWriting,
    required this.title,
    required this.subtitle,
  });

  @override
  State<_ModernLoaderCard> createState() => _ModernLoaderCardState();
}

class _ModernLoaderCardState extends State<_ModernLoaderCard>
    with TickerProviderStateMixin {
  late final AnimationController _spinCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _spinCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final surface = isDark ? const Color(0xF0161C28) : const Color(0xF5FFFFFF);
    final border = isDark ? const Color(0xFF2B3548) : const Color(0xFFE3E8F2);
    final ink = isDark ? Colors.white : const Color(0xFF0D0E12);
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B);

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: border, width: 1),
          boxShadow: [
            BoxShadow(
              color: primary.withValues(alpha: isDark ? 0.25 : 0.14),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 58,
              height: 58,
              child: AnimatedBuilder(
                animation: Listenable.merge([_spinCtrl, _pulseCtrl]),
                builder: (_, _) {
                  final scale = 0.88 + (_pulseCtrl.value * 0.14);
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(58, 58),
                        painter: _DualRingPainter(
                          progress: _spinCtrl.value,
                          isDark: isDark,
                        ),
                      ),
                      Transform.scale(
                        scale: scale,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: primary.withValues(alpha: isDark ? 0.22 : 0.10),
                          ),
                          child: const Icon(
                            Icons.eco_rounded,
                            size: 15,
                            color: Color(0xFF0F9D58),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DualRingPainter extends CustomPainter {
  final double progress;
  final bool isDark;

  _DualRingPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 3;
    final innerR = outerR - 7;

    // Soft outer track
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = (isDark ? Colors.white : const Color(0xFF1423C8))
            .withValues(alpha: isDark ? 0.08 : 0.09)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    // Outer gradient arc rotating clockwise
    final outerRect = Rect.fromCircle(center: center, radius: outerR);
    final outerStart = progress * 2 * math.pi;
    final outerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: isDark
            ? const [Color(0xFF4F6BFF), Color(0xFF38BDF8), Color(0x004F6BFF)]
            : const [Color(0xFF1423C8), Color(0xFF38BDF8), Color(0x001423C8)],
        transform: GradientRotation(outerStart),
      ).createShader(outerRect);
    canvas.drawArc(outerRect, outerStart, math.pi * 1.45, false, outerPaint);

    // Inner emerald accent arc rotating counter-clockwise
    final innerRect = Rect.fromCircle(center: center, radius: innerR);
    final innerStart = -progress * 2 * math.pi;
    final innerPaint = Paint()
      ..color = isDark ? const Color(0xFF34D399) : const Color(0xFF0F9D58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(innerRect, innerStart, math.pi * 0.65, false, innerPaint);
  }

  @override
  bool shouldRepaint(covariant _DualRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isDark != isDark;
}
