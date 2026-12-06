import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

import '../utils/rational.dart';
import '../widgets/graph_pinch_zoom.dart';

/// Inflation model: current rate vs cumulative cost to the dollar
/// over a long horizon (default 100 years) using a standard basket (CPI).
class InflationScreen extends StatefulWidget {
  const InflationScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<InflationScreen> createState() => _InflationScreenState();
}

class _InflationScreenState extends State<InflationScreen> {
  final TextEditingController _rate = TextEditingController(text: '2.5');
  final TextEditingController _years = TextEditingController(text: '100');
  final TextEditingController _startAmount = TextEditingController(text: '1');

  String _output = 'Enter the annual rate and years, then Calculate.';
  List<FlSpot> _initialSpots = const [];
  List<FlSpot> _realSpots = const [];
  List<FlSpot> _deltaSpots = const [];
  double _chartMaxX = 1;
  double _chartMaxY = 1;
  double _chartMinY = 0;
  String? _chartCaption;
  double? _horizonYear;

  @override
  void dispose() {
    _rate.dispose();
    _years.dispose();
    _startAmount.dispose();
    super.dispose();
  }

  String _fmt(double v) => rationalTex(v);

  void _calculate() {
    final ratePct = double.tryParse(_rate.text.trim()) ?? 0;
    final years = int.tryParse(_years.text.trim()) ?? 100;
    final start = double.tryParse(_startAmount.text.trim()) ?? 1;

    if (years <= 0 || years > 500 || start <= 0 || ratePct <= -100) {
      setState(() {
        _output =
            'Years must be 1–500. Starting amount must be positive. Rate must be above -100%.';
        _clearChart();
      });
      return;
    }

    final r = ratePct / 100.0;
    final factor = math.pow(1 + r, years).toDouble();
    final cumulativePct = (factor - 1) * 100;
    final purchasingPower = start / factor;
    final dollarsNeeded = start * factor;
    final annualChange = ratePct;

    final lines = <String>[
      r'\textbf{Current annual rate (standard basket)}',
      r'i = ' + _fmt(annualChange) + r'\%',
      '',
      r'\textbf{Cumulative factor over ' + years.toString() + r' years}',
      r'(1 + r)^{N} = (1 + ' +
          _fmt(r) +
          r')^{' +
          years.toString() +
          r'} = ' +
          _fmt(factor),
      r'\text{Cumulative inflation} = ' + _fmt(cumulativePct) + r'\%',
      '',
      r'\textbf{Purchasing power of \$' + moneyTex(start) + r'}',
      r'\text{Remaining purchasing power} = \dfrac{' +
          moneyTex(start) +
          r'}{(1+r)^N} = \$' +
          moneyTex(purchasingPower),
      '',
      r'\textbf{Dollars needed today to equal past \$' + moneyTex(start) + r'}',
      r'\text{Dollars needed} = ' +
          moneyTex(start) +
          r' \times (1+r)^N = \$' +
          moneyTex(dollarsNeeded),
      '',
      r'\textbf{Comparison}',
      r'\text{Current rate of change: } ' +
          _fmt(annualChange) +
          r'\% \text{ per year}',
      r'\text{Cumulative cost over } ' +
          years.toString() +
          r' \text{ years: } ' +
          _fmt(cumulativePct) +
          r'\%',
      if (r > 0)
        r'\text{Real value is } 1\% \text{ of the start at year } ' +
            _fmt(math.log(100) / math.log(1 + r)),
    ];

    final body =
        lines.where((l) => l.isNotEmpty).map((l) => '& $l').join(r' \\ ');
    final chart = _buildChart(start: start, rate: r, horizon: years);
    setState(() {
      _output = 'LATEX:\\begin{aligned}$body\\end{aligned}';
      _initialSpots = chart.initial;
      _realSpots = chart.real;
      _deltaSpots = chart.delta;
      _chartMaxX = chart.maxX;
      _chartMaxY = chart.maxY;
      _chartMinY = chart.minY;
      _chartCaption = chart.caption;
      _horizonYear = chart.horizon;
    });
  }

  void _clearChart() {
    _initialSpots = const [];
    _realSpots = const [];
    _deltaSpots = const [];
    _chartCaption = null;
    _horizonYear = null;
  }

