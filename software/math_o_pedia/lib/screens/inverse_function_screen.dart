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

class InverseFunctionScreen extends StatefulWidget {
  const InverseFunctionScreen({super.key, this.embedded = false});

  final bool embedded;
  @override
  State<InverseFunctionScreen> createState() => _InverseFunctionScreenState();
}

class _InverseFunctionScreenState extends State<InverseFunctionScreen> {
  final MathFieldEditingController _fCtrl = CalculusMathController();
  final TextEditingController _restrictCtrl = TextEditingController();

  // 0 = No restriction, 1 = x >= h, 2 = x <= h
  int _branchMode = 0;

  List<FlSpot> _fSpots = [];
  List<FlSpot> _invSpots = [];
  List<FlSpot> _diagSpots = [];
  double _minX = -10;
  double _maxX = 10;
  double _yMin = -10;
  double _yMax = 10;

  String _output =
      'Enter f(x) above (e.g., 5(x - 4)^3 + 7 or (2x + 3)/(x - 1)) and tap Find Inverse.';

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

  /// Formats `x - h` cleanly as `x`, `x - 4`, or `x + 4`.
  String _fmtShift(double h, {String varName = 'x'}) {
    if (h.abs() < 1e-8) return varName;
    if (h > 0) return '$varName - ${_fmtExact(h)}';
    return '$varName + ${_fmtExact(-h)}';
  }

  /// Formats `a * inner + k` cleanly in KaTeX.
  String _fmtLinearOf(String inner, double a, double k) {
    String term;
    if ((a - 1.0).abs() < 1e-8) {
      term = inner;
    } else if ((a + 1.0).abs() < 1e-8) {
      term = '-($inner)';
    } else {
      term = '${_fmtExact(a)}\\left($inner\\right)';
    }
    if (k.abs() < 1e-8) return term;
    if (k > 0) return '$term + ${_fmtExact(k)}';
    return '$term - ${_fmtExact(-k)}';
  }

