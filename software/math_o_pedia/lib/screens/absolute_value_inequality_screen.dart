import 'package:flutter/material.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:katex/katex.dart';
import 'dart:math' as math;

import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';

class AbsoluteValueInequalityScreen extends StatefulWidget {
  const AbsoluteValueInequalityScreen({super.key});
  @override
  State<AbsoluteValueInequalityScreen> createState() =>
      _AbsoluteValueInequalityScreenState();
}

class _AbsoluteValueInequalityScreenState
    extends State<AbsoluteValueInequalityScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  String _result = '';

  void _solve() {
    final raw = latexToSolver(_math.currentEditingValue()).replaceAll(' ', '');
    if (raw.isEmpty) {
      setState(() => _result = 'Enter an inequality (e.g. |4x-3|+1 ≥ 22)');
      return;
    }
    try {
      final absMatch = RegExp(r'\|([^|]+)\|').firstMatch(raw);
      if (absMatch == null) {
        setState(() => _result = 'Could not find |expression|');
        return;
      }
      final inside = absMatch.group(1)!;
      String rest = raw.replaceFirst(absMatch.group(0)!, '');
      double outside = 0;
      final outsideMatch = RegExp(r'^([+-]\d+(?:\.\d+)?)').firstMatch(rest);
      if (outsideMatch != null) {
        outside = double.parse(outsideMatch.group(1)!);
        rest = rest.substring(outsideMatch.end);
      }
      final opMatch = RegExp(r'(>=|<=|>|<)(.+)$').firstMatch(rest);
      if (opMatch == null) {
        setState(() => _result = 'Could not find inequality operator');
        return;
      }
      final op = opMatch.group(1)!;
      final rhs = double.parse(opMatch.group(2)!);
      final threshold = rhs - outside;

      // FIX: handle the degenerate threshold cases before doing any algebra.
      if (threshold < 0) {
        final alwaysTrue = op == '>' || op == '>=';
        setState(() => _result = alwaysTrue
            ? r'\text{Solution: } (-\infty, \infty)'
            : r'\text{No solution.}');
        return;
      }

      // FIX: accept "3 - 4x" as well as "4x - 3".
      final lin = _parseLinear(inside);
      if (lin == null) {
        setState(() => _result =
            'Could not parse expression inside absolute value (try a linear form such as 4x-3).');
        return;
      }
      final a = lin.$1;
      final b = lin.$2;
      if (a.abs() < 1e-12) {
        setState(() => _result = 'The x-coefficient cannot be zero.');
        return;
      }

      final b1 = (threshold - b) / a;
      final b2 = (-threshold - b) / a;
      final low = math.min(b1, b2);
      final high = math.max(b1, b2);

      final String body;
      if (op == '>=' || op == '>') {
        final lb = op == '>=' ? ']' : ')';
        final rb = op == '>=' ? '[' : '(';
        body = r'(-\infty, ' +
            _fmt(low) +
            lb +
            r' \cup ' +
            rb +
            _fmt(high) +
            r', \infty)';
      } else {
        final lb = op == '<=' ? '[' : '(';
        final rb = op == '<=' ? ']' : ')';
        body = lb + _fmt(low) + ', ' + _fmt(high) + rb;
      }

      setState(() => _result = r'\text{Solution: } ' + body);
    } on Exception {
      setState(() => _result = 'Parse error. Try form: |4x-3|+1 ≥ 22');
    }
  }

  /// Returns (a, b) for the linear expression a*x + b, or null.
  (double, double)? _parseLinear(String raw) {
    final s = raw.replaceAll(' ', '').replaceAll('*', '');
    var i = 0;
    double a = 0, b = 0;
    var sawTerm = false;
    while (i < s.length) {
      var sign = 1.0;
      if (s[i] == '+' || s[i] == '-') {
        sign = s[i] == '-' ? -1 : 1;
        i++;
      } else if (sawTerm) {
        return null;
      }
      if (i >= s.length) return null;
      // coefficient * x?
      final coeffStart = i;
      while (i < s.length &&
          (s.codeUnitAt(i) >= 48 && s.codeUnitAt(i) <= 57 || s[i] == '.')) {
        i++;
      }
      final coeffStr = s.substring(coeffStart, i);
      if (i < s.length && s[i] == 'x') {
        final c = coeffStr.isEmpty ? 1.0 : double.tryParse(coeffStr);
        if (c == null) return null;
        a += sign * c;
        i++;
        sawTerm = true;
      } else {
        final n = coeffStr.isEmpty ? null : double.tryParse(coeffStr);
        if (n == null) return null;
        b += sign * n;
        sawTerm = true;
      }
    }
    return sawTerm ? (a, b) : null;
  }

  String _fmt(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-9) return v.round().toString();
    final r = Rational.fromDouble(v.abs(), maxDen: 1000);
    final sign = v < 0 ? '-' : '';
    if (r.den != 1 && ((r.num / r.den) - v.abs()).abs() < 1e-6) {
      return '$sign\\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Absolute Value Inequality')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            CalculusMathField(
              controller: _math,
              label: 'Enter inequality (e.g. |4x-3|+1 ≥ 22)',
              onSubmitted: _solve,
            ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _solve, child: const Text('Solve')),
            const SizedBox(height: 24),
            _result.startsWith(r'\text') ||
                    _result.contains(r'\frac') ||
                    _result.contains(r'\infty')
                ? Math(_result, displayMode: true, fontSize: 18)
                : Text(_result,
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 20, height: 1.4)),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _math.dispose();
    super.dispose();
  }
}
