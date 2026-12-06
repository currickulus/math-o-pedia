import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:math_expressions/math_expressions.dart';
import 'package:katex/katex.dart';
import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import '../widgets/graph_pinch_zoom.dart';

class Piece {
  String formula;
  String condition;
  Color color;
  Piece(this.formula, this.condition, this.color);
}

class PlottedPiece {
  final List<FlSpot> spots;
  final Color color;
  PlottedPiece(this.spots, this.color);
}

class EndpointDot {
  final FlSpot spot;
  final bool filled;
  final Color color;
  EndpointDot(this.spot, this.filled, this.color);
}

class PiecewiseScreen extends StatefulWidget {
  const PiecewiseScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<PiecewiseScreen> createState() => _PiecewiseScreenState();
}

class _PiecewiseScreenState extends State<PiecewiseScreen> {
  final List<Piece> _pieces = [
    Piece(r'x^2-2', r'x < 1', Colors.indigo),
    Piece(r'-x^2+3', r'x \ge 1', Colors.teal),
  ];

  final List<Color> _palette = [
    Colors.indigo,
    Colors.teal,
    Colors.purple,
    Colors.orange,
    Colors.blue,
  ];

  final List<MathFieldEditingController> _formulaCtrls = [];
  final List<MathFieldEditingController> _conditionCtrls = [];

  final TextEditingController _hShiftCtrl = TextEditingController(text: '0');
  final TextEditingController _vShiftCtrl = TextEditingController(text: '0');
  final TextEditingController _hStretchCtrl = TextEditingController(text: '1');
  final TextEditingController _vStretchCtrl = TextEditingController(text: '1');

  double _hShift = 0;
  double _vShift = 0;
  double _hStretch = 1;
  double _vStretch = 1;
  bool _reflectX = false;
  bool _reflectY = false;

  List<PlottedPiece> _plottedPieces = [];
  List<EndpointDot> _endpoints = [];
  double _minX = -10;
  double _maxX = 10;
  final double _yMin = -10;
  final double _yMax = 10;
  String _status = 'Add pieces and adjust transformations.';
  String _analysisResult = '';

  static const double _chartPad = 8;
  static const double _titleL = 40;
  static const double _titleR = 40;
  static const double _titleT = 20;
  static const double _titleB = 30;

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  void _syncControllers() {
    while (_formulaCtrls.length < _pieces.length) {
      _formulaCtrls.add(CalculusMathController());
      _conditionCtrls.add(CalculusMathController());
    }
    while (_formulaCtrls.length > _pieces.length) {
      _formulaCtrls.removeLast().dispose();
      _conditionCtrls.removeLast().dispose();
    }
  }

  String _normalizeCond(String condition) {
    var s = latexToSolver(condition).replaceAll(' ', '');
    s = s.replaceAllMapped(RegExp(r'\(([+-]?\d+(?:\.\d+)?)\)'), (m) => m[1]!);
    return s;
  }

  bool _satisfies(String condition, double x) {
    final c = _normalizeCond(condition);
    if (c.isEmpty) return true;

    final compound = RegExp(
      r'^([+-]?\d+(?:\.\d+)?)(<=|<)x(<=|<)([+-]?\d+(?:\.\d+)?)$',
    ).firstMatch(c);
    if (compound != null) {
      final low = double.parse(compound.group(1)!);
      final op1 = compound.group(2)!;
      final op2 = compound.group(3)!;
      final high = double.parse(compound.group(4)!);
      final leftOk = op1 == '<=' ? x >= low : x > low;
      final rightOk = op2 == '<=' ? x <= high : x < high;
      return leftOk && rightOk;
    }

    // FIX: reversed forms N < x, N <= x, N > x, N >= x.
    final rev = RegExp(
      r'^([+-]?\d+(?:\.\d+)?)(<=|<|>=|>)x$',
    ).firstMatch(c);
    if (rev != null) {
      final bound = double.parse(rev.group(1)!);
      final op = rev.group(2)!;
      switch (op) {
        case '<':
          return x > bound;
        case '<=':
          return x >= bound;
        case '>':
          return x < bound;
        case '>=':
          return x <= bound;
      }
    }
    if (RegExp(r'^x=[+-]?\d+(?:\.\d+)?$').hasMatch(c)) {
      final bound = double.tryParse(c.split('=').last);
      return bound != null && (x - bound).abs() < 1e-9;
    }

    if (c.contains('>=')) {
      final bound = double.tryParse(c.split('>=').last);
      return bound != null && x >= bound;
    }
    if (c.contains('<=')) {
      final bound = double.tryParse(c.split('<=').last);
      return bound != null && x <= bound;
    }
    if (c.contains('>')) {
      final bound = double.tryParse(c.split('>').last);
      return bound != null && x > bound;
    }
    if (c.contains('<')) {
      final bound = double.tryParse(c.split('<').last);
      return bound != null && x < bound;
    }
    return false;
  }

