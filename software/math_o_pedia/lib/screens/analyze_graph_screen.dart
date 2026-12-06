import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:math_expressions/math_expressions.dart';
import 'package:katex/katex.dart';
import 'dart:math' as math;
import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import '../widgets/graph_pinch_zoom.dart';

class AnalyzeGraphScreen extends StatefulWidget {
  const AnalyzeGraphScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AnalyzeGraphScreen> createState() => _AnalyzeGraphScreenState();
}

class _AnalyzeGraphScreenState extends State<AnalyzeGraphScreen> {
  // Mode 0 = Formula f(x), Mode 1 = Grid Points
  int _mode = 0;

  final MathFieldEditingController _math = CalculusMathController();
  final TextEditingController _domainMinCtrl =
      TextEditingController(text: '-10');
  final TextEditingController _domainMaxCtrl =
      TextEditingController(text: '10');
  bool _leftArrow = true;
  bool _rightArrow = true;

  final TextEditingController _pointsController = TextEditingController(
    text: '-2 -1\n-1 6\n1 2\n2 6',
  );

  List<FlSpot> _curveSpots = [];
  List<FlSpot> _maxSpots = [];
  List<FlSpot> _minSpots = [];
  double _minX = -10;
  double _maxX = 10;
  double _yMin = -10;
  double _yMax = 10;
  String _result = 'Enter a function or points, then tap Analyze.';

  static const double _chartPad = 8;
  static const double _titleL = 40;
  static const double _titleR = 40;
  static const double _titleT = 20;
  static const double _titleB = 30;

  String _fmtNum(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-3) {
      return v.round().toString();
    }
    final r = Rational.fromDouble(v, maxDen: 100);
    if (((r.num / r.den) - v).abs() < 1e-3) {
      return r.den == 1 ? '${r.num}' : r'\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  void _analyze() {
    if (_mode == 0) {
      _analyzeFormula();
    } else {
      _analyzePoints();
    }
  }

