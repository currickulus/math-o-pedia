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

class FunctionOperationsScreen extends StatefulWidget {
  const FunctionOperationsScreen({super.key, this.embedded = false});

  final bool embedded;
  @override
  State<FunctionOperationsScreen> createState() =>
      _FunctionOperationsScreenState();
}

class _FunctionOperationsScreenState extends State<FunctionOperationsScreen> {
  final MathFieldEditingController _fCtrl = CalculusMathController();
  final MathFieldEditingController _gCtrl = CalculusMathController();
  final TextEditingController _evalXCtrl = TextEditingController();

  // 0: (f+g)(x), 1: (f-g)(x), 2: (f*g)(x), 3: (f/g)(x), 4: (f∘g)(x), 5: (g∘f)(x)
  int _selectedOp = 5;

  List<FlSpot> _fSpots = [];
  List<FlSpot> _gSpots = [];
  List<FlSpot> _resSpots = [];
  double _minX = -10;
  double _maxX = 10;
  double _yMin = -10;
  double _yMax = 10;

  String _output =
      'Enter f(x) and g(x) above, choose an operation, and tap Compute.';

  static const double _chartPad = 8;
  static const double _titleL = 40;
  static const double _titleR = 40;
  static const double _titleT = 20;
  static const double _titleB = 30;

