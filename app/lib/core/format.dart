import 'package:intl/intl.dart';

/// Keeps a run of numbers/units left-to-right inside Arabic text ("0 / 1,900 kcal").
String ltr(String s) => '\u2066$s\u2069';

const _eastern = '٠١٢٣٤٥٦٧٨٩';
/// Uses Western digits everywhere so dates match the rest of the numbers in the app.
String westernDigits(String s) {
  final b = StringBuffer();
  for (final c in s.runes) {
    final i = _eastern.indexOf(String.fromCharCode(c));
    b.write(i >= 0 ? '$i' : String.fromCharCode(c));
  }
  return b.toString();
}

String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String today() => ymd(DateTime.now());

DateTime? parseDate(dynamic s) => s == null ? null : DateTime.tryParse(s.toString())?.toLocal();

String fmtDate(dynamic s, String locale) {
  final d = s is DateTime ? s : parseDate(s);
  if (d == null) return '-';
  return westernDigits(DateFormat.yMMMd(locale).format(d));
}

String fmtDateTime(dynamic s, String locale) {
  final d = s is DateTime ? s : parseDate(s);
  if (d == null) return '-';
  return westernDigits(DateFormat.yMMMd(locale).add_jm().format(d));
}

String fmtTime(dynamic s, String locale) {
  final d = s is DateTime ? s : parseDate(s);
  if (d == null) return '';
  return westernDigits(DateFormat.jm(locale).format(d));
}

/// "16:00" -> "4:00 PM" / "4:00 م"
String fmtHm(String? hm, String locale) {
  if (hm == null || !hm.contains(':')) return hm ?? '';
  final p = hm.split(':');
  return westernDigits(DateFormat.jm(locale).format(DateTime(2000, 1, 1, int.parse(p[0]), int.parse(p[1]))));
}

String money(num? v, {String currency = 'IQD'}) {
  if (v == null) return '-';
  return '${NumberFormat.decimalPattern('en').format(v.round())} $currency';
}

String numFmt(num? v, {int digits = 0}) {
  if (v == null) return '-';
  return digits == 0 ? NumberFormat.decimalPattern('en').format(v.round()) : v.toStringAsFixed(digits);
}

num? toNum(dynamic v) => v is num ? v : (v == null ? null : num.tryParse(v.toString()));
