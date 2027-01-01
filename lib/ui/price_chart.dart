import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/money.dart';
import '../data/models.dart';

final _axisDate = DateFormat('d MMM', 'tr');
final _compact = NumberFormat.compact(locale: 'tr');

/// Fiyatın zaman içindeki seyri. Fiyat iki kayıt arasında sabit kabul edilir,
/// bu yüzden basamaklı çizilir; son nokta ilanın son görüldüğü ana uzatılır.
class PriceChart extends StatelessWidget {
  const PriceChart({super.key, required this.points, required this.until, this.currency});

  final List<PricePoint> points;
  final DateTime until;
  final String? currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);

    final spots = [
      for (final p in points) FlSpot(p.at.millisecondsSinceEpoch.toDouble(), p.amount.toDouble()),
    ];
    final end = until.millisecondsSinceEpoch.toDouble();
    if (end > spots.last.x) spots.add(FlSpot(end, spots.last.y));

    final minX = spots.first.x;
    final maxX = spots.last.x;
    final prices = points.map((p) => p.amount);
    final low = prices.reduce((a, b) => a < b ? a : b).toDouble();
    final high = prices.reduce((a, b) => a > b ? a : b).toDouble();
    final pad = (high - low) * 0.15 + 1;

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          minY: low - pad,
          maxY: high + pad,
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                getTitlesWidget: (value, meta) {
                  // Uçlardaki yuvarlak olmayan etiketler üst üste binmesin.
                  if (value == meta.min || value == meta.max) return const SizedBox.shrink();
                  return SideTitleWidget(meta: meta, child: Text(_compact.format(value), style: labelStyle));
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: maxX - minX,
                getTitlesWidget: (value, meta) {
                  final date = _axisDate.format(DateTime.fromMillisecondsSinceEpoch(value.round()));
                  return SideTitleWidget(
                    meta: meta,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                    child: Text(date, style: labelStyle),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (touched) => [
                for (final t in touched)
                  LineTooltipItem(
                    '${formatPrice(t.y.round(), currency)}\n'
                    '${_axisDate.format(DateTime.fromMillisecondsSinceEpoch(t.x.round()))}',
                    TextStyle(color: scheme.onInverseSurface, fontSize: 12),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isStepLineChart: true,
              color: scheme.primary,
              barWidth: 2.5,
              dotData: const FlDotData(),
              belowBarData: BarAreaData(show: true, color: scheme.primary.withValues(alpha: 0.10)),
            ),
          ],
        ),
      ),
    );
  }
}
