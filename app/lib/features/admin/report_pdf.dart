import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';

/// Fetches the weekly report for a subscriber and opens the PDF share / print sheet.
Future<void> showReportPdf(BuildContext context, WidgetRef ref, String userId) async {
  final data = await runAction(context, () => ref.read(apiProvider).get('/admin/users/$userId/report'));
  if (data == null || !context.mounted) return;
  await sharePdfFromData(context, data as Json);
}

Future<void> sharePdfFromData(BuildContext context, Json d) async {
  try {
    final bytes = await buildReportPdf(d);
    await Printing.sharePdf(bytes: bytes, filename: 'report-${d['user']['name']}-${d['period']['to']}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errorText(e), error: true);
  }
}

Future<Uint8List> buildReportPdf(Json d) async {
  final rtl = currentLocale == 'ar';
  pw.Font? font, bold;
  try {
    font = await PdfGoogleFonts.notoNaskhArabicRegular();
    bold = await PdfGoogleFonts.notoNaskhArabicBold();
  } catch (_) {}
  final theme = font == null ? null : pw.ThemeData.withFont(base: font, bold: bold, fontFallback: [await PdfGoogleFonts.robotoRegular()]);
  final doc = pw.Document(theme: theme);
  final u = d['user'] as Json;
  final a = d['adherence'] as Json;
  final w = d['weight'] as Json;
  final n = d['nutrition'] as Json;
  final green = PdfColor.fromHex('#12A37F');

  String v(dynamic x, [String suffix = '']) => x == null ? '-' : '$x$suffix';

  pw.Widget kv(String k, String val) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(children: [pw.Expanded(child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700))), pw.Text(val, style: pw.TextStyle(fontWeight: pw.FontWeight.bold))]),
      );

  pw.Widget box(String title, List<pw.Widget> children) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 10),
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: green, fontSize: 13)), pw.SizedBox(height: 6), ...children]),
      );

  final days = (n['days'] as List).cast<Json>();
  final maxCal = days.fold<num>(n['target'] ?? 1, (m, x) => (x['calories'] as num) > m ? x['calories'] : m);

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    margin: const pw.EdgeInsets.all(28),
    build: (c) => [
      pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(color: green, borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(t('weekly_report'), style: pw.TextStyle(color: PdfColors.white, fontSize: 20, fontWeight: pw.FontWeight.bold)),
              pw.Text('${u['name']} · ${u['phone']}', style: const pw.TextStyle(color: PdfColors.white)),
              pw.Text('${d['period']['from']} → ${d['period']['to']}', style: const pw.TextStyle(color: PdfColors.white)),
            ]),
          ),
          pw.Column(children: [
            pw.Text(v(a['score'], '%'), style: pw.TextStyle(color: PdfColors.white, fontSize: 26, fontWeight: pw.FontWeight.bold)),
            pw.Text(t('commitment'), style: const pw.TextStyle(color: PdfColors.white)),
          ]),
        ]),
      ),
      pw.SizedBox(height: 12),
      if (d['course'] != null) pw.Text('${t('program')}: ${d['course']['title']}'),
      pw.SizedBox(height: 8),
      box(t('commitment'), [
        kv(t('meals_on_time'), v(a['mealsOnTimePct'], '%')),
        kv(t('meals_late'), v(a['mealsLatePct'], '%')),
        kv(t('workouts_done'), '${d['workouts']['done']} / ${d['workouts']['scheduled']}'),
        kv(t('sleep_logged'), v(a['sleepLoggedPct'], '%')),
        kv(t('streak'), '${a['streak']} ${t('days')}'),
      ]),
      box(t('weight'), [
        kv(t('start_of_week'), v(w['start'], ' kg')),
        kv(t('end_of_week'), v(w['end'], ' kg')),
        kv(t('change'), v(w['change'], ' kg')),
        kv(t('total_change'), v(w['totalChange'], ' kg')),
        kv('BMI', v(w['bmi'])),
        if (d['measurements'] != null) kv(t('m_waistCm'), v(d['measurements']['waistCm'], ' cm')),
      ]),
      box(t('nutrition'), [
        kv(t('avg_calories'), '${v(n['avgCalories'])} / ${v(n['target'])} kcal'),
        pw.SizedBox(height: 6),
        ...days.map((x) => pw.Row(children: [
              pw.SizedBox(width: 70, child: pw.Text((x['date'] as String).substring(5), style: const pw.TextStyle(fontSize: 9))),
              pw.Expanded(
                child: pw.Stack(children: [
                  pw.Container(height: 8, decoration: pw.BoxDecoration(color: PdfColors.grey200, borderRadius: pw.BorderRadius.circular(4))),
                  pw.Container(height: 8, width: 300 * ((x['calories'] as num) / (maxCal == 0 ? 1 : maxCal)).toDouble(), decoration: pw.BoxDecoration(color: green, borderRadius: pw.BorderRadius.circular(4))),
                ]),
              ),
              pw.SizedBox(width: 50, child: pw.Text('${x['calories']}', style: const pw.TextStyle(fontSize: 9), textAlign: pw.TextAlign.right)),
            ])),
      ]),
      box(t('water_sleep_mood'), [
        kv(t('avg_water'), '${v(d['water']['avgMl'])} / ${v(d['water']['targetMl'])} ml'),
        kv(t('avg_sleep'), v(d['sleep']['avgHours'], ' h')),
        kv(t('sleep_quality'), v(d['sleep']['avgQuality'], ' / 5')),
        kv(t('mood'), v(d['mood']['avgMood'], ' / 5')),
        kv(t('energy'), v(d['mood']['avgEnergy'], ' / 5')),
      ]),
      if ((d['labs'] as List).isNotEmpty) box(t('lab_tests'), (d['labs'] as List).map((l) => kv(l['name'], '${t('status_${l['status']}')}${l['adminComment'] != null ? ' · ${l['adminComment']}' : ''}')).toList()),
      pw.SizedBox(height: 8),
      pw.Text('${t('generated_at')} ${d['generatedAt'].toString().substring(0, 16).replaceAll('T', ' ')}', style: const pw.TextStyle(color: PdfColors.grey600, fontSize: 9)),
    ],
  ));
  return doc.save();
}
