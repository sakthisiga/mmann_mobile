import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';

/// Shared in-memory cache for `/v1/settings/autocomplete` so navigating between
/// Settings, Documents, Plots, Harvest Rounds, and Common Finance does not
/// repeatedly re-fetch the same autocomplete list.
class AutocompleteSettingsNotifier
    extends StateNotifier<List<Map<String, dynamic>>> {
  final Ref _ref;
  bool _loaded = false;
  Future<List<Map<String, dynamic>>>? _inFlight;

  AutocompleteSettingsNotifier(this._ref) : super(const []);

  bool get isLoaded => _loaded;

  Future<List<Map<String, dynamic>>> load({bool forceRefresh = false}) {
    if (!forceRefresh && _loaded) {
      return Future.value(state);
    }
    final existing = _inFlight;
    if (existing != null) return existing;

    final future = _fetch();
    _inFlight = future;
    future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    return future;
  }

  Future<List<Map<String, dynamic>>> _fetch() async {
    try {
      final res = await _ref.read(dioProvider).get('/v1/settings/autocomplete');
      if (res.data is List) {
        final items = (res.data as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (mounted) {
          state = items;
          _loaded = true;
        }
        return items;
      }
    } catch (_) {}
    return state;
  }

  void invalidate() {
    _loaded = false;
  }

  void reset() {
    _loaded = false;
    _inFlight = null;
    state = const [];
  }
}

final autocompleteSettingsProvider = StateNotifierProvider<
    AutocompleteSettingsNotifier, List<Map<String, dynamic>>>((ref) {
  return AutocompleteSettingsNotifier(ref);
});
