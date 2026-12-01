import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../logic/formatting.dart';
import '../../theme/app_theme.dart';

// 1 group of bars on the chart: a day or a week
class ChartPoint {
  const ChartPoint({
    required this.label,
    required this.title,
    required this.used,
    required this.expected,
    required this.gapText,
  });

  // what shows under the bars, like "Nov 2"
  final String label;
  // the first line of the popup, like "Mon, Nov 2" or "Week of Nov 2"
  final String title;
  final double used;
  // null = no recipe that day, only the used bar shows
  final double? expected;
  // the gap already in words like "+3 pcs" or "0", null when there is no expected
  final String? gapText;
}

// most labels under the chart, more would overlap, the rest are skipped
const int _maxLabels = 10;

// about how many lines across the chart, the step between them is rounded to 1, 2, 5, 10, 20...
const int _lines = 5;

// the step between the lines on the left side, a round number and never under 1
// only number items (whole pieces) are on this chart, so a step like 0.5 pcs would make no sense
// like: tallest bar 23 -> about 4.6 per line -> rounded up to 5
double niceStep(double top) {
  if (top <= 0) return 1;
  final rough = top / _lines;
  // the power of 10 under the rough step, like 1, 10, 100
  final power = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  for (final m in [1, 2, 5, 10]) {
    final step = m * power;
    if (step >= rough) return math.max(1, step);
  }
  return math.max(1, 10 * power);
}

// the analytics bar chart: for each day (or week) a brown bar for used and a caramel bar
// for expected (from orders) right next to it, so the difference is easy to see
// bars and not lines since each day is its own count, a line would look like it goes on between days
// tapping a bar opens a popup with the date, used, expected and the gap (no judging, the owner reads it)
// the popup stays open until the next tap, so the owner doesnt have to keep a finger on it
// fl_chart draws it, x = the place of the group (0, 1, 2...), y = the amount in the item's unit
class UsageChart extends StatefulWidget {
  const UsageChart({super.key, required this.points, required this.unit});

  final List<ChartPoint> points;
  // the item's unit word, like "packs", for the popup
  final String unit;

  @override
  State<UsageChart> createState() => _UsageChartState();
}

class _UsageChartState extends State<UsageChart> {
  // the group with its popup open, null = none
  int? _open;

  @override
  void didUpdateWidget(UsageChart old) {
    super.didUpdateWidget(old);
    // new points (another item, range or by week) = the old popup could point at the wrong bar
    if (old.points != widget.points) _open = null;
  }

  // a tap on a bar opens its popup, a tap on the same bar or next to the bars closes it
  void _onTouch(FlTouchEvent event, BarTouchResponse? response) {
    if (event is! FlTapUpEvent) return;
    final tapped = response?.spot?.touchedBarGroupIndex;
    setState(() => _open = tapped == _open ? null : tapped);
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final small = Theme.of(context).textTheme.bodySmall;
    // show every step-th label so they dont overlap on a long range
    final labelStep = math.max(1, (points.length / _maxLabels).ceil());
    // the tallest bar sets the top, a bit of room is added and it is rounded up to a whole line
    final top = points.fold<double>(
      0,
      (most, point) =>
          math.max(most, math.max(point.used, point.expected ?? 0)),
    );
    final step = niceStep(top);
    final maxY = math.max(step, ((top * 1.1) / step).ceil() * step);

    // LayoutBuilder = gives the width the chart gets, so the bars can be as wide as fits
    return LayoutBuilder(
      builder: (context, size) {
        // the space 1 group gets, the 2 bars take about 2/3 of it, between 2 and 22 px each
        final groupWidth = (size.maxWidth - 50) / math.max(1, points.length);
        final barWidth = (groupWidth / 3).clamp(2.0, 22.0);

        return BarChart(
          BarChartData(
            minY: 0,
            maxY: maxY,
            alignment: BarChartAlignment.spaceAround,
            barGroups: [
              for (var i = 0; i < points.length; i++)
                BarChartGroupData(
                  x: i,
                  barsSpace: barWidth > 6 ? 3 : 1,
                  // [0] = the popup of this group is open, it hangs over the used bar
                  showingTooltipIndicators: i == _open ? const [0] : const [],
                  barRods: [
                    _rod(points[i].used, AppColors.espresso, barWidth),
                    // no recipe that day = no expected bar
                    if (points[i].expected != null)
                      _rod(points[i].expected!, AppColors.caramel, barWidth),
                  ],
                ),
            ],
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 44,
                  interval: step,
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(formatAmount(value), style: small),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (value, meta) {
                    final i = value.round();
                    // only every labelStep-th group gets its label
                    if (i < 0 || i >= points.length || i % labelStep != 0) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      child: Text(points[i].label, style: small),
                    );
                  },
                ),
              ),
            ),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: step,
              getDrawingHorizontalLine: (_) =>
                  const FlLine(color: AppColors.divider, strokeWidth: 1),
            ),
            borderData: FlBorderData(
              show: true,
              border: const Border(
                bottom: BorderSide(color: AppColors.divider),
              ),
            ),
            barTouchData: BarTouchData(
              // false = fl_chart doesnt open and close the popup by itself, _onTouch does
              handleBuiltInTouches: false,
              touchCallback: _onTouch,
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => AppColors.textMain,
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                maxContentWidth: 220,
                getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                    _popup(points[groupIndex]),
              ),
            ),
          ),
        );
      },
    );
  }

  // 1 bar with round top corners
  BarChartRodData _rod(double value, Color color, double width) {
    return BarChartRodData(
      toY: value,
      color: color,
      width: width,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
    );
  }

  // like "Mon, Nov 2 / Used 21 pcs / Expected 18 pcs / Gap +3 pcs"
  BarTooltipItem _popup(ChartPoint point) {
    // w400 = normal weight, otherwise the lines take the bold of the date line above them
    const line = TextStyle(
      color: Colors.white,
      fontSize: 12,
      height: 1.5,
      fontWeight: FontWeight.w400,
    );
    final expected = point.expected;
    final unit = widget.unit;
    return BarTooltipItem(
      '${point.title}\n',
      const TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
      textAlign: TextAlign.left,
      children: [
        TextSpan(text: 'Used ${formatAmount(point.used)} $unit\n', style: line),
        TextSpan(
          text: expected == null
              ? 'Expected: no recipe'
              : 'Expected ${formatAmount(expected)} $unit',
          style: line,
        ),
        if (point.gapText != null)
          TextSpan(text: '\nGap ${point.gapText}', style: line),
      ],
    );
  }
}
