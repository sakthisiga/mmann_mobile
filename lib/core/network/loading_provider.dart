import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/app_colors.dart';

class LoadingState {
  final int readCount;
  final int writeCount;

  const LoadingState({this.readCount = 0, this.writeCount = 0});

  bool get isReading => readCount > 0;
  bool get isWriting => writeCount > 0;
  bool get isLoading => readCount > 0 || writeCount > 0;
}

class GlobalLoadingNotifier extends StateNotifier<LoadingState> {
  GlobalLoadingNotifier() : super(const LoadingState());

  void _safeUpdate(VoidCallback fn) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => fn());
    } else {
      fn();
    }
  }

  void begin({required bool isWrite}) {
    _safeUpdate(() {
      if (isWrite) {
        state = LoadingState(
          readCount: state.readCount,
          writeCount: state.writeCount + 1,
        );
      } else {
        state = LoadingState(
          readCount: state.readCount + 1,
          writeCount: state.writeCount,
        );
      }
    });
  }

  void end({required bool isWrite}) {
    _safeUpdate(() {
      if (isWrite) {
        state = LoadingState(
          readCount: state.readCount,
          writeCount: state.writeCount > 0 ? state.writeCount - 1 : 0,
        );
      } else {
        state = LoadingState(
          readCount: state.readCount > 0 ? state.readCount - 1 : 0,
          writeCount: state.writeCount,
        );
      }
    });
  }

  void reset() {
    _safeUpdate(() {
      state = const LoadingState();
    });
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
/// - On `GET` requests: displays a crisp top progress bar + compact floating
///   loading pill so every screen gives immediate visual feedback.
/// - On `POST`/`PUT`/`PATCH`/`DELETE`: displays a blocking scrim with a
///   centered card (`AbsorbPointer` + `ModalBarrier`) to physically prevent
///   double-taps and duplicate entries.
class GlobalLoadingOverlay extends ConsumerWidget {
  final Widget child;

  const GlobalLoadingOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(globalLoadingProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      children: [
        child,
        if (loading.isReading && !loading.isWriting) ...[
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: LinearProgressIndicator(
                minHeight: 3,
                color: isDark ? AppColors.darkPrimary : AppColors.lightPrimary,
                backgroundColor: const Color(0x331423C8),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: IgnorePointer(
                child: Center(
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(20),
                    color: isDark ? const Color(0xFF1A2233) : Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isDark
                                  ? AppColors.darkPrimary
                                  : AppColors.lightPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Loading...',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0D0E12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (loading.isWriting) ...[
          const ModalBarrier(
            dismissible: false,
            color: Color(0x55000000),
          ),
          Center(
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              color: isDark ? const Color(0xFF1A2233) : Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.8,
                        color: isDark
                            ? AppColors.darkPrimary
                            : AppColors.lightPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Processing...',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF0D0E12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
