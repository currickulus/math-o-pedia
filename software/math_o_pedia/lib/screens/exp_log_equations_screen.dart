import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

import '../utils/math_input.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';

class ExpLogEquationsScreen extends StatefulWidget {
  const ExpLogEquationsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<ExpLogEquationsScreen> createState() => _ExpLogEquationsScreenState();
}

class _ExpLogEquationsScreenState extends State<ExpLogEquationsScreen> {
  int _mode =
      0; // 0=Like Bases, 1=Other Methods, 2=Log Equations, 3=Applications, 4=Models

  final _likeEqCtrl = seedMath('(1/27)^{x-1} = 9^{2x+3}');
  final _otherEqCtrl = seedMath('7^{4x-1} = 5^{2x+9}');
  final _logEqCtrl = seedMath('log x = 2 - log(x+48)');
  final _appA0Ctrl = seedMath('525');
  final _appAtCtrl = seedMath('100');
  final _appTCtrl = seedMath('3');
  final _appTargetCtrl = seedMath('25');
  final _modelTsCtrl = seedMath('74');
  final _modelT0Ctrl = seedMath('205');
  final _modelKCtrl = seedMath('0.035551');
  final _modelTargetCtrl = seedMath('100');

  String _output = 'Choose a mode and enter values.';

  double? _parseNum(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length == 2) {
        final n = double.tryParse(parts[0].trim());
        final d = double.tryParse(parts[1].trim());
        if (n != null && d != null && d.abs() > 1e-12) return n / d;
      }
    }
    return double.tryParse(s);
  }

  String _fmt(double v, {int? decimals}) {
    if (!v.isFinite) return r'\text{undefined}';
    if (decimals != null) return v.toStringAsFixed(decimals);
    return rationalTex(v);
  }

  String _frac(int n, int d) {
    if (d == 0) return r'\text{undefined}';
    if (d < 0) {
      n = -n;
      d = -d;
    }
    final g = _gcd(n.abs(), d);
    n ~/= g;
    d ~/= g;
    if (d == 1) return '$n';
    if (n < 0) return '-\\frac{${-n}}{$d}';
    return '\\frac{$n}{$d}';
  }

  int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  String _aligned(List<String> lines) {
    final body = lines.map((line) => '& $line').join(r' \\ ');
    return 'LATEX:\\begin{aligned}$body\\end{aligned}';
  }

  List<String> _likeBases() {
    final parsed = _parseExpEquation(_likeEqCtrl.text);
    if (parsed == null) {
      return [
        r'\text{Use the form } a^{mx+c} = b^{nx+d}. \text{ Example: } (1/27)^{x-1} = 9^{2x+3}.'
      ];
    }
    final left = parsed.$1;
    final right = parsed.$2;
    int? base;
    int? p1;
    int? p2;
    for (var b = 2; b <= 12; b++) {
      final e1 = _intPower(left.base, b);
      final e2 = _intPower(right.base, b);
      if (e1 != null && e2 != null) {
        base = b;
        p1 = e1;
        p2 = e2;
        break;
      }
    }
    if (base == null) {
      return [
        r'\text{Those bases do not share a small integer base. Use Other Methods.}',
      ];
    }
    final exp1 = '(${p1})(${left.exp.raw})';
    final exp2 = '(${p2})(${right.exp.raw})';
    final leftA = p1! * left.exp.ai;
    final leftC = p1 * left.exp.ci;
    final rightA = p2! * right.exp.ai;
    final rightC = p2 * right.exp.ci;
    final coef = leftA - rightA;
    final rest = rightC - leftC;
    final lines = <String>[
      _sideTex(left) + ' = ' + _sideTex(right),
      r'\text{Common base } ' + base.toString() + ':',
      '\\left(' +
          _powerTex(base, p1) +
          '\\right)^{' +
          left.exp.raw +
          '} = \\left(' +
          _powerTex(base, p2) +
          '\\right)^{' +
          right.exp.raw +
          '}',
      '$base^{$exp1} = $base^{$exp2}',
      r'\text{Set the exponents equal: } ' + exp1 + ' = ' + exp2,
      _linTex(leftA, leftC) + ' = ' + _linTex(rightA, rightC),
    ];
    if (coef == 0) {
      lines.add(
        rest == 0
            ? r'\textbf{Answer: every real } x \text{ for which both sides are defined.}'
            : r'\textbf{No solution.}',
      );
      return lines;
    }
    lines.add(_linTex(coef, 0) + ' = ' + _fmt(rest.toDouble()));
    lines.add(r'\textbf{Answer: } x = ' + _frac(rest, coef));
    return lines;
  }

  List<String> _otherMethods() {
    final parsed = _parseExpEquation(_otherEqCtrl.text);
    if (parsed == null) {
      return [
        r'\text{Use the form } a^{mx+c} = b^{nx+d}. \text{ Example: } 7^{4x-1} = 5^{2x+9}.'
      ];
    }
    final left = parsed.$1;
    final right = parsed.$2;
    if (left.base <= 0 ||
        right.base <= 0 ||
        (left.base - 1).abs() < 1e-12 ||
        (right.base - 1).abs() < 1e-12) {
      return [r'\text{Each base must be positive and not equal to } 1.'];
    }
    final b1 = _fmt(left.base);
    final b2 = _fmt(right.base);
    final e1 = left.exp.raw;
    final e2 = right.exp.raw;
    final numTerms = _lnTerms([
      (right.exp.ci, right.base),
      (-left.exp.ci, left.base),
    ]);
    final denTerms = _lnTerms([
      (left.exp.ai, left.base),
      (-right.exp.ai, right.base),
    ]);
    final denValue =
        left.exp.a * math.log(left.base) - right.exp.a * math.log(right.base);
    final numValue =
        right.exp.c * math.log(right.base) - left.exp.c * math.log(left.base);
    final lines = <String>[
      '$b1^{$e1} = $b2^{$e2}',
      r'\text{Take the natural log of both sides:}',
      r'\ln\left(' +
          b1 +
          '^{$e1}' +
          r'\right) = \ln\left(' +
          b2 +
          '^{$e2}' +
          r'\right)',
      '($e1)\\ln $b1 = ($e2)\\ln $b2',
      _expandLn(left.exp, b1) + ' = ' + _expandLn(right.exp, b2),
      denTerms + ' = ' + numTerms,
    ];
    if (denValue.abs() < 1e-12) {
      lines.add(
          r'\textbf{No single solution. The coefficients of } x \text{ cancelled.}');
      return lines;
    }
    lines.add(
        r'\textbf{Answer: } x = \frac{' + numTerms + '}{' + denTerms + '}');
    lines.add(r'x \approx ' + _fmt(numValue / denValue));
    return lines;
  }

  List<String> _logEquation() {
    final raw = _logEqCtrl.text.trim();
    final parts = raw.split('=');
    if (parts.length != 2) {
      return [
        r'\text{Use one equals sign. Example: } \log x = 2 - \log(x+48).'
      ];
    }
    try {
      final left = _parseLogSide(parts[0]);
      final right = _parseLogSide(parts[1]);
      final terms = [...left, ...right.map((t) => t.negated())];
      if (terms.where((t) => t.isLog).any((t) => (t.base - 10).abs() > 1e-9)) {
        return [r'\text{This mode solves common logs, written } \log.'];
      }
      final logs = terms.where((t) => t.isLog).toList();
      final constant =
          terms.where((t) => !t.isLog).fold<double>(0, (s, t) => s + t.value);
      if (logs.isEmpty) return [r'\text{The equation needs a logarithm.}'];
      final target = -constant;
      final positive = logs.where((t) => t.coef > 0).toList();
      final negative = logs.where((t) => t.coef < 0).toList();
      final lines = <String>[
        _logSideTex(left) + ' = ' + _logSideTex(right),
        _logSideTex(positive) +
            ' = ' +
            _fmt(target) +
            _negativeLogTail(negative),
      ];
      final rhsValue = math.pow(10, target).toDouble();
      if (!rhsValue.isFinite || rhsValue <= 0) {
        lines.add(r'\text{That logarithm equation has no real solution.}');
        return lines;
      }
      var leftPoly = _Poly.one();
      for (final term in positive) {
        leftPoly = leftPoly.mul(term.argPoly.powInt(term.coef.round()));
      }
      var rightPoly = _Poly.constant(rhsValue);
      for (final term in negative) {
        rightPoly = rightPoly.mul(term.argPoly.powInt((-term.coef).round()));
      }
      final equation = leftPoly.add(rightPoly.scale(-1));
      lines.add(_productTex(positive) +
          ' = ' +
          _fmt(rhsValue) +
          _productTail(negative));
      lines.add(equation.tex() + ' = 0');
      final roots = equation.roots();
      if (roots.isEmpty) {
        lines.add(r'\textbf{No real solution.}');
        return lines;
      }
      lines.add(r'\text{Candidate solutions: } ' +
          roots.map((r) => 'x = ${_fmt(r)}').join(r', \quad '));
      final valid = roots
          .where((x) => logs.every((t) => t.argumentAt(x) > 1e-8))
          .toList();
      lines.add(r'\text{A solution must make every log argument positive.}');
      if (valid.isEmpty) {
        lines.add(r'\textbf{No solution in the domain.}');
      } else {
        lines.add(r'\textbf{Valid solution: } ' +
            valid.map((r) => 'x = ${_fmt(r)}').join(', '));
      }
      return lines;
    } on FormatException {
      return [
        r'\text{Could not read that equation. Example: } \log x = 2 - \log(x+48).'
      ];
    }
  }

  List<String> _applications() {
    final a0 = _parseNum(_appA0Ctrl.text);
    final at = _parseNum(_appAtCtrl.text);
    final t = _parseNum(_appTCtrl.text);
    final target = _parseNum(_appTargetCtrl.text);
    if (a0 == null || at == null || t == null || target == null) {
      return [
        r'\text{Enter the initial amount, the later amount, the time, and the target.}'
      ];
    }
    if (a0 <= 0 || at <= 0 || target <= 0 || t.abs() < 1e-12) {
      return [
        r'\text{Amounts must be positive, and the measured time cannot be } 0.'
      ];
    }
    final k = math.log(at / a0) / t;
    if (k.abs() < 1e-12) {
      return [
        r'\text{The amount did not change, so it never reaches a different target.}'
      ];
    }
    final time = math.log(target / a0) / k;
    return [
      r'A(t) = A_0 e^{kt}',
      'A_0 = ${_fmt(a0)}, \\quad A(${_fmt(t)}) = ${_fmt(at)}',
      'k = \\frac{\\ln(${_fmt(at)}/${_fmt(a0)})}{${_fmt(t)}} = ${_fmt(k, decimals: 5)}',
      '\\text{Time to reach } ${_fmt(target)} \\text{ mg:}',
      't = \\frac{\\ln(${_fmt(target)}/${_fmt(a0)})}{k} \\approx ${_fmt(time, decimals: 2)} \\text{ hours}',
    ];
  }

  List<String> _models() {
    final ts = _parseNum(_modelTsCtrl.text);
    final t0 = _parseNum(_modelT0Ctrl.text);
    final k = _parseNum(_modelKCtrl.text);
    final target = _parseNum(_modelTargetCtrl.text);
    if (ts == null || t0 == null || k == null || target == null) {
      return [
        r'\text{Enter the surrounding temperature, initial temperature, } k, \text{ and the target.}'
      ];
    }
    if (k.abs() < 1e-12 || (t0 - ts).abs() < 1e-12) {
      return [
        r'\text{Cooling needs a nonzero } k \text{ and an initial temperature different from the room.}'
      ];
    }
    final ratio = (target - ts) / (t0 - ts);
    if (ratio <= 0) {
      return [r'\text{That target is not reached by this cooling model.}'];
    }
    final time = math.log(ratio) / (-k);
    return [
      r'y(t) = T_s + (T_0 - T_s)e^{-kt}',
      'T_s = ${_fmt(ts)}, \\quad T_0 = ${_fmt(t0)}, \\quad k = ${_fmt(k, decimals: 5)}',
      '\\text{Time to cool to } ${_fmt(target)}^\\circ\\text{F:}',
      't = \\frac{\\ln\\left(\\frac{${_fmt(target)} - ${_fmt(ts)}}{${_fmt(t0)} - ${_fmt(ts)}}\\right)}{-k}',
      't \\approx ${_fmt(time, decimals: 1)} \\text{ minutes}',
    ];
  }

  void _solve() {
    late List<String> lines;
    try {
      lines = switch (_mode) {
        0 => _likeBases(),
        1 => _otherMethods(),
        2 => _logEquation(),
        3 => _applications(),
        _ => _models(),
      };
    } on Exception catch (e) {
      lines = [r'\text{Error: } ' + e.toString()];
    }
    setState(() => _output = _aligned(lines));
  }

  int? _intPower(double value, int base) {
    if (value <= 0) return null;
    final k = math.log(value) / math.log(base);
    final r = k.round();
    if ((k - r).abs() > 1e-6) return null;
    final rebuilt = math.pow(base, r).toDouble();
    if ((rebuilt - value).abs() > 1e-6 * math.max(1, value)) return null;
    return r;
  }

  String _powerTex(int base, int power) {
    if (power == 0) return '1';
    if (power > 0) {
      return power == 1 ? '$base' : '$base^{$power}';
    }
    final mag = -power;
    final den = mag == 1 ? '$base' : '$base^{$mag}';
    return '\\frac{1}{$den}';
  }

  String _sideTex(_ExpSide side) =>
      _baseTex(side.base) + '^{' + side.exp.raw + '}';

  String _baseTex(double base) {
    final text = _fmt(base);
    if (text.contains(r'\frac')) return text;
    return text;
  }

  String _linTex(int a, int c) {
    if (a == 0) return '$c';
    final buf = StringBuffer();
    if (a == 1) {
      buf.write('x');
    } else if (a == -1) {
      buf.write('-x');
    } else {
      buf.write('${a}x');
    }
    if (c > 0) buf.write(' + $c');
    if (c < 0) buf.write(' - ${c.abs()}');
    return buf.toString();
  }

  String _lnTerms(List<(int, double)> terms) {
    final buf = StringBuffer();
    var first = true;
    for (final term in terms) {
      if (term.$1 == 0) continue;
      final mag = term.$1.abs();
      final piece = (mag == 1 ? '' : '$mag') + r'\ln ' + _fmt(term.$2);
      if (first) {
        buf.write(term.$1 < 0 ? '-$piece' : piece);
        first = false;
      } else {
        buf.write(term.$1 < 0 ? ' - $piece' : ' + $piece');
      }
    }
    return buf.isEmpty ? '0' : buf.toString();
  }

  String _expandLn(_Lin exp, String base) {
    final xCoef = exp.ai;
    final constant = exp.ci;
    final xPart = xCoef == 1
        ? 'x\\ln $base'
        : xCoef == -1
            ? '-x\\ln $base'
            : '$xCoef x\\ln $base';
    if (constant == 0) return xPart;
    final cPart =
        constant.abs() == 1 ? '\\ln $base' : '${constant.abs()}\\ln $base';
    return constant > 0 ? '$xPart + $cPart' : '$xPart - $cPart';
  }

  (_ExpSide, _ExpSide)? _parseExpEquation(String raw) {
    final eq = raw.replaceAll(' ', '');
    final index = eq.indexOf('=');
    if (index <= 0 || index == eq.length - 1) return null;
    final left = _parseExpSide(eq.substring(0, index));
    final right = _parseExpSide(eq.substring(index + 1));
    if (left == null ||
        right == null ||
        !left.exp.integral ||
        !right.exp.integral) return null;
    return (left, right);
  }

  _ExpSide? _parseExpSide(String raw) {
    var s = raw.trim();
    String baseStr;
    String rest;
    if (s.startsWith('(')) {
      final close = s.indexOf(')');
      if (close < 1) return null;
      baseStr = s.substring(1, close);
      rest = s.substring(close + 1);
    } else {
      final caret = s.indexOf('^');
      if (caret <= 0) return null;
      baseStr = s.substring(0, caret);
      rest = s.substring(caret);
    }
    if (!rest.startsWith('^')) return null;
    rest = rest.substring(1);
    final String exp;
    if (rest.startsWith('{')) {
      if (!rest.endsWith('}')) return null;
      exp = rest.substring(1, rest.length - 1);
    } else {
      exp = rest;
    }
    final base = _parseNum(baseStr);
    final lin = _parseLin(exp);
    if (base == null || lin == null) return null;
    return _ExpSide(base, lin);
  }

  _Lin? _parseLin(String raw) {
    final s = raw.replaceAll(' ', '');
    if (s.isEmpty) return null;
    var i = 0;
    var a = 0.0;
    var c = 0.0;
    while (i < s.length) {
      var sign = 1.0;
      if (s[i] == '+' || s[i] == '-') {
        sign = s[i] == '-' ? -1 : 1;
        i++;
      } else if (i != 0) {
        return null;
      }
      if (i >= s.length) return null;
      if (s[i] == 'x') {
        a += sign;
        i++;
      } else if (_isDigit(s[i]) || s[i] == '.') {
        final start = i;
        while (i < s.length && (_isDigit(s[i]) || s[i] == '.')) {
          i++;
        }
        final n = double.tryParse(s.substring(start, i));
        if (n == null) return null;
        if (i < s.length && s[i] == 'x') {
          a += sign * n;
          i++;
        } else {
          c += sign * n;
        }
      } else {
        return null;
      }
    }
    return _Lin(a, c, raw.replaceAll(' ', ''));
  }

  List<_LogTerm> _parseLogSide(String raw) {
    final s = raw.trim();
    final terms = <_LogTerm>[];
    var i = 0;
    while (i < s.length) {
      while (i < s.length && s[i] == ' ') {
        i++;
      }
      if (i >= s.length) break;
      var sign = 1.0;
      if (s[i] == '+' || s[i] == '-') {
        sign = s[i] == '-' ? -1 : 1;
        i++;
        while (i < s.length && s[i] == ' ') {
          i++;
        }
      } else if (terms.isNotEmpty) {
        throw const FormatException('Missing + or -.');
      }
      if (i >= s.length) throw const FormatException('Incomplete side.');
      final rest = s.substring(i).toLowerCase();
      if (rest.startsWith('log')) {
        i += 3;
        while (i < s.length && s[i] == ' ') {
          i++;
        }
        final arg = _readLogArg(s, i);
        i = arg.$2;
        final lin = _parseLin(arg.$1);
        if (lin == null)
          throw const FormatException('Log argument must be linear in x.');
        terms.add(_LogTerm.log(sign, lin));
      } else {
        final start = i;
        if (s[i] == '.') i++;
        while (i < s.length && (_isDigit(s[i]) || s[i] == '.')) {
          i++;
        }
        if (i < s.length && s[i] == '/') {
          i++;
          while (i < s.length && (_isDigit(s[i]) || s[i] == '.')) {
            i++;
          }
        }
        final n = _parseNum(s.substring(start, i));
        if (n == null) throw const FormatException('Expected a number or log.');
        terms.add(_LogTerm.constant(sign * n));
      }
    }
    if (terms.isEmpty) throw const FormatException('Empty side.');
    return terms;
  }

  (String, int) _readLogArg(String s, int i) {
    if (i < s.length && s[i] == '(') {
      var depth = 0;
      final buf = StringBuffer();
      for (var j = i; j < s.length; j++) {
        final ch = s[j];
        if (ch == '(') {
          depth++;
          if (depth > 1) buf.write(ch);
        } else if (ch == ')') {
          depth--;
          if (depth == 0) return (buf.toString().trim(), j + 1);
          buf.write(ch);
        } else {
          buf.write(ch);
        }
      }
      throw const FormatException('Missing ).');
    }
    final start = i;
    while (i < s.length && s[i] != ' ' && s[i] != '+' && s[i] != '-') {
      i++;
    }
    return (s.substring(start, i), i);
  }

  String _logSideTex(List<_LogTerm> terms) {
    if (terms.isEmpty) return '0';
    final buf = StringBuffer();
    for (var n = 0; n < terms.length; n++) {
      final term = terms[n];
      final body =
          term.isLog ? '\\log(${term.arg.raw})' : _fmt(term.value.abs());
      if (n == 0) {
        buf.write(
            term.coef < 0 || (!term.isLog && term.value < 0) ? '-$body' : body);
      } else if (term.coef < 0 || (!term.isLog && term.value < 0)) {
        buf.write(' - $body');
      } else {
        buf.write(' + $body');
      }
    }
    return buf.toString();
  }

  String _negativeLogTail(List<_LogTerm> negative) {
    if (negative.isEmpty) return '';
    return ' - ' + negative.map((t) => '\\log(${t.arg.raw})').join(' - ');
  }

  String _productTex(List<_LogTerm> terms) {
    if (terms.isEmpty) return '1';
    return terms
        .map((t) => t.coef.round() == 1
            ? '(${t.arg.raw})'
            : '(${t.arg.raw})^{${t.coef.round()}}')
        .join();
  }

  String _productTail(List<_LogTerm> negative) {
    if (negative.isEmpty) return '';
    return ' / ' +
        negative.map((t) {
          final power = (-t.coef).round();
          return power == 1 ? '(${t.arg.raw})' : '(${t.arg.raw})^{$power}';
        }).join();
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
              ButtonSegment(value: 0, label: Text('Like Bases')),
              ButtonSegment(value: 1, label: Text('Other Methods')),
              ButtonSegment(value: 2, label: Text('Log Equations')),
              ButtonSegment(value: 3, label: Text('Applications')),
              ButtonSegment(value: 4, label: Text('Models')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() {
              _mode = s.first;
              _output = 'Enter values and press Solve.';
            }),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (_mode == 0)
                _field(_likeEqCtrl, 'Equation with like bases',
                    hint: '(1/27)^{x-1} = 9^{2x+3}')
              else if (_mode == 1)
                _field(_otherEqCtrl, 'Equation (different bases)')
              else if (_mode == 2)
                _field(_logEqCtrl, 'Logarithmic equation')
              else if (_mode == 3) ...[
                _field(_appA0Ctrl, 'Initial amount A0'),
                _field(_appAtCtrl, 'Amount at time t'),
                _field(_appTCtrl, 'Time t'),
                _field(_appTargetCtrl, 'Target amount'),
              ] else ...[
                _field(_modelTsCtrl, 'Surrounding temp Ts'),
                _field(_modelT0Ctrl, 'Initial temp T0'),
                _field(_modelKCtrl, 'Constant k'),
                _field(_modelTargetCtrl, 'Target temperature'),
              ],
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _solve, child: const Text('Solve')),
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
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Exp & Log Equations and Models')),
      body: body,
    );
  }

  @override
  void dispose() {
    for (final c in [
      _likeEqCtrl,
      _otherEqCtrl,
      _logEqCtrl,
      _appA0Ctrl,
      _appAtCtrl,
      _appTCtrl,
      _appTargetCtrl,
      _modelTsCtrl,
      _modelT0Ctrl,
      _modelKCtrl,
      _modelTargetCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }
}

class _Lin {
  _Lin(this.a, this.c, this.raw);
  final double a;
  final double c;
  final String raw;
  bool get integral =>
      (a - a.roundToDouble()).abs() < 1e-8 &&
      (c - c.roundToDouble()).abs() < 1e-8;
  int get ai => a.round();
  int get ci => c.round();
}

class _ExpSide {
  _ExpSide(this.base, this.exp);
  final double base;
  final _Lin exp;
}

class _LogTerm {
  _LogTerm.log(this.coef, _Lin arg)
      : isLog = true,
        value = 0,
        arg = arg,
        base = 10;

  _LogTerm.constant(this.value)
      : isLog = false,
        coef = value < 0 ? -1 : 1,
        arg = _Lin(0, 0, ''),
        base = 10;

  final bool isLog;
  final double coef;
  final double value;
  final _Lin arg;
  final double base;

  _Poly get argPoly => _Poly([arg.c, arg.a]);

  double argumentAt(double x) => arg.a * x + arg.c;

  _LogTerm negated() {
    if (isLog) return _LogTerm.log(-coef, arg);
    return _LogTerm.constant(-value);
  }
}

class _Poly {
  _Poly(this.c);
  final List<double> c;

  static _Poly one() => _Poly([1]);
  static _Poly constant(double k) => _Poly([k]);

  int get degree {
    var d = c.length - 1;
    while (d > 0 && c[d].abs() < 1e-8) {
      d--;
    }
    return d;
  }

  _Poly mul(_Poly other) {
    final out = List<double>.filled(c.length + other.c.length - 1, 0);
    for (var i = 0; i < c.length; i++) {
      for (var j = 0; j < other.c.length; j++) {
        out[i + j] += c[i] * other.c[j];
      }
    }
    return _Poly(out);
  }

  _Poly scale(double k) => _Poly([for (final v in c) v * k]);

  _Poly add(_Poly other) {
    final n = math.max(c.length, other.c.length);
    return _Poly([
      for (var i = 0; i < n; i++)
        (i < c.length ? c[i] : 0) + (i < other.c.length ? other.c[i] : 0),
    ]);
  }

  _Poly powInt(int n) {
    var result = _Poly.one();
    for (var i = 0; i < n; i++) {
      result = result.mul(this);
    }
    return result;
  }

  String tex() {
    final buf = StringBuffer();
    var first = true;
    for (var p = degree; p >= 0; p--) {
      final coef = c[p];
      if (coef.abs() < 1e-8) continue;
      final mag = coef.abs();
      final shown = rationalTex(mag);
      final piece = p == 0
          ? shown
          : (shown == '1'
              ? (p == 1 ? 'x' : 'x^$p')
              : (p == 1 ? '${shown}x' : '${shown}x^$p'));
      if (first) {
        buf.write(coef < 0 ? '-$piece' : piece);
        first = false;
      } else {
        buf.write(coef < 0 ? ' - $piece' : ' + $piece');
      }
    }
    return buf.isEmpty ? '0' : buf.toString();
  }

  List<double> roots() {
    final d = degree;
    if (d == 1) {
      if (c[1].abs() < 1e-12) return [];
      return [-c[0] / c[1]];
    }
    if (d != 2) return [];
    final a = c[2];
    final b = c[1];
    final constant = c[0];
    if (a.abs() < 1e-12) {
      if (b.abs() < 1e-12) return [];
      return [-constant / b];
    }
    final disc = b * b - 4 * a * constant;
    if (disc < -1e-8) return [];
    if (disc.abs() <= 1e-8) return [-b / (2 * a)];
    final root = math.sqrt(disc);
    return [(-b + root) / (2 * a), (-b - root) / (2 * a)];
  }
}

bool _isDigit(String ch) {
  final code = ch.codeUnitAt(0);
  return code >= 48 && code <= 57;
}
