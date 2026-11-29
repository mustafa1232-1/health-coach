import 'package:intl/intl.dart';

String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String today() => ymd(DateTime.now());

DateTime? parseDate(dynamic s) => s == null ? null : DateTime.tryParse(s.toString())?.toLocal();

String fmtDate(dynamic s, String locale) {
  final d = s is DateTime ? s : parseDate(s);
  if (d == null) return '-';
  return DateFormat.yMMMd(locale).format(d);
}

String fmtDateTime(dynamic s, String locale) {
  final d = s is DateTime ? s : parseDate(s);
  if (d == null) return '-';
  return DateFormat.yMMMd(locale).add_jm().format(d);
}

String fmtTime(dynamic s, String locale) {
  final d = s is DateTime ? s : parseDate(s);
  if (d == null) return '';
  return DateFormat.jm(locale).format(d);
}

/// "16:00" -> "4:00 PM" / "4:00 م"
String fmtHm(String? hm, String locale) {
  if (hm == null || !hm.contains(':')) return hm ?? '';
  final p = hm.split(':');
  return DateFormat.jm(locale).format(DateTime(2000, 1, 1, int.parse(p[0]), int.parse(p[1])));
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