  String _fmtExact(double v) {
    if (v.abs() < 1e-8) return '0';
    final sign = v < 0 ? '-' : '';
    final absV = v.abs();
    if ((absV - absV.roundToDouble()).abs() < 1e-6) {
      return '$sign${absV.round()}';
    }
    final r = Rational.fromDouble(absV, maxDen: 1000);
    if (r.den != 1 && ((r.num / r.den) - absV).abs() < 1e-6) {
      return '$sign\\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  /// Attempts to extract polynomial coefficients [c0, c1, c2, ...] up to degree 6
  /// via finite differences / Vandermonde interpolation if the expression is a polynomial.
  List<double>? _extractPolyCoeffs(double Function(double) fn) {
    const maxDeg = 6;
    final pts = <Offset>[];
    for (int i = 0; i <= maxDeg; i++) {
      final x = (i - 3).toDouble();
      final y = fn(x);
      if (!y.isFinite || y.isNaN) return null;
      pts.add(Offset(x, y));
    }

    // Solve 7x7 Vandermonde system
    final n = maxDeg + 1;
    final A = List.generate(n, (r) {
      final row = List<double>.filled(n + 1, 0);
      double xp = 1;
      for (int c = 0; c < n; c++) {
        row[c] = xp;
        xp *= pts[r].dx;
      }
      row[n] = pts[r].dy;
      return row;
    });

    for (int col = 0; col < n; col++) {
      int pivot = col;
      for (int r = col + 1; r < n; r++) {
        if (A[r][col].abs() > A[pivot][col].abs()) pivot = r;
      }
      if (A[pivot][col].abs() < 1e-12) return null;
      final tmp = A[col];
      A[col] = A[pivot];
      A[pivot] = tmp;
      final div = A[col][col];
      for (int j = col; j <= n; j++) {
        A[col][j] /= div;
      }
      for (int r = 0; r < n; r++) {
        if (r == col) continue;
        final factor = A[r][col];
        for (int j = col; j <= n; j++) {
          A[r][j] -= factor * A[col][j];
        }
      }
    }

    final coeffs = List.generate(n, (i) => A[i][n]);

    // Verify at non-integer test points to confirm it's truly a polynomial
    for (final tx in [0.5, -1.5, 2.7, -3.3]) {
      double polyVal = 0, xp = 1;
      for (final c in coeffs) {
        polyVal += c * xp;
        xp *= tx;
      }
      final actual = fn(tx);
      if (!actual.isFinite || (polyVal - actual).abs() > 1e-5) {
        return null;
      }
    }

    while (coeffs.length > 1 && coeffs.last.abs() < 1e-7) {
      coeffs.removeLast();
    }
    return coeffs;
  }

  String _polyToLatex(List<double> c) {
    final parts = <String>[];
    for (int i = c.length - 1; i >= 0; i--) {
      final v = c[i];
      if (v.abs() < 1e-7) continue;
      final isFirst = parts.isEmpty;
      final sign = v < 0 ? '- ' : (isFirst ? '' : '+ ');
      final absV = v.abs();
      final coeffStr =
          (i > 0 && (absV - 1.0).abs() < 1e-7) ? '' : _fmtExact(absV);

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

  void _compute() {
    final fRaw = _fCtrl.currentEditingValue().trim();
    final gRaw = _gCtrl.currentEditingValue().trim();
    final fSolver = latexToSolver(fRaw);
    final gSolver = latexToSolver(gRaw);

    if (fSolver.isEmpty || gSolver.isEmpty) {
      setState(() => _output = 'Enter both f(x) and g(x) first.');
      return;
    }

    try {
      final parser = GrammarParser();
      final fExpr = parser.parse(fSolver);
      final gExpr = parser.parse(gSolver);
      final cm = ContextModel();

      double evalF(double x) {
        cm.bindVariableName('x', Number(x));
        final v = fExpr.evaluate(EvaluationType.REAL, cm);
        return v is num ? v.toDouble() : double.nan;
      }

      double evalG(double x) {
        cm.bindVariableName('x', Number(x));
        final v = gExpr.evaluate(EvaluationType.REAL, cm);
        return v is num ? v.toDouble() : double.nan;
      }

      double evalOp(double x) {
        final fx = evalF(x);
        final gx = evalG(x);
        switch (_selectedOp) {
          case 0:
            return fx + gx;
          case 1:
            return fx - gx;
          case 2:
            return fx * gx;
          case 3:
            return gx.abs() < 1e-12 ? double.nan : fx / gx;
          case 4:
            return gx.isFinite ? evalF(gx) : double.nan;
          case 5:
            return fx.isFinite ? evalG(fx) : double.nan;
          default:
            return double.nan;
        }
      }

      final fCleanTex =
          fRaw.replaceFirst(RegExp(r'^[a-zA-Z]\(x\)\s*='), '').trim();
      final gCleanTex =
          gRaw.replaceFirst(RegExp(r'^[a-zA-Z]\(x\)\s*='), '').trim();

      late String opLabelTex;
      late String unsimplifiedTex;
      switch (_selectedOp) {
        case 0:
          opLabelTex = '(f + g)(x)';
          unsimplifiedTex = '($fCleanTex) + ($gCleanTex)';
          break;
        case 1:
          opLabelTex = '(f - g)(x)';
          unsimplifiedTex = '($fCleanTex) - ($gCleanTex)';
          break;
        case 2:
          opLabelTex = '(f \\cdot g)(x)';
          unsimplifiedTex = '($fCleanTex)($gCleanTex)';
          break;
        case 3:
          opLabelTex = r'\left(\frac{f}{g}\right)(x)';
          unsimplifiedTex = '\\frac{$fCleanTex}{$gCleanTex}';
          break;
        case 4:
          opLabelTex = r'(f \circ g)(x) = f(g(x))';
          unsimplifiedTex = 'f($gCleanTex)';
          break;
        case 5:
          opLabelTex = r'(g \circ f)(x) = g(f(x))';
          unsimplifiedTex = 'g($fCleanTex)';
          break;
      }

      final polyCoeffs = _extractPolyCoeffs(evalOp);
      final simplifiedTex =
          polyCoeffs != null ? _polyToLatex(polyCoeffs) : unsimplifiedTex;

      final texLines = <String>[
        'f(x) = $fCleanTex, \\quad g(x) = $gCleanTex',
        '$opLabelTex = $unsimplifiedTex',
        if (polyCoeffs != null) '\\text{Simplified: } = $simplifiedTex',
      ];

      final xVal = double.tryParse(_evalXCtrl.text.trim());
      if (xVal != null) {
        final resAtX = evalOp(xVal);
        final shortOp = [
          '(f+g)',
          '(f-g)',
          '(f\\cdot g)',
          '(f/g)',
          '(f\\circ g)',
          '(g\\circ f)',
        ][_selectedOp];
        texLines.add(
          '$shortOp(${_fmtExact(xVal)}) = ' +
              (resAtX.isFinite ? _fmtExact(resAtX) : r'\text{undefined}'),
        );
      }

      // Build graph spots
      final fSpots = <FlSpot>[];
      final gSpots = <FlSpot>[];
      final resSpots = <FlSpot>[];
      double lo = -1, hi = 1;

      for (double x = -50.0; x <= 50.0001; x += 0.1) {
        final fy = evalF(x);
        final gy = evalG(x);
        final ry = evalOp(x);
        if (fy.isFinite && fy.abs() < 1e4) {
          fSpots.add(FlSpot(x, fy));
          if (x >= -10 && x <= 10) {
            lo = math.min(lo, fy);
            hi = math.max(hi, fy);
          }
        }
        if (gy.isFinite && gy.abs() < 1e4) {
          gSpots.add(FlSpot(x, gy));
          if (x >= -10 && x <= 10) {
            lo = math.min(lo, gy);
            hi = math.max(hi, gy);
          }
        }
        if (ry.isFinite && ry.abs() < 1e4) {
          resSpots.add(FlSpot(x, ry));
          if (x >= -10 && x <= 10) {
            lo = math.min(lo, ry);
            hi = math.max(hi, ry);
          }
        }
      }

      setState(() {
        _fSpots = fSpots;
        _gSpots = gSpots;
        _resSpots = resSpots;
        _yMin = math.max(lo - 1, -50);
        _yMax = math.min(hi + 1, 50);
        _output = 'LATEX:${texLines.join(r' \\ ')}';
      });
    } catch (e) {
      setState(() => _output = 'Parse error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: CalculusMathField(
                  controller: _fCtrl,
                  label: 'f(x)',
                  onSubmitted: _compute,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CalculusMathField(
                  controller: _gCtrl,
                  label: 'g(x)',
                  onSubmitted: _compute,
                ),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('f + g')),
              ButtonSegment(value: 1, label: Text('f − g')),
              ButtonSegment(value: 2, label: Text('f · g')),
              ButtonSegment(value: 3, label: Text('f / g')),
              ButtonSegment(value: 4, label: Text('f ∘ g')),
              ButtonSegment(value: 5, label: Text('g ∘ f')),
            ],
            selected: {_selectedOp},
            onSelectionChanged: (s) {
              setState(() => _selectedOp = s.first);
              _compute();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Text('Evaluate at x = '),
              SizedBox(
                width: 65,
                child: TextField(
                  controller: _evalXCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                      signed: true, decimal: true),
                  decoration:
                      const InputDecoration(hintText: 'opt.', isDense: true),
                  onSubmitted: (_) => _compute(),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _compute,
                child: const Text('Compute'),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          color: Colors.grey.shade100,
          child: _output.startsWith('LATEX:')
              ? Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Math(
                      _output.substring(6),
                      displayMode: false,
                      fontSize: 16,
                    ),
                  ),
                )
              : Text(
                  _output,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15),
                ),
        ),
        Expanded(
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
                      if (_fSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _fSpots,
                          isCurved: false,
                          color: Colors.indigo.withValues(alpha: 0.45),
                          barWidth: 1.5,
                          dotData: const FlDotData(show: false),
                        ),
                      if (_gSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _gSpots,
                          isCurved: false,
                          color: Colors.teal.withValues(alpha: 0.45),
                          barWidth: 1.5,
                          dotData: const FlDotData(show: false),
                        ),
                      if (_resSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _resSpots,
                          isCurved: false,
                          color: Colors.purple,
                          barWidth: 2.5,
                          dotData: const FlDotData(show: false),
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
      appBar: AppBar(title: const Text('Function Operations & Composition')),
      body: body,
    );
  }

  @override
  void dispose() {
    _fCtrl.dispose();
    _gCtrl.dispose();
    _evalXCtrl.dispose();
    super.dispose();
  }
}