  double? _evalPiece(String formula, double x) {
    try {
      final solver = latexToSolver(formula);
      if (solver.isEmpty) return null;
      final expr = GrammarParser().parse(solver);
      final cm = ContextModel()..bindVariableName('x', Number(x));
      return expr.evaluate(EvaluationType.REAL, cm).toDouble();
    } on Exception {
      return null;
    }
  }

  double _applyTransform(double x) {
    double tx = x;
    if (_reflectX) tx = -tx;
    tx = (tx - _hShift) / (_hStretch == 0 ? 1 : _hStretch);
    return tx;
  }

  double _applyYTransform(double y) {
    double ty = y;
    if (_reflectY) ty = -ty;
    ty = ty * _vStretch + _vShift;
    return ty;
  }

  double _reverseTransformX(double originalX) {
    double x = originalX;
    x = x * (_hStretch == 0 ? 1 : _hStretch) + _hShift;
    if (_reflectX) x = -x;
    return x;
  }

  List<({double x, bool closed})> _extractBounds(String condition) {
    final c = _normalizeCond(condition);
    final result = <({double x, bool closed})>[];

    final compound = RegExp(
      r'^([+-]?\d+(?:\.\d+)?)(<=|<)x(<=|<)([+-]?\d+(?:\.\d+)?)$',
    ).firstMatch(c);
    if (compound != null) {
      result.add((
        x: double.parse(compound.group(1)!),
        closed: compound.group(2)! == '<=',
      ));
      result.add((
        x: double.parse(compound.group(4)!),
        closed: compound.group(3)! == '<=',
      ));
      return result;
    }

    if (c.contains('>=')) {
      final bound = double.tryParse(c.split('>=').last);
      if (bound != null) result.add((x: bound, closed: true));
    } else if (c.contains('<=')) {
      final bound = double.tryParse(c.split('<=').last);
      if (bound != null) result.add((x: bound, closed: true));
    } else if (c.contains('>')) {
      final bound = double.tryParse(c.split('>').last);
      if (bound != null) result.add((x: bound, closed: false));
    } else if (c.contains('<')) {
      final bound = double.tryParse(c.split('<').last);
      if (bound != null) result.add((x: bound, closed: false));
    } else if (c.contains('=')) {
      final bound = double.tryParse(c.split('=').last);
      if (bound != null) result.add((x: bound, closed: true));
    }
    return result;
  }

  void _plot() {
    _hShift = double.tryParse(_hShiftCtrl.text) ?? 0;
    _vShift = double.tryParse(_vShiftCtrl.text) ?? 0;
    _hStretch = double.tryParse(_hStretchCtrl.text) ?? 1;
    _vStretch = double.tryParse(_vStretchCtrl.text) ?? 1;

    final plotted = <PlottedPiece>[];
    final endpoints = <EndpointDot>[];
    final warnings = <String>[];

    for (int i = 0; i < _pieces.length; i++) {
      final formula = _formulaCtrls[i].currentEditingValue().trim();
      final condition = _conditionCtrls[i].currentEditingValue().trim();
      if (formula.isEmpty) continue;

      final color = _pieces[i].color;
      final bounds = _extractBounds(condition);
      if (condition.isNotEmpty && bounds.isEmpty && !_satisfies(condition, 0)) {
        // Fail-closed: the condition could not be read at all.
        warnings.add('Piece ${i + 1}: could not read "$condition".');
        continue;
      }
      final rawSpots = <FlSpot>[];

      for (var x = -50.0; x <= 50.0001; x += 0.05) {
        final originalX = _applyTransform(x);
        if (!_satisfies(condition, originalX)) continue;
        final yRaw = _evalPiece(formula, originalX);
        if (yRaw == null || !yRaw.isFinite) continue;
        final y = _applyYTransform(yRaw);
        if (y.abs() < 1e4) rawSpots.add(FlSpot(x, y));
      }

      // Split into runs so a pole is not drawn as a vertical line.
      final runs = <List<FlSpot>>[];
      for (final spot in rawSpots) {
        final startsNew = runs.isEmpty ||
            spot.x - runs.last.last.x > 0.075 ||
            _crossesAsymptote(runs.last.last, spot);
        if (startsNew) {
          runs.add([spot]);
        } else {
          runs.last.add(spot);
        }
      }
      for (final run in runs) {
        if (run.length >= 2) plotted.add(PlottedPiece(run, color));
      }

      for (final b in bounds) {
        // FIX: endpoint y for reflectX uses f(reverse(b.x)), not f(b.x).
        final domainX = b.x;
        final yRaw = _evalPiece(formula, domainX);
        if (yRaw == null || !yRaw.isFinite) continue;
        final plotX = _reverseTransformX(domainX);
        final plotY = _applyYTransform(yRaw);
        endpoints.add(EndpointDot(FlSpot(plotX, plotY), b.closed, color));
      }
    }

    _analyzePieces(plotted, endpoints);

    setState(() {
      _plottedPieces = plotted;
      _endpoints = endpoints;
      _status = warnings.isEmpty
          ? 'Analysis complete. See report below.'
          : warnings.join('\n');
    });
  }

