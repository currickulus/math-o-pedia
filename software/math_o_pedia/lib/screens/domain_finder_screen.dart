import 'package:flutter/material.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:math_expressions/math_expressions.dart';
import 'package:katex/katex.dart';
import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';

class DomainFinderScreen extends StatefulWidget {
  const DomainFinderScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DomainFinderScreen> createState() => _DomainFinderScreenState();
}

class _DomainFinderScreenState extends State<DomainFinderScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  String _result = '';

  String _formatBound(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-4) {
      return v.round().toString();
    }
    final r = Rational.fromDouble(v, maxDen: 100);
    final approx = r.num / r.den;
    if ((approx - v).abs() < 1e-4) {
      return r.den == 1 ? '${r.num}' : r'\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  void _findDomain() {
    final raw = _math.currentEditingValue().trim();
    final solver = latexToSolver(raw);
    if (solver.isEmpty) {
      setState(() => _result = 'Enter a function (e.g. (x+7)/(x^2-5x-6))');
      return;
    }

    try {
      final expr = GrammarParser().parse(solver);
      final cm = ContextModel();

      double evalAt(double x) {
        try {
          cm.bindVariableName('x', Number(x));
          final v = expr.evaluate(EvaluationType.REAL, cm);
          return v is num ? v.toDouble() : double.nan;
        } catch (_) {
          return double.nan;
        }
      }

      bool isDefined(double x) {
        final y = evalAt(x);
        return y.isFinite && !y.isNaN && y.abs() < 1e8;
      }

      // Refine a pole inside [lo, hi] by minimizing 1 / |f(x)|
      double refinePole(double lo, double hi) {
        double a = lo, b = hi;
        for (int i = 0; i < 40; i++) {
          final m1 = a + (b - a) / 3;
          final m2 = b - (b - a) / 3;
          final y1 = evalAt(m1).abs();
          final y2 = evalAt(m2).abs();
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

      // Refine a domain edge (where defined transitions to NaN, e.g. sqrt(x-2))
      double refineEdge(double definedX, double undefinedX) {
        double a = definedX, b = undefinedX;
        for (int i = 0; i < 40; i++) {
          final mid = (a + b) / 2;
          if (isDefined(mid)) {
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

      // Collect intervals of valid x across [minScan, maxScan]
      final intervals = <({
        double start,
        bool startClosed,
        bool leftInf,
        double end,
        bool endClosed,
        bool rightInf,
      })>[];

      double? curStart;
      bool curStartClosed = false;
      bool curLeftInf = false;

      double prevX = minScan;
      bool prevDef = isDefined(prevX);
      double prevY = evalAt(prevX);

      if (prevDef) {
        curStart = minScan;
        curStartClosed = false;
        curLeftInf = true;
      }

      for (double x = minScan + step; x <= maxScan + 1e-9; x += step) {
        final def = isDefined(x);
        final y = evalAt(x);

        if (prevDef && def) {
          // Check if there is an isolated pole (hole / vertical asymptote) inside (prevX, x)
          final mid = (prevX + x) / 2;
          final midDef = isDefined(mid);
          final jumped = (y - prevY).abs() > 100 && prevY.sign != y.sign;

          if (!midDef || jumped) {
            final pole = refinePole(prevX, x);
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
          // Defined -> Undefined (either a pole or a radical/log boundary)
          final edge = refineEdge(prevX, x);
          final closed = isDefined(edge);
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
          // Undefined -> Defined
          final edge = refineEdge(x, prevX);
          curStart = edge;
          curStartClosed = isDefined(edge);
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
        setState(() => _result = r'LATEX:\text{Domain: } \emptyset');
        return;
      }

      // Format each interval into KaTeX
      final texParts = <String>[];
      for (final iv in intervals) {
        // Skip zero-width numerical artifacts
        if (!iv.leftInf && !iv.rightInf && (iv.end - iv.start).abs() < 1e-3) {
          continue;
        }
        final leftBracket = iv.leftInf ? '(' : (iv.startClosed ? '[' : '(');
        final leftVal = iv.leftInf ? r'-\infty' : _formatBound(iv.start);
        final rightVal = iv.rightInf ? r'\infty' : _formatBound(iv.end);
        final rightBracket = iv.rightInf ? ')' : (iv.endClosed ? ']' : ')');
        texParts.add('$leftBracket$leftVal, $rightVal$rightBracket');
      }

      final domainTex = texParts.join(r' \cup ');
      setState(() => _result = 'LATEX:\\text{Domain: } $domainTex');
    } catch (e) {
      setState(() => _result = 'Parse error: $e\nSolver: $solver');
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          CalculusMathField(
            controller: _math,
            label: 'Function f(x)',
            onSubmitted: _findDomain,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
              onPressed: _findDomain, child: const Text('Find Domain')),
          const SizedBox(height: 20),
          if (_result.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
              color: Colors.grey.shade100,
              child: _result.startsWith('LATEX:')
                  ? Center(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Math(
                          _result.substring(6),
                          displayMode: true,
                          fontSize: 18,
                        ),
                      ),
                    )
                  : Text(_result,
                      style: const TextStyle(fontSize: 16, height: 1.4)),
            ),
        ],
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Domain Finder')),
      body: body,
    );
  }

  @override
  void dispose() {
    _math.dispose();
    super.dispose();
  }
}
