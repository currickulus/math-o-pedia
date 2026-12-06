import 'package:flutter/material.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:math_expressions/math_expressions.dart';
import 'package:katex/katex.dart';

import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import 'polynomial_roots_screen.dart';

class PolynomialAnalyzerScreen extends StatefulWidget {
  const PolynomialAnalyzerScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<PolynomialAnalyzerScreen> createState() =>
      _PolynomialAnalyzerScreenState();
}

class _PolynomialAnalyzerScreenState extends State<PolynomialAnalyzerScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  String _output =
      'Enter a polynomial, such as (3x^9+10)(4x^2-7), and tap Analyze.';
  int _section = 0;

  static const double _scanHalf = 50;

  @override
  void dispose() {
    _math.dispose();
    super.dispose();
  }

  String _fmtExact(double v) {
    if (v.abs() < 1e-8) return '0';
    final sign = v < 0 ? '-' : '';
    final absV = v.abs();
    if ((absV - absV.roundToDouble()).abs() < 1e-4) {
      return '$sign${absV.round()}';
    }
    final r = Rational.fromDouble(absV, maxDen: 100);
    if (r.den != 1 && ((r.num / r.den) - absV).abs() < 1e-3) {
      return '$sign\\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  List<String> _degreeLines(Expression expr) {
    final terms = _asPolynomial(expr);
    if (terms == null) {
      return [r'\text{Degree: not a polynomial in } x'];
    }
    final degrees = terms.keys.where((d) => !terms[d]!.isZero).toList()..sort();
    if (degrees.isEmpty) {
      return [r'\text{The zero polynomial has no degree.}'];
    }
    final degree = degrees.last;
    return [
      '\\textbf{Degree: } $degree',
      r'\textbf{Leading coefficient: } ' + terms[degree]!.tex,
    ];
  }

  void _analyze() {
    if (!mounted) return;
    final raw = _math.currentEditingValue().trim();

    if (raw.isEmpty) {
      setState(() => _output = 'Enter a function.');
      return;
    }

    final solver = latexToSolver(raw);
    if (solver.isEmpty) {
      setState(() => _output = 'Could not parse expression.');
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
        } on Exception {
          return double.nan;
        }
      }

      final texLines = <String>[];

      texLines.add(r'\textbf{Function: } f(x) = ' + raw);
      texLines.addAll(_degreeLines(expr));

      final yInt = evalF(0);
      texLines.add(r'\text{Y-Intercept: } (0, ' + _fmtExact(yInt) + ')');

      final roots = <double>[];
      for (double x = -_scanHalf; x <= _scanHalf; x += 0.05) {
        final y1 = evalF(x);
        final y2 = evalF(x + 0.05);

        if (y1.isNaN || y2.isNaN) continue;

        if (y1.isFinite && y1.abs() < 1e-5) {
          if (roots.isEmpty || (roots.last - x).abs() > 1e-2) roots.add(x);
        }

        if (y1.isFinite && y2.isFinite && y1 * y2 < 0) {
          double a = x, b = x + 0.05;
          for (int i = 0; i < 40; i++) {
            final mid = (a + b) / 2;
            final ym = evalF(mid);
            if (!ym.isFinite) break;
            if (y1 * ym <= 0) {
              b = mid;
            } else {
              a = mid;
            }
          }
          final r = (a + b) / 2;
          if (roots.isEmpty || (roots.last - r).abs() > 1e-2) roots.add(r);
        }
      }

      // FIX: snap only when already very close to an integer.
      final cleanRoots = roots.map((r) {
        if (r.abs() < 1e-2) return 0.0;
        final nearest = r.roundToDouble();
        return (r - nearest).abs() < 1e-6 ? nearest : r;
      }).toList();
      final uniqueRoots = <double>[];
      for (final r in cleanRoots) {
        if (evalF(r).abs() > 1e-4) continue;
        if (uniqueRoots.isEmpty || (uniqueRoots.last - r).abs() > 0.1) {
          uniqueRoots.add(r);
        }
      }

      if (uniqueRoots.isEmpty) {
        texLines.add(r'\text{X-Intercepts: none found.}');
      } else {
        final displayRoots = uniqueRoots.take(4).toList();
        final xInts =
            displayRoots.map((r) => '(' + _fmtExact(r) + ', 0)').join(r',\; ');
        final suffix = uniqueRoots.length > 4 ? r' \dots' : '';
        texLines.add(r'\text{X-Intercepts: } ' + xInts + suffix);
      }

      final yLeft = evalF(-1e5);
      final yRight = evalF(1e5);

      if (yLeft.isFinite && yRight.isFinite) {
        final leftB = yLeft > 0 ? r'\infty' : r'-\infty';
        final rightB = yRight > 0 ? r'\infty' : r'-\infty';
        texLines.add(r'\text{End Behavior: as } x \to -\infty, f(x) \to ' +
            leftB +
            r';\; \text{as } x \to \infty, f(x) \to ' +
            rightB);
      } else {
        texLines.add(r'\text{End Behavior: could not determine.}');
      }

      setState(() {
        _output = 'LATEX:${texLines.join(r' \\ ')}';
      });
    } on Exception {
      setState(() => _output = 'Parse error. Please check your syntax.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Analyze')),
              ButtonSegment(value: 1, label: Text('Roots & Division')),
            ],
            selected: {_section},
            onSelectionChanged: (s) => setState(() => _section = s.first),
          ),
        ),
        Expanded(
          child: _section == 0
              ? Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CalculusMathField(
                        controller: _math,
                        label: 'Function f(x)',
                        onSubmitted: _analyze,
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _analyze,
                        child: const Text('Analyze Function'),
                      ),
                      const SizedBox(height: 20),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          color: Colors.grey.shade100,
                          child: _output.startsWith('LATEX:')
                              ? SingleChildScrollView(
                                  child: Math(
                                    _output.substring(6),
                                    displayMode: true,
                                    fontSize: 16,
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
                )
              : const PolynomialRootsScreen(embedded: true),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Polynomial & Quadratic Analyzer')),
      body: body,
    );
  }
}