  bool _crossesAsymptote(FlSpot a, FlSpot b) {
    return a.y.sign != b.y.sign &&
        a.y.abs() > 1 &&
        b.y.abs() > 1 &&
        (a.y - b.y).abs() > 4;
  }

  void _analyzePieces(List<PlottedPiece> plotted, List<EndpointDot> endpoints) {
    if (plotted.isEmpty) {
      _analysisResult = 'No pieces to analyze.';
      return;
    }

    final criticalPoints = <({double x, double y, bool closed})>[];

    for (final e in endpoints) {
      criticalPoints.add((x: e.spot.x, y: e.spot.y, closed: e.filled));
    }

    for (final piece in plotted) {
      for (int i = 1; i < piece.spots.length - 1; i++) {
        final p0 = piece.spots[i - 1];
        final p1 = piece.spots[i];
        final p2 = piece.spots[i + 1];

        if ((p1.y >= p0.y && p1.y > p2.y) || (p1.y <= p0.y && p1.y < p2.y)) {
          if (criticalPoints.isEmpty || criticalPoints.last.x - p1.x > 0.1) {
            criticalPoints.add((x: p1.x, y: p1.y, closed: true));
          }
        }
      }
    }

    criticalPoints.sort((a, b) => a.x.compareTo(b.x));

    // FIX: dedupe against all existing points, not just the last one.
    final nodes = <({double x, double y, bool closed})>[];
    for (final p in criticalPoints) {
      if (!nodes.any((q) => (q.x - p.x).abs() < 0.05)) {
        nodes.add(p);
      }
    }

    if (nodes.isEmpty) {
      _analysisResult = 'Could not identify key points.';
      return;
    }

    final increasing = <String>[];
    final decreasing = <String>[];

    if (plotted.isNotEmpty && plotted.first.spots.isNotEmpty) {
      final leftEdge = plotted.first.spots.first;
      if (leftEdge.y < nodes.first.y) {
        increasing.add(
            '(-\\infty, ${_fmtNum(nodes.first.x)}${nodes.first.closed ? ']' : ')'}');
      }
      if (leftEdge.y > nodes.first.y) {
        decreasing.add(
            '(-\\infty, ${_fmtNum(nodes.first.x)}${nodes.first.closed ? ']' : ')'}');
      }
    }

    for (int i = 0; i < nodes.length - 1; i++) {
      final a = nodes[i];
      final b = nodes[i + 1];
      final leftBracket = a.closed ? '[' : '(';
      final rightBracket = b.closed ? ']' : ')';
      final interval =
          '$leftBracket${_fmtNum(a.x)}, ${_fmtNum(b.x)}$rightBracket';

      if (b.y > a.y) {
        increasing.add(interval);
      } else if (b.y < a.y) {
        decreasing.add(interval);
      }
    }

    if (plotted.isNotEmpty && plotted.last.spots.isNotEmpty) {
      final rightEdge = plotted.last.spots.last;
      if (rightEdge.y > nodes.last.y) {
        increasing.add(
            '${nodes.last.closed ? '[' : '('}${_fmtNum(nodes.last.x)}, \\infty)');
      }
      if (rightEdge.y < nodes.last.y) {
        decreasing.add(
            '${nodes.last.closed ? '[' : '('}${_fmtNum(nodes.last.x)}, \\infty)');
      }
    }

    final localMax = <String>[];
    final localMin = <String>[];

    for (int i = 1; i < nodes.length - 1; i++) {
      final prev = nodes[i - 1];
      final curr = nodes[i];
      final next = nodes[i + 1];

      if (curr.y > prev.y && curr.y > next.y) {
        localMax.add('${_fmtNum(curr.y)} \\text{ at } x = ${_fmtNum(curr.x)}');
      } else if (curr.y < prev.y && curr.y < next.y) {
        localMin.add('${_fmtNum(curr.y)} \\text{ at } x = ${_fmtNum(curr.x)}');
      }
    }

    final texLines = <String>[
      r'\text{Increasing: } ' +
          (increasing.isEmpty ? r'\text{none}' : increasing.join(r' \cup ')),
      r'\text{Decreasing: } ' +
          (decreasing.isEmpty ? r'\text{none}' : decreasing.join(r' \cup ')),
      r'\text{Local Max: } ' +
          (localMax.isEmpty ? r'\text{none}' : localMax.join(r',\; ')),
      r'\text{Local Min: } ' +
          (localMin.isEmpty ? r'\text{none}' : localMin.join(r',\; ')),
    ];

    _analysisResult = 'LATEX:' + texLines.join(r' \\ ');
  }

  String _fmtNum(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-6) return v.round().toString();
    return rationalTex(v);
  }

  @override
  void dispose() {
    for (final c in _formulaCtrls) {
      c.dispose();
    }
    for (final c in _conditionCtrls) {
      c.dispose();
    }
    _hShiftCtrl.dispose();
    _vShiftCtrl.dispose();
    _hStretchCtrl.dispose();
    _vStretchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (int i = 0; i < _pieces.length; i++)
                Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Piece ${i + 1}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.delete, size: 20),
                              onPressed: () {
                                setState(() {
                                  _pieces.removeAt(i);
                                  _syncControllers();
                                });
                              },
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: CalculusMathField(
                                controller: _formulaCtrls[i],
                                label: 'Formula',
                                onSubmitted: _plot,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: CalculusMathField(
                                controller: _conditionCtrls[i],
                                label: 'Condition',
                                onSubmitted: _plot,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _pieces.add(Piece('x', 'x > 0',
                        _palette[_pieces.length % _palette.length]));
                    _syncControllers();
                  });
                },
                icon: const Icon(Icons.add),
                label: const Text('Add Piece'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _hShiftCtrl,
                      decoration: const InputDecoration(
                          labelText: 'H-Shift', isDense: true),
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _plot(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _vShiftCtrl,
                      decoration: const InputDecoration(
                          labelText: 'V-Shift', isDense: true),
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _plot(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _hStretchCtrl,
                      decoration: const InputDecoration(
                          labelText: 'H-Stretch', isDense: true),
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _plot(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _vStretchCtrl,
                      decoration: const InputDecoration(
                          labelText: 'V-Stretch', isDense: true),
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _plot(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Checkbox(
                    value: _reflectX,
                    onChanged: (v) {
                      setState(() => _reflectX = v ?? false);
                      _plot();
                    },
                  ),
                  const Text('Reflect X'),
                  const SizedBox(width: 12),
                  Checkbox(
                    value: _reflectY,
                    onChanged: (v) {
                      setState(() => _reflectY = v ?? false);
                      _plot();
                    },
                  ),
                  const Text('Reflect Y'),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: _plot,
                    child: const Text('Plot'),
                  ),
                ],
              ),
              if (_status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_status),
                ),
              if (_analysisResult.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _analysisResult.startsWith('LATEX:')
                      ? Math(
                          _analysisResult.substring(6),
                          displayMode: false,
                          fontSize: 14,
                        )
                      : Text(
                          _analysisResult,
                          style: const TextStyle(fontSize: 15),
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

              // FIX: derive endpoint dots from _endpoints by an explicit map
              // so fl_chart's positional index cannot drift from our list.
              final endpointSpots =
                  _endpoints.map((e) => e.spot).toList(growable: false);
              final endpointBySpot = <FlSpot, EndpointDot>{
                for (final e in _endpoints) e.spot: e,
              };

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
                      ..._plottedPieces.map((p) => LineChartBarData(
                            spots: p.spots,
                            isCurved: false,
                            color: p.color,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                          )),
                      if (endpointSpots.isNotEmpty)
                        LineChartBarData(
                          spots: endpointSpots,
                          isCurved: false,
                          color: Colors.transparent,
                          barWidth: 0,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (spot, percent, bar, index) {
                              final ep = endpointBySpot[spot];
                              if (ep == null) {
                                return FlDotCirclePainter(
                                  radius: 0,
                                  color: Colors.transparent,
                                  strokeWidth: 0,
                                  strokeColor: Colors.transparent,
                                );
                              }
                              return FlDotCirclePainter(
                                radius: 4,
                                color:
                                    ep.filled ? ep.color : Colors.transparent,
                                strokeWidth: 2,
                                strokeColor: ep.color,
                              );
                            },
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
      appBar: AppBar(title: const Text('Piecewise Functions')),
      body: body,
    );
  }
}
