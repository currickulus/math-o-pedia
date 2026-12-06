import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:katex/katex.dart';
import '../utils/math_input.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import '../widgets/graph_pinch_zoom.dart';

class ExponentialFunctionsScreen extends StatefulWidget {
  const ExponentialFunctionsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<ExponentialFunctionsScreen> createState() =>
      _ExponentialFunctionsScreenState();
}

class _ExponentialFunctionsScreenState
    extends State<ExponentialFunctionsScreen> {
  int _mode = 0;

  final _aCtrl = seedMath('55000');
  final _bCtrl = seedMath('1.035');
  final _xCtrl = seedMath('3');

  final _rCtrl = seedMath('0.019');
  final _nCtrl = seedMath('4');
  final _tCtrl = seedMath('18');
  final _aTargetCtrl = seedMath('15000');

  final _kCtrl = seedMath('0.035');

  final _x1Ctrl = seedMath('2');
  final _y1Ctrl = seedMath('18/25');
  final _x2Ctrl = seedMath('4');
  final _y2Ctrl = seedMath('162/625');

  final _baseCtrl = seedMath('11/7');
  final _kCtrl2 = seedMath('-3/2');
  final _hCtrl = seedMath('-9');
  final _vCtrl = seedMath('5');

  final _graphACtrl = seedMath('-6');
  final _graphBCtrl = seedMath('4/3');

  List<FlSpot> _spots = [];
  double _minX = -5, _maxX = 5, _yMin = -10, _yMax = 10;
  String _output = 'Choose a mode and enter values.';

  double? _parseNum(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length == 2) {
        final num = double.tryParse(parts[0].trim());
        final den = double.tryParse(parts[1].trim());
        if (num != null && den != null && den.abs() > 1e-12) return num / den;
      }
    }
    return double.tryParse(s);
  }

  String _fmt(double v, {int decimals = 4}) {
    if (!v.isFinite) return r'\text{undefined}';
    if ((v - v.roundToDouble()).abs() < 1e-6) return v.round().toString();
    final r = Rational.fromDouble(v.abs(), maxDen: 1000);
    final s = v < 0 ? '-' : '';
    if (r.den != 1 && ((r.num / r.den) - v.abs()).abs() < 1e-6) {
      return '$s\\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  void _solve() {
    final lines = <String>[];
    List<FlSpot> newSpots = [];
    double newYMin = _yMin;
    double newYMax = _yMax;

    try {
      if (_mode == 0) {
        final a = _parseNum(_aCtrl.text) ?? 0;
        final b = _parseNum(_bCtrl.text) ?? 1;
        final x = _parseNum(_xCtrl.text) ?? 0;
        final val = a * math.pow(b, x).toDouble();
        lines.add(r'S(x) = ' + _fmt(a) + r'(' + _fmt(b) + r')^{x}');
        lines.add(r'S(' + _fmt(x) + r') = ' + moneyTex(val));
      } else if (_mode == 1) {
        final A = _parseNum(_aTargetCtrl.text) ?? 0;
        final r = _parseNum(_rCtrl.text) ?? 0;
        final n = _parseNum(_nCtrl.text) ?? 1;
        final t = _parseNum(_tCtrl.text) ?? 0;
        if (n.abs() < 1e-12) {
          lines.add(r'\text{Compounding count } n \text{ cannot be } 0.');
        } else {
          final factor = math.pow(1 + r / n, n * t).toDouble();
          final P = factor.abs() < 1e-12 ? double.nan : A / factor;
          lines.add(r'A = P\left(1 + \frac{r}{n}\right)^{nt}');
          lines.add(r'P = \frac{A}{\left(1 + \frac{r}{n}\right)^{nt}} = ' +
              moneyTex(P));
        }
      } else if (_mode == 2) {
        final k = _parseNum(_kCtrl.text) ?? 0;
        final percent = (math.exp(k) - 1) * 100;
        final dir = k >= 0 ? 'increase' : 'decrease';
        lines.add(r'A(t) = A_0 e^{kt}');
        lines.add(r'\textbf{Answer: } ' + _fmt(percent.abs()) + r'\%; ' + dir);
      } else if (_mode == 3) {
        final x1 = _parseNum(_x1Ctrl.text) ?? 0;
        final y1 = _parseNum(_y1Ctrl.text) ?? 0;
        final x2 = _parseNum(_x2Ctrl.text) ?? 0;
        final y2 = _parseNum(_y2Ctrl.text) ?? 0;
        if (y1 <= 0 || y2 <= 0) {
          lines.add(r'\text{Both } y\text{-values must be positive.}');
        } else if ((x2 - x1).abs() < 1e-9) {
          lines.add(r'\text{Invalid points}');
        } else {
          final b = math.pow(y2 / y1, 1 / (x2 - x1)).toDouble();
          final a = y1 / math.pow(b, x1).toDouble();
          lines.add(r'f(x) = a \cdot b^{x}');
          lines.add(r'b = \left(\frac{' +
              _fmt(y2) +
              r'}{' +
              _fmt(y1) +
              r'}\right)^{1/(' +
              _fmt(x2 - x1) +
              r')} = ' +
              _fmt(b));
          lines.add(r'a = \frac{' +
              _fmt(y1) +
              r'}{' +
              _fmt(b) +
              r'^{' +
              _fmt(x1) +
              r'}} = ' +
              _fmt(a));
          lines.add(r'\textbf{Answer: } f(x) = ' +
              _fmt(a) +
              r' \cdot \left(' +
              _fmt(b) +
              r'\right)^{x}');
        }
      } else if (_mode == 4) {
        final a = _parseNum(_graphACtrl.text) ?? 1;
        final b = _parseNum(_graphBCtrl.text) ?? 1;

        final isIncreasing = (a > 0 && b > 1) || (a < 0 && b < 1 && b > 0);
        final yInt = a;

        lines.add(r'f(x) = ' + _fmt(a) + r'\left(' + _fmt(b) + r'\right)^x');
        lines.add(r'\text{Increasing/Decreasing: } ' +
            (isIncreasing ? 'Increasing' : 'Decreasing'));
        lines.add(r'\text{Domain: } (-\infty, \infty)');
        lines.add(r'\text{Range: } (' +
            (a > 0 ? '0' : r'-\infty') +
            ', ' +
            (a > 0 ? r'\infty' : '0') +
            ')');
        lines.add(r'\text{y-intercept: } (0, ' + _fmt(yInt) + ')');
        lines.add(r'\text{Horizontal Asymptote: } y = 0');

        for (double x = -5; x <= 5.01; x += 0.1) {
          final y = a * math.pow(b, x).toDouble();
          if (y.isFinite && y.abs() < 200) newSpots.add(FlSpot(x, y));
        }
        final bound = math.max(10.0, yInt.abs() * 2);
        newYMin = -bound;
        newYMax = bound;
      } else {
        final b = _parseNum(_baseCtrl.text) ?? 1;
        final k = _parseNum(_kCtrl2.text) ?? 1;
        final h = _parseNum(_hCtrl.text) ?? 0;
        final c = _parseNum(_vCtrl.text) ?? 0;

        lines.add(r'f(x) = \left(' + _fmt(b) + r'\right)^x');
        lines.add(r'g(x) = ' +
            _fmt(k) +
            r'\left(' +
            _fmt(b) +
            r'\right)^{x - (' +
            _fmt(h) +
            ')} + ' +
            _fmt(c));
        lines.add(r'\text{Transformations:}');
        if (k < 0) lines.add(r'\bullet \text{ Reflected over the x-axis}');
        if ((k.abs() - 1).abs() > 1e-6) {
          final kind = k.abs() < 1 ? 'Compressed' : 'Stretched';
          lines.add(r'\bullet \text{ ' +
              kind +
              r' by a factor of } ' +
              _fmt(k.abs()));
        }
        if (h != 0)
          lines.add(r'\bullet \text{ Shifted } ' +
              _fmt(h.abs()) +
              r' \text{ units to the } ' +
              (h > 0 ? 'right' : 'left'));
        if (c != 0)
          lines.add(r'\bullet \text{ Shifted } ' +
              _fmt(c.abs()) +
              r' \text{ units } ' +
              (c > 0 ? 'up' : 'down'));
      }
    } on Exception catch (e) {
      lines
        ..clear()
        ..add(r'\text{Error: } ' + e.toString());
    }

    setState(() {
      _output = 'LATEX:${lines.join(r' \\ ')}';
      if (_mode == 4) {
        _spots = newSpots;
        _yMin = newYMin;
        _yMax = newYMax;
      }
    });
  }

  Widget _field(MathFieldEditingController ctrl, String label, {String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CalculusMathField(
        controller: ctrl,
        label: label,
        hint: hint,
        onSubmitted: _solve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Evaluate')),
              ButtonSegment(value: 1, label: Text('Compound')),
              ButtonSegment(value: 2, label: Text('Continuous')),
              ButtonSegment(value: 3, label: Text('From Points')),
              ButtonSegment(value: 4, label: Text('Graph Props')),
              ButtonSegment(value: 5, label: Text('Transforms')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() {
              _mode = s.first;
              _output = 'Enter values and press Solve.';
              _spots = [];
            }),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (_mode == 0) ...[
                _field(_aCtrl, 'a (initial)'),
                _field(_bCtrl, 'b (base / growth factor)'),
                _field(_xCtrl, 'x (evaluate at)'),
              ] else if (_mode == 1) ...[
                _field(_aTargetCtrl, 'Target amount A'),
                _field(_rCtrl, 'Annual rate r (decimal)'),
                _field(_nCtrl, 'Compounds per year n'),
                _field(_tCtrl, 'Years t'),
              ] else if (_mode == 2) ...[
                _field(_kCtrl, 'Continuous rate k'),
              ] else if (_mode == 3) ...[
                Row(children: [
                  Expanded(child: _field(_x1Ctrl, 'x₁')),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_y1Ctrl, 'y₁ (e.g., 18/25)')),
                ]),
                Row(children: [
                  Expanded(child: _field(_x2Ctrl, 'x₂')),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_y2Ctrl, 'y₂ (e.g., 162/625)')),
                ]),
              ] else if (_mode == 4) ...[
                _field(_graphACtrl, 'Leading Coefficient (a)'),
                _field(_graphBCtrl, 'Base (b)'),
              ] else ...[
                _field(_baseCtrl, 'Base of f(x) (b)'),
                _field(_kCtrl2, 'Vertical Stretch/Reflect (k)'),
                _field(_hCtrl, 'Horizontal Shift (h)'),
                _field(_vCtrl, 'Vertical Shift (c)'),
              ],
              const SizedBox(height: 12),
              ElevatedButton(
                  onPressed: _solve, child: const Text('Solve / Graph')),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: Colors.grey.shade100,
                child: _output.startsWith('LATEX:')
                    ? Math(_output.substring(6),
                        displayMode: true, fontSize: 15)
                    : Text(_output),
              ),
              if (_mode == 4 && _spots.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 250,
                  child: GraphPinchZoom(
                    minX: _minX,
                    maxX: _maxX,
                    minY: _yMin,
                    maxY: _yMax,
                    builder: (view) => LineChart(
                      LineChartData(
                        lineTouchData: const LineTouchData(enabled: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: _spots,
                            isCurved: true,
                            color: Colors.indigo,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                          ),
                        ],
                        minX: view.minX,
                        maxX: view.maxX,
                        minY: view.minY,
                        maxY: view.maxY,
                        titlesData: const FlTitlesData(show: true),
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
              ],
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Exponential Functions')),
      body: body,
    );
  }

  @override
  void dispose() {
    for (final c in [
      _aCtrl,
      _bCtrl,
      _xCtrl,
      _rCtrl,
      _nCtrl,
      _tCtrl,
      _aTargetCtrl,
      _kCtrl,
      _x1Ctrl,
      _y1Ctrl,
      _x2Ctrl,
      _y2Ctrl,
      _baseCtrl,
      _kCtrl2,
      _hCtrl,
      _vCtrl,
      _graphACtrl,
      _graphBCtrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }
}