  /// Real value is the purchasing power left. The delta is the initial
  /// amount minus that real value. Worthless means 1% of the start remains.
  _InflationChart _buildChart({
    required double start,
    required double rate,
    required int horizon,
  }) {
    double? worthlessYear;
    if (rate > 0) {
      worthlessYear = math.log(100) / math.log(1 + rate);
    }
    final end = worthlessYear == null
        ? horizon.toDouble()
        : math.min(worthlessYear, 2000).toDouble();
    const steps = 80;
    final initial = <FlSpot>[];
    final real = <FlSpot>[];
    final delta = <FlSpot>[];
    var minY = 0.0;
    var maxY = start;
    for (var i = 0; i <= steps; i++) {
      final t = end * i / steps;
      final growth = math.pow(1 + rate, t).toDouble();
      final realValue = start / growth;
      final lost = start - realValue;
      initial.add(FlSpot(t, start));
      real.add(FlSpot(t, realValue));
      delta.add(FlSpot(t, lost));
      minY = math.min(minY, math.min(realValue, lost));
      maxY = math.max(maxY, math.max(realValue, lost));
    }
    final pad = (maxY - minY) * 0.08;
    final year = worthlessYear;
    final caption = rate <= 0 || year == null
        ? 'This rate does not make the amount worthless. The chart covers the $horizon-year horizon. Value lost is the initial amount minus the real value.'
        : year > 2000
            ? 'Value lost is the initial amount minus the real value. Real value is still above 1% of the start after 2000 years (worthless at year ${year.round()}).'
            : 'Value lost is the initial amount minus the real value. Worthless at year ${year.round()}, when real value is 1% of the start. Dashed line: year $horizon.';
    return _InflationChart(
      initial: initial,
      real: real,
      delta: delta,
      maxX: end,
      minY: minY - pad,
      maxY: maxY + pad,
      caption: caption,
      horizon: horizon.toDouble(),
    );
  }

  Widget _num(TextEditingController c, String label) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Inflation Model — Current Rate vs Cumulative',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        _num(_rate, 'Annual inflation rate (%)'),
        Row(children: [
          Expanded(child: _num(_years, 'Years (default 100)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_startAmount, 'Starting amount (\$)')),
        ]),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(8),
          color: Colors.amber.shade50,
          child: const Text(
            'Uses a constant annual rate on a standard basket (CPI-style). The chart is the gap between the starting amount and the real purchasing power, drawn out to the year the real value is 1% of the start.',
            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton(onPressed: _calculate, child: const Text('Calculate')),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          color: Colors.grey.shade100,
          child: _output.startsWith('LATEX:')
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Math(_output.substring(6),
                      displayMode: true, fontSize: 14),
                )
              : Text(_output),
        ),
        if (_realSpots.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Initial value to real value',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: const [
              _LegendDot(color: Colors.blueGrey, label: 'Initial value'),
              _LegendDot(color: Colors.teal, label: 'Real value'),
              _LegendDot(color: Colors.deepOrange, label: 'Value lost'),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 280,
            child: GraphPinchZoom(
              minX: 0,
              maxX: _chartMaxX,
              minY: _chartMinY,
              maxY: _chartMaxY,
              insets: const EdgeInsets.fromLTRB(66, 0, 0, 50),
              builder: (view) => LineChart(
              LineChartData(
                lineTouchData: const LineTouchData(enabled: false),
                minX: view.minX,
                maxX: view.maxX,
                minY: view.minY,
                maxY: view.maxY,
                lineBarsData: [
                  LineChartBarData(
                    spots: _initialSpots,
                    isCurved: false,
                    color: Colors.blueGrey,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: _realSpots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: Colors.teal,
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: _deltaSpots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: Colors.deepOrange,
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                  ),
                ],
                betweenBarsData: [
                  BetweenBarsData(
                    fromIndex: 0,
                    toIndex: 1,
                    color: const Color(0x33E65100),
                  ),
                ],
                extraLinesData: ExtraLinesData(
                  verticalLines: [
                    if (_horizonYear != null &&
                        _horizonYear! > 0 &&
                        _horizonYear! < _chartMaxX - 0.5)
                      VerticalLine(
                        x: _horizonYear!,
                        color: Colors.indigo,
                        strokeWidth: 1.5,
                        dashArray: [4, 4],
                      ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    axisNameWidget: const Text('Years'),
                    axisNameSize: 22,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: _axisInterval(view.xSpan),
                      getTitlesWidget: (value, meta) => Text(
                        value.toStringAsFixed(0),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  leftTitles: AxisTitles(
                    axisNameWidget: const Text('Dollars'),
                    axisNameSize: 22,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      getTitlesWidget: (value, meta) => Text(
                        moneyTex(value),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  horizontalInterval: graphGridStep(view.ySpan),
                  verticalInterval: graphGridStep(view.xSpan),
                ),
                borderData: FlBorderData(show: true),
              ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _chartCaption ?? '',
            style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
          ),
        ],
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Inflation Model')),
      body: body,
    );
  }
}

double _axisInterval(double maxX) {
  if (maxX <= 10) return 1;
  if (maxX <= 50) return 10;
  if (maxX <= 200) return 25;
  if (maxX <= 500) return 50;
  return 100;
}

class _InflationChart {
  const _InflationChart({
    required this.initial,
    required this.real,
    required this.delta,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.caption,
    required this.horizon,
  });

  final List<FlSpot> initial;
  final List<FlSpot> real;
  final List<FlSpot> delta;
  final double maxX;
  final double minY;
  final double maxY;
  final String caption;
  final double horizon;
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 3, color: color),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