  /// Attempts closed-form algebraic inversion for common Precalculus families:
  /// 1. Linear: f(x) = m*x + b
  /// 2. Shifted power: f(x) = a*(x - h)^n + k  (integer n >= 2)
  /// 3. Radical: f(x) = a*sqrt(b*x + c) + k
  /// 4. Rational / Mobius: f(x) = (a*x + b)/(c*x + d)
  ({
    String invLatex,
    String stepsLatex,
    double? autoRestrictH,
    int? autoBranch
  })? _trySymbolicInverse(double Function(double) f, String cleanTex) {
    // Test points
    final y0 = f(0);
    final y1 = f(1);
    final y2 = f(2);
    final ym1 = f(-1);

    // 1. Linear check: f(x) = m*x + b
    if (y0.isFinite && y1.isFinite && y2.isFinite && ym1.isFinite) {
      final m = y1 - y0;
      if (m.abs() > 1e-8 &&
          ((y2 - y1) - m).abs() < 1e-6 &&
          ((y0 - ym1) - m).abs() < 1e-6 &&
          (f(0.37) - (m * 0.37 + y0)).abs() < 1e-6) {
        final b = y0;
        final invM = 1.0 / m;
        final invB = -b / m;

        String invTex;
        if ((invM - 1.0).abs() < 1e-8) {
          invTex = _fmtShift(-invB);
        } else if ((invM + 1.0).abs() < 1e-8) {
          invTex = invB.abs() < 1e-8
              ? '-x'
              : (invB > 0
                  ? '-x + ${_fmtExact(invB)}'
                  : '-x - ${_fmtExact(-invB)}');
        } else {
          final mx = '${_fmtExact(invM)}x';
          if (invB.abs() < 1e-8) {
            invTex = mx;
          } else if (invB > 0) {
            invTex = '$mx + ${_fmtExact(invB)}';
          } else {
            invTex = '$mx - ${_fmtExact(-invB)}';
          }
        }

        final steps = [
          'y = $cleanTex',
          'x = ${_fmtLinearOf('y', m, b)}',
          '${_fmtShift(b)} = ${_fmtExact(m)}y',
          'f^{-1}(x) = $invTex',
        ].join(r' \\ ');

        return (
          invLatex: invTex,
          stepsLatex: steps,
          autoRestrictH: null,
          autoBranch: null,
        );
      }
    }

    // 2. Shifted power / polynomial: f(x) = a*(x - h)^n + k for n in 2..6
    for (int n = 2; n <= 6; n++) {
      double probe = 2.5;
      while (!f(probe).isFinite && probe < 20) {
        probe += 1.3;
      }
      final fp = f(probe);
      if (!fp.isFinite) continue;

      const d = 0.5;
      final vals = List.generate(n + 2, (i) => f(probe + i * d));
      if (vals.any((v) => !v.isFinite)) continue;

      var diff = List<double>.from(vals);
      for (int order = 0; order < n; order++) {
        diff = [
          for (int i = 0; i < diff.length - 1; i++) diff[i + 1] - diff[i]
        ];
      }
      if ((diff[1] - diff[0]).abs() > 1e-4) continue;

      double fact = 1;
      for (int i = 2; i <= n; i++) {
        fact *= i;
      }
      final a = diff[0] / (fact * math.pow(d, n));
      if (a.abs() < 1e-8) continue;

      var diffNm1 = List<double>.from(vals);
      for (int order = 0; order < n - 1; order++) {
        diffNm1 = [
          for (int i = 0; i < diffNm1.length - 1; i++)
            diffNm1[i + 1] - diffNm1[i]
        ];
      }
      final xMinusH =
          diffNm1[0] / (fact * a * math.pow(d, n - 1)) - (n - 1) * d / 2.0;
      final h = probe - xMinusH;
      final k = fp - a * math.pow(probe - h, n);

      final testX = h + 1.37;
      final pred = a * math.pow(testX - h, n) + k;
      if ((f(testX) - pred).abs() > 1e-4) continue;

      final shiftNum = _fmtShift(k);
      final insideRad = (a - 1.0).abs() < 1e-8
          ? shiftNum
          : (a + 1.0).abs() < 1e-8
              ? _fmtShift(-k, varName: '-x')
              : '\\frac{$shiftNum}{${_fmtExact(a)}}';

      final radTex = n == 2 ? '\\sqrt{$insideRad}' : '\\sqrt[$n]{$insideRad}';

      final signPrefix = (n.isEven && _branchMode == 2) ? '-' : '';
      String invTex = '$signPrefix$radTex';
      if (h.abs() >= 1e-8) {
        invTex += h > 0 ? ' + ${_fmtExact(h)}' : ' - ${_fmtExact(-h)}';
      }

      final steps = [
        'y = $cleanTex',
        'x = ${_fmtLinearOf('(${_fmtShift(h, varName: 'y')})^{$n}', a, k)}',
        '$insideRad = (${_fmtShift(h, varName: 'y')})^{$n}',
        'f^{-1}(x) = $invTex' +
            (n.isEven
                ? ' \\quad (${_branchMode == 2 ? 'x \\le' : 'x \\ge'} ${_fmtExact(h)})'
                : ''),
      ].join(r' \\ ');

      return (
        invLatex: invTex,
        stepsLatex: steps,
        autoRestrictH: n.isEven ? h : null,
        autoBranch: n.isEven && _branchMode == 0 ? 1 : null,
      );
    }

    // 3. Fractional-linear (Mobius) rational: f(x) = (a*x + b) / (c*x + d)
    final sampleXs = <double>[];
    final sampleYs = <double>[];
    for (final candidate in [-3.0, -1.0, 0.0, 1.0, 2.0, 4.0, 5.0]) {
      final y = f(candidate);
      if (y.isFinite && y.abs() < 1e5) {
        sampleXs.add(candidate);
        sampleYs.add(y);
        if (sampleXs.length == 4) break;
      }
    }
    if (sampleXs.length == 4) {
      final M = List.generate(3, (i) {
        final x = sampleXs[i];
        final y = sampleYs[i];
        return [x, 1.0, -y, x * y];
      });
      bool ok = true;
      for (int col = 0; col < 3; col++) {
        int piv = col;
        for (int r = col + 1; r < 3; r++) {
          if (M[r][col].abs() > M[piv][col].abs()) piv = r;
        }
        if (M[piv][col].abs() < 1e-9) {
          ok = false;
          break;
        }
        final tmp = M[col];
        M[col] = M[piv];
        M[piv] = tmp;
        final div = M[col][col];
        for (int j = col; j <= 3; j++) {
          M[col][j] /= div;
        }
        for (int r = 0; r < 3; r++) {
          if (r == col) continue;
          final fac = M[r][col];
          for (int j = col; j <= 3; j++) {
            M[r][j] -= fac * M[col][j];
          }
        }
      }
      if (ok) {
        final a = M[0][3];
        final b = M[1][3];
        final d = M[2][3];
        const c = 1.0;
        final x4 = sampleXs[3];
        final y4 = sampleYs[3];
        final pred4 = (a * x4 + b) / (c * x4 + d);
        if ((pred4 - y4).abs() < 1e-5 && (a * d - b * c).abs() > 1e-6) {
          final numTex = _fmtLinearOf('x', -d, b);
          final denTex = _fmtShift(a);
          final invTex = '\\frac{$numTex}{$denTex}';
          final steps = [
            'y = $cleanTex',
            'x = \\frac{${_fmtLinearOf('y', a, b)}}{${_fmtShift(-d, varName: 'y')}}',
            'x(${_fmtShift(-d, varName: 'y')}) = ${_fmtLinearOf('y', a, b)}',
            'f^{-1}(x) = $invTex',
          ].join(r' \\ ');
          return (
            invLatex: invTex,
            stepsLatex: steps,
            autoRestrictH: null,
            autoBranch: null,
          );
        }
      }
    }

    // 4. Square-root radical: f(x) = a * sqrt(b*x + c) + k
    final radPts = <({double x, double y})>[];
    for (final cx in [-4.0, -1.0, 0.0, 1.0, 3.0, 5.0, 8.0, 12.0]) {
      final cy = f(cx);
      if (cy.isFinite && cy.abs() < 1e4) {
        radPts.add((x: cx, y: cy));
        if (radPts.length == 3) break;
      }
    }
    if (radPts.length == 3) {
      final x0 = radPts[0].x, y0 = radPts[0].y;
      final x1 = radPts[1].x, y1 = radPts[1].y;
      final x2 = radPts[2].x, y2 = radPts[2].y;
      final slope01 = (y1 - y0) / (x1 - x0);
      final slope12 = (y2 - y1) / (x2 - x1);
      if ((slope01 - slope12).abs() > 1e-4 && slope01 * slope12 > 0) {
        final d01 = x1 - x0;
        final d12 = x2 - x1;
        final numK = (y2 * y2 - y1 * y1) * d01 - (y1 * y1 - y0 * y0) * d12;
        final denK = 2.0 * ((y2 - y1) * d01 - (y1 - y0) * d12);
        if (denK.abs() > 1e-8) {
          final k = numK / denK;
          final s0 = (y0 - k) * (y0 - k);
          final s1 = (y1 - k) * (y1 - k);
          final P = (s1 - s0) / d01;
          final Q = s0 - P * x0;
          final sgn = (y0 - k) >= 0 ? 1.0 : -1.0;

          final testX = x2 + 2.37;
          final radVal = P * testX + Q;
          if (radVal > 0 &&
              P.abs() > 1e-8 &&
              (f(testX) - (sgn * math.sqrt(radVal) + k)).abs() < 1e-4) {
            final shiftY = _fmtShift(k);
            final sqTerm = (k.abs() < 1e-8) ? 'x^2' : '($shiftY)^2';
            final invNum = _fmtLinearOf(sqTerm, 1.0, -Q);
            final invTex = (P - 1.0).abs() < 1e-8
                ? invNum
                : '\\frac{$invNum}{${_fmtExact(P)}}';
            final domIneq =
                sgn > 0 ? 'x \\ge ${_fmtExact(k)}' : 'x \\le ${_fmtExact(k)}';

            final steps = [
              'y = $cleanTex',
              'x = $cleanTex'.replaceAll('x', 'y'),
              '($shiftY)^2 = ${_fmtLinearOf('y', P, Q)}',
              'f^{-1}(x) = $invTex \\quad ($domIneq)',
            ].join(r' \\ ');

            return (
              invLatex: invTex,
              stepsLatex: steps,
              autoRestrictH: null,
              autoBranch: null,
            );
          }
        }
      }
    }

    // 5. Odd/even n-th root: f(x) = a * (b*x + c)^(1/n) + k for n in 3..6
    for (int n = 3; n <= 6; n++) {
      final xs = [10.0, 15.0, 22.0];
      final ys = xs.map(f).toList();
      if (ys.any((y) => !y.isFinite)) continue;
      final m1 = (ys[1] - ys[0]) / (xs[1] - xs[0]);
      final m2 = (ys[2] - ys[1]) / (xs[2] - xs[1]);
      if ((m1 - m2).abs() < 1e-5 || m1 * m2 <= 0) continue;

      final p0 = math.pow(ys[0], n).toDouble();
      final p1 = math.pow(ys[1], n).toDouble();
      final p2 = math.pow(ys[2], n).toDouble();
      final slope01 = (p1 - p0) / (xs[1] - xs[0]);
      final slope12 = (p2 - p1) / (xs[2] - xs[1]);
      if ((slope01 - slope12).abs() < 1e-3 && slope01.abs() > 1e-8) {
        final P = slope01;
        final Q = p0 - P * xs[0];
        final testX = 18.3;
        final pred = math.pow(P * testX + Q, 1.0 / n).toDouble();
        if ((f(testX) - pred).abs() < 1e-4) {
          final invNum = _fmtLinearOf('x^{$n}', 1.0, -Q);
          final invTex = (P - 1.0).abs() < 1e-8
              ? invNum
              : '\\frac{$invNum}{${_fmtExact(P)}}';
          final domNote = n.isEven
              ? ' \\quad (${ys[0] >= 0 ? 'x \\ge 0' : 'x \\le 0'})'
              : '';
          final steps = [
            'y = $cleanTex',
            'x = \\sqrt[$n]{${_fmtLinearOf('y', P, Q)}}',
            'x^{$n} = ${_fmtLinearOf('y', P, Q)}',
            'f^{-1}(x) = $invTex$domNote',
          ].join(r' \\ ');
          return (
            invLatex: invTex,
            stepsLatex: steps,
            autoRestrictH: null,
            autoBranch: null,
          );
        }
      }
    }

    return null;
  }