  void _analyzeFormula() {
    final raw = _math.currentEditingValue().trim();
    final solver = latexToSolver(raw);
    if (solver.isEmpty) {
      setState(() => _result = 'Enter a function f(x) first.');
      return;
    }

    final dMin = double.tryParse(_domainMinCtrl.text) ?? -10.0;
    final dMax = double.tryParse(_domainMaxCtrl.text) ?? 10.0;
    if (dMax <= dMin) {
      setState(() => _result = 'Max x must be greater than Min x.');
      return;
    }

    try {
      final expr = GrammarParser().parse(solver);
      final cm = ContextModel();

      double evalAt(double x) {
        cm.bindVariableName('x', Number(x));
        final v = expr.evaluate(EvaluationType.REAL, cm);
        return v is num ? v.toDouble() : double.nan;
      }

      // Golden-section search for local extremum on [a, b]
      double refineExtremum(double a, double b, {required bool findMax}) {
        const phi = 0.6180339887498949;
        double x1 = b - phi * (b - a);
        double x2 = a + phi * (b - a);
        double f1 = evalAt(x1);
        double f2 = evalAt(x2);
        for (int i = 0; i < 40; i++) {
          final cond = findMax ? (f1 > f2) : (f1 < f2);
          if (cond) {
            b = x2;
            x2 = x1;
            f2 = f1;
            x1 = b - phi * (b - a);
            f1 = evalAt(x1);
          } else {
            a = x1;
            x1 = x2;
            f1 = f2;
            x2 = a + phi * (b - a);
            f2 = evalAt(x2);
          }
        }
        return (a + b) / 2;
      }

      // Sample across [-50, 50] for smooth wide-screen plotting,
      // while analyzing extrema on [dMin, dMax].
      final spots = <FlSpot>[];
      for (double x = -50.0; x <= 50.0001; x += 0.05) {
        final y = evalAt(x);
        if (y.isFinite && !y.isNaN && y.abs() < 1e4) {
          spots.add(FlSpot(x, y));
        }
      }

      final scanPts = <({double x, double y})>[];
      const steps = 400;
      final dx = (dMax - dMin) / steps;
      for (int i = 0; i <= steps; i++) {
        final x = dMin + i * dx;
        final y = evalAt(x);
        if (y.isFinite && !y.isNaN && y.abs() < 1e5) {
          scanPts.add((x: x, y: y));
        }
      }

      if (scanPts.length < 3) {
        setState(() => _result = 'Function produced too few real points.');
        return;
      }

      // Detect local turning points (sign changes in first difference)
      final turns = <({double x, double y, bool isMax})>[];
      for (int i = 1; i < scanPts.length - 1; i++) {
        final p0 = scanPts[i - 1];
        final p1 = scanPts[i];
        final p2 = scanPts[i + 1];
        // Ensure continuous neighbor spacing (skip vertical asymptotes)
        if ((p1.x - p0.x).abs() > dx * 2 || (p2.x - p1.x).abs() > dx * 2) {
          continue;
        }
        if ((p1.y - p0.y).abs() > 50 || (p2.y - p1.y).abs() > 50) {
          continue;
        }

        if (p1.y >= p0.y && p1.y > p2.y) {
          final rx = refineExtremum(p0.x, p2.x, findMax: true);
          final ry = evalAt(rx);
          if (turns.isEmpty || (rx - turns.last.x).abs() > 1e-2) {
            turns.add((x: rx, y: ry, isMax: true));
          }
        } else if (p1.y <= p0.y && p1.y < p2.y) {
          final rx = refineExtremum(p0.x, p2.x, findMax: false);
          final ry = evalAt(rx);
          if (turns.isEmpty || (rx - turns.last.x).abs() > 1e-2) {
            turns.add((x: rx, y: ry, isMax: false));
          }
        }
      }

      // Build ordered key nodes: left boundary -> turning points -> right boundary
      final nodes = <({double x, double y, bool isLeftInf, bool isRightInf})>[
        (
          x: scanPts.first.x,
          y: scanPts.first.y,
          isLeftInf: _leftArrow,
          isRightInf: false,
        ),
        for (final t in turns)
          (x: t.x, y: t.y, isLeftInf: false, isRightInf: false),
        (
          x: scanPts.last.x,
          y: scanPts.last.y,
          isLeftInf: false,
          isRightInf: _rightArrow,
        ),
      ];

      _buildReportAndChart(
        nodes: nodes,
        turns: turns,
        curveSpots: spots,
        yRangePts: scanPts.map((p) => p.y).toList(),
      );
    } catch (e) {
      setState(() => _result = 'Parse error: $e\nSolver: $solver');
    }
  }

  void _analyzePoints() {
    final lines = _pointsController.text.trim().split('\n');
    final pts = <(double, double)>[];
    for (final line in lines) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final x = double.tryParse(parts[0]);
      final y = double.tryParse(parts[1]);
      if (x == null || y == null) {
        setState(() => _result = 'Invalid point: "$line"');
        return;
      }
      pts.add((x, y));
    }
    if (pts.length < 2) {
      setState(() => _result = 'Enter at least two points, one per line: x y');
      return;
    }
    pts.sort((a, b) => a.$1.compareTo(b.$1));

    final turns = <({double x, double y, bool isMax})>[];
    for (int i = 1; i < pts.length - 1; i++) {
      final (x, y) = pts[i];
      final prev = pts[i - 1].$2;
      final next = pts[i + 1].$2;
      if (y > prev && y > next) {
        turns.add((x: x, y: y, isMax: true));
      } else if (y < prev && y < next) {
        turns.add((x: x, y: y, isMax: false));
      }
    }

    final nodes = <({double x, double y, bool isLeftInf, bool isRightInf})>[
      for (int i = 0; i < pts.length; i++)
        (
          x: pts[i].$1,
          y: pts[i].$2,
          isLeftInf: i == 0 && _leftArrow,
          isRightInf: i == pts.length - 1 && _rightArrow,
        ),
    ];

