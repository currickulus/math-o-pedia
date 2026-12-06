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
import 'package:flutter/gestures.dart';

class PlottedLine {
  final List<FlSpot> spots;
  final Color color;
  final String displayEq;
  final String solverExpr;
  final double slope; // double.nan when not a line
  final double intercept;
  final bool dashed;
  final double strokeWidth;

  PlottedLine(
    this.spots,
    this.color,
    this.displayEq,
    this.solverExpr,
    this.slope,
    this.intercept, {
    this.dashed = false,
    this.strokeWidth = 2.2,
  });
}

class FitPoint {
  double x;
  double y;
  int mult; // 1 = cross, 2 = bounce/tangent (f'=0), 3 = inflection (f'=f''=0)
  FitPoint(this.x, this.y, {this.mult = 1});
}

class PolynomialFitScreen extends StatefulWidget {
  const PolynomialFitScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<PolynomialFitScreen> createState() => _PolynomialFitScreenState();
}

class _PolynomialFitScreenState extends State<PolynomialFitScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  final TextEditingController _degree = TextEditingController(text: '1');
  final List<FitPoint> _points = [];
  final List<TextEditingController> _xCtrls = [];
  final List<TextEditingController> _yCtrls = [];

  final List<PlottedLine> _lines = [];
  final List<Color> _lineColors = [
    Colors.indigo,
    Colors.teal,
    Colors.purple,
    Colors.orange,
    Colors.blue,
  ];

  List<FlSpot> _dots = [];
  List<FlSpot> _maxDots = [];
  List<FlSpot> _minDots = [];
  final List<double> _verticalLinesX = [];

  double _centerX = 0;
  double _minX = -10;
  double _maxX = 10;
  double _yMin = -10;
  double _yMax = 10;
  double _scaleStartYMin = -10;
  double _scaleStartYMax = 10;
  double _scaleStartCenterX = 0;
  double _scaleStartXHalf = 10;
  Offset _scaleStartFocal = Offset.zero;
  String _steps = 'Enter a formula, tap the graph, or add points.';

  static const double _chartPad = 8;
  static const double _titleL = 40;
  static const double _titleR = 40;
  static const double _titleT = 20;
  static const double _titleB = 30;

  String get _tex => _math.currentEditingValue();

  String _fmtExact(double v, {bool showPlus = false}) {
    if (!v.isFinite) {
      return v.isNaN ? r'\text{undef}' : (v > 0 ? r'\infty' : r'-\infty');
    }
    if (v.abs() < 1e-8) return showPlus ? '+ 0' : '0';
    final sign = v < 0 ? '-' : (showPlus ? '+' : '');
    final absV = v.abs();

    if ((absV - absV.roundToDouble()).abs() < 1e-5) {
      return '$sign${absV.round()}';
    }

    final r = Rational.fromDouble(absV, maxDen: 1000);
    if (r.den != 1 && ((r.num / r.den) - absV).abs() < 1e-5) {
      return '$sign\\frac{${r.num}}{${r.den}}';
    }

    return '$sign${rationalTex(absV)}';
  }

  String _fmtCoord(double v, {bool wrapNegative = false}) {
    final s = _fmtExact(v);
    if (wrapNegative && v < 0) return '($s)';
    return s;
  }

  String _fmtBox(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-6) return v.round().toString();
    return v
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  void _syncControllers() {
    while (_xCtrls.length < _points.length) {
      final idx = _xCtrls.length;
      _xCtrls.add(TextEditingController(text: _fmtBox(_points[idx].x)));
      _yCtrls.add(TextEditingController(text: _fmtBox(_points[idx].y)));
    }
    while (_xCtrls.length > _points.length) {
      _xCtrls.removeLast().dispose();
      _yCtrls.removeLast().dispose();
    }
  }

  void _addManualPoint() {
    setState(() {
      _points.add(FitPoint(0, 0));
      _syncControllers();
      _dots = _points.map((p) => FlSpot(p.x, p.y)).toList();
      _steps =
          'Enter coordinates for P${_points.length}, then tap Points → Formula.';
    });
  }

  void _updatePointFromBox(int i) {
    final x = double.tryParse(_xCtrls[i].text.trim());
    final y = double.tryParse(_yCtrls[i].text.trim());
    if (x == null || y == null) return;
    setState(() {
      _points[i].x = x;
      _points[i].y = y;
      _dots = _points.map((p) => FlSpot(p.x, p.y)).toList();
    });
  }

  void _resetView() {
    setState(() {
      if (_points.isNotEmpty) {
        final minPx = _points.map((p) => p.x).reduce(math.min);
        final maxPx = _points.map((p) => p.x).reduce(math.max);
        final minPy = _points.map((p) => p.y).reduce(math.min);
        final maxPy = _points.map((p) => p.y).reduce(math.max);
        _centerX = (minPx + maxPx) / 2;
        final yMargin = math.max((maxPy - minPy) * 0.25, 3.0);
        _yMin = minPy - yMargin;
        _yMax = maxPy + yMargin;
      } else {
        _centerX = 0;
        _yMin = -10;
        _yMax = 10;
      }
    });
  }

  void _clearGraphs() {
    setState(() {
      _lines.clear();
      _verticalLinesX.clear();
      _dots.clear();
      _maxDots.clear();
      _minDots.clear();
      _points.clear();
      for (final c in _xCtrls) {
        c.dispose();
      }
      for (final c in _yCtrls) {
        c.dispose();
      }
      _xCtrls.clear();
      _yCtrls.clear();
      _centerX = 0;
      _minX = -10;
      _maxX = 10;
      _yMin = -10;
      _yMax = 10;
      _steps = 'Graphs cleared. Ready for new inputs.';
    });
  }

  double _evalXY(Expression e, double x, double y) {
    try {
      final cm = ContextModel()
        ..bindVariableName('x', Number(x))
        ..bindVariableName('y', Number(y));
      final v = e.evaluate(EvaluationType.REAL, cm);
      return v is num ? v.toDouble() : double.nan;
    } catch (_) {
      return double.nan;
    }
  }

  void _addGraphFromSolver(
    String solver,
    String rawInput,
    Color color, {
    bool dashed = false,
  }) {
    try {
      final p = GrammarParser();
      Expression? explicit;
      Expression? lhs, rhs;
      if (solver.contains('=')) {
        final parts = solver.split('=');
        if (parts.length != 2) throw const FormatException('Use a single "="');
        lhs = p.parse(parts[0]);
        rhs = p.parse(parts[1]);
        for (final tx in [0.37, -1.3]) {
          final f0 = _evalXY(lhs, tx, 0) - _evalXY(rhs, tx, 0);
          final f1 = _evalXY(lhs, tx, 1) - _evalXY(rhs, tx, 1);
          final f2 = _evalXY(lhs, tx, 2) - _evalXY(rhs, tx, 2);
          if (((f2 - f1) - (f1 - f0)).abs() > 1e-6) {
            throw const FormatException('Equation must be linear in y');
          }
        }
      } else {
        explicit = p.parse(solver);
      }

      double? yAt(double x) {
        if (explicit != null) return _evalXY(explicit, x, 0);
        final f0 = _evalXY(lhs!, x, 0) - _evalXY(rhs!, x, 0);
        final dy = (_evalXY(lhs, x, 1) - _evalXY(rhs, x, 1)) - f0;
        if (dy.abs() < 1e-12) return null;
        return -f0 / dy;
      }

      final y0 = yAt(0);
      final y1 = yAt(1);
      final y2 = yAt(2);

      if (y0 == null && lhs != null) {
        final a0 = _evalXY(lhs, 0, 0) - _evalXY(rhs!, 0, 0);
        final a1 = (_evalXY(lhs, 1, 0) - _evalXY(rhs, 1, 0)) - a0;
        if (a1.abs() > 1e-12) {
          final rootX = -a0 / a1;
          setState(() {
            _verticalLinesX.add(rootX);
            _centerX = rootX;
            _steps =
                'LATEX:' + r'\text{Vertical line: } x = ' + _fmtExact(rootX);
          });
          return;
        }
      }

      final intercept = y0 ?? 0;
      final slope = (y1 ?? intercept) - intercept;
      final isLinear = y0 != null &&
          y1 != null &&
          y2 != null &&
          y0.isFinite &&
          y1.isFinite &&
          y2.isFinite &&
          (((y2 - y1) - slope).abs() < 1e-6);

      var displayEq = rawInput.contains('=') ? rawInput : 'y = $rawInput';
      if (lhs != null && isLinear) {
        displayEq +=
            r'\;\Rightarrow\; y = ' + _coeffsToLatex([intercept, slope]);
      }

      final intersections = <Offset>[];
      if (isLinear) {
        for (final existing in _lines) {
          if (existing.slope.isFinite) {
            final dm = slope - existing.slope;
            if (dm.abs() > 1e-12) {
              final ix = (existing.intercept - intercept) / dm;
              final iy = slope * ix + intercept;
              if (ix.isFinite && iy.isFinite) {
                intersections.add(Offset(ix, iy));
              }
            }
          }
        }
      }

      double scanMax = 50.0;
      for (final pt in intersections) {
        scanMax = math.max(scanMax, pt.dx.abs() * 1.5);
      }

      List<FlSpot> sampleLine(double m, double b) {
        return [
          FlSpot(-scanMax, m * (-scanMax) + b),
          FlSpot(scanMax, m * scanMax + b),
        ];
      }

      final spots = <FlSpot>[];
      if (isLinear) {
        spots.addAll(sampleLine(slope, intercept));
      } else {
        for (var x = -50.0; x <= 50.0001; x += 0.08) {
          final y = yAt(x);
          if (y == null || !y.isFinite || y.abs() > 1e5) continue;
          spots.add(FlSpot(x, y));
        }
      }

      if (spots.isEmpty) {
        setState(
            () => _steps = 'Formula produced no real points.\nSolver: $solver');
        return;
      }

      final explicitSolver = explicit != null
          ? solver
          : (isLinear ? '$slope * x + ($intercept)' : '');

      setState(() {
        for (int i = 0; i < _lines.length; i++) {
          if (_lines[i].slope.isFinite) {
            _lines[i] = PlottedLine(
              sampleLine(_lines[i].slope, _lines[i].intercept),
              _lines[i].color,
              _lines[i].displayEq,
              _lines[i].solverExpr,
              _lines[i].slope,
              _lines[i].intercept,
              dashed: _lines[i].dashed,
              strokeWidth: _lines[i].strokeWidth,
            );
          }
        }

        _lines.add(PlottedLine(
          spots,
          color,
          displayEq,
          explicitSolver,
          isLinear ? slope : double.nan,
          intercept,
          dashed: dashed,
        ));

        if (intersections.isNotEmpty) {
          _dots = intersections.map((pt) => FlSpot(pt.dx, pt.dy)).toList();
          final maxY = intersections.map((p) => p.dy.abs()).reduce(math.max);
          final spanY = math.max(maxY * 1.3, 10.0);
          _centerX = intersections.last.dx;
          _yMin = -spanY;
          _yMax = spanY;
        } else {
          double lo = -1, hi = 1;
          for (final l in _lines) {
            for (final s in l.spots) {
              if (s.x >= -10.0 && s.x <= 10.0 && s.y.abs() < 500) {
                lo = math.min(lo, s.y);
                hi = math.max(hi, s.y);
              }
            }
          }
          _yMin = lo - 1;
          _yMax = hi + 1;
        }

        String plotInfo = r'\text{Plotted Equations:}';
        for (int i = 0; i < _lines.length; i++) {
          plotInfo +=
              r'\\ \text{Curve ' + '${i + 1}' + r': } ' + _lines[i].displayEq;
          if (_lines[i].slope.isFinite) {
            plotInfo += r' \quad (m = ' + _fmtExact(_lines[i].slope) + ')';
          }
        }
        for (final pt in intersections) {
          plotInfo += r'\\ \text{Intersection: } (' +
              _fmtExact(pt.dx) +
              ', ' +
              _fmtExact(pt.dy) +
              ')';
        }
        _steps = 'LATEX:' + plotInfo;
      });
    } catch (err) {
      setState(() => _steps = 'Parse error: $err\nSolver: $solver');
    }
  }

  void _addLineToGraph() {
    final raw = _tex.trim();
    final solver = latexToSolver(raw);

    if (raw.isEmpty || solver.isEmpty) {
      setState(() => _steps = 'Enter a formula first.');
      return;
    }

    final nextColor = _lineColors[_lines.length % _lineColors.length];
    _addGraphFromSolver(solver, raw, nextColor);
  }

  void _plotFormula() {
    setState(() {
      _lines.clear();
      _verticalLinesX.clear();
      _maxDots.clear();
      _minDots.clear();
    });
    _addLineToGraph();
  }

  /// Hermite polynomial interpolation supporting per-point multiplicities (1, 2, 3).
  /// For mult >= 2, enforces f'(x_i) = 0; for mult == 3, also enforces f''(x_i) = 0.
  List<double>? _hermiteFit(List<FitPoint> pts, int deg) {
    final totalConstraints = pts.fold<int>(0, (sum, p) => sum + p.mult);
    if (totalConstraints < deg + 1) return null;

    final rows = <({double x, int deriv, double rhs})>[];
    for (final p in pts) {
      for (int d = 0; d < p.mult && rows.length <= deg; d++) {
        rows.add((x: p.x, deriv: d, rhs: d == 0 ? p.y : 0.0));
      }
    }

    final n = deg + 1;
    final A = List.generate(n, (r) {
      final row = List<double>.filled(n + 1, 0.0);
      final x = rows[r].x;
      final d = rows[r].deriv;
      for (int c = d; c < n; c++) {
        double coeff = 1.0;
        for (int k = 0; k < d; k++) {
          coeff *= (c - k);
        }
        row[c] = coeff * math.pow(x, c - d);
      }
      row[n] = rows[r].rhs;
      return row;
    });

    for (int col = 0; col < n; col++) {
      int piv = col;
      for (int r = col + 1; r < n; r++) {
        if (A[r][col].abs() > A[piv][col].abs()) piv = r;
      }
      if (A[piv][col].abs() < 1e-12) return null;
      final tmp = A[col];
      A[col] = A[piv];
      A[piv] = tmp;

      final div = A[col][col];
      for (int j = col; j <= n; j++) {
        A[col][j] /= div;
      }
      for (int r = 0; r < n; r++) {
        if (r == col) continue;
        final fac = A[r][col];
        for (int j = col; j <= n; j++) {
          A[r][j] -= fac * A[col][j];
        }
      }
    }

    return List.generate(n, (i) => A[i][n]);
  }

  void _fit() {
    for (int i = 0; i < _points.length; i++) {
      final x = double.tryParse(_xCtrls[i].text.trim());
      final y = double.tryParse(_yCtrls[i].text.trim());
      if (x != null && y != null) {
        _points[i].x = x;
        _points[i].y = y;
      }
    }

    final totalMult = _points.fold<int>(0, (s, p) => s + p.mult);
    if (totalMult < 2) {
      setState(
          () => _steps = 'Add at least two points (or a point with Mult ≥ 2).');
      return;
    }

    int requestedDeg = int.tryParse(_degree.text) ?? 1;
    if (requestedDeg < 1) requestedDeg = 1;

    int deg = math.max(requestedDeg, totalMult - 1);
    if (deg != requestedDeg) {
      _degree.text = '$deg';
    }

    if (deg == 1 &&
        _points.length >= 2 &&
        (_points[1].x - _points[0].x).abs() < 1e-12) {
      final vx = _points[0].x;
      setState(() {
        _lines.clear();
        _verticalLinesX
          ..clear()
          ..add(vx);
        _centerX = vx;
        _dots = _points.map((p) => FlSpot(p.x, p.y)).toList();
        _steps = 'LATEX:' +
            r'\text{Vertical Line: } x = ' +
            _fmtExact(vx) +
            r' \quad (m = \text{undefined})';
      });
      return;
    }

    final coeffs = _hermiteFit(_points, deg);
    if (coeffs == null) {
      setState(() => _steps = 'Could not fit degree $deg (degenerate points).');
      return;
    }

    final latex = _coeffsToLatex(coeffs);
    final solverPoly = _coeffsToSolver(coeffs);

    final ptMinX = _points.map((p) => p.x).reduce(math.min);
    final ptMaxX = _points.map((p) => p.x).reduce(math.max);
    final xPad = math.max((ptMaxX - ptMinX) * 0.25, 2.0);
    final viewMinX = ptMinX - xPad;
    final viewMaxX = ptMaxX + xPad;

    final spots = <FlSpot>[];
    double yMin = double.infinity;
    double yMax = -double.infinity;
    for (var x = -50.0; x <= 50.0001; x += 0.05) {
      double y = 0, xp = 1;
      for (final c in coeffs) {
        y += c * xp;
        xp *= x;
      }
      if (y.isFinite && y.abs() < 1e5) {
        spots.add(FlSpot(x, y));
        if (x >= viewMinX && x <= viewMaxX) {
          if (y < yMin) yMin = y;
          if (y > yMax) yMax = y;
        }
      }
    }

    setState(() {
      _lines.clear();
      _verticalLinesX.clear();
      _maxDots.clear();
      _minDots.clear();
      _lines.add(PlottedLine(
        spots,
        Colors.indigo,
        'y = $latex',
        solverPoly,
        deg == 1 ? coeffs[1] : double.nan,
        deg == 1 ? coeffs[0] : 0,
      ));
      _centerX = (viewMinX + viewMaxX) / 2;
      _dots = _points.map((p) => FlSpot(p.x, p.y)).toList();

      double lo = yMin.isFinite ? yMin : -5.0;
      double hi = yMax.isFinite ? yMax : 5.0;
      for (final pt in _points) {
        lo = math.min(lo, pt.y);
        hi = math.max(hi, pt.y);
      }
      final yMargin = math.max((hi - lo) * 0.2, 1.5);
      _yMin = lo - yMargin;
      _yMax = hi + yMargin;

      final linesTex = <String>[];
      if (deg == 1 && _points.length == 2 && _points[0].mult == 1) {
        final x1 = _points[0].x, y1 = _points[0].y;
        final x2 = _points[1].x, y2 = _points[1].y;
        final dy = y2 - y1;
        final dx = x2 - x1;
        final mExact = _fmtExact(coeffs[1]);

        linesTex.add(
          r'm = \frac{y_2 - y_1}{x_2 - x_1} = \frac{' +
              '${_fmtCoord(y2)} - ${_fmtCoord(y1, wrapNegative: true)}' +
              r'}{' +
              '${_fmtCoord(x2)} - ${_fmtCoord(x1, wrapNegative: true)}' +
              r'} = \frac{' +
              _fmtExact(dy) +
              r'}{' +
              _fmtExact(dx) +
              r'} = ' +
              mExact,
        );
        linesTex.add(r'\text{Equation: } y = ' + latex);
        linesTex.add(r'\text{Y-Intercept: } (0, ' + _fmtExact(coeffs[0]) + ')');
      } else {
        linesTex.add(r'\text{Fit (degree ' + '$deg' + r'): } y = ' + latex);
        if (deg == 1) {
          linesTex.add(r'\text{Slope: } m = ' + _fmtExact(coeffs[1]));
          linesTex
              .add(r'\text{Y-Intercept: } (0, ' + _fmtExact(coeffs[0]) + ')');
        }
      }
      _steps = 'LATEX:' + linesTex.join(r' \\ ');
    });
  }

  String _coeffsToSolver(List<double> c) {
    final terms = <String>[];
    for (int i = c.length - 1; i >= 0; i--) {
      if (c[i].abs() < 1e-12) continue;
      if (i == 0) {
        terms.add('(${c[i]})');
      } else if (i == 1) {
        terms.add('(${c[i]})*x');
      } else {
        terms.add('(${c[i]})*(x^$i)');
      }
    }
    return terms.isEmpty ? '0' : terms.join(' + ');
  }

  String _coeffsToLatex(List<double> c) {
    final parts = <String>[];
    for (var i = c.length - 1; i >= 0; i--) {
      final v = c[i];
      if (v.abs() < 1e-9) continue;
      final isFirst = parts.isEmpty;
      final sign = v < 0 ? '- ' : (isFirst ? '' : '+ ');
      final absV = v.abs();

      final coeffStr =
          (i > 0 && (absV - 1.0).abs() < 1e-9) ? '' : _fmtExact(absV);

      if (i == 0) {
        parts.add('$sign$coeffStr');
      } else if (i == 1) {
        parts.add('$sign${coeffStr}x');
      } else {
        parts.add('$sign${coeffStr}x^{$i}');
      }
    }
    return parts.isEmpty ? '0' : parts.join(' ');
  }

  /// Extracts polynomial coefficients [c0, c1, ..., cn] up to degree 8 from an expression.
  List<double>? _extractPolyCoeffs(Expression expr) {
    const maxDeg = 8;
    final n = maxDeg + 1;
    final A = List.generate(n, (r) {
      final x = (r - 4).toDouble();
      final y = _evalXY(expr, x, 0);
      final row = List<double>.filled(n + 1, 0.0);
      double xp = 1.0;
      for (int c = 0; c < n; c++) {
        row[c] = xp;
        xp *= x;
      }
      row[n] = y;
      return row;
    });

    if (A.any((row) => !row[n].isFinite)) return null;

    for (int col = 0; col < n; col++) {
      int piv = col;
      for (int r = col + 1; r < n; r++) {
        if (A[r][col].abs() > A[piv][col].abs()) piv = r;
      }
      if (A[piv][col].abs() < 1e-12) return null;
      final tmp = A[col];
      A[col] = A[piv];
      A[piv] = tmp;
      final div = A[col][col];
      for (int j = col; j <= n; j++) {
        A[col][j] /= div;
      }
      for (int r = 0; r < n; r++) {
        if (r == col) continue;
        final fac = A[r][col];
        for (int j = col; j <= n; j++) {
          A[r][j] -= fac * A[col][j];
        }
      }
    }

    final coeffs = List.generate(n, (i) => A[i][n]);
    for (final tx in [0.35, -1.75, 2.45]) {
      double val = 0, xp = 1;
      for (final c in coeffs) {
        val += c * xp;
        xp *= tx;
      }
      final actual = _evalXY(expr, tx, 0);
      if (!actual.isFinite || (val - actual).abs() > 1e-4) return null;
    }

    while (coeffs.length > 1 && coeffs.last.abs() < 1e-8) {
      coeffs.removeLast();
    }
    return coeffs;
  }

  /// Polynomial long division: returns (quotient coeffs, remainder coeffs).
  ({List<double> q, List<double> r})? _polyDivide(
      List<double> dividend, List<double> divisor) {
    final rem = List<double>.from(dividend);
    while (rem.length > 1 && rem.last.abs() < 1e-9) {
      rem.removeLast();
    }
    final div = List<double>.from(divisor);
    while (div.length > 1 && div.last.abs() < 1e-9) {
      div.removeLast();
    }
    if (div.length == 1 && div[0].abs() < 1e-12) return null;

    final degN = rem.length - 1;
    final degD = div.length - 1;
    if (degN < degD) {
      return (q: [0.0], r: rem);
    }

    final q = List<double>.filled(degN - degD + 1, 0.0);
    for (int i = degN - degD; i >= 0; i--) {
      final coeff = rem[i + degD] / div[degD];
      q[i] = coeff;
      for (int j = 0; j <= degD; j++) {
        rem[i + j] -= coeff * div[j];
      }
    }

    while (rem.length > 1 && rem.last.abs() < 1e-8) {
      rem.removeLast();
    }
    return (q: q, r: rem);
  }

  int _gcd(int a, int b) {
    a = a.abs();
    b = b.abs();
    while (b != 0) {
      final t = b;
      b = a % b;
      a = t;
    }
    return a == 0 ? 1 : a;
  }

  List<int> _divisorsOf(int n) {
    final absN = n.abs();
    if (absN == 0) return [1];
    final divs = <int>[];
    for (int i = 1; i * i <= absN; i++) {
      if (absN % i == 0) {
        divs.add(i);
        if (i * i != absN) divs.add(absN ~/ i);
      }
    }
    divs.sort();
    return divs;
  }

  ({int k, int rad}) _simplifySqrt(int n) {
    final absN = n.abs();
    if (absN == 0) return (k: 0, rad: 0);
    int k = 1;
    int rad = absN;
    for (int d = 2; d * d <= rad; d++) {
      while (rad % (d * d) == 0) {
        k *= d;
        rad ~/= (d * d);
      }
    }
    return (k: k, rad: rad);
  }

  ({List<String> zeros, List<String> factors}) _formatQuadraticExact(
      int a, int b, int c) {
    final disc = b * b - 4 * a * c;
    final twoA = 2 * a;

    String fmtFrac(int num, int den) {
      if (num == 0) return '0';
      if (den < 0) {
        num = -num;
        den = -den;
      }
      final g = _gcd(num, den);
      final rn = num ~/ g;
      final rd = den ~/ g;
      if (rd == 1) return '$rn';
      return rn < 0 ? '-\\frac{${-rn}}{$rd}' : '\\frac{$rn}{$rd}';
    }

    String linearFactorFromFrac(int num, int den) {
      if (num == 0) return 'x';
      if (den < 0) {
        num = -num;
        den = -den;
      }
      final g = _gcd(num, den);
      final rn = num ~/ g;
      final rd = den ~/ g;
      final fracTex = rd == 1 ? '${rn.abs()}' : '\\frac{${rn.abs()}}{$rd}';
      return rn > 0 ? '(x - $fracTex)' : '(x + $fracTex)';
    }

    if (disc == 0) {
      final z = fmtFrac(-b, twoA);
      final f = linearFactorFromFrac(-b, twoA);
      return (zeros: ['$z\\text{ (mult 2)}'], factors: ['$f^{2}']);
    }

    final sq = _simplifySqrt(disc);
    final isImag = disc < 0;

    if (!isImag && sq.rad == 1) {
      final z1 = fmtFrac(-b - sq.k, twoA);
      final z2 = fmtFrac(-b + sq.k, twoA);
      final f1 = linearFactorFromFrac(-b - sq.k, twoA);
      final f2 = linearFactorFromFrac(-b + sq.k, twoA);
      return (zeros: [z1, z2], factors: ['$f1$f2']);
    }

    final absTwoA = twoA.abs();
    final gRad = _gcd(sq.k, absTwoA);
    final rk = sq.k ~/ gRad;
    final rDen = absTwoA ~/ gRad;

    final surdPart = sq.rad == 1 ? '' : '\\sqrt{${sq.rad}}';
    final iPart = isImag ? 'i' : '';
    final coeffPart =
        (rk == 1 && (surdPart.isNotEmpty || iPart.isNotEmpty)) ? '' : '$rk';
    final numStr = '$coeffPart$surdPart$iPart';
    final radFrac = rDen == 1 ? numStr : '\\frac{$numStr}{$rDen}';

    if (b == 0) {
      return (
        zeros: ['-$radFrac', radFrac],
        factors: ['(x - $radFrac)(x + $radFrac)'],
      );
    }
    final realPart = fmtFrac(-b, twoA);
    final z1 = '$realPart - $radFrac';
    final z2 = '$realPart + $radFrac';
    return (
      zeros: [z1, z2],
      factors: ['(x - ($z1))(x - ($z2))'],
    );
  }

  /// Rational Zero Theorem + synthetic deflation + exact quadratic formula + Linear Factorization.
  ({String pqLatex, String exactZerosLatex, String linearFactorLatex})?
      _solveExactPolyZeros(List<double> rawCoeffs) {
    final coeffs = List<double>.from(rawCoeffs);
    while (coeffs.length > 1 && coeffs.last.abs() < 1e-8) {
      coeffs.removeLast();
    }
    if (coeffs.length < 2) return null;

    final leadA = coeffs.last;

    int lcmDen = 1;
    final rats = <Rational>[];
    for (final c in coeffs) {
      final r = Rational.fromDouble(c, maxDen: 1000);
      if (((r.num / r.den) - c).abs() > 1e-5) return null;
      rats.add(r);
      lcmDen = (lcmDen * r.den) ~/ _gcd(lcmDen, r.den);
    }
    var intCoeffs = rats.map((r) => r.num * (lcmDen ~/ r.den)).toList();

    final zeroCounts = <String, int>{};
    final factorBaseMap = <String, String>{};
    final zeroOrder = <String>[];

    void recordZero(String zeroTex, String baseFactorTex) {
      if (!zeroCounts.containsKey(zeroTex)) {
        zeroOrder.add(zeroTex);
        zeroCounts[zeroTex] = 1;
        factorBaseMap[zeroTex] = baseFactorTex;
      } else {
        zeroCounts[zeroTex] = zeroCounts[zeroTex]! + 1;
      }
    }

    while (intCoeffs.length > 1 && intCoeffs.first == 0) {
      recordZero('0', 'x');
      intCoeffs.removeAt(0);
    }

    String pqTex = '';
    if (intCoeffs.length > 1) {
      final pDivs = _divisorsOf(intCoeffs.first);
      final qDivs = _divisorsOf(intCoeffs.last);
      final seen = <String>{};
      final candList = <String>[];
      for (final p in pDivs) {
        for (final q in qDivs) {
          final g = _gcd(p, q);
          final rp = p ~/ g;
          final rq = q ~/ g;
          final key = '$rp/$rq';
          if (seen.add(key)) {
            candList.add(rq == 1 ? '\\pm $rp' : '\\pm\\frac{$rp}{$rq}');
          }
        }
      }
      pqTex = candList.take(12).join(',\\; ') +
          (candList.length > 12 ? ',\\; \\dots' : '');
    }

    bool foundRational = true;
    while (foundRational && intCoeffs.length > 2) {
      foundRational = false;
      final pDivs = _divisorsOf(intCoeffs.first);
      final qDivs = _divisorsOf(intCoeffs.last);

      for (final p in pDivs) {
        for (final q in qDivs) {
          if (_gcd(p, q) != 1) continue;
          for (final sgn in [1, -1]) {
            final numR = sgn * p;
            final denR = q;
            final deg = intCoeffs.length - 1;
            final next = List<int>.filled(deg, 0);
            int rem = intCoeffs[deg];
            bool divisible = true;
            for (int i = deg - 1; i >= 0; i--) {
              if (rem % denR != 0) {
                divisible = false;
                break;
              }
              final qCoeff = rem ~/ denR;
              next[i] = qCoeff;
              rem = intCoeffs[i] + qCoeff * numR;
            }
            if (divisible && rem == 0) {
              final absFrac =
                  denR == 1 ? '${numR.abs()}' : '\\frac{${numR.abs()}}{$denR}';
              final rTex = numR < 0 ? '-$absFrac' : absFrac;
              final fTex = numR > 0 ? '(x - $absFrac)' : '(x + $absFrac)';
              recordZero(rTex, fTex);
              intCoeffs = next;
              foundRational = true;
              break;
            }
          }
          if (foundRational) break;
        }
        if (foundRational) break;
      }
    }

    final finalZeros = <String>[];
    final finalFactors = <String>[];

    for (final z in zeroOrder) {
      final m = zeroCounts[z]!;
      final baseF = factorBaseMap[z]!;
      finalZeros.add(m > 1 ? '$z\\text{ (mult $m)}' : z);
      finalFactors.add(m > 1 ? '$baseF^{$m}' : baseF);
    }

    if (intCoeffs.length == 2) {
      final c0 = intCoeffs[0];
      final c1 = intCoeffs[1];
      final g = _gcd(c0, c1);
      int num = -c0 ~/ g;
      int den = c1 ~/ g;
      if (den < 0) {
        num = -num;
        den = -den;
      }
      final absFrac = den == 1 ? '${num.abs()}' : '\\frac{${num.abs()}}{$den}';
      final linTex = num == 0 ? '0' : (num < 0 ? '-$absFrac' : absFrac);
      final linFactor =
          num == 0 ? 'x' : (num > 0 ? '(x - $absFrac)' : '(x + $absFrac)');
      finalZeros.add(linTex);
      finalFactors.add(linFactor);
    } else if (intCoeffs.length == 3) {
      final quad =
          _formatQuadraticExact(intCoeffs[2], intCoeffs[1], intCoeffs[0]);
      finalZeros.addAll(quad.zeros);
      finalFactors.addAll(quad.factors);
    }

    if (finalZeros.isEmpty) return null;

    final leadPrefix = (leadA - 1.0).abs() < 1e-8
        ? ''
        : ((leadA + 1.0).abs() < 1e-8 ? '-' : _fmtExact(leadA));

    return (
      pqLatex: pqTex,
      exactZerosLatex: finalZeros.join(',\\; '),
      linearFactorLatex: '$leadPrefix${finalFactors.join('')}',
    );
  }

  void _addPoint(TapDownDetails d, BoxConstraints c) {
    final w = c.maxWidth - 2 * _chartPad - _titleL - _titleR;
    final h = c.maxHeight - 2 * _chartPad - _titleT - _titleB;
    final px = d.localPosition.dx - _chartPad - _titleL;
    final py = d.localPosition.dy - _chartPad - _titleT;
    if (w <= 0 || h <= 0 || px < 0 || py < 0 || px > w || py > h) return;
    final rawX = px / w * (_maxX - _minX) + _minX;
    final rawY = (1 - py / h) * (_yMax - _yMin) + _yMin;
    final x = (rawX * 2).round() / 2.0;
    final y = (rawY * 2).round() / 2.0;
    setState(() {
      _points.add(FitPoint(x, y));
      _syncControllers();
      _dots = _points.map((p) => FlSpot(p.x, p.y)).toList();
      _steps = 'Point added. Set Mult if it bounces, or tap Points → Formula.';
    });
  }

  List<double> _findShiftedRoots(Expression expr, double targetY) {
    double f(double x) => _evalXY(expr, x, 0) - targetY;

    final roots = <double>[];
    const step = 0.05;
    for (double x = -50.0; x < 50.0; x += step) {
      final y1 = f(x);
      final y2 = f(x + step);
      if (!y1.isFinite || !y2.isFinite) continue;

      if (y1.abs() < 1e-8) {
        final r = x.abs() < 1e-5 ? 0.0 : x;
        if (roots.isEmpty || (roots.last - r).abs() > 1e-2) roots.add(r);
      } else if (y1 * y2 < 0) {
        double lo = x, hi = x + step;
        double fLo = y1;
        for (int i = 0; i < 45; i++) {
          final mid = (lo + hi) / 2;
          final fMid = f(mid);
          if (!fMid.isFinite) break;
          if (fLo * fMid <= 0) {
            hi = mid;
          } else {
            lo = mid;
            fLo = fMid;
          }
        }
        double r = (lo + hi) / 2;
        if (r.abs() < 1e-5) r = 0.0;
        if (roots.isEmpty || (roots.last - r).abs() > 1e-2) roots.add(r);
      } else {
        final mid = x + step / 2;
        final ym = f(mid);
        if (ym.isFinite &&
            ym.abs() < 1e-4 &&
            ym.abs() < y1.abs() &&
            ym.abs() < y2.abs()) {
          double lo = x, hi = x + step;
          for (int i = 0; i < 40; i++) {
            final m1 = lo + (hi - lo) / 3;
            final m2 = hi - (hi - lo) / 3;
            if (f(m1).abs() < f(m2).abs()) {
              hi = m2;
            } else {
              lo = m1;
            }
          }
          double r = (lo + hi) / 2;
          if (f(r).abs() < 1e-3) {
            if (r.abs() < 1e-5) r = 0.0;
            if (roots.isEmpty || (roots.last - r).abs() > 1e-2) roots.add(r);
          }
        }
      }
    }
    return roots;
  }

  /// Finds domain intervals and vertical poles across [-50, 50].
  ({String domainTex, List<double> poles}) _analyzeDomain(Expression expr) {
    bool isDef(double x) {
      final y = _evalXY(expr, x, 0);
      return y.isFinite && !y.isNaN && y.abs() < 1e7;
    }

    double refinePole(double lo, double hi) {
      double a = lo, b = hi;
      for (int i = 0; i < 40; i++) {
        final m1 = a + (b - a) / 3;
        final m2 = b - (b - a) / 3;
        final y1 = _evalXY(expr, m1, 0).abs();
        final y2 = _evalXY(expr, m2, 0).abs();
        final inv1 = y1.isFinite && y1 > 0 ? 1.0 / y1 : 0.0;
        final inv2 = y2.isFinite && y2 > 0 ? 1.0 / y2 : 0.0;
        if (inv1 < inv2) {
          b = m2;
        } else {
          a = m1;
        }
      }
      return (a + b) / 2;
    }

    double refineEdge(double defX, double undefX) {
      double a = defX, b = undefX;
      for (int i = 0; i < 40; i++) {
        final mid = (a + b) / 2;
        if (isDef(mid)) {
          a = mid;
        } else {
          b = mid;
        }
      }
      return (a + b) / 2;
    }

    const minScan = -50.0;
    const maxScan = 50.0;
    const step = 0.05;

    final intervals = <({
      double start,
      bool startClosed,
      bool leftInf,
      double end,
      bool endClosed,
      bool rightInf,
    })>[];
    final poles = <double>[];

    double? curStart;
    bool curStartClosed = false;
    bool curLeftInf = false;

    double prevX = minScan;
    bool prevDef = isDef(prevX);
    double prevY = _evalXY(expr, prevX, 0);

    if (prevDef) {
      curStart = minScan;
      curLeftInf = true;
    }

    for (double x = minScan + step; x <= maxScan + 1e-9; x += step) {
      final def = isDef(x);
      final y = _evalXY(expr, x, 0);

      if (prevDef && def) {
        final mid = (prevX + x) / 2;
        final midDef = isDef(mid);
        final jumped = (y - prevY).abs() > 100 && prevY.sign != y.sign;

        if (!midDef || jumped) {
          final pole = refinePole(prevX, x);
          poles.add(pole.abs() < 1e-5 ? 0.0 : pole);
          if (curStart != null) {
            intervals.add((
              start: curStart,
              startClosed: curStartClosed,
              leftInf: curLeftInf,
              end: pole,
              endClosed: false,
              rightInf: false,
            ));
          }
          curStart = pole;
          curStartClosed = false;
          curLeftInf = false;
        }
      } else if (prevDef && !def) {
        final edge = refineEdge(prevX, x);
        final closed = isDef(edge);
        if (curStart != null) {
          intervals.add((
            start: curStart,
            startClosed: curStartClosed,
            leftInf: curLeftInf,
            end: edge,
            endClosed: closed,
            rightInf: false,
          ));
          curStart = null;
        }
      } else if (!prevDef && def) {
        final edge = refineEdge(x, prevX);
        curStart = edge;
        curStartClosed = isDef(edge);
        curLeftInf = false;
      }

      prevX = x;
      prevDef = def;
      prevY = y;
    }

    if (curStart != null) {
      intervals.add((
        start: curStart,
        startClosed: curStartClosed,
        leftInf: curLeftInf,
        end: maxScan,
        endClosed: false,
        rightInf: true,
      ));
    }

    if (intervals.isEmpty) {
      return (domainTex: r'\emptyset', poles: poles);
    }

    final parts = <String>[];
    for (final iv in intervals) {
      if (!iv.leftInf && !iv.rightInf && (iv.end - iv.start).abs() < 1e-3) {
        continue;
      }
      final lb = iv.leftInf ? '(' : (iv.startClosed ? '[' : '(');
      final lv = iv.leftInf ? r'-\infty' : _fmtExact(iv.start);
      final rv = iv.rightInf ? r'\infty' : _fmtExact(iv.end);
      final rb = iv.rightInf ? ')' : (iv.endClosed ? ']' : ')');
      parts.add('$lb$lv, $rv$rb');
    }

    return (domainTex: parts.join(r' \cup '), poles: poles);
  }

  /// Finds local extrema and increasing/decreasing intervals on [-25, 25].
  ({
    List<({double x, double y, bool isMax})> turns,
    List<String> inc,
    List<String> dec,
  }) _analyzeExtrema(Expression expr) {
    double evalAt(double x) => _evalXY(expr, x, 0);

    double refine(double a, double b, {required bool findMax}) {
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

    const dMin = -25.0;
    const dMax = 25.0;
    const steps = 500;
    const dx = (dMax - dMin) / steps;

    final pts = <({double x, double y})>[];
    for (int i = 0; i <= steps; i++) {
      final x = dMin + i * dx;
      final y = evalAt(x);
      if (y.isFinite && !y.isNaN && y.abs() < 1e5) {
        pts.add((x: x, y: y));
      }
    }

    final turns = <({double x, double y, bool isMax})>[];
    for (int i = 1; i < pts.length - 1; i++) {
      final p0 = pts[i - 1];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      if ((p1.x - p0.x).abs() > dx * 2 || (p2.x - p1.x).abs() > dx * 2) {
        continue;
      }
      if ((p1.y - p0.y).abs() > 50 || (p2.y - p1.y).abs() > 50) continue;

      if (p1.y >= p0.y && p1.y > p2.y) {
        final rx = refine(p0.x, p2.x, findMax: true);
        final ry = evalAt(rx);
        if (turns.isEmpty || (rx - turns.last.x).abs() > 1e-2) {
          turns.add((
            x: rx.abs() < 1e-5 ? 0.0 : rx,
            y: ry.abs() < 1e-5 ? 0.0 : ry,
            isMax: true,
          ));
        }
      } else if (p1.y <= p0.y && p1.y < p2.y) {
        final rx = refine(p0.x, p2.x, findMax: false);
        final ry = evalAt(rx);
        if (turns.isEmpty || (rx - turns.last.x).abs() > 1e-2) {
          turns.add((
            x: rx.abs() < 1e-5 ? 0.0 : rx,
            y: ry.abs() < 1e-5 ? 0.0 : ry,
            isMax: false,
          ));
        }
      }
    }

    final inc = <String>[];
    final dec = <String>[];

    if (pts.length >= 2) {
      final nodes = <({double x, double y, bool isLeftInf, bool isRightInf})>[
        (x: pts.first.x, y: pts.first.y, isLeftInf: true, isRightInf: false),
        for (final t in turns)
          (x: t.x, y: t.y, isLeftInf: false, isRightInf: false),
        (x: pts.last.x, y: pts.last.y, isLeftInf: false, isRightInf: true),
      ];

      for (int i = 0; i < nodes.length - 1; i++) {
        final a = nodes[i];
        final b = nodes[i + 1];
        final l = a.isLeftInf ? r'-\infty' : _fmtExact(a.x);
        final r = b.isRightInf ? r'\infty' : _fmtExact(b.x);
        if (b.y > a.y + 1e-5) {
          inc.add('($l, $r)');
        } else if (b.y < a.y - 1e-5) {
          dec.add('($l, $r)');
        }
      }
    }

    return (turns: turns, inc: inc, dec: dec);
  }

  /// Detects g(x) = a * f(b*(x - h)) + k relative to parent f(x).
  String? _detectTransformLatex(Expression fExpr, Expression gExpr) {
    double evalF(double x) => _evalXY(fExpr, x, 0);
    double evalG(double x) => _evalXY(gExpr, x, 0);

    for (double h = -10.0; h <= 10.0001; h += 0.5) {
      for (double k = -20.0; k <= 20.0001; k += 0.5) {
        final fx1 = evalF(3.0 - h);
        final fx2 = evalF(4.5 - h);
        final gx1 = evalG(3.0) - k;
        final gx2 = evalG(4.5) - k;
        if (!fx1.isFinite ||
            !fx2.isFinite ||
            fx1.abs() < 1e-6 ||
            fx2.abs() < 1e-6) {
          continue;
        }
        final a1 = gx1 / fx1;
        final a2 = gx2 / fx2;
        if ((a1 - a2).abs() > 1e-4 || a1.abs() < 1e-6) continue;

        bool ok = true;
        for (final tx in [-2.0, -1.0, 0.5, 1.5, 2.5, 5.0]) {
          final ft = evalF(tx - h);
          final gt = evalG(tx) - k;
          if (!ft.isFinite || !gt.isFinite) continue;
          if ((gt - a1 * ft).abs() > 1e-3 * math.max(1, gt.abs())) {
            ok = false;
            break;
          }
        }
        if (ok) {
          final parts = <String>[];
          if (h.abs() > 1e-6) {
            parts.add(r'\text{Shift }' +
                (h > 0 ? r'\text{right }' : r'\text{left }') +
                _fmtExact(h.abs()));
          }
          if ((a1.abs() - 1.0).abs() > 1e-6) {
            parts.add((a1.abs() > 1
                    ? r'\text{Vertical stretch }'
                    : r'\text{Vertical shrink }') +
                _fmtExact(a1.abs()));
          }
          if (a1 < 0) parts.add(r'\text{Reflect across } x\text{-axis}');
          if (k.abs() > 1e-6) {
            parts.add(r'\text{Shift }' +
                (k > 0 ? r'\text{up }' : r'\text{down }') +
                _fmtExact(k.abs()));
          }
          return r'\textbf{Transformations: } ' +
              (parts.isEmpty
                  ? r'\text{None (identical)}'
                  : parts.join(r';\; '));
        }
      }
    }

    for (double h = -10.0; h <= 10.0001; h += 0.5) {
      for (double k = -10.0; k <= 10.0001; k += 0.5) {
        for (double b = -4.0; b <= 4.0001; b += 0.25) {
          if (b.abs() < 1e-6) continue;
          bool ok = true;
          for (final tx in [-2.0, -1.0, 0.5, 1.5, 2.5]) {
            final ft = evalF(b * (tx - h));
            final gt = evalG(tx) - k;
            if (!ft.isFinite || !gt.isFinite) continue;
            if ((gt - ft).abs() > 1e-3 * math.max(1, gt.abs())) {
              ok = false;
              break;
            }
          }
          if (ok) {
            final parts = <String>[];
            if (h.abs() > 1e-6) {
              parts.add(r'\text{Shift }' +
                  (h > 0 ? r'\text{right }' : r'\text{left }') +
                  _fmtExact(h.abs()));
            }
            if ((b.abs() - 1.0).abs() > 1e-6) {
              parts.add(
                  r'\text{Horizontal factor } ' + _fmtExact(1.0 / b.abs()));
            }
            if (b < 0) parts.add(r'\text{Reflect across } y\text{-axis}');
            if (k.abs() > 1e-6) {
              parts.add(r'\text{Shift }' +
                  (k > 0 ? r'\text{up }' : r'\text{down }') +
                  _fmtExact(k.abs()));
            }
            return r'\textbf{Transformations: } ' +
                (parts.isEmpty ? r'\text{None}' : parts.join(r';\; '));
          }
        }
      }
    }
    return null;
  }

  void _openAnalyzerSheet() {
    String rawTex = _tex.trim();
    String solver = latexToSolver(rawTex);
    if (solver.isEmpty &&
        _lines.isNotEmpty &&
        _lines.last.solverExpr.isNotEmpty) {
      solver = _lines.last.solverExpr;
      rawTex = _lines.last.displayEq.replaceFirst(RegExp(r'^y\s*=\s*'), '');
    }

    if (solver.isEmpty) {
      setState(() => _steps =
          'Enter a function or fit points first, then tap Analyze / IVT.');
      return;
    }

    final aCtrl = TextEditingController();
    final bCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final parentCtrl = TextEditingController();
    final divCtrl = TextEditingController();

    String buildAnalysisLatex() {
      try {
        String cleanSolver = solver;
        if (cleanSolver.contains('=')) {
          cleanSolver = cleanSolver.split('=').last.trim();
        }
        final expr = GrammarParser().parse(cleanSolver);
        final lines = <String>[];

        lines.add(r'\textbf{Function: } f(x) = ' + rawTex);

        // 1. Domain & Vertical Asymptotes
        final dom = _analyzeDomain(expr);
        lines.add(r'\text{Domain: } ' + dom.domainTex);
        if (dom.poles.isNotEmpty) {
          final va = dom.poles.map((p) => 'x = ${_fmtExact(p)}').join(r',\; ');
          lines.add(r'\text{Vertical Asymptotes / Holes: } ' + va);
        }

        // 2. Y-Intercept
        final yInt = _evalXY(expr, 0, 0);
        if (yInt.isFinite) {
          lines.add(r'\text{Y-Intercept: } (0, ' + _fmtExact(yInt) + ')');
        }

        // 3. Exact Symbolic Zeros (Rational Zero Theorem + Quadratic Formula + Linear Factorization)
        final polyCoeffs = _extractPolyCoeffs(expr);
        if (polyCoeffs != null && polyCoeffs.length >= 2) {
          final exact = _solveExactPolyZeros(polyCoeffs);
          if (exact != null) {
            if (exact.pqLatex.isNotEmpty) {
              lines.add(r'\text{Possible } \frac{p}{q}: ' + exact.pqLatex);
            }
            lines.add(r'\textbf{Exact Zeros: } ' + exact.exactZerosLatex);
            if (exact.linearFactorLatex.isNotEmpty) {
              lines.add(r'\textbf{Linear Factorization: } f(x) = ' +
                  exact.linearFactorLatex);
            }
          }
        }

        // 4. Numerical Real Zeros & X-Intercepts (for non-polynomials or fallback)
        final zeros = _findShiftedRoots(expr, 0.0);
        if (zeros.isEmpty) {
          lines.add(r'\text{Real X-Intercepts: none in } [-50, 50]');
        } else {
          final xInts = zeros.map((r) => '(${_fmtExact(r)}, 0)').join(r',\; ');
          lines.add(r'\text{Real X-Intercepts: } ' + xInts);
        }

        // 5. Local Extrema & Increasing/Decreasing Intervals
        final ext = _analyzeExtrema(expr);
        final maxList = ext.turns
            .where((t) => t.isMax)
            .map((t) => '${_fmtExact(t.y)} \\text{ at } x = ${_fmtExact(t.x)}')
            .toList();
        final minList = ext.turns
            .where((t) => !t.isMax)
            .map((t) => '${_fmtExact(t.y)} \\text{ at } x = ${_fmtExact(t.x)}')
            .toList();
        if (maxList.isNotEmpty) {
          lines.add(r'\text{Local Max: } ' + maxList.join(r',\; '));
        }
        if (minList.isNotEmpty) {
          lines.add(r'\text{Local Min: } ' + minList.join(r',\; '));
        }
        if (ext.inc.isNotEmpty) {
          lines.add(r'\text{Increasing: } ' + ext.inc.join(r' \cup '));
        }
        if (ext.dec.isNotEmpty) {
          lines.add(r'\text{Decreasing: } ' + ext.dec.join(r' \cup '));
        }

        // 6. End Behavior
        final yLeft = _evalXY(expr, -10000, 0);
        final yRight = _evalXY(expr, 10000, 0);
        if (yLeft.isFinite &&
            yRight.isFinite &&
            yLeft.abs() > 1 &&
            yRight.abs() > 1) {
          final leftB = yLeft > 0 ? r'\infty' : r'-\infty';
          final rightB = yRight > 0 ? r'\infty' : r'-\infty';
          lines.add(
              r'\text{End Behavior: } x \to -\infty \Rightarrow f(x) \to ' +
                  leftB +
                  r'; \quad x \to \infty \Rightarrow f(x) \to ' +
                  rightB);
        }

        // 7. Optional Parent Transformation Comparison
        final pRaw = parentCtrl.text.trim();
        if (pRaw.isNotEmpty) {
          final pSolver = latexToSolver(pRaw);
          if (pSolver.isNotEmpty) {
            final pExpr = GrammarParser().parse(pSolver);
            final trans = _detectTransformLatex(pExpr, expr);
            if (trans != null) lines.add(trans);
          }
        }

        // 8. Optional Polynomial Long Division / Remainder & Factor Theorems
        final divRaw = divCtrl.text.trim();
        if (divRaw.isNotEmpty) {
          final divSolver = latexToSolver(divRaw);
          if (divSolver.isNotEmpty) {
            final divExpr = GrammarParser().parse(divSolver);
            final denCoeffs = _extractPolyCoeffs(divExpr);
            if (polyCoeffs != null && denCoeffs != null) {
              final res = _polyDivide(polyCoeffs, denCoeffs);
              if (res != null) {
                final qTex = _coeffsToLatex(res.q);
                final rTex = _coeffsToLatex(res.r);
                final isZeroRem = res.r.length == 1 && res.r[0].abs() < 1e-7;

                lines.add(r'\textbf{Division by } (' + divRaw + '):');
                lines.add(r'\text{Quotient: } ' +
                    qTex +
                    r', \quad \text{Remainder: } ' +
                    rTex);

                if (denCoeffs.length == 2) {
                  final k = -denCoeffs[0] / denCoeffs[1];
                  lines.add(r'\text{Remainder Theorem: } f(' +
                      _fmtExact(k) +
                      ') = ' +
                      rTex +
                      (isZeroRem
                          ? r' \;\Rightarrow\; \text{Factor!}'
                          : r' \;\Rightarrow\; \text{Not a factor}'));
                }
                if (isZeroRem) {
                  lines.add(r'\text{Factored: } f(x) = (' +
                      divRaw +
                      ')(' +
                      qTex +
                      ')');
                }
              }
            } else {
              lines.add(r'\text{Division requires polynomial expressions.}');
            }
          }
        }

        // 9. Optional Interval Check: Average Rate of Change + IVT
        final a = double.tryParse(aCtrl.text.trim());
        final b = double.tryParse(bCtrl.text.trim());
        final target = double.tryParse(targetCtrl.text.trim());

        if (a != null && b != null) {
          final fa = _evalXY(expr, a, 0);
          final fb = _evalXY(expr, b, 0);
          lines.add(r'\textbf{Interval } [' +
              _fmtExact(a) +
              ', ' +
              _fmtExact(b) +
              ']: \quad f(' +
              _fmtExact(a) +
              ') = ' +
              _fmtExact(fa) +
              r',\; f(' +
              _fmtExact(b) +
              ') = ' +
              _fmtExact(fb));

          if (fa.isFinite && fb.isFinite && (b - a).abs() > 1e-12) {
            final aroc = (fb - fa) / (b - a);
            lines.add(r'\text{Avg Rate of Change: } \frac{' +
                _fmtExact(fb) +
                ' - ' +
                _fmtCoord(fa, wrapNegative: true) +
                '}{' +
                _fmtExact(b) +
                ' - ' +
                _fmtCoord(a, wrapNegative: true) +
                '} = ' +
                _fmtExact(aroc));
          }

          if (target != null && fa.isFinite && fb.isFinite) {
            final loVal = math.min(fa, fb);
            final hiVal = math.max(fa, fb);
            final between = target >= loVal - 1e-9 && target <= hiVal + 1e-9;

            lines.add(between
                ? '${_fmtExact(target)} \\text{ is between } ${_fmtExact(fa)} \\text{ and } ${_fmtExact(fb)} \\text{ (IVT applies)}'
                : '${_fmtExact(target)} \\text{ is NOT between } ${_fmtExact(fa)} \\text{ and } ${_fmtExact(fb)}');

            final loX = math.min(a, b);
            final hiX = math.max(a, b);
            final allC = _findShiftedRoots(expr, target);
            final insideC =
                allC.where((c) => c >= loX - 1e-6 && c <= hiX + 1e-6).toList();

            if (insideC.isNotEmpty) {
              final cStr =
                  insideC.map((c) => 'c = ${_fmtExact(c)}').join(r',\; ');
              lines.add(r'\text{Solution in } [' +
                  _fmtExact(loX) +
                  ', ' +
                  _fmtExact(hiX) +
                  ']: ' +
                  cStr);
            } else {
              lines.add(r'\text{No solution } f(c) = ' +
                  _fmtExact(target) +
                  r' \text{ inside } [' +
                  _fmtExact(loX) +
                  ', ' +
                  _fmtExact(hiX) +
                  ']');
            }
          }
        }

        return lines.join(r' \\ ');
      } catch (e) {
        return r'\text{Could not analyze expression: }' + e.toString();
      }
    }

    String currentLatex = buildAnalysisLatex();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Polynomial, Division, Extrema & IVT Analyzer',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: aCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Interval a',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              signed: true, decimal: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: bCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Interval b',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              signed: true, decimal: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: targetCtrl,
                          decoration: const InputDecoration(
                            labelText: 'IVT f(c)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              signed: true, decimal: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: divCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Divide by D(x) (opt., e.g. x+1)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => setSheetState(() {
                            currentLatex = buildAnalysisLatex();
                          }),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: parentCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Parent f(x) (opt., e.g. x^2)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => setSheetState(() {
                            currentLatex = buildAnalysisLatex();
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          setSheetState(() {
                            currentLatex = buildAnalysisLatex();
                          });
                        },
                        child: const Text('Update'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 270),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: Math(
                          currentLatex,
                          displayMode: true,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      final cleanSolver = solver.contains('=')
                          ? solver.split('=').last.trim()
                          : solver;
                      final expr = GrammarParser().parse(cleanSolver);
                      final zeros = _findShiftedRoots(expr, 0.0);
                      final dom = _analyzeDomain(expr);
                      final ext = _analyzeExtrema(expr);
                      final a = double.tryParse(aCtrl.text.trim());
                      final b = double.tryParse(bCtrl.text.trim());
                      final target = double.tryParse(targetCtrl.text.trim());
                      final pRaw = parentCtrl.text.trim();

                      setState(() {
                        if (_lines.isEmpty) {
                          _addGraphFromSolver(
                              cleanSolver, rawTex, Colors.indigo);
                        }
                        _verticalLinesX
                          ..clear()
                          ..addAll(dom.poles);

                        _maxDots = ext.turns
                            .where((t) => t.isMax)
                            .map((t) => FlSpot(t.x, t.y))
                            .toList();
                        _minDots = ext.turns
                            .where((t) => !t.isMax)
                            .map((t) => FlSpot(t.x, t.y))
                            .toList();

                        final spots = zeros.map((z) => FlSpot(z, 0)).toList();

                        if (a != null && b != null && (b - a).abs() > 1e-12) {
                          final fa = _evalXY(expr, a, 0);
                          final fb = _evalXY(expr, b, 0);
                          if (fa.isFinite && fb.isFinite) {
                            spots.add(FlSpot(a, fa));
                            spots.add(FlSpot(b, fb));
                            final m = (fb - fa) / (b - a);
                            final b0 = fa - m * a;
                            _lines.add(PlottedLine(
                              [
                                FlSpot(-50, m * -50 + b0),
                                FlSpot(50, m * 50 + b0),
                              ],
                              Colors.brown,
                              'Secant (m=${_fmtExact(m)})',
                              '$m*x + ($b0)',
                              m,
                              b0,
                              dashed: true,
                              strokeWidth: 1.8,
                            ));
                          }
                        }

                        if (target != null) {
                          final cPts = _findShiftedRoots(expr, target);
                          for (final c in cPts) {
                            spots.add(FlSpot(c, target));
                          }
                          _lines.add(PlottedLine(
                            [FlSpot(-50, target), FlSpot(50, target)],
                            Colors.deepOrange,
                            'y = ${_fmtExact(target)}',
                            '$target',
                            0,
                            target,
                            dashed: true,
                            strokeWidth: 1.8,
                          ));
                        }

                        if (pRaw.isNotEmpty) {
                          final pSolver = latexToSolver(pRaw);
                          if (pSolver.isNotEmpty) {
                            _addGraphFromSolver(
                              pSolver,
                              pRaw,
                              Colors.grey.shade700,
                              dashed: true,
                            );
                          }
                        }

                        if (spots.isNotEmpty) _dots = spots;
                      });
                      Navigator.pop(sheetCtx);
                    },
                    icon: const Icon(Icons.auto_graph),
                    label: const Text(
                        'Overlay Zeros, Extrema, Asymptotes & Secant on Graph'),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      aCtrl.dispose();
      bCtrl.dispose();
      targetCtrl.dispose();
      parentCtrl.dispose();
      divCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: CalculusMathField(
            controller: _math,
            label: 'Math input',
            onSubmitted: _addLineToGraph,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              ElevatedButton(
                  onPressed: _plotFormula, child: const Text('Plot (Replace)')),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _addLineToGraph,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Add Line'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _openAnalyzerSheet,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.analytics_outlined, size: 18),
                label: const Text('Analyze / IVT'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                  onPressed: _fit, child: const Text('Points → Formula')),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _addManualPoint,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Point'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _clearGraphs,
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Clear'),
              ),
              if (widget.embedded)
                IconButton(
                  tooltip: 'Reset View',
                  icon: const Icon(Icons.center_focus_strong),
                  onPressed: _resetView,
                ),
              const SizedBox(width: 8),
              const Text('Deg'),
              SizedBox(
                width: 40,
                child: TextField(
                  controller: _degree,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(isDense: true),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          color: Colors.grey.shade100,
          child: _steps.startsWith('LATEX:')
              ? Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Math(_steps.substring(6),
                        displayMode: false, fontSize: 16),
                  ),
                )
              : Text(
                  _steps,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
        ),
        Expanded(
          flex: 4,
          child: LayoutBuilder(
            builder: (context, c) {
              final plotW = c.maxWidth - 2 * _chartPad - _titleL - _titleR;
              final plotH = c.maxHeight - 2 * _chartPad - _titleT - _titleB;

              final ySpan = _yMax - _yMin;
              final xHalfSpan = (plotW > 0 && plotH > 0)
                  ? (ySpan * (plotW / plotH)) / 2
                  : 10.0;
              _minX = _centerX - xHalfSpan;
              _maxX = _centerX + xHalfSpan;

              final gridStepY =
                  math.max(0.5, ((_yMax - _yMin) / 10).roundToDouble());
              final gridStepX =
                  math.max(0.5, ((_maxX - _minX) / 10).roundToDouble());

              return Listener(
                onPointerSignal: (event) {
                  if (event is! PointerScrollEvent) return;
                  final zoomFactor =
                      event.scrollDelta.dy > 0 ? 1.15 : (1 / 1.15);
                  final px = event.localPosition.dx - _chartPad - _titleL;
                  final py = event.localPosition.dy - _chartPad - _titleT;

                  double anchorX = _centerX;
                  double anchorY = (_yMin + _yMax) / 2;
                  if (plotH > 0 &&
                      plotW > 0 &&
                      px >= 0 &&
                      px <= plotW &&
                      py >= 0 &&
                      py <= plotH) {
                    anchorX = (px / plotW) * (_maxX - _minX) + _minX;
                    anchorY = (1 - py / plotH) * (_yMax - _yMin) + _yMin;
                  }

                  setState(() {
                    final newYMin = anchorY + (_yMin - anchorY) * zoomFactor;
                    final newYMax = anchorY + (_yMax - anchorY) * zoomFactor;
                    if ((newYMax - newYMin) >= 0.2 &&
                        (newYMax - newYMin) <= 2e6) {
                      _centerX = anchorX + (_centerX - anchorX) * zoomFactor;
                      _yMin = newYMin;
                      _yMax = newYMax;
                    }
                  });
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _addPoint(
                    TapDownDetails(
                      globalPosition: d.globalPosition,
                      localPosition: d.localPosition,
                      kind: d.kind,
                    ),
                    c,
                  ),
                  onScaleStart: (details) {
                    _scaleStartYMin = _yMin;
                    _scaleStartYMax = _yMax;
                    _scaleStartCenterX = _centerX;
                    _scaleStartXHalf = xHalfSpan;
                    _scaleStartFocal = details.localFocalPoint;
                  },
                  onScaleUpdate: (details) {
                    if (plotW <= 0 || plotH <= 0) return;
                    final start = GraphWindow(
                      minX: _scaleStartCenterX - _scaleStartXHalf,
                      maxX: _scaleStartCenterX + _scaleStartXHalf,
                      minY: _scaleStartYMin,
                      maxY: _scaleStartYMax,
                    );
                    final next = applyChartZoom(
                      start: start,
                      base: start,
                      scale: details.scale,
                      startFocal: _scaleStartFocal,
                      focal: details.localFocalPoint,
                      size: Size(c.maxWidth, c.maxHeight),
                      insets: const EdgeInsets.fromLTRB(
                        _chartPad + _titleL,
                        _chartPad + _titleT,
                        _chartPad + _titleR,
                        _chartPad + _titleB,
                      ),
                      clampToBase: false,
                      minYSpan: 0.2,
                      maxYSpan: 2e6,
                    );
                    setState(() {
                      _yMin = next.minY;
                      _yMax = next.maxY;
                      _centerX = (next.minX + next.maxX) / 2;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(_chartPad),
                    child: LineChart(
                      LineChartData(
                        lineTouchData: const LineTouchData(enabled: false),
                        lineBarsData: [
                          ..._lines.map((line) => LineChartBarData(
                                spots: line.spots,
                                isCurved: false,
                                color: line.color,
                                barWidth: line.strokeWidth,
                                dashArray: line.dashed ? [6, 4] : null,
                                dotData: const FlDotData(show: false),
                              )),
                          ..._verticalLinesX.map((vx) => LineChartBarData(
                                spots: [
                                  FlSpot(vx, _yMin),
                                  FlSpot(vx, _yMax),
                                ],
                                isCurved: false,
                                color: Colors.redAccent,
                                barWidth: 1.5,
                                dashArray: [5, 4],
                                dotData: const FlDotData(show: false),
                              )),
                          if (_dots.isNotEmpty)
                            LineChartBarData(
                              spots: _dots,
                              isCurved: false,
                              color: Colors.red,
                              barWidth: 0,
                              dotData: const FlDotData(show: true),
                            ),
                          if (_maxDots.isNotEmpty)
                            LineChartBarData(
                              spots: _maxDots,
                              isCurved: false,
                              color: Colors.green,
                              barWidth: 0,
                              dotData: FlDotData(
                                show: true,
                                getDotPainter: (s, p, b, i) =>
                                    FlDotCirclePainter(
                                  radius: 5,
                                  color: Colors.green,
                                  strokeWidth: 2,
                                  strokeColor: Colors.white,
                                ),
                              ),
                            ),
                          if (_minDots.isNotEmpty)
                            LineChartBarData(
                              spots: _minDots,
                              isCurved: false,
                              color: Colors.deepOrange,
                              barWidth: 0,
                              dotData: FlDotData(
                                show: true,
                                getDotPainter: (s, p, b, i) =>
                                    FlDotCirclePainter(
                                  radius: 5,
                                  color: Colors.deepOrange,
                                  strokeWidth: 2,
                                  strokeColor: Colors.white,
                                ),
                              ),
                            ),
                        ],
                        minX: _minX,
                        maxX: _maxX,
                        minY: _yMin,
                        maxY: _yMax,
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
                          horizontalInterval: gridStepY,
                          verticalInterval: gridStepX,
                        ),
                        borderData: FlBorderData(show: true),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Expanded(
          flex: 2,
          child: ListView.builder(
            itemCount: _points.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: [
                  Text('P${i + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _xCtrls[i],
                      decoration:
                          const InputDecoration(labelText: 'x', isDense: true),
                      keyboardType: const TextInputType.numberWithOptions(
                          signed: true, decimal: true),
                      onChanged: (_) => _updatePointFromBox(i),
                      onSubmitted: (_) => _updatePointFromBox(i),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _yCtrls[i],
                      decoration:
                          const InputDecoration(labelText: 'y', isDense: true),
                      keyboardType: const TextInputType.numberWithOptions(
                          signed: true, decimal: true),
                      onChanged: (_) => _updatePointFromBox(i),
                      onSubmitted: (_) => _updatePointFromBox(i),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('Mult:', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 4),
                  DropdownButton<int>(
                    value: _points[i].mult,
                    isDense: true,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1')),
                      DropdownMenuItem(value: 2, child: Text('2')),
                      DropdownMenuItem(value: 3, child: Text('3')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _points[i].mult = v);
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, size: 20),
                    onPressed: () => setState(() {
                      _points.removeAt(i);
                      _xCtrls.removeAt(i).dispose();
                      _yCtrls.removeAt(i).dispose();
                      _dots = _points.map((p) => FlSpot(p.x, p.y)).toList();
                    }),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Polynomial & Graph Workbench'),
        actions: [
          IconButton(
            tooltip: 'Reset View',
            icon: const Icon(Icons.center_focus_strong),
            onPressed: _resetView,
          ),
        ],
      ),
      body: body,
    );
  }

  @override
  void dispose() {
    _math.dispose();
    _degree.dispose();
    for (final c in _xCtrls) {
      c.dispose();
    }
    for (final c in _yCtrls) {
      c.dispose();
    }
    super.dispose();
  }
}
