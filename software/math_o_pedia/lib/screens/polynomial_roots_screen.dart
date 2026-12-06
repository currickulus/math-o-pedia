import 'package:flutter/material.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:katex/katex.dart';
import 'package:math_expressions/math_expressions.dart';
import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';

class PolynomialRootsScreen extends StatefulWidget {
  const PolynomialRootsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<PolynomialRootsScreen> createState() => _PolynomialRootsScreenState();
}

class _PolynomialRootsScreenState extends State<PolynomialRootsScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  final TextEditingController _aCtrl = TextEditingController(text: '-3');
  final TextEditingController _bCtrl = TextEditingController(text: '1');
  final TextEditingController _targetCtrl = TextEditingController(text: '14');

  String _output = 'Enter a polynomial and tap Analyze.';

  @override
  void dispose() {
    _math.dispose();
    _aCtrl.dispose();
    _bCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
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

  List<double> _findRootsOfShifted(Expression parsed, double shift) {
    double f(double x) {
      final cm = ContextModel()..bindVariableName('x', Number(x));
      final val = parsed.evaluate(EvaluationType.REAL, cm);
      return val is num ? val.toDouble() - shift : double.nan;
    }

    final roots = <double>[];
    const step = 0.05;
    for (double x = -50.0; x < 50.0; x += step) {
      final y1 = f(x);
      final y2 = f(x + step);
      if (!y1.isFinite || !y2.isFinite) continue;

      // Exact hit or sign change
      if (y1.abs() < 1e-9) {
        final r = x.abs() < 1e-5 ? 0.0 : x;
        if (roots.isEmpty || (roots.last - r).abs() > 1e-2) roots.add(r);
      } else if (y1 * y2 < 0) {
        double lo = x, hi = x + step;
        double fLo = y1;
        for (int i = 0; i < 45; i++) {
          final mid = (lo + hi) / 2;
          final fMid = f(mid);
          if (fLo * fMid <= 0) {
            hi = mid;
          } else {
            lo = mid;
            fLo = fMid;
          }
        }
        double root = (lo + hi) / 2;
        if (root.abs() < 1e-5) root = 0.0;
        if (roots.isEmpty || (roots.last - root).abs() > 1e-2) {
          roots.add(root);
        }
      } else {
        // Detect tangent (even-multiplicity) roots where |f(x)| dips to ~0
        final mid = x + step / 2;
        final ym = f(mid);
        if (ym.isFinite &&
            ym.abs() < 1e-3 &&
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
          double root = (lo + hi) / 2;
          if (f(root).abs() < 1e-3) {
            if (root.abs() < 1e-5) root = 0.0;
            if (roots.isEmpty || (roots.last - root).abs() > 1e-2) {
              roots.add(root);
            }
          }
        }
      }
    }
    return roots;
  }

  void _analyze() {
    if (!mounted) return;

    final raw = _math.currentEditingValue().trim();
    if (raw.isEmpty) {
      setState(() => _output = 'Enter a polynomial.');
      return;
    }

    final solver = latexToSolver(raw);
    if (solver.isEmpty) {
      setState(() => _output = 'Could not convert input to solver expression.');
      return;
    }

    try {
      final parsed = GrammarParser().parse(solver);
      double evalAt(double x) {
        final cm = ContextModel()..bindVariableName('x', Number(x));
        final res = parsed.evaluate(EvaluationType.REAL, cm);
        return res is num ? res.toDouble() : double.nan;
      }

      final realRoots = _findRootsOfShifted(parsed, 0.0);

      final texLines = <String>[];
      texLines.add(r'\textbf{Function: } f(x) = ' + raw);

      if (realRoots.isEmpty) {
        texLines.add(r'\text{No real roots found in [-50, 50].}');
      } else {
        final rootStrings = <String>[];
        for (final r in realRoots) {
          final left = evalAt(r - 0.05);
          final right = evalAt(r + 0.05);
          final multStr =
              (left.sign == right.sign) ? r'\text{ (even mult)}' : '';
          rootStrings.add(_fmtExact(r) + multStr);
        }
        texLines.add(r'\text{Real Zeros: } ' + rootStrings.join(r',\; '));
        final xInts =
            realRoots.map((r) => '(${_fmtExact(r)}, 0)').join(r',\; ');
        texLines.add(r'\text{X-Intercepts: } ' + xInts);
      }

      // IVT Check on [a, b] for f(c) = V
      final a = double.tryParse(_aCtrl.text.trim());
      final b = double.tryParse(_bCtrl.text.trim());
      final target = double.tryParse(_targetCtrl.text.trim());

      if (a != null && b != null) {
        final fa = evalAt(a);
        final fb = evalAt(b);
        texLines.add(r'\textbf{IVT Check on } [' +
            _fmtExact(a) +
            ', ' +
            _fmtExact(b) +
            ']:');
        texLines.add(
            'f(${_fmtExact(a)}) = ${_fmtExact(fa)}, \\quad f(${_fmtExact(b)}) = ${_fmtExact(fb)}');

        if (target != null && fa.isFinite && fb.isFinite) {
          final loVal = fa < fb ? fa : fb;
          final hiVal = fa < fb ? fb : fa;
          final inBetween = target >= loVal - 1e-9 && target <= hiVal + 1e-9;

          if (inBetween) {
            texLines.add(
                '${_fmtExact(target)} \\text{ is between } ${_fmtExact(fa)} \\text{ and } ${_fmtExact(fb)} \\text{ (IVT applies)}');
          } else {
            texLines.add(
                '${_fmtExact(target)} \\text{ is NOT between } ${_fmtExact(fa)} \\text{ and } ${_fmtExact(fb)}');
          }

          final loX = a < b ? a : b;
          final hiX = a < b ? b : a;
          final allC = _findRootsOfShifted(parsed, target);
          final validC =
              allC.where((c) => c >= loX - 1e-6 && c <= hiX + 1e-6).toList();

          if (validC.isNotEmpty) {
            final cStr = validC.map((c) => 'c = ${_fmtExact(c)}').join(r',\; ');
            texLines.add(r'\text{Solution in } [' +
                _fmtExact(loX) +
                ', ' +
                _fmtExact(hiX) +
                r']: ' +
                cStr);
          } else {
            texLines.add(r'\text{No solution } f(c) = ' +
                _fmtExact(target) +
                r' \text{ inside } [' +
                _fmtExact(loX) +
                ', ' +
                _fmtExact(hiX) +
                ']');
          }
        }
      }

      setState(() {
        _output = 'LATEX:${texLines.join(r' \\ ')}';
      });
    } on Exception catch (e) {
      setState(() => _output = 'Parse error: $e\nSolver: $solver');
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CalculusMathField(
            controller: _math,
            label: 'Polynomial f(x)',
            onSubmitted: _analyze,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _aCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IVT a',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                      signed: true, decimal: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _bCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IVT b',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                      signed: true, decimal: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _targetCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Target f(c)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                      signed: true, decimal: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: _analyze,
            child: const Text('Find Zeros & Analyze'),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Colors.grey.shade100,
              child: _output.startsWith('LATEX:')
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: Math(
                          _output.substring(6),
                          displayMode: true,
                          fontSize: 16,
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        _output,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Polynomial Root & Division Analyzer')),
      body: body,
    );
  }
}