/// A reduced rational coefficient.
class _Q {
  final int n;
  final int d;

  const _Q(int num, int den)
      : n = den < 0 ? -num : num,
        d = den < 0 ? -den : den;

  static const zero = _Q(0, 1);
  static const one = _Q(1, 1);

  bool get isZero => n == 0;

  _Q operator +(_Q other) =>
      _Q(n * other.d + other.n * d, d * other.d)._reduced;

  _Q operator -(_Q other) => this + _Q(-other.n, other.d);

  _Q operator *(_Q other) => _Q(n * other.n, d * other.d)._reduced;

  _Q operator /(_Q other) => _Q(n * other.d, d * other.n)._reduced;

  _Q get _reduced {
    if (n == 0) return zero;
    var a = n.abs();
    var b = d.abs();
    while (b != 0) {
      final t = a % b;
      a = b;
      b = t;
    }
    return _Q(n ~/ a, d ~/ a);
  }

  int? get whole => d == 1 ? n : null;

  String get tex {
    final r = _reduced;
    if (r.d == 1) return '${r.n}';
    final sign = r.n < 0 ? '-' : '';
    return '$sign\\frac{${r.n.abs()}}{${r.d}}';
  }

  static _Q? fromDouble(double value) {
    if (!value.isFinite) return null;
    if ((value - value.roundToDouble()).abs() < 1e-9) {
      return _Q(value.round(), 1);
    }
    final r = Rational.fromDouble(value, maxDen: 10000);
    if ((r.num / r.den - value).abs() > 1e-8) return null;
    return _Q(r.num, r.den);
  }
}

Map<int, _Q>? _asPolynomial(Expression expr) {
  if (expr is Number) {
    final q = _Q.fromDouble(expr.value as double);
    if (q == null) return null;
    return {0: q};
  }
  if (expr is Variable) {
    if (expr.name != 'x') return null;
    return {1: _Q.one};
  }
  if (expr is UnaryMinus) {
    final inner = _asPolynomial(expr.exp);
    if (inner == null) return null;
    return {for (final e in inner.entries) e.key: _Q.zero - e.value};
  }
  if (expr is UnaryPlus) return _asPolynomial(expr.exp);
  if (expr is Plus || expr is Minus || expr is Times || expr is Divide) {
    final left = _asPolynomial((expr as BinaryOperator).first);
    final right = _asPolynomial(expr.second);
    if (left == null || right == null) return null;
    if (expr is Plus) return _addTerms(left, right, subtract: false);
    if (expr is Minus) return _addTerms(left, right, subtract: true);
    if (expr is Times) return _multiplyTerms(left, right);
    final divisor = _onlyConstant(right);
    if (divisor == null || divisor.isZero) return null;
    return {
      for (final e in left.entries) e.key: e.value / divisor,
    };
  }
  if (expr is Power) {
    final base = _asPolynomial(expr.first);
    final exponent = _asPolynomial(expr.second);
    if (base == null || exponent == null) return null;
    final power = _onlyConstant(exponent)?.whole;
    if (power == null || power < 0 || power > 40) return null;
    return _raise(base, power);
  }
  return null;
}

Map<int, _Q>? _addTerms(
  Map<int, _Q> left,
  Map<int, _Q> right, {
  required bool subtract,
}) {
  final out = Map<int, _Q>.from(left);
  for (final e in right.entries) {
    final next = subtract ? _Q.zero - e.value : e.value;
    out[e.key] = (out[e.key] ?? _Q.zero) + next;
  }
  out.removeWhere((_, q) => q.isZero);
  return out;
}

Map<int, _Q>? _multiplyTerms(Map<int, _Q> left, Map<int, _Q> right) {
  final out = <int, _Q>{};
  for (final a in left.entries) {
    for (final b in right.entries) {
      final degree = a.key + b.key;
      if (degree > 64) return null;
      out[degree] = (out[degree] ?? _Q.zero) + a.value * b.value;
    }
  }
  out.removeWhere((_, q) => q.isZero);
  if (out.length > 200) return null;
  return out;
}

Map<int, _Q>? _raise(Map<int, _Q> base, int power) {
  var result = <int, _Q>{0: _Q.one};
  var factor = base;
  var remaining = power;
  while (remaining > 0) {
    if (remaining.isOdd) {
      final next = _multiplyTerms(result, factor);
      if (next == null) return null;
      result = next;
    }
    remaining >>= 1;
    if (remaining == 0) break;
    final squared = _multiplyTerms(factor, factor);
    if (squared == null) return null;
    factor = squared;
  }
  return result;
}

_Q? _onlyConstant(Map<int, _Q> terms) {
  if (terms.isEmpty) return _Q.zero;
  if (terms.length == 1 && terms.containsKey(0)) return terms[0];
  if (terms.length == 1 && terms.keys.single != 0) return null;
  if (terms.keys.any((d) => d != 0 && !terms[d]!.isZero)) return null;
  return terms[0] ?? _Q.zero;
}