    _buildReportAndChart(
      nodes: nodes,
      turns: turns,
      curveSpots: pts.map((p) => FlSpot(p.$1, p.$2)).toList(),
      yRangePts: pts.map((p) => p.$2).toList(),
    );
  }

  void _buildReportAndChart({
    required List<({double x, double y, bool isLeftInf, bool isRightInf})>
        nodes,
    required List<({double x, double y, bool isMax})> turns,
    required List<FlSpot> curveSpots,
    required List<double> yRangePts,
  }) {
    final increasing = <String>[];
    final decreasing = <String>[];
    final constant = <String>[];

    for (int i = 0; i < nodes.length - 1; i++) {
      final a = nodes[i];
      final b = nodes[i + 1];
      final leftStr = a.isLeftInf ? r'-\infty' : _fmtNum(a.x);
      final rightStr = b.isRightInf ? r'\infty' : _fmtNum(b.x);
      final interval = '($leftStr, $rightStr)';

      if ((b.y - a.y).abs() < 1e-4) {
        constant.add(interval);
      } else if (b.y > a.y) {
        increasing.add(interval);
      } else {
        decreasing.add(interval);
      }
    }

    final localMaxTex = turns
        .where((t) => t.isMax)
        .map((t) => '${_fmtNum(t.y)} \\text{ at } x = ${_fmtNum(t.x)}')
        .toList();
    final localMinTex = turns
        .where((t) => !t.isMax)
        .map((t) => '${_fmtNum(t.y)} \\text{ at } x = ${_fmtNum(t.x)}')
        .toList();

    // Absolute extrema check (considering end-behavior arrows)
    final leftNode = nodes.first;
    final rightNode = nodes.last;
    final leftGoesPosInf =
        leftNode.isLeftInf && nodes.length > 1 && nodes[1].y < leftNode.y;
    final leftGoesNegInf =
        leftNode.isLeftInf && nodes.length > 1 && nodes[1].y > leftNode.y;
    final rightGoesPosInf = rightNode.isRightInf &&
        nodes.length > 1 &&
        nodes[nodes.length - 2].y < rightNode.y;
    final rightGoesNegInf = rightNode.isRightInf &&
        nodes.length > 1 &&
        nodes[nodes.length - 2].y > rightNode.y;

    String absMaxTex;
    if (leftGoesPosInf || rightGoesPosInf) {
      absMaxTex = r'\text{None } (\to \infty)';
    } else {
      final best = nodes.reduce((a, b) => a.y >= b.y ? a : b);
      absMaxTex = '${_fmtNum(best.y)} \\text{ at } x = ${_fmtNum(best.x)}';
    }

    String absMinTex;
    if (leftGoesNegInf || rightGoesNegInf) {
      absMinTex = r'\text{None } (\to -\infty)';
    } else {
      final best = nodes.reduce((a, b) => a.y <= b.y ? a : b);
      absMinTex = '${_fmtNum(best.y)} \\text{ at } x = ${_fmtNum(best.x)}';
    }

    final texLines = <String>[
      r'\text{Increasing: } ' +
          (increasing.isEmpty ? r'\text{none}' : increasing.join(r' \cup ')),
      r'\text{Decreasing: } ' +
          (decreasing.isEmpty ? r'\text{none}' : decreasing.join(r' \cup ')),
      if (constant.isNotEmpty) r'\text{Constant: } ' + constant.join(r' \cup '),
      r'\text{Local Max: } ' +
          (localMaxTex.isEmpty ? r'\text{none}' : localMaxTex.join(',\\; ')),
      r'\text{Local Min: } ' +
          (localMinTex.isEmpty ? r'\text{none}' : localMinTex.join(',\\; ')),
      r'\text{Absolute Max: } ' + absMaxTex,
      r'\text{Absolute Min: } ' + absMinTex,
    ];

    double lo = -1, hi = 1;
    for (final y in yRangePts) {
      lo = math.min(lo, y);
      hi = math.max(hi, y);
    }

    setState(() {
      _curveSpots = curveSpots;
      _maxSpots =
          turns.where((t) => t.isMax).map((t) => FlSpot(t.x, t.y)).toList();
      _minSpots =
          turns.where((t) => !t.isMax).map((t) => FlSpot(t.x, t.y)).toList();
      _yMin = lo - 1;
      _yMax = hi + 1;
      _result = 'LATEX:${texLines.join(r' \\ ')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Expanded(
          flex: 3,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Formula f(x)')),
                  ButtonSegment(value: 1, label: Text('Grid Points')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 10),
              if (_mode == 0) ...[
                CalculusMathField(
                  controller: _math,
                  label: 'Function f(x)',
                  onSubmitted: _analyze,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Scan x: '),
                    SizedBox(
                      width: 55,
                      child: TextField(
                        controller: _domainMinCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            signed: true, decimal: true),
                        decoration: const InputDecoration(isDense: true),
                      ),
                    ),
                    const Text(' to '),
                    SizedBox(
                      width: 55,
                      child: TextField(
                        controller: _domainMaxCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            signed: true, decimal: true),
                        decoration: const InputDecoration(isDense: true),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const Text(
                  'Turning & boundary points (one per line: x y):',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _pointsController,
                  maxLines: 4,
                  style: const TextStyle(fontFamily: 'monospace'),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
              Row(
                children: [
                  Checkbox(
                    value: _leftArrow,
                    onChanged: (v) => setState(() => _leftArrow = v ?? false),
                  ),
                  const Text('Left arrow (−∞)'),
                  const SizedBox(width: 12),
                  Checkbox(
                    value: _rightArrow,
                    onChanged: (v) => setState(() => _rightArrow = v ?? false),
                  ),
                  const Text('Right arrow (∞)'),
                ],
              ),
              ElevatedButton(
                onPressed: _analyze,
                child: const Text('Analyze'),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                color: Colors.grey.shade100,
                child: _result.startsWith('LATEX:')
                    ? SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Math(
                          _result.substring(6),
                          displayMode: false,
                          fontSize: 15,
                        ),
                      )
                    : Text(
                        _result,
                        style: const TextStyle(fontSize: 15, height: 1.4),
                      ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          flex: 2,
          child: LayoutBuilder(
            builder: (context, c) {
              final plotW = c.maxWidth - 2 * _chartPad - _titleL - _titleR;
              final plotH = c.maxHeight - 2 * _chartPad - _titleT - _titleB;

              final ySpan = _yMax - _yMin;
              final xHalfSpan = (plotW > 0 && plotH > 0)
                  ? (ySpan * (plotW / plotH)) / 2
                  : 10.0;
              _minX = -xHalfSpan;
              _maxX = xHalfSpan;

              return Padding(
                padding: const EdgeInsets.all(_chartPad),
                child: GraphPinchZoom(
                  minX: _minX,
                  maxX: _maxX,
                  minY: _yMin,
                  maxY: _yMax,
                  insets: const EdgeInsets.fromLTRB(
                      _titleL, _titleT, _titleR, _titleB),
                  builder: (view) => LineChart(
                  LineChartData(
                    lineTouchData: const LineTouchData(enabled: false),
                    lineBarsData: [
                      if (_curveSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _curveSpots,
                          isCurved: _mode == 1,
                          color: Colors.indigo,
                          barWidth: 2,
                          dotData: const FlDotData(show: false),
                        ),
                      if (_maxSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _maxSpots,
                          isCurved: false,
                          color: Colors.green,
                          barWidth: 0,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                              radius: 5,
                              color: Colors.green,
                              strokeWidth: 2,
                              strokeColor: Colors.white,
                            ),
                          ),
                        ),
                      if (_minSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _minSpots,
                          isCurved: false,
                          color: Colors.red,
                          barWidth: 0,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                              radius: 5,
                              color: Colors.red,
                              strokeWidth: 2,
                              strokeColor: Colors.white,
                            ),
                          ),
                        ),
                    ],
                    minX: view.minX,
                    maxX: view.maxX,
                    minY: view.minY,
                    maxY: view.maxY,
                    clipData: const FlClipData.all(),
                    titlesData: const FlTitlesData(
                      show: true,
                      leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                              showTitles: true, reservedSize: _titleL)),
                      rightTitles: AxisTitles(
                          sideTitles: SideTitles(
                              showTitles: true, reservedSize: _titleR)),
                      topTitles: AxisTitles(
                          sideTitles: SideTitles(
                              showTitles: true, reservedSize: _titleT)),
                      bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                              showTitles: true, reservedSize: _titleB)),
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
              );
            },
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Analyze Graph')),
      body: body,
    );
  }

  @override
  void dispose() {
    _math.dispose();
    _domainMinCtrl.dispose();
    _domainMaxCtrl.dispose();
    _pointsController.dispose();
    super.dispose();
  }
}
