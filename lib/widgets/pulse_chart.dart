import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class PulseChart extends StatelessWidget {
  final List<double> dataPoints;

  const PulseChart({Key? key, required this.dataPoints}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (dataPoints.isEmpty) {
      return const Center(
        child: Text("Waiting for signal...", style: TextStyle(color: Colors.white70)),
      );
    }

    final spots = dataPoints.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value);
    }).toList();

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: 256, // matching _windowSize
        minY: -1.2,
        maxY: 1.2,
        gridData: FlGridData(show: false),
        titlesData: FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: Colors.redAccent,
            barWidth: 2,
            isStrokeCapRound: true,
            dotData: FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: Colors.redAccent.withOpacity(0.2),
            ),
          ),
        ],
      ),
    );
  }
}
