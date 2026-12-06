import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:katex/katex.dart';
import 'package:math_expressions/math_expressions.dart';

import '../utils/latex_parser.dart';
import '../utils/math_input.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import '../widgets/graph_pinch_zoom.dart';

class RationalFunctionsScreen extends StatefulWidget {
  const RationalFunctionsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<RationalFunctionsScreen> createState() =>
      _RationalFunctionsScreenState();
}

class _RationalFunctionsScreenState extends State<RationalFunctionsScreen> {
  int _mode = 0; // 0=Domain, 1=Asymptotes/Holes, 2=Analyze/Graph, 3=Write Eq

  final _fnCtrl = seedMath('');

  final _vasCtrl = seedMath('2');
  final _zerosCtrl = seedMath('3');
  final _holesCtrl = seedMath('');
  final _haCtrl = seedMath('0');
  final _ptXCtrl = seedMath('0');
  final _ptYCtrl = seedMath('3');
  final _vaPowerCtrl = seedMath('2');

  List<FlSpot> _spots = [];
  double _minX = -10, _maxX = 10, _yMin = -10, _yMax = 10;
  String _output = 'Choose a mode and enter a rational function.';

  static const double _scanHalf = 50;

  @override
  void dispose() {
    _fnCtrl.dispose();
    _vasCtrl.dispose();
    _zerosCtrl.dispose();
    _holesCtrl.dispose();
    _haCtrl.dispose();
    _ptXCtrl.dispose();
    _ptYCtrl.dispose();
    _vaPowerCtrl.dispose();
    super.dispose();
  }

