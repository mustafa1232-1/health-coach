import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme.dart';

class SimpleLineChart extends StatelessWidget {
  final List<(String, double)> points; // (label yyyy-mm-dd, value)
  final double? target;
  final Color color;
  final double height;
  const SimpleLineChart({super.key, required this.points, this.target, this.color = brand, this.height = 200});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return SizedBox(height: height, child: const Center(child: Text('—')));
    final values = points.map((p) => p.$2).toList();
    var minY = values.reduce((a, b) => a < b ? a : b);
    var maxY = values.reduce((a, b) => a > b ? a : b);
    if (target != null) {
      minY = minY < target! ? minY : target!;
      maxY = maxY > target! ? maxY : target!;
    }
    final pad = ((maxY - minY).abs() * .15).clamp(1, double.infinity);
    return SizedBox(
      height: height,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: LineChart(LineChartData(
          minY: minY - pad,
          maxY: maxY + pad,
          gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .4), strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40, getTitlesWidget: (v, m) => Text(numFmt(v), style: const TextStyle(fontSize: 10)))),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: (points.length / 5).ceilToDouble().clamp(1, 1000),
                getTitlesWidget: (v, m) {
                  final i = v.toInt();
                  if (i < 0 || i >= points.length) return const SizedBox.shrink();
                  final s = points[i].$1;
                  return Text(s.length >= 10 ? s.substring(5) : s, style: const TextStyle(fontSize: 10));
                },
              ),
            ),
          ),
          extraLinesData: target == null ? null : ExtraLinesData(horizontalLines: [HorizontalLine(y: target!, color: warnColor, strokeWidth: 1.5, dashArray: [6, 4])]),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].$2)],
              isCurved: true,
              preventCurveOverShooting: true,
              color: color,
              barWidth: 3,
              dotData: FlDotData(show: points.length < 20),
              belowBarData: BarAreaData(show: true, color: color.withValues(alpha: .12)),
            ),
          ],
        )),
      ),
    );
  }
}

class SimpleBarChart extends StatelessWidget {
  final List<(String, double)> bars;
  final double? target;
  final Color color;
  final double height;
  final String Function(double)? fmt;
  const SimpleBarChart({super.key, required this.bars, this.target, this.color = brand, this.height = 200, this.fmt});

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) return SizedBox(height: height, child: const Center(child: Text('—')));
    final maxV = [...bars.map((b) => b.$2), target ?? 0].reduce((a, b) => a > b ? a : b);
    final step = niceStep(maxV <= 0 ? 1 : maxV / 4);
    final top = maxV <= 0 ? step * 4 : ((maxV * 1.05) / step).ceil() * step;
    return SizedBox(
      height: height,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BarChart(BarChartData(
          maxY: top,
          gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: step, getDrawingHorizontalLine: (_) => FlLine(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .4), strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(touchTooltipData: BarTouchTooltipData(getTooltipItem: (g, gi, r, ri) => BarTooltipItem(fmt?.call(r.toY) ?? numFmt(r.toY), const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)))),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44, interval: step, getTitlesWidget: (v, m) => Text(fmt?.call(v) ?? numFmt(v), style: const TextStyle(fontSize: 10)))),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                getTitlesWidget: (v, m) {
                  final i = v.toInt();
                  final every = (bars.length / 7).ceil();
                  if (i < 0 || i >= bars.length || i % every != 0) return const SizedBox.shrink();
                  final s = bars[i].$1;
                  return Text(s.length >= 10 ? s.substring(5) : s, style: const TextStyle(fontSize: 10));
                },
              ),
            ),
          ),
          extraLinesData: target == null ? null : ExtraLinesData(horizontalLines: [HorizontalLine(y: target!, color: warnColor, strokeWidth: 1.5, dashArray: [6, 4])]),
          barGroups: [
            for (var i = 0; i < bars.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: bars[i].$2,
                  width: bars.length > 20 ? 6 : 14,
                  borderRadius: BorderRadius.circular(4),
                  color: target != null && bars[i].$2 > target! * 1.1 ? badColor : color,
                ),
              ]),
          ],
        )),
      ),
    );
  }
}

/// 1, 2, 5 × 10^n step at or above [raw], so axis labels never repeat.
double niceStep(double raw) {
  if (raw <= 1) return 1;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final n = raw / mag;
  return (n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10) * mag;
}
