import 'package:intl/intl.dart';

final NumberFormat _enInFormat = NumberFormat('#,##,##0.#', 'en_IN');

double round1(num? value) {
  if (value == null || !value.isFinite) return 0;
  final rounded = (value * 10).roundToDouble() / 10;
  return rounded == 0 ? 0 : rounded;
}

String formatNum1(num? value) {
  return _enInFormat.format(round1(value));
}

String formatInr(num? value) {
  final r = round1(value);
  if (r < 0) {
    return '-₹${_enInFormat.format(r.abs())}';
  }
  return '₹${_enInFormat.format(r)}';
}