  String _fmt(double v) {
    if (!v.isFinite) return r'\text{undefined}';
    if (v.abs() < 1e-9) return '0';
    if ((v - v.roundToDouble()).abs() < 1e-6) return v.round().toString();
    final r = Rational.fromDouble(v.abs(), maxDen: 1000);
    final sign = v < 0 ? '-' : '';
    if (r.den != 1 && ((r.num / r.den) - v.abs()).abs() < 1e-5) {
      return '$sign\\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  String _lin(double root, [int power = 1]) {
    final mag = _fmt(root.abs());
    final core =
        root.abs() < 1e-9 ? 'x' : (root > 0 ? '(x - $mag)' : '(x + $mag)');
    if (power == 1) return core;
    return '$core^{$power}';
  }

  List<int>? _vaPowers(String text, int count) {
    final raw = text.trim();
    if (raw.isEmpty) return List.filled(count, 1);
    final parts = raw.split(',').map((s) => int.tryParse(s.trim())).toList();
    if (parts.any((p) => p == null || p < 1)) return null;
    final nums = parts.cast<int>();
    if (nums.length == 1) return List.filled(count, nums.first);
    if (nums.length == count) return nums;
    return null;
  }

  String _equationTex(double a, String numFactors, String denFactors) {
    final whole = (a - a.roundToDouble()).abs() < 1e-6;
    if (whole) {
      final n = a.round();
      if (n == 1) return '\\frac{$numFactors}{$denFactors}';
      if (n == -1) return '-\\frac{$numFactors}{$denFactors}';
      return '$n\\frac{$numFactors}{$denFactors}';
    }
    final r = Rational.fromDouble(a.abs(), maxDen: 1000);
    final close = ((r.num.abs() / r.den) - a.abs()).abs() < 1e-5;
    if (!close || r.den == 1) {
      return '${_fmt(a)}\\frac{$numFactors}{$denFactors}';
    }
    final sign = a < 0 ? '-' : '';
    final top =
        numFactors == '1' ? '${r.num.abs()}' : '${r.num.abs()}$numFactors';
    return '$sign\\frac{$top}{${r.den}$denFactors}';
  }

  String _aligned(List<String> lines) {
    final body = lines.map((l) => '& $l').join(r' \\ ');
    return 'LATEX:\\begin{aligned}$body\\end{aligned}';
  }

  // ---------- Domain ----------
  List<String> _domain() {
    final raw = mathFieldRaw(_fnCtrl).trim();
    if (raw.isEmpty) return [r'\text{Enter a rational function.}'];
    final solver = latexToSolver(raw);
    if (solver.isEmpty) return [r'\text{Could not parse the expression.}'];

    try {
      final expr = GrammarParser().parse(solver);
      final poles = _findPoles(expr);
      final lines = <String>['f(x) = $raw'];
      if (poles.isEmpty) {
        lines.add(r'\text{Domain: } (-\infty, \infty)');
        lines.add(_boundaryHint());
      } else {
        final sorted = poles.toList()..sort();
        final parts = <String>[];
        double left = double.negativeInfinity;
        for (final p in sorted) {
          final leftStr = left.isInfinite ? r'-\infty' : _fmt(left);
          final rightStr = _fmt(p);
          parts.add('($leftStr, $rightStr)');
          left = p;
        }
        parts.add('(${_fmt(sorted.last)}, \\infty)');
        lines.add(r'\text{Domain: } ' + parts.join(r' \cup '));
        lines.add(r'\text{Excluded: } x = ' + sorted.map(_fmt).join(r',\; '));
        lines.add(_boundaryHint());
      }
      return lines.where((l) => l.isNotEmpty).toList();
    } on Exception catch (e) {
      return [r'\text{Parse error: } ' + e.toString()];
    }
  }

  String _boundaryHint() {
    final maxPole = _lastScanHit;
    if (maxPole != null && maxPole.abs() > _scanHalf - 1) {
      return r'\text{Note: a feature was detected near the scan boundary } \pm ' +
          _fmt(_scanHalf) +
          r'; widen the scan for certainty.';
    }
    return '';
  }

  double? _lastScanHit;

  Set<double> _findPoles(Expression expr) {
    final poles = <double>{};
    _lastScanHit = null;
    const step = 0.05;
    double prev = double.nan;
    bool prevDef = false;
    for (double x = -_scanHalf; x <= _scanHalf + 0.001; x += step) {
      final y = _eval(expr, x);
      final def = y.isFinite && y.abs() < 1e6;
      if (prevDef != def) {
        final pole = _refinePole(expr, x - step, x);
        if (pole != null) {
          poles.add(pole);
          if (pole.abs() > (_lastScanHit?.abs() ?? 0)) _lastScanHit = pole;
        }
      }
      if (prevDef && def && (y - prev).abs() > 200 && prev.sign != y.sign) {
        final mid = (x + (x - step)) / 2;
        final ym = _eval(expr, mid);
        if (!ym.isFinite || ym.abs() > 1e5) {
          final pole = _refinePole(expr, x - step, x);
          if (pole != null) {
            poles.add(pole);
            if (pole.abs() > (_lastScanHit?.abs() ?? 0)) _lastScanHit = pole;
          }
        }
      }
      prev = y;
      prevDef = def;
    }
    _addDenominatorRoots(expr, poles);
    return _clusterPoles(poles);
  }

  void _addDenominatorRoots(Expression expr, Set<double> poles) {
    for (final divisor in _divisors(expr)) {
      for (final root in _nearZeros(divisor)) {
        final value = _eval(expr, root);
        final divisorValue = _eval(divisor, root);
        if (!value.isFinite || value.abs() > 1e6 || divisorValue.abs() < 1e-4) {
          poles.add(root);
          if (root.abs() > (_lastScanHit?.abs() ?? 0)) _lastScanHit = root;
        }
      }
    }
  }

  List<Expression> _divisors(Expression expr) {
    final divisors = <Expression>[];
    void walk(Expression node) {
      if (node is Divide) divisors.add(node.second);
      if (node is BinaryOperator) {
        walk(node.first);
        walk(node.second);
      } else if (node is UnaryOperator) {
        walk(node.exp);
      }
    }

    walk(expr);
    return divisors;
  }

  List<double> _nearZeros(Expression expr) {
    final zeros = <double>[];
    const step = 0.05;
    for (double x = -_scanHalf; x < _scanHalf; x += step) {
      final y1 = _eval(expr, x);
      final y2 = _eval(expr, x + step);
      if (!y1.isFinite || !y2.isFinite) continue;
      double? candidate;
      if (y1.abs() < 1e-8) {
        candidate = x;
      } else if (y1 * y2 < 0) {
        candidate = _bisectRoot(expr, x, x + step);
      } else if (y1.abs() < 0.2 && y2.abs() < 0.2) {
        candidate = _minimizeAbs(expr, x, x + step);
        if (_eval(expr, candidate).abs() > 1e-4) candidate = null;
      }
      if (candidate != null &&
          (zeros.isEmpty || (zeros.last - candidate).abs() > 0.1)) {
        zeros.add(candidate);
      }
    }
    return zeros;
  }

  double _bisectRoot(Expression expr, double lo, double hi) {
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      if (_eval(expr, lo) * _eval(expr, mid) <= 0) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return (lo + hi) / 2;
  }

  double _minimizeAbs(Expression expr, double a, double b) {
    var left = a;
    var right = b;
    for (var i = 0; i < 40; i++) {
      final m1 = left + (right - left) / 3;
      final m2 = right - (right - left) / 3;
      if (_eval(expr, m1).abs() < _eval(expr, m2).abs()) {
        right = m2;
      } else {
        left = m1;
      }
    }
    return (left + right) / 2;
  }

  Set<double> _clusterPoles(Set<double> raw) {
    final sorted = raw.toList()..sort();
    final clustered = <double>[];
    for (final pole in sorted) {
      if (clustered.isNotEmpty && (pole - clustered.last).abs() < 0.05) {
        clustered[clustered.length - 1] = _snapNice(pole);
      } else {
        clustered.add(_snapNice(pole));
      }
    }
    return clustered.toSet();
  }

  double _snapNice(double pole) {
    final nearest = pole.roundToDouble();
    if ((pole - nearest).abs() < 1e-3) return nearest;
    final r = Rational.fromDouble(pole.abs(), maxDen: 20);
    final value = r.num / r.den;
    if (r.den != 1 && (value - pole.abs()).abs() < 1e-3) {
      return pole < 0 ? -value : value;
    }
    return pole;
  }

  double? _refinePole(Expression expr, double a, double b) {
    for (int i = 0; i < 40; i++) {
      final m1 = a + (b - a) / 3;
      final m2 = b - (b - a) / 3;
      final y1 = _eval(expr, m1).abs();
      final y2 = _eval(expr, m2).abs();
      final inv1 = y1.isFinite && y1 > 0 ? 1.0 / y1 : 0.0;
      final inv2 = y2.isFinite && y2 > 0 ? 1.0 / y2 : 0.0;
      if (inv1 < inv2) {
        b = m2;
      } else {
        a = m1;
      }
    }
    final mid = (a + b) / 2;
    final y = _eval(expr, mid);
    if (!y.isFinite || y.abs() > 1e4) return mid;
    return null;
  }

  double _eval(Expression e, double x) {
    try {
      final cm = ContextModel()..bindVariableName('x', Number(x));
      final v = e.evaluate(EvaluationType.REAL, cm);
      return v is num ? v.toDouble() : double.nan;
    } on Exception {
      return double.nan;
    }
  }

  // ---------- Asymptotes & Holes ----------
  List<String> _asymptotes() {
    final raw = mathFieldRaw(_fnCtrl).trim();
    if (raw.isEmpty) return [r'\text{Enter a rational function.}'];
    final solver = latexToSolver(raw);
    if (solver.isEmpty) return [r'\text{Could not parse.}'];

    try {
      final expr = GrammarParser().parse(solver);
      final poles = _findPoles(expr).toList()..sort();
      final zeros = _findZeros(expr);

      final lines = <String>['f(x) = $raw'];

      final vas = <double>[];
      final holes = <double>[];
      for (final p in poles) {
        final left = _eval(expr, p - 0.001);
        final right = _eval(expr, p + 0.001);
        final farLeft = _eval(expr, p - 0.05);
        final farRight = _eval(expr, p + 0.05);
        final nearMag = math.max(left.abs(), right.abs());
        final farMag = math.max(farLeft.abs(), farRight.abs());
        // A hole has finite, roughly equal neighbors that don't grow toward
        // the pole. A vertical asymptote grows without bound (or is infinite
        // on one side). Widen the ratio so even-order asymptotes stay VAs.
        final isHole = left.isFinite &&
            right.isFinite &&
            farLeft.isFinite &&
            farRight.isFinite &&
            (left - right).abs() < 5 &&
            nearMag < farMag * 2 + 1;
        if (isHole) {
          holes.add(p);
        } else {
          vas.add(p);
        }
      }

      if (vas.isEmpty) {
        lines.add(r'\text{No vertical asymptotes.}');
      } else {
        lines.add(
            r'\text{Vertical asymptotes: } x = ' + vas.map(_fmt).join(r',\; '));
      }
      if (holes.isEmpty) {
        lines.add(r'\text{No holes.}');
      } else {
        final holePts = holes.map((h) {
          final left = _eval(expr, h - 1e-4);
          final right = _eval(expr, h + 1e-4);
          final y = left.isFinite && right.isFinite
              ? (left + right) / 2
              : (left.isFinite ? left : right);
          return '(${_fmt(h)}, ${_fmt(y.isFinite ? y : 0)})';
        }).join(r',\; ');
        lines.add(r'\text{Holes: } ' + holePts);
      }

      final yFar = _eval(expr, 1000);
      final yFar2 = _eval(expr, 2000);
      final yNeg = _eval(expr, -1000);
      final yNeg2 = _eval(expr, -2000);
      if (yFar.isFinite && yNeg.isFinite && (yFar - yNeg).abs() < 1) {
        var level = (yFar + yNeg) / 2;
        if (yFar2.isFinite && yNeg2.isFinite) {
          final fromPos = 2 * yFar2 - yFar;
          final fromNeg = 2 * yNeg2 - yNeg;
          if ((fromPos - fromNeg).abs() < 0.05) {
            level = (fromPos + fromNeg) / 2;
          }
        }
        lines.add(r'\text{Horizontal asymptote: } y = ' + _fmt(level));
      } else if (yFar.isFinite) {
        lines.add(r'\text{End behavior: } y \to ' +
            _fmt(yFar) +
            r' \text{ as } x \to \infty');
      } else {
        lines.add(r'\text{No horizontal asymptote (possible slant/oblique).}');
      }

      if (zeros.isNotEmpty) {
        lines.add(r'\text{Zeros (x-intercepts): } ' +
            zeros.map((z) => '(${_fmt(z)}, 0)').join(r',\; '));
      }
      final yInt = _eval(expr, 0);
      if (yInt.isFinite) {
        lines.add(r'\text{y-intercept: } (0, ' + _fmt(yInt) + ')');
      }

      final hint = _boundaryHint();
      if (hint.isNotEmpty) lines.add(hint);

      return lines.where((l) => l.isNotEmpty).toList();
    } on Exception catch (e) {
      return [r'\text{Error: } ' + e.toString()];
    }
  }

  List<double> _findZeros(Expression expr) {
    final zeros = <double>[];
    const step = 0.05;
    for (double x = -_scanHalf; x < _scanHalf; x += step) {
      final y1 = _eval(expr, x);
      final y2 = _eval(expr, x + step);
      if (!y1.isFinite || !y2.isFinite) continue;
      if (y1.abs() < 1e-6) {
        if (zeros.isEmpty || (zeros.last - x).abs() > 0.1) zeros.add(x);
      } else if (y1 * y2 < 0) {
        double lo = x, hi = x + step;
        for (int i = 0; i < 30; i++) {
          final mid = (lo + hi) / 2;
          if (_eval(expr, lo) * _eval(expr, mid) <= 0) {
            hi = mid;
          } else {
            lo = mid;
          }
        }
        final root = (lo + hi) / 2;
        if (zeros.isEmpty || (zeros.last - root).abs() > 0.1) {
          zeros.add(root);
        }
      }
    }
    return zeros;
  }

  // ---------- Analyze / Graph ----------
  ({List<String> lines, List<FlSpot> spots, double yMin, double yMax})
      _analyze() {
    final raw = mathFieldRaw(_fnCtrl).trim();
    if (raw.isEmpty) {
      return (
        lines: [r'\text{Enter a rational function.}'],
        spots: <FlSpot>[],
        yMin: -10.0,
        yMax: 10.0,
      );
    }
    final solver = latexToSolver(raw);
    if (solver.isEmpty) {
      return (
        lines: [r'\text{Could not parse.}'],
        spots: <FlSpot>[],
        yMin: -10.0,
        yMax: 10.0,
      );
    }

    try {
      final expr = GrammarParser().parse(solver);
      final lines = _asymptotes();
      final spots = <FlSpot>[];
      double lo = -5, hi = 5;
      for (double x = -15; x <= 15.01; x += 0.05) {
        final y = _eval(expr, x);
        if (y.isFinite && y.abs() < 50) {
          spots.add(FlSpot(x, y));
          if (x.abs() <= 8) {
            lo = math.min(lo, y);
            hi = math.max(hi, y);
          }
        }
      }
      return (
        lines: lines,
        spots: spots,
        yMin: lo - 1,
        yMax: hi + 1,
      );
    } on Exception catch (e) {
      return (
        lines: [r'\text{Error: } ' + e.toString()],
        spots: <FlSpot>[],
        yMin: -10.0,
        yMax: 10.0,
      );
    }
  }

  // ---------- Write Equation ----------
  List<String> _writeEquation() {
    final vas = _vasCtrl.text
        .split(',')
        .map((s) => double.tryParse(s.trim()))
        .whereType<double>()
        .toList();
    final zeros = _zerosCtrl.text
        .split(',')
        .map((s) => double.tryParse(s.trim()))
        .whereType<double>()
        .toList();
    final holes = _holesCtrl.text
        .split(',')
        .map((s) => double.tryParse(s.trim()))
        .whereType<double>()
        .toList();
    final ha = double.tryParse(_haCtrl.text.trim()) ?? 0;
    final px = double.tryParse(_ptXCtrl.text.trim());
    final py = double.tryParse(_ptYCtrl.text.trim());
    final powers = _vaPowers(_vaPowerCtrl.text, vas.length);

    if (vas.isEmpty) {
      return [r'\text{Enter at least one vertical asymptote.}'];
    }
    if (powers == null) {
      return [r'\text{Enter one VA power, or one power for each asymptote.}'];
    }
    if (px == null || py == null) {
      return [r'\text{Enter a point (x, y) that lies on the graph.}'];
    }

    final holeFactors = holes.map(_lin).join('');

    String numFactors = zeros.isEmpty ? '1' : zeros.map(_lin).join('');
    if (holeFactors.isNotEmpty) numFactors += holeFactors;

    final denFactors = [
      for (var i = 0; i < vas.length; i++) _lin(vas[i], powers[i]),
      if (holeFactors.isNotEmpty) holeFactors,
    ].join('');

    double numVal = 1;
    for (final z in zeros) {
      numVal *= (px - z);
    }
    // FIX: guard against numVal == 0 (point is on a zero / x-intercept).
    if (numVal.abs() < 1e-12) {
      return [
        r'\text{The chosen point lies on an x-intercept. Choose a different point.}'
      ];
    }
    double denVal = 1;
    for (var i = 0; i < vas.length; i++) {
      denVal *= math.pow(px - vas[i], powers[i]);
    }
    if (denVal.abs() < 1e-12) {
      return [
        r'\text{The point lies on a vertical asymptote. Choose a different point.}'
      ];
    }
    final a = py * denVal / numVal;

    final aTex = _fmt(a);
    final lines = <String>[
      r'\text{Form: } f(x) = a \cdot \frac{' +
          numFactors +
          '}{' +
          denFactors +
          '}',
    ];
    if (holes.isNotEmpty) {
      lines.add(r'\text{Hole factors } ' +
          holes.map((h) => '(x - ${_fmt(h)})').join(r',\; ') +
          r' \text{ appear in both numerator and denominator.}');
    }
    lines.addAll([
      r'\text{Using point } (' + _fmt(px) + ', ' + _fmt(py) + r'):',
      'a = ' + aTex,
      r'\textbf{Equation: } f(x) = ' + _equationTex(a, numFactors, denFactors),
    ]);
    if (ha.abs() > 1e-9) {
      lines.add(r'\text{Note: horizontal asymptote } y = ' +
          _fmt(ha) +
          r' \text{ requires matching degrees. Adjust powers if needed.}');
    }
    return lines;
  }

  void _solve() {
    List<String> lines;
    List<FlSpot> spots = [];
    double yMin = _yMin, yMax = _yMax;

    try {
      switch (_mode) {
        case 0:
          lines = _domain();
          break;
        case 1:
          lines = _asymptotes();
          break;
        case 2:
          final r = _analyze();
          lines = r.lines;
          spots = r.spots;
          yMin = r.yMin;
          yMax = r.yMax;
          break;
        default:
          lines = _writeEquation();
      }
    } on Exception catch (e) {
      lines = [r'\text{Error: } ' + e.toString()];
      spots = [];
    }

    setState(() {
      _output = _aligned(lines);
      if (_mode == 2) {
        _spots = spots;
        _yMin = yMin;
        _yMax = yMax;
      } else {
        _spots = [];
      }
    });
  }

  List<LineChartBarData> _graphBars() {
    final runs = <List<FlSpot>>[];
    for (final spot in _spots) {
      final startsNew = runs.isEmpty ||
          spot.x - runs.last.last.x > 0.075 ||
          _crossesAsymptote(runs.last.last, spot);
      if (startsNew) {
        runs.add([spot]);
      } else {
        runs.last.add(spot);
      }
    }
    final drawn = runs.where((run) => run.length >= 2).toList();
    final source = drawn.isEmpty ? <List<FlSpot>>[_spots] : drawn;
    return [
      for (final run in source)
        if (run.length >= 2)
          LineChartBarData(
            spots: run,
            isCurved: true,
            preventCurveOverShooting: true,
            color: Colors.indigo,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
          ),
    ];
  }

  bool _crossesAsymptote(FlSpot a, FlSpot b) {
    return a.y.sign != b.y.sign &&
        a.y.abs() > 1 &&
        b.y.abs() > 1 &&
        (a.y - b.y).abs() > 4;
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
              ButtonSegment(value: 0, label: Text('Domain')),
              ButtonSegment(value: 1, label: Text('Asymptotes')),
              ButtonSegment(value: 2, label: Text('Analyze/Graph')),
              ButtonSegment(value: 3, label: Text('Write Eq')),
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
              if (_mode < 3)
                CalculusMathField(
                  controller: _fnCtrl,
                  label: 'Rational function f(x)',
                  helper: '(5x^2+3x-6)/(25x^2-4)',
                  onSubmitted: _solve,
                )
              else ...[
                _field(_vasCtrl, 'Vertical asymptotes (comma-separated)',
                    hint: '2'),
                _field(
                  _vaPowerCtrl,
                  'VA powers (one number, or one per asymptote)',
                  hint: '1, 2',
                ),
                _field(_zerosCtrl, 'Zeros / x-intercepts (comma-separated)',
                    hint: '3'),
                _field(_holesCtrl, 'Holes (blank if none)'),
                _field(_haCtrl, 'Horizontal asymptote y =', hint: '0'),
                Row(children: [
                  Expanded(child: _field(_ptXCtrl, 'Point x')),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_ptYCtrl, 'Point y')),
                ]),
              ],
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _solve,
                child: const Text('Solve / Analyze'),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: Colors.grey.shade100,
                child: _output.startsWith('LATEX:')
                    ? SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Math(
                          _output.substring(6),
                          displayMode: true,
                          fontSize: 15,
                        ),
                      )
                    : Text(_output),
              ),
              if (_mode == 2 && _spots.isNotEmpty) ...[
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
                        lineBarsData: _graphBars(),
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
      appBar: AppBar(title: const Text('Rational Functions')),
      body: body,
    );
  }
}
