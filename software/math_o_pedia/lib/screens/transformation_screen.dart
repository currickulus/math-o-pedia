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

class TransformationScreen extends StatefulWidget {
  const TransformationScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<TransformationScreen> createState() => _TransformationScreenState();
}

class _TransformationScreenState extends State<TransformationScreen> {
  final MathFieldEditingController _fCtrl = CalculusMathController();
  final MathFieldEditingController _gCtrl = CalculusMathController();

  String _result =
      'Enter the parent function f(x) and the transformed function g(x), then tap Analyze.';

  List<FlSpot> _fSpots = [];
  List<FlSpot> _gSpots = [];
  double _minX = -10;
  double _maxX = 10;
  double _yMin = -10;
  double _yMax = 10;

  static const double _chartPad = 8;
  static const double _titleL = 40;
  static const double _titleR = 40;
  static const double _titleT = 20;
  static const double _titleB = 30;

  bool _isDisposed = false;
  @override
  void initState() {
    super.initState();
    _isDisposed = false;

    // Pre-fill with the Sophia example
    try {
      final parser = GrammarParser();
      // Note: we MUST use explicit '*' here because math_expressions
      // does not support implicit multiplication.
      final fExpr = parser.parse('x^2');
      final gExpr = parser.parse('-3.14*(x - 5)^2 + 2');

      _fCtrl.updateValue(fExpr);
      _gCtrl.updateValue(gExpr);
    } catch (e) {
      // If parsing fails, just log it so the app doesn't crash on load
      debugPrint('Failed to pre-fill initial values: $e');
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _fCtrl.dispose();
    _gCtrl.dispose();
    super.dispose();
  }

  void _safeSetState(VoidCallback fn) {
    if (!mounted || _isDisposed) return;
    setState(fn);
  }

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

  void _analyze() {
    if (!mounted) return;

    String fRaw, gRaw;
    try {
      fRaw = _fCtrl.currentEditingValue().trim();
      gRaw = _gCtrl.currentEditingValue().trim();
    } catch (e) {
      _safeSetState(() => _result = 'Error reading input: $e');
      return;
    }

    if (fRaw.isEmpty || gRaw.isEmpty) {
      _safeSetState(() => _result = 'Enter both f(x) and g(x).');
      return;
    }

    final fSolver = latexToSolver(fRaw);
    final gSolver = latexToSolver(gRaw);

    if (fSolver.isEmpty || gSolver.isEmpty) {
      _safeSetState(() => _result = 'Could not parse expressions.');
      return;
    }

    try {
      final parser = GrammarParser();
      final fExpr = parser.parse(fSolver);
      final gExpr = parser.parse(gSolver);
      final cm = ContextModel();

      double evalF(double x) {
        try {
          cm.bindVariableName('x', Number(x));
          final v = fExpr.evaluate(EvaluationType.REAL, cm);
          return v is num ? v.toDouble() : double.nan;
        } catch (_) {
          return double.nan;
        }
      }

      double evalG(double x) {
        try {
          cm.bindVariableName('x', Number(x));
          final v = gExpr.evaluate(EvaluationType.REAL, cm);
          return v is num ? v.toDouble() : double.nan;
        } catch (_) {
          return double.nan;
        }
      }

      // ---- Graph spots ----
      final fSpots = <FlSpot>[];
      final gSpots = <FlSpot>[];
      double lo = -1, hi = 1;
      for (double x = -30.0; x <= 30.0001; x += 0.1) {
        final fy = evalF(x);
        final gy = evalG(x);
        if (fy.isFinite && fy.abs() < 200) {
          fSpots.add(FlSpot(x, fy));
          if (x.abs() <= 10) {
            lo = math.min(lo, fy);
            hi = math.max(hi, fy);
          }
        }
        if (gy.isFinite && gy.abs() < 200) {
          gSpots.add(FlSpot(x, gy));
          if (x.abs() <= 10) {
            lo = math.min(lo, gy);
            hi = math.max(hi, gy);
          }
        }
      }

      // ---- Transformation detection ----
      // Test g(x) = a * f(b*(x - h)) + k
      // Probe across a spread of x values and attempt to fit.

      final texLines = <String>[];

      // Clean labels
      final fLabel =
          fRaw.replaceFirst(RegExp(r'^[a-zA-Z]\(x\)\s*='), '').trim();
      final gLabel =
          gRaw.replaceFirst(RegExp(r'^[a-zA-Z]\(x\)\s*='), '').trim();

      texLines.add(r'\text{Parent: } f(x) = ' + fLabel);
      texLines.add(r'\text{Result: } g(x) = ' + gLabel);

      // Strategy: compare f(x) vs g(x) at strategic points.
      // 1. Look for a "vertex/key point" match to find (h, k)
      // 2. Compare slopes to detect vertical/horizontal stretch and reflection.

      // Probe evenly, exclude undefined
      final probeXs = <double>[];
      for (double x = -8.0; x <= 8.0001; x += 0.25) {
        if (evalF(x).isFinite && evalG(x).isFinite) probeXs.add(x);
      }

      // Detect if g is a linear family: g(x) = a * x + k
      // Or g(x) = a * (x - h)^n + k
      // We use simple tests based on common Precalculus parent functions.

      // Test 1: Is g(x) = a*f(x) + k (no horizontal shift/stretch)?
      // This works if f is symmetric or has simple features.
      // More general: try to find (h, k) such that g(x) - k = a * f(x - h).

      bool detected = false;

      // Search space for h (horizontal shift)
      for (double hTry = -10.0; hTry <= 10.0001 && !detected; hTry += 0.5) {
        for (double kTry = -20.0; kTry <= 20.0001 && !detected; kTry += 0.5) {
          // Pick two test points to derive 'a' from
          // g(x) - k = a * f(x - h)  => a = (g(x) - k) / f(x - h)
          final x1 = 3.0;
          final x2 = 4.5;
          final fx1 = evalF(x1 - hTry);
          final fx2 = evalF(x2 - hTry);
          final gx1 = evalG(x1) - kTry;
          final gx2 = evalG(x2) - kTry;
          if (!fx1.isFinite ||
              !fx2.isFinite ||
              fx1.abs() < 1e-6 ||
              fx2.abs() < 1e-6) continue;

          final a1 = gx1 / fx1;
          final a2 = gx2 / fx2;
          if ((a1 - a2).abs() > 1e-4 || a1.abs() < 1e-6) continue;

          // Verify at additional points
          bool allGood = true;
          for (final tx in [-2.0, -1.0, 0.5, 1.5, 2.5, 5.0]) {
            final ft = evalF(tx - hTry);
            final gt = evalG(tx) - kTry;
            if (!ft.isFinite || !gt.isFinite) continue;
            if ((gt - a1 * ft).abs() > 1e-3 * math.max(1, gt.abs())) {
              allGood = false;
              break;
            }
          }
          if (allGood) {
            // Found it
            final a = a1;
            texLines.add(r'\text{Form: } g(x) = ' +
                _fmtExact(a) +
                r' \cdot f(x' +
                (hTry.abs() < 1e-6
                    ? ''
                    : (hTry > 0
                        ? ' - ${_fmtExact(hTry)}'
                        : ' + ${_fmtExact(-hTry)}')) +
                ')' +
                (kTry.abs() < 1e-6
                    ? ''
                    : (kTry > 0
                        ? ' + ${_fmtExact(kTry)}'
                        : ' - ${_fmtExact(-kTry)}')));

            texLines.add(
                r'\textbf{Sequence of transformations (applied to } f\textbf{):}');

            // Order: typically horizontal shift, horizontal stretch, reflection, vertical stretch, vertical shift
            // But for a clean readout, list them.
            if (hTry.abs() > 1e-6) {
              texLines.add(r'\bullet\; \text{Shift horizontally by } ' +
                  _fmtExact(hTry.abs()) +
                  (hTry > 0
                      ? r' \text{ to the right}'
                      : r' \text{ to the left}'));
            }
            if (a.abs() < 1e-6) continue;
            if (a < 0) {
              texLines
                  .add(r'\bullet\; \text{Reflect across the } x\text{-axis}');
            }
            if (a.abs() - 1.0 > 1e-6) {
              texLines.add(
                  r'\bullet\; \text{Stretch vertically by a factor of } ' +
                      _fmtExact(a.abs()));
            } else if (a.abs() < 1 - 1e-6) {
              texLines.add(
                  r'\bullet\; \text{Compress vertically by a factor of } ' +
                      _fmtExact(a.abs()));
            }
            if (kTry.abs() > 1e-6) {
              texLines.add(r'\bullet\; \text{Shift vertically by } ' +
                  _fmtExact(kTry.abs()) +
                  (kTry > 0 ? r' \text{ up}' : r' \text{ down}'));
            }
            detected = true;
          }
        }
      }

      // Fallback: g(x) = a*f(x-h)+k failed. Try g(x) = f(a(x-h))+k (horizontal stretch)
      if (!detected) {
        for (double hTry = -10.0; hTry <= 10.0001 && !detected; hTry += 0.5) {
          for (double kTry = -10.0; kTry <= 10.0001 && !detected; kTry += 0.5) {
            for (double aTry = -4.0;
                aTry <= 4.0001 && !detected;
                aTry += 0.25) {
              if (aTry.abs() < 1e-6) continue;
              bool allGood = true;
              for (final tx in [-2.0, -1.0, 0.5, 1.5, 2.5]) {
                final ft = evalF(aTry * (tx - hTry));
                final gt = evalG(tx) - kTry;
                if (!ft.isFinite || !gt.isFinite) continue;
                if ((gt - ft).abs() > 1e-3 * math.max(1, gt.abs())) {
                  allGood = false;
                  break;
                }
              }
              if (allGood) {
                texLines.add(r'\text{Form: } g(x) = f(' +
                    _fmtExact(aTry) +
                    r'(x' +
                    (hTry.abs() < 1e-6
                        ? ''
                        : (hTry > 0
                            ? ' - ${_fmtExact(hTry)}'
                            : ' + ${_fmtExact(-hTry)}')) +
                    '))' +
                    (kTry.abs() < 1e-6
                        ? ''
                        : (kTry > 0
                            ? ' + ${_fmtExact(kTry)}'
                            : ' - ${_fmtExact(-kTry)}')));
                texLines.add(r'\textbf{Sequence:}');
                if (hTry.abs() > 1e-6) {
                  texLines.add(r'\bullet\; \text{Shift horizontally by } ' +
                      _fmtExact(hTry.abs()) +
                      (hTry > 0 ? r' \text{ right}' : r' \text{ left}'));
                }
                if ((aTry.abs() - 1.0).abs() > 1e-6) {
                  texLines.add(r'\bullet\; \text{Horizontal stretch by } ' +
                      _fmtExact(1.0 / aTry.abs()));
                }
                if (aTry < 0) {
                  texLines.add(
                      r'\bullet\; \text{Reflect across the } y\text{-axis}');
                }
                if (kTry.abs() > 1e-6) {
                  texLines.add(r'\bullet\; \text{Shift vertically by } ' +
                      _fmtExact(kTry.abs()) +
                      (kTry > 0 ? r' \text{ up}' : r' \text{ down}'));
                }
                detected = true;
              }
            }
          }
        }
      }

      if (!detected) {
        texLines.add(
            r'\text{No simple } a \cdot f(b(x - h)) + k \text{ form detected.}');
        texLines.add(
            r'\text{Try functions of the same family (e.g. both quadratics).}');
      }

      _safeSetState(() {
        _fSpots = fSpots;
        _gSpots = gSpots;
        _yMin = lo - 1;
        _yMax = hi + 1;
        _result = 'LATEX:${texLines.join(r' \\ ')}';
      });
    } catch (e) {
      _safeSetState(
          () => _result = 'Parse error: $e\nSolver: $fSolver | $gSolver');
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
                  label: 'Parent f(x)',
                  onSubmitted: _analyze,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CalculusMathField(
                  controller: _gCtrl,
                  label: 'Transformed g(x)',
                  onSubmitted: _analyze,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              ElevatedButton(
                onPressed: _analyze,
                child: const Text('Analyze Transformations'),
              ),
              const SizedBox(width: 12),
              const _LegendDot(color: Colors.indigo, label: 'f(x)'),
              const SizedBox(width: 8),
              const _LegendDot(color: Colors.teal, label: 'g(x)'),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          color: Colors.grey.shade100,
          child: _result.startsWith('LATEX:')
              ? Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Math(
                      _result.substring(6),
                      displayMode: false,
                      fontSize: 15,
                    ),
                  ),
                )
              : Text(
                  _result,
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
                          color: Colors.indigo,
                          barWidth: 2,
                          dashArray: [5, 3],
                          dotData: const FlDotData(show: false),
                        ),
                      if (_gSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _gSpots,
                          isCurved: false,
                          color: Colors.teal,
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
      appBar: AppBar(title: const Text('Transformation Grapher')),
      body: body,
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