  void _findInverse() {
    final raw = _fCtrl.currentEditingValue().trim();
    final solver = latexToSolver(raw);
    if (solver.isEmpty) {
      setState(() => _output = 'Enter a function f(x) first.');
      return;
    }

    try {
      final expr = GrammarParser().parse(solver);
      final cm = ContextModel();

      double evalF(double x) {
        try {
          cm.bindVariableName('x', Number(x));
          final v = expr.evaluate(EvaluationType.REAL, cm);
          return v is num ? v.toDouble() : double.nan;
        } catch (_) {
          return double.nan;
        }
      }

      final cleanTex =
          raw.replaceFirst(RegExp(r'^[a-zA-Z]\(x\)\s*='), '').trim();

      final sym = _trySymbolicInverse(evalF, cleanTex);
      double? restrictH = double.tryParse(_restrictCtrl.text.trim());
      int effectiveBranch = _branchMode;

      if (sym != null &&
          restrictH == null &&
          sym.autoRestrictH != null &&
          sym.autoBranch != null) {
        restrictH = sym.autoRestrictH;
        effectiveBranch = sym.autoBranch!;
        _restrictCtrl.text = _fmtExact(restrictH!);
        _branchMode = effectiveBranch;
      }

      bool inDomain(double x) {
        if (restrictH != null) {
          if (effectiveBranch == 1 && x < restrictH - 1e-9) return false;
          if (effectiveBranch == 2 && x > restrictH + 1e-9) return false;
        }
        final y = evalF(x);
        return y.isFinite && !y.isNaN && y.abs() < 1e4;
      }

      // Build f(x) and reflected f^-1(x) spots directly from valid (x, f(x)) pairs
      final fSpots = <FlSpot>[];
      final rawInvPairs = <({double x, double y})>[];
      double lo = -10, hi = 10;

      for (double x = -30.0; x <= 30.0001; x += 0.05) {
        if (!inDomain(x)) continue;
        final y = evalF(x);
        if (!y.isFinite || y.abs() > 50) continue;
        fSpots.add(FlSpot(x, y));
        rawInvPairs.add((x: y, y: x));
        if (x >= -10 && x <= 10 && y >= -10 && y <= 10) {
          lo = math.min(lo, math.min(x, y));
          hi = math.max(hi, math.max(x, y));
        }
      }

      rawInvPairs.sort((a, b) => a.x.compareTo(b.x));
      final invSpots = rawInvPairs.map((p) => FlSpot(p.x, p.y)).toList();

      if (fSpots.isEmpty) {
        setState(() => _output = 'No real points found on the active domain.');
        return;
      }

      final diagSpots = [
        const FlSpot(-50, -50),
        const FlSpot(50, 50),
      ];

      String texOut;
      if (sym != null) {
        texOut = sym.stepsLatex + r' \\ \text{Check: } f(f^{-1}(x)) = x';
      } else {
        texOut = [
          'y = $cleanTex',
          r'\text{Swap } x \leftrightarrow y \text{ and solve for } y',
          r'\text{Graph shows } f^{-1}(x) \text{ reflected across } y = x',
        ].join(r' \\ ');
      }

      setState(() {
        _fSpots = fSpots;
        _invSpots = invSpots;
        _diagSpots = diagSpots;
        _yMin = lo;
        _yMax = hi;
        _output = 'LATEX:$texOut';
      });
    } catch (e) {
      setState(() => _output = 'Parse error: $e\nSolver: $solver');
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: CalculusMathField(
            controller: _fCtrl,
            label: 'Function f(x)',
            onSubmitted: _findInverse,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              ElevatedButton(
                onPressed: _findInverse,
                child: const Text('Find Inverse'),
              ),
              const SizedBox(width: 10),
              const Text('Domain: '),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('All')),
                  ButtonSegment(value: 1, label: Text('x ≥ h')),
                  ButtonSegment(value: 2, label: Text('x ≤ h')),
                ],
                selected: {_branchMode},
                onSelectionChanged: (s) {
                  setState(() => _branchMode = s.first);
                  _findInverse();
                },
              ),
              if (_branchMode != 0) ...[
                const SizedBox(width: 8),
                const Text('h = '),
                SizedBox(
                  width: 55,
                  child: TextField(
                    controller: _restrictCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                        signed: true, decimal: true),
                    decoration: const InputDecoration(isDense: true),
                    onSubmitted: (_) => _findInverse(),
                  ),
                ),
              ],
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
                      if (_diagSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _diagSpots,
                          isCurved: false,
                          color: Colors.grey,
                          barWidth: 1.5,
                          dashArray: [6, 4],
                          dotData: const FlDotData(show: false),
                        ),
                      if (_fSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _fSpots,
                          isCurved: false,
                          color: Colors.indigo,
                          barWidth: 2.5,
                          dotData: const FlDotData(show: false),
                        ),
                      if (_invSpots.isNotEmpty)
                        LineChartBarData(
                          spots: _invSpots,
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
      appBar: AppBar(title: const Text('Inverse Functions')),
      body: body,
    );
  }

  @override
  void dispose() {
    _fCtrl.dispose();
    _restrictCtrl.dispose();
    super.dispose();
  }
}
