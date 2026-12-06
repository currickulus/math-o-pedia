import 'dart:math' as math;

import 'latex_parser.dart';

/// Solves the trig problems the other modes do not take: inverse values,
/// compositions, equations on [0, 2π), identities, a signed ratio such as
/// tan = 12/5 in quadrant III, standard-angle sums, a vector dot product,
/// polar complex arithmetic, polar zeros, and polar-to-rectangular equations.
List<String> solveTrigProblem(String raw) {
  try {
    return _solve(_prep(raw));
  } on FormatException {
    return _help();
  }
}

List<String> _help() {
  return [
    r'\text{Solver examples:}',
    r'\sin^{-1}\left(-\frac{\sqrt{2}}{2}\right),\; \cos(\tan^{-1}(-1)),\; 4\sin^{2} x - 3 = 0',
    r'\sin^{4} x,\; (1-\cos x)^{2}+2\cos x-2\cos^{2} x,\; \frac{1}{1+\sin x}+\frac{1}{1-\sin x}',
    r'\tan = \frac{12}{5},\; Q3,\; \cos\left(\frac{3\pi}{4}-\frac{\pi}{3}\right),\; (-7i-4j) \text{ dot } (3i-5j)',
    r'15\left(\cos\frac{7\pi}{6}+i\sin\frac{7\pi}{6}\right)/10\left(\cos\frac{\pi}{3}+i\sin\frac{\pi}{3}\right),\; r=1+2\cos x,\; r=-10\sec x',
  ];
}

String _prep(String raw) {
  var s = raw.trim().toLowerCase();
  s = s.replaceAll('−', '-').replaceAll('·', 'dot');
  if (s.contains(r'\') || s.contains('{')) {
    s = latexToSolver(raw).toLowerCase();
  }
  s = s.replaceAll(RegExp(r'\s+'), '');
  s = s.replaceAll('theta', 'x');
  s = s.replaceAll('π', 'pi');
  s = s.replaceAll('isin(', 'i*sin(');
  s = s.replaceAll('icos(', 'i*cos(');
  s = _expandCis(s);
  s = s.replaceAllMapped(
    RegExp(r'(?<![a-z])r(sin|cos|tan|csc|sec|cot)'),
    (m) => 'r*${m[1]}',
  );
  s = s.replaceAllMapped(
    RegExp(r'(?<![a-z])(sin|cos|tan|csc|sec|cot)\^\(-1\)\*?'),
    (m) => 'arc${m[1]}',
  );
  s = s.replaceAllMapped(
    RegExp(r'(?<![a-z])(sin|cos|tan|csc|sec|cot)\^-1'),
    (m) => 'arc${m[1]}',
  );
  s = s.replaceAllMapped(RegExp(r'\^\((-?\d+)\)'), (m) => '^${m[1]}');
  for (final name in [
    'arcsin',
    'arccos',
    'arctan',
    'sin',
    'cos',
    'tan',
    'csc',
    'sec',
    'cot',
  ]) {
    s = s.replaceAllMapped(
      RegExp('(?<![a-z])$name\\^(-?\\d+)\\(([^()]*)\\)'),
      (m) => '($name(${m[2]}))^${m[1]}',
    );
    s = s.replaceAllMapped(
      RegExp('(?<![a-z])$name\\^(-?\\d+)x(?![a-z])'),
      (m) => '($name(x))^${m[1]}',
    );
    s = s.replaceAllMapped(
      RegExp('(?<![a-z])$name\\^(-?\\d+)(?![0-9a-z(])'),
      (m) => '($name(x))^${m[1]}',
    );
    s = s.replaceAllMapped(
      RegExp('(?<![a-z])${name}x(?![a-z])'),
      (m) => '$name(x)',
    );
  }
  s = s.replaceAllMapped(RegExp(r'(\d)\('), (m) => '${m[1]}*(');
  s = s.replaceAll(')(', ')*(');
  return s;
}

List<String> _solve(String s) {
  if (s.isEmpty) return _help();
  final vector = _vectors(s);
  if (vector != null) return vector;
  final complex = _complexPolar(s);
  if (complex != null) return complex;
  final polar = _polarEquation(s);
  if (polar != null) return polar;
  final given = _given(s);
  if (given != null) return given;
  final interval = RegExp(r',?(?:on)?\[0,2pi\)');
  final equation = s.contains('=') ? s.replaceAll(interval, '') : null;
  if (equation != null) {
    final parts = equation.split('=');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      return _help();
    }
    final diff = _Parser('${parts[0]}-(${parts[1]})').parse();
    return _equation(diff);
  }
  if (_isPowerReduce(s)) return _powerReduce();
  final expr = _Parser(s).parse();
  final evaluated = _evaluateExpr(expr);
  if (evaluated != null) return evaluated;
  final simplified = _simplify(expr);
  if (simplified != null) return simplified;
  return _help();
}

String _expandCis(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final at = s.indexOf('cis(', i);
    if (at < 0) {
      out.write(s.substring(i));
      break;
    }
    if (at > 0 && _isLetterChar(s[at - 1])) {
      out.write(s.substring(i, at + 1));
      i = at + 1;
      continue;
    }
    final body = _balancedBody(s, at + 4);
    if (body == null) {
      out.write(s.substring(i, at + 4));
      i = at + 4;
      continue;
    }
    out.write(s.substring(i, at));
    out.write('(cos(${body.$1})+i*sin(${body.$1}))');
    i = body.$2;
  }
  return out.toString();
}

bool _isLetterChar(String c) {
  final u = c.codeUnitAt(0);
  return u >= 97 && u <= 122;
}

/// [open] is the first character inside a parenthesis. Returns the body and
/// the index just after its closing parenthesis.
(String, int)? _balancedBody(String s, int open) {
  var depth = 1;
  var i = open;
  while (i < s.length && depth > 0) {
    final ch = s[i];
    if (ch == '(') {
      depth++;
    } else if (ch == ')') {
      depth--;
      if (depth == 0) return (s.substring(open, i), i + 1);
    }
    i++;
  }
  return null;
}

class _At {
  _At(this.s);
  final String s;
  int i = 0;

  bool get end => i >= s.length;
  String get ch => s[i];

  bool take(String lit) {
    if (!s.startsWith(lit, i)) return false;
    i += lit.length;
    return true;
  }

  int? integer() {
    if (end || !_digit(ch)) return null;
    final start = i;
    while (!end && _digit(ch)) {
      i++;
    }
    return int.parse(s.substring(start, i));
  }

  bool _digit(String c) {
    final u = c.codeUnitAt(0);
    return u >= 48 && u <= 57;
  }
}

class _Polar {
  const _Polar(this.mod, this.k, this.shown);
  final _Ex mod;
  final int k;
  final String shown;
}

_Polar? _readPolar(_At sc) {
  final mark = sc.i;
  var mod = _Ex.one;
  var shown = '1';
  final n = sc.integer();
  if (n != null) {
    var den = 1;
    if (sc.take('/')) {
      final d = sc.integer();
      if (d == null || d == 0) {
        sc.i = mark;
        return null;
      }
      den = d;
    }
    if (!sc.take('*')) {
      sc.i = mark;
    } else {
      mod = _Ex.frac(n, den);
      shown = den == 1 ? '$n' : '\\frac{$n}{$den}';
    }
  }
  if (!sc.take('(cos(')) {
    sc.i = mark;
    return null;
  }
  final angle = _balancedBody(sc.s, sc.i);
  if (angle == null) return null;
  sc.i = angle.$2;
  if (!sc.take('+i*sin(')) return null;
  final angle2 = _balancedBody(sc.s, sc.i);
  if (angle2 == null) return null;
  sc.i = angle2.$2;
  if (!sc.take(')')) return null;
  try {
    final v1 = _tryPi(_Parser(angle.$1).parse());
    final v2 = _tryPi(_Parser(angle2.$1).parse());
    if (v1 == null || v2 == null) return null;
    final k1 = _snapAny(v1);
    final k2 = _snapAny(v2);
    if (k1 == null || k2 == null || k1 != k2) return null;
    return _Polar(mod, k1, shown);
  } on FormatException {
    return null;
  }
}

List<String>? _complexPolar(String s) {
  if (!s.contains('i*sin(')) return null;
  final sc = _At(s);
  final first = _readPolar(sc);
  if (first == null) return null;
  if (sc.end) return _polarToRect(first, null, null);
  if (sc.ch != '/' && sc.ch != '*') return null;
  final op = sc.ch;
  sc.i++;
  final second = _readPolar(sc);
  if (second == null || !sc.end) return null;
  return _polarToRect(first, op, second);
}

List<String> _polarToRect(_Polar first, String? op, _Polar? second) {
  final lines = <String>[];
  late final _Ex mod;
  late final int k;
  if (op == null || second == null) {
    mod = first.mod;
    k = first.k;
  } else if (op == '/') {
    if (second.mod.isZero) return [r'\text{The divisor modulus is zero.}'];
    mod = first.mod / second.mod;
    k = first.k - second.k;
    final written = '\\frac{${first.shown}}{${second.shown}}';
    lines.add(
      written == mod.tex ? 'r = ${mod.tex}' : '$written = ${mod.tex}',
    );
    lines.add(
      '\\theta = ${_kTex(first.k)} - ${_kTex(second.k)} = ${_kTex(k)}',
    );
  } else {
    mod = first.mod * second.mod;
    k = first.k + second.k;
    lines.add(
      'r = (${first.shown})(${second.shown}) = ${mod.tex}',
    );
    lines.add(
      '\\theta = ${_kTex(first.k)} + ${_kTex(second.k)} = ${_kTex(k)}',
    );
  }
  final real = mod * _exactCos(k);
  final imag = mod * _exactSin(k);
  lines.add('${mod.tex}\\cos ${_kTex(k)} = ${real.tex}');
  lines.add('${mod.tex}\\sin ${_kTex(k)} = ${imag.tex}');
  lines.add('\\textbf{Answer: } ${_rectTex(real, imag)}');
  return lines;
}

String _rectTex(_Ex real, _Ex imag) {
  if (imag.isZero) return real.tex;
  if (real.isZero) {
    if (imag.isOne) return 'i';
    if ((imag + _Ex.one).isZero) return '-i';
    if (imag.isNegative) return '-${imag.negate().tex}i';
    return '${imag.tex}i';
  }
  if (imag.isNegative) return '${real.tex}-${imag.negate().tex}i';
  return '${real.tex}+${imag.tex}i';
}

List<String>? _polarEquation(String s) {
  final body = s.replaceAll(RegExp(r',?(?:on)?\[0,2pi\)$'), '');
  final direct = RegExp(r'^r\*(cos|sin)\(x\)=(.+)$').firstMatch(body);
  if (direct != null) {
    final value = _literalEx(direct.group(2)!);
    if (value == null) return null;
    final fn = direct.group(1)!;
    final axis = fn == 'cos' ? 'x' : 'y';
    return [
      'r\\$fn\\theta = ${value.tex}',
      '\\textbf{Answer: } $axis = ${value.tex}',
    ];
  }
  if (!body.startsWith('r=')) return null;
  final rhs = body.substring(2);
  final constant = _literalEx(rhs);
  if (constant != null) {
    final sq = constant * constant;
    return [
      'r = ${constant.tex}',
      r'x^{2}+y^{2} = r^{2}',
      '\\textbf{Answer: } x^{2}+y^{2} = ${sq.tex}',
    ];
  }
  final scaled = _scaledTrig(rhs);
  if (scaled != null) {
    final coeff = scaled.$1;
    final fn = scaled.$2;
    switch (fn) {
      case 'sec':
        return [
          'r = ${coeff.tex}\\sec\\theta',
          'r\\cos\\theta = ${coeff.tex}',
          'x = r\\cos\\theta',
          '\\textbf{Answer: } x = ${coeff.tex}',
        ];
      case 'csc':
        return [
          'r = ${coeff.tex}\\csc\\theta',
          'r\\sin\\theta = ${coeff.tex}',
          'y = r\\sin\\theta',
          '\\textbf{Answer: } y = ${coeff.tex}',
        ];
      case 'cos':
        return _circleLine('x', coeff);
      case 'sin':
        return _circleLine('y', coeff);
    }
  }
  return _polarZeros(rhs);
}

List<String> _circleLine(String axis, _Ex coeff) {
  final fn = axis == 'x' ? 'cos' : 'sin';
  return [
    'r = ${coeff.tex}\\$fn\\theta',
    'r^{2} = ${coeff.tex}$axis',
    r'x^{2}+y^{2} = r^{2}',
    '\\textbf{Answer: } x^{2}+y^{2} = ${_axisTerm(coeff, axis)}',
  ];
}

String _axisTerm(_Ex coeff, String axis) {
  if (coeff.isOne) return axis;
  if ((coeff + _Ex.one).isZero) return '-$axis';
  return '${coeff.tex}$axis';
}

(_Ex, String)? _scaledTrig(String rhs) {
  final match = RegExp(
    r'^([+-]?(?:\d+(?:/\d+)?)?)?\*?(\()?(sin|cos|tan|sec|csc|cot)\(x\)(\))?$',
  ).firstMatch(rhs);
  if (match == null) return null;
  if ((match.group(2) == null) != (match.group(4) == null)) return null;
  final coeff = _coeffOf(match.group(1));
  if (coeff == null || coeff.isZero) return null;
  return (coeff, match.group(3)!);
}

_Ex? _coeffOf(String? raw) {
  if (raw == null || raw.isEmpty || raw == '+') return _Ex.one;
  if (raw == '-') return _Ex.int(-1);
  return _literalEx(raw);
}

_Ex? _literalEx(String raw) {
  final match = RegExp(r'^([+-]?\d+)(?:/([+-]?\d+))?$').firstMatch(raw);
  if (match == null) return null;
  final n = int.parse(match.group(1)!);
  final d = match.group(2) == null ? 1 : int.parse(match.group(2)!);
  if (d == 0) return null;
  return _Ex.frac(n, d);
}

List<String>? _polarZeros(String rhs) {
  List<String> lines;
  try {
    lines = _equation(_Parser(rhs).parse());
  } on FormatException {
    return null;
  }
  if (lines.any(
    (line) => line.contains('can use one of') || line.contains('polynomial in'),
  )) {
    return null;
  }
  return [
    r'r = 0',
    for (final line in lines)
      line.replaceAll(' x', r' \theta').replaceAll('{x}', r'{\theta}'),
  ];
}

bool _isPowerReduce(String s) {
  return s == '(sin(x))^4' || s == 'sin^4' || s == 'sin4';
}

List<String> _powerReduce() {
  return [
    r'\sin^{4} x = (\sin^{2} x)^{2}',
    r'\sin^{2} x = \frac{1 - \cos 2x}{2}',
    r'\sin^{4} x = \left(\frac{1 - \cos 2x}{2}\right)^{2}',
    r'= \frac{1 - 2\cos 2x + \cos^{2} 2x}{4}',
    r'= \frac{1}{4} - \frac{1}{2}\cos 2x + \frac{1}{4}\left(\frac{1 + \cos 4x}{2}\right)',
    r'\textbf{Answer: } \frac{3}{8} - \frac{1}{2}\cos 2x + \frac{1}{8}\cos 4x',
  ];
}

const _direct = {'sin', 'cos', 'tan', 'csc', 'sec', 'cot'};
const _inverse = {'arcsin', 'arccos', 'arctan'};

List<String>? _evaluateExpr(_E expr) {
  if (expr is! _Call) return null;
  if (_inverse.contains(expr.name)) {
    final value = _tryNum(expr.arg);
    if (value == null) return null;
    return _inverseValue(expr.name, value, expr.arg);
  }
  if (!_direct.contains(expr.name)) return null;
  if (expr.arg is _Call && _inverse.contains((expr.arg as _Call).name)) {
    return _composition(expr.name, expr.arg as _Call);
  }
  final angle = _tryNum(expr.arg);
  if (angle == null) return null;
  return _functionOfAngle(expr.name, angle, expr.arg);
}

List<String> _inverseValue(String name, double value, _E shown) {
  final snap = _snapInverse(name, value);
  final argTex = _tryExact(shown)?.tex ?? _numTex(value);
  final fn = _invTex(name);
  if (snap == null) {
    return [
      '$fn\\left($argTex\\right)',
      r'\text{That value is not one of the standard exact angles.}',
    ];
  }
  final angle = _kTex(snap);
  final check = _valueTex(_directName(name), snap);
  return [
    '$fn\\left($argTex\\right)',
    '${_fnTex(_directName(name))}\\left($angle\\right) = $check',
    '${_rangeTex(name)}',
    '\\textbf{Answer: } $angle',
  ];
}

List<String> _composition(String outer, _Call inner) {
  final value = _tryNum(inner.arg);
  if (value == null) return _help();
  final snap = _snapInverse(inner.name, value);
  final argTex = _tryExact(inner.arg)?.tex ?? _numTex(value);
  if (snap == null) {
    final triangle = _compositionTriangle(outer, inner.name, value);
    if (triangle != null) return triangle;
    return [
      r'\text{The inside inverse is not a standard exact angle.}',
    ];
  }
  final angle = _kTex(snap);
  final result = _valueTex(outer, snap);
  return [
    '${_invTex(inner.name)}\\left($argTex\\right) = $angle',
    '${_fnTex(outer)}\\left($angle\\right) = $result',
    '\\textbf{Answer: } $result',
  ];
}

List<String> _functionOfAngle(String name, double angle, _E arg) {
  final lines = <String>[];
  if (arg is _Bin && (arg.op == '+' || arg.op == '-')) {
    final left = _tryNum(arg.a);
    final right = _tryNum(arg.b);
    final ka = left == null ? null : _snapAny(left);
    final kb = right == null ? null : _snapAny(right);
    if (ka != null && kb != null && (name == 'sin' || name == 'cos')) {
      lines.addAll(_sumDifference(name, arg.op, ka, kb));
    }
  }
  final k = _snapAny(angle);
  if (k == null) {
    if (lines.isNotEmpty) return lines;
    return [r'\text{That angle is not on the } \pi/12 \text{ grid.}'];
  }
  final value = _valueTex(name, k);
  lines.add(
    '${_fnTex(name)}\\left(${_kTex(k)}\\right) = $value',
  );
  lines.add('\\textbf{Answer: } $value');
  return lines;
}

List<String> _sumDifference(String name, String op, int ka, int kb) {
  final a = _kTex(ka);
  final b = _kTex(kb);
  final cosA = _exactCos(ka);
  final sinA = _exactSin(ka);
  final cosB = _exactCos(kb);
  final sinB = _exactSin(kb);
  final _Ex value;
  final String identity;
  if (name == 'cos' && op == '-') {
    identity = '\\cos($a)\\cos($b)+\\sin($a)\\sin($b)';
    value = (cosA * cosB) + (sinA * sinB);
  } else if (name == 'cos' && op == '+') {
    identity = '\\cos($a)\\cos($b)-\\sin($a)\\sin($b)';
    value = (cosA * cosB) - (sinA * sinB);
  } else if (name == 'sin' && op == '+') {
    identity = '\\sin($a)\\cos($b)+\\cos($a)\\sin($b)';
    value = (sinA * cosB) + (cosA * sinB);
  } else {
    identity = '\\sin($a)\\cos($b)-\\cos($a)\\sin($b)';
    value = (sinA * cosB) - (cosA * sinB);
  }
  return [
    '${_fnTex(name)}\\left($a $op $b\\right)',
    '= $identity',
    '= ${value.tex}',
  ];
}

List<String>? _compositionTriangle(String outer, String inner, double value) {
  final exact = _Ex.fromDouble(value);
  if (exact == null || !exact.isRational) return null;
  final ratio = exact.rational;
  if (ratio == null) return null;
  final triangle = _triangleFrom(inner, ratio.$1.abs(), ratio.$2);
  if (triangle == null) return null;
  final signed = _applyInverseSign(inner, outer, triangle, ratio.$1.sign);
  if (signed == null) return null;
  return [
    '${_fnTex(outer)}\\left(${_invTex(inner)}(${exact.tex})\\right)',
    signed,
  ];
}

String? _applyInverseSign(
  String inner,
  String outer,
  ({int opp, int adj, int hyp}) t,
  int sign,
) {
  int mag(String fn) {
    return switch (fn) {
      'sin' || 'csc' => fn == 'sin' ? t.opp : t.hyp,
      'cos' || 'sec' => fn == 'cos' ? t.adj : t.hyp,
      _ => fn == 'tan' ? t.opp : t.adj,
    };
  }

  int den(String fn) {
    return switch (fn) {
      'sin' => t.hyp,
      'cos' => t.hyp,
      'tan' => t.adj,
      'csc' => t.opp,
      'sec' => t.adj,
      _ => t.opp,
    };
  }

  var s = 1;
  if (inner == 'arcsin' || inner == 'arctan') s = sign;
  if (inner == 'arccos' && (outer == 'cos' || outer == 'sec')) s = sign;
  if (inner == 'arcsin' && (outer == 'cos' || outer == 'sec')) s = 1;
  if (inner == 'arctan' && (outer == 'cos' || outer == 'sec')) s = 1;
  if (inner == 'arccos' && (outer == 'sin' || outer == 'csc')) s = 1;
  final n = s < 0 ? -mag(outer) : mag(outer);
  final body = _ratioTex(n, den(outer));
  return '\\textbf{Answer: } $body';
}

({int opp, int adj, int hyp})? _triangleFrom(String fn, int a, int b) {
  int? third(int hyp, int leg) {
    final diff = hyp * hyp - leg * leg;
    if (diff <= 0) return null;
    final root = math.sqrt(diff).round();
    if (root * root != diff) return null;
    return root;
  }

  switch (fn) {
    case 'sin':
    case 'arcsin':
    case 'csc':
      final hyp = fn == 'csc' ? a : b;
      final opp = fn == 'csc' ? b : a;
      final adj = third(hyp, opp);
      if (adj == null) return null;
      return (opp: opp, adj: adj, hyp: hyp);
    case 'cos':
    case 'arccos':
    case 'sec':
      final hyp = fn == 'sec' ? a : b;
      final adj = fn == 'sec' ? b : a;
      final opp = third(hyp, adj);
      if (opp == null) return null;
      return (opp: opp, adj: adj, hyp: hyp);
    default:
      final opp = fn == 'cot' ? b : a;
      final adj = fn == 'cot' ? a : b;
      final sum = opp * opp + adj * adj;
      final root = math.sqrt(sum).round();
      if (root * root != sum) return null;
      return (opp: opp, adj: adj, hyp: root);
  }
}

List<String> _equation(_E expr) {
  final fn = _onlyFunction(expr);
  if (fn == null) {
    return [
      r'\text{An equation here can use one of } \sin, \cos, \text{ or } \tan.',
    ];
  }
  final poly = _asPoly(expr, fn);
  if (poly == null) {
    return [
      '\\text{Write the equation as a polynomial in } \\$fn x\\text{.}',
    ];
  }
  final roots = _roots(poly);
  if (roots == null) {
    return [
      r'\text{That equation needs degree 1, 2, or a cubic with no constant term.}',
    ];
  }
  final angles = <int>[];
  for (final root in roots) {
    final value = root.toDouble();
    if (value == null) continue;
    for (var k = 0; k < 24; k++) {
      if (fn == 'tan' && k % 12 == 6) continue;
      final hit = switch (fn) {
        'sin' => _exactSin(k).toDouble(),
        'cos' => _exactCos(k).toDouble(),
        _ => _tanDouble(k),
      };
      if (hit != null && (hit - value).abs() < 1e-8) angles.add(k);
    }
  }
  angles.sort();
  final unique = angles.toSet().toList()..sort();
  if (unique.isEmpty) {
    return [r'\textbf{No solution on } [0, 2\pi).'];
  }
  final rootTex = _rootStatement(fn, roots);
  final list = unique.map(_kTex).join(', ');
  return [
    rootTex,
    r'\text{On } [0, 2\pi):',
    '\\textbf{Answer: } x = $list',
  ];
}

String _rootStatement(String fn, List<_Ex> roots) {
  final body = fn == 'sin'
      ? r'\sin x'
      : fn == 'cos'
          ? r'\cos x'
          : r'\tan x';
  if (roots.length == 2 && (roots[0] + roots[1]).isZero) {
    return '$body = \\pm ${roots[0].abs().tex}';
  }
  final parts = roots.map((r) => '$body = ${r.tex}').join(r',\; ');
  return parts;
}

String? _onlyFunction(_E expr) {
  final names = <String>{};
  void walk(_E e) {
    switch (e) {
      case _Call(:final name, :final arg):
        if (_direct.contains(name)) names.add(name);
        walk(arg);
      case _Bin(:final a, :final b):
        walk(a);
        walk(b);
      case _Neg(:final a):
        walk(a);
      case _Num() || _Pi() || _Var():
        break;
    }
  }

  walk(expr);
  if (names.length != 1) return null;
  final name = names.single;
  if (name == 'sin' || name == 'cos' || name == 'tan') return name;
  return null;
}

List<_Ex>? _roots(_Poly poly) {
  final c = poly.trimmed();
  if (c.isEmpty) return const [_Ex.zero];
  if (c.length == 2) {
    final a = c[1];
    if (a.isZero) return null;
    return [c[0].negate() / a];
  }
  if (c.length == 3) return _quadratic(c[2], c[1], c[0]);
  if (c.length == 4 && c[0].isZero) {
    final rest = _quadratic(c[3], c[2], c[1]);
    if (rest == null) return null;
    return [_Ex.zero, ...rest];
  }
  return null;
}

List<_Ex>? _quadratic(_Ex a, _Ex b, _Ex c) {
  if (!a.isRational || !b.isRational || !c.isRational) return null;
  final disc = (b * b) - (_Ex.int(4) * a * c);
  final root = disc.sqrtRational();
  if (root == null) return null;
  final den = a * _Ex.int(2);
  return [(b.negate() + root) / den, (b.negate() - root) / den];
}

_Poly? _asPoly(_E expr, String fn) {
  switch (expr) {
    case _Num(:final v):
      return _Poly([v]);
    case _Pi() || _Var():
      return null;
    case _Neg(:final a):
      final p = _asPoly(a, fn);
      return p?.scale(_Ex.int(-1));
    case _Call(:final name, :final arg):
      if (name == fn && arg is _Var) return _Poly([_Ex.zero, _Ex.one]);
      final n = _tryExact(expr);
      if (n == null) return null;
      return _Poly([n]);
    case _Bin(:final op, :final a, :final b):
      final left = _asPoly(a, fn);
      final right = _asPoly(b, fn);
      if (left == null || right == null) return null;
      switch (op) {
        case '+':
          return left.add(right);
        case '-':
          return left.add(right.scale(_Ex.int(-1)));
        case '*':
          return left.mul(right);
        case '/':
          if (right.degree != 0) return null;
          return left.scale(_Ex.one / right.coeff(0));
        case '^':
          final exp = _tryNum(b);
          if (exp == null || exp < 0 || exp != exp.roundToDouble()) {
            return null;
          }
          return left.pow(exp.round());
        default:
          return null;
      }
  }
}

List<String>? _simplify(_E expr) {
  final rat = _asRat(expr);
  if (rat == null) return null;
  final shown = rat.tex;
  final reduced = rat.reduced();
  final answer = _recognize(reduced);
  if (answer == null) {
    if (shown == null) return null;
    return [shown, r'\text{This does not reduce to one trig term.}'];
  }
  final lines = <String>[];
  if (shown != null && shown != answer) lines.add(shown);
  lines.add('\\textbf{Answer: } $answer');
  return lines;
}

String? _recognize(_Rat rat) {
  final n = rat.n.clean();
  final d = rat.d.clean();
  if (d.isConstant(1)) {
    final sin2 = _matchesDiff(n, sine: true);
    if (sin2 != null) return _coefTerm(sin2, r'\sin^{2} x');
    final cos2 = _matchesDiff(n, sine: false);
    if (cos2 != null) return _coefTerm(cos2, r'\cos^{2} x');
    if (n.terms.length == 1) {
      final e = n.terms.entries.single;
      if (e.key == (0, 0)) return e.value.tex;
      if (e.key == (1, 0)) return _coefTerm(e.value, r'\sin x');
      if (e.key == (0, 1)) return _coefTerm(e.value, r'\cos x');
      if (e.key == (2, 0)) return _coefTerm(e.value, r'\sin^{2} x');
      if (e.key == (0, 2)) return _coefTerm(e.value, r'\cos^{2} x');
    }
  }
  if (n.isConstantValue && d.terms.length == 1) {
    final e = d.terms.entries.single;
    final k = n.constant / e.value;
    if (e.key == (0, 2)) return _coefTerm(k, r'\sec^{2} x');
    if (e.key == (2, 0)) return _coefTerm(k, r'\csc^{2} x');
    if (e.key == (0, 1)) return _coefTerm(k, r'\sec x');
    if (e.key == (1, 0)) return _coefTerm(k, r'\csc x');
  }
  if (n.terms.length == 1 && d.terms.length == 1) {
    final a = n.terms.entries.single;
    final b = d.terms.entries.single;
    final k = a.value / b.value;
    if (a.key == (2, 0) && b.key == (0, 2)) return _coefTerm(k, r'\tan^{2} x');
    if (a.key == (0, 2) && b.key == (2, 0)) return _coefTerm(k, r'\cot^{2} x');
    if (a.key == (1, 0) && b.key == (0, 1)) return _coefTerm(k, r'\tan x');
    if (a.key == (0, 1) && b.key == (1, 0)) return _coefTerm(k, r'\cot x');
  }
  return null;
}

_Ex? _matchesDiff(_TPoly poly, {required bool sine}) {
  if (poly.terms.length != 2) return null;
  final constant = poly.terms[(0, 0)];
  final square = poly.terms[sine ? (0, 2) : (2, 0)];
  if (constant == null || square == null) return null;
  if (!(constant + square).isZero) return null;
  return constant;
}

String _coefTerm(_Ex k, String body) {
  if (k.isOne) return body;
  if ((k + _Ex.one).isZero) return '-$body';
  if (k.isRational && k.rational!.$1.abs() != 1 && k.rational!.$2 == 1) {
    final n = k.rational!.$1;
    final sign = n < 0 ? '-' : '';
    return '$sign${n.abs()}$body';
  }
  return '${k.tex}$body';
}

_Rat? _asRat(_E expr) {
  switch (expr) {
    case _Num(:final v):
      return _Rat(_TPoly.constTerm(v), _TPoly.one);
    case _Pi():
      return null;
    case _Var():
      return null;
    case _Neg(:final a):
      final r = _asRat(a);
      if (r == null) return null;
      return _Rat(r.n.scale(_Ex.int(-1)), r.d);
    case _Call(:final name, :final arg):
      if (arg is! _Var) {
        final n = _tryExact(expr);
        if (n == null) return null;
        return _Rat(_TPoly.constTerm(n), _TPoly.one);
      }
      return switch (name) {
        'sin' => _Rat(_TPoly.monomial(1, 0, _Ex.one), _TPoly.one),
        'cos' => _Rat(_TPoly.monomial(0, 1, _Ex.one), _TPoly.one),
        'tan' => _Rat(
            _TPoly.monomial(1, 0, _Ex.one),
            _TPoly.monomial(0, 1, _Ex.one),
          ),
        'cot' => _Rat(
            _TPoly.monomial(0, 1, _Ex.one),
            _TPoly.monomial(1, 0, _Ex.one),
          ),
        'sec' => _Rat(_TPoly.one, _TPoly.monomial(0, 1, _Ex.one)),
        'csc' => _Rat(_TPoly.one, _TPoly.monomial(1, 0, _Ex.one)),
        _ => null,
      };
    case _Bin(:final op, :final a, :final b):
      final left = _asRat(a);
      final right = _asRat(b);
      if (left == null || right == null) return null;
      switch (op) {
        case '+':
          return left.add(right);
        case '-':
          return left.add(_Rat(right.n.scale(_Ex.int(-1)), right.d));
        case '*':
          return left.mul(right);
        case '/':
          return left.div(right);
        case '^':
          final exp = _tryNum(b);
          if (exp == null || exp < 0 || exp != exp.roundToDouble()) {
            return null;
          }
          return left.pow(exp.round());
        default:
          return null;
      }
  }
}

List<String>? _given(String s) {
  final match = RegExp(
    r'^(sin|cos|tan|csc|sec|cot)(?:\(x\))?=(.+)$',
  ).firstMatch(s);
  if (match == null) return null;
  final fn = match.group(1)!;
  final rest = match.group(2)!;
  final bits = rest.split(',');
  if (RegExp(r'sin|cos|tan|sec|csc|cot|x').hasMatch(bits[0])) return null;
  final valueExpr = _Parser(bits[0]).parse();
  final value = _tryExact(valueExpr);
  if (value == null || !value.isRational || value.rational == null) {
    return null;
  }
  var quadrant = bits.length > 1 ? _quadrant(bits[1]) : null;
  var target = bits.length > 2 ? bits[2] : null;
  if (bits.length > 1 && quadrant == null && _direct.contains(bits[1])) {
    target = bits[1];
  }
  target ??= switch (fn) {
    'sin' || 'csc' => 'cos',
    'cos' || 'sec' => 'sin',
    _ => 'cos',
  };
  if (!_direct.contains(target)) target = 'cos';
  final ratio = value.rational!;
  final tri = _triangleFrom(fn, ratio.$1.abs(), ratio.$2);
  if (tri == null) {
    return [r'\text{Those sides do not make a right triangle.}'];
  }
  final lines = <String>[
    '\\text{Reference triangle: opposite } ${tri.opp}\\text{, adjacent } ${tri.adj}\\text{, hypotenuse } ${tri.hyp}.',
  ];
  if (fn == 'tan' || fn == 'cot') {
    lines.add(r'1+\tan^{2}\theta = \sec^{2}\theta');
    lines.add(
      '\\cos\\theta = \\pm ${_ratioTex(tri.adj, tri.hyp)}',
    );
  }
  if (quadrant == null) {
    lines.add(
      r'\text{Add a quadrant, for example Q3, to choose the sign.}',
    );
    lines.add(
      '\\textbf{Answer: } |\\${target}\\theta| = ${_ratioTex(_mag(target, tri), _den(target, tri))}',
    );
    return lines;
  }
  final givenSign = ratio.$1 == 0 ? 1 : ratio.$1.sign;
  if (_quadSign(fn, quadrant) != givenSign && ratio.$1 != 0) {
    return [
      '\\text{That sign of } $fn \\text{ does not occur in quadrant } $quadrant\\text{.}',
    ];
  }
  lines.add('\\text{Quadrant $quadrant fixes the signs.}');
  for (final name in ['sin', 'cos', 'tan', 'csc', 'sec', 'cot']) {
    final signed = _quadSign(name, quadrant) * _mag(name, tri);
    final tex = '\\$name\\theta = ${_ratioTex(signed, _den(name, tri))}';
    if (name == target) {
      lines.add('\\textbf{Answer: } $tex');
    } else {
      lines.add(tex);
    }
  }
  return lines;
}

int _mag(String fn, ({int opp, int adj, int hyp}) t) {
  return switch (fn) {
    'sin' => t.opp,
    'cos' => t.adj,
    'tan' => t.opp,
    'csc' => t.hyp,
    'sec' => t.hyp,
    _ => t.adj,
  };
}

int _den(String fn, ({int opp, int adj, int hyp}) t) {
  return switch (fn) {
    'sin' => t.hyp,
    'cos' => t.hyp,
    'tan' => t.adj,
    'csc' => t.opp,
    'sec' => t.adj,
    _ => t.opp,
  };
}

int _quadSign(String fn, int q) {
  const table = {
    'sin': [1, 1, -1, -1],
    'cos': [1, -1, -1, 1],
    'tan': [1, -1, 1, -1],
  };
  final key = switch (fn) {
    'csc' => 'sin',
    'sec' => 'cos',
    'cot' => 'tan',
    _ => fn,
  };
  return table[key]![q - 1];
}

int? _quadrant(String raw) {
  final s = raw.replaceAll('quadrant', 'q');
  return switch (s) {
    'q1' || 'qi' || 'i' => 1,
    'q2' || 'qii' || 'ii' => 2,
    'q3' || 'qiii' || 'iii' => 3,
    'q4' || 'qiv' || 'iv' => 4,
    _ => _quadrantInterval(s),
  };
}

int? _quadrantInterval(String s) {
  if (s.contains('3pi/2') && s.contains('pi<')) return 3;
  if (s.contains('pi/2<') && s.endsWith('<pi')) return 2;
  if (s.contains('3pi/2<')) return 4;
  if (s.startsWith('0<') && s.contains('pi/2')) return 1;
  return null;
}

List<String>? _vectors(String s) {
  String? left;
  String? right;
  if (s.contains('dot')) {
    final parts = s.split('dot');
    if (parts.length == 2) {
      left = parts[0];
      right = parts[1];
    }
  } else if (s.contains('*')) {
    final parts = s.split('*');
    if (parts.length == 2 && _looksVector(parts[0]) && _looksVector(parts[1])) {
      left = parts[0];
      right = parts[1];
    }
  }
  if (left == null || right == null) return null;
  final a = _parseVector(left);
  final b = _parseVector(right);
  if (a == null || b == null) return null;
  final products = <_Ex>[];
  final bits = <String>[];
  for (var i = 0; i < a.length; i++) {
    products.add(a[i] * b[i]);
    bits.add('(${a[i].tex})(${b[i].tex})');
  }
  final total = products.reduce((x, y) => x + y);
  return [
    bits.join('+'),
    '= ${products.map((p) => p.tex).join('+')}',
    '\\textbf{Answer: } ${total.tex}',
  ];
}

bool _looksVector(String s) {
  final body = s.replaceAll(RegExp(r'[()<>]'), '');
  return RegExp(r'[ij]').hasMatch(body) &&
      !RegExp(r'sin|cos|tan|sqrt|pi|arc').hasMatch(body);
}

List<_Ex>? _parseVector(String raw) {
  var s = raw;
  while (s.startsWith('(') && s.endsWith(')')) {
    s = s.substring(1, s.length - 1);
  }
  if (s.startsWith('<') && s.endsWith('>')) {
    final parts = s.substring(1, s.length - 1).split(',');
    if (parts.length < 2 || parts.length > 3) return null;
    final values = <_Ex>[];
    for (final part in parts) {
      final v = _tryExact(_Parser(part).parse());
      if (v == null) return null;
      values.add(v);
    }
    while (values.length < 3) {
      values.add(_Ex.zero);
    }
    return values;
  }
  final x = _Ex.zero;
  final y = _Ex.zero;
  final z = _Ex.zero;
  final found = [x, y, z];
  final pattern = RegExp(r'([+-]?)(\d*)([ijk])');
  if (!pattern.hasMatch(s)) return null;
  var used = '';
  for (final match in pattern.allMatches(s)) {
    final sign = match.group(1) == '-' ? -1 : 1;
    final digits = match.group(2)!;
    final coeff = _Ex.int(sign * (digits.isEmpty ? 1 : int.parse(digits)));
    final axis = 'ijk'.indexOf(match.group(3)!);
    found[axis] = found[axis] + coeff;
    used += match.group(0)!;
  }
  if (used != s.replaceAll(RegExp(r'[()]'), '')) return null;
  if (found[2].isZero) return [found[0], found[1]];
  return found;
}

int? _snapInverse(String name, double value) {
  final lo = name == 'arccos' ? 0 : -6;
  final hi = name == 'arccos' ? 12 : 6;
  for (var k = lo; k <= hi; k++) {
    if ((name == 'arctan') && k.abs() == 6) continue;
    final hit = switch (name) {
      'arcsin' => _exactSin(k).toDouble(),
      'arccos' => _exactCos(k).toDouble(),
      _ => _tanDouble(k),
    };
    if (hit != null && (hit - value).abs() < 1e-8) return k;
  }
  return null;
}

int? _snapAny(double rad) {
  for (var k = -48; k <= 48; k++) {
    if ((k * math.pi / 12 - rad).abs() < 1e-8) return k;
  }
  return null;
}

const _ref = [
  0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1, //
  0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1,
];
const _neg = [
  false, false, false, false, false, false, false, false, //
  false, false, false, false, false, true, true, true, //
  true, true, true, true, true, true, true, true,
];

_Ex _exactSin(int k) {
  var r = k % 24;
  if (r < 0) r += 24;
  final body = _sinRef(_ref[r]);
  if (!_neg[r] || body.isZero) return body;
  return body.negate();
}

_Ex _exactCos(int k) => _exactSin(k + 6);

double? _tanDouble(int k) {
  var r = k % 24;
  if (r < 0) r += 24;
  if (r % 12 == 6) return null;
  final c = _exactCos(k).toDouble();
  final s = _exactSin(k).toDouble();
  if (c == null || s == null || c.abs() < 1e-12) return null;
  return s / c;
}

_Ex _sinRef(int ref) {
  return switch (ref) {
    0 => _Ex.zero,
    1 => _Ex.sqrt(6, 4) - _Ex.sqrt(2, 4),
    2 => _Ex.frac(1, 2),
    3 => _Ex.sqrt(2, 2),
    4 => _Ex.sqrt(3, 2),
    5 => _Ex.sqrt(6, 4) + _Ex.sqrt(2, 4),
    _ => _Ex.one,
  };
}

String _valueTex(String name, int k) {
  final ex = switch (name) {
    'sin' || 'csc' => name == 'sin' ? _exactSin(k) : _Ex.one / _exactSin(k),
    'cos' || 'sec' => name == 'cos' ? _exactCos(k) : _Ex.one / _exactCos(k),
    _ =>
      name == 'tan' ? _exactSin(k) / _exactCos(k) : _exactCos(k) / _exactSin(k),
  };
  return ex.tex;
}

String _kTex(int k) {
  if (k == 0) return '0';
  final sign = k < 0 ? '-' : '';
  var n = k.abs();
  var d = 12;
  final g = _gcd(n, d);
  n ~/= g;
  d ~/= g;
  if (d == 1) return n == 1 ? '$sign\\pi' : '$sign$n\\pi';
  if (n == 1) return '$sign\\frac{\\pi}{$d}';
  return '$sign\\frac{$n\\pi}{$d}';
}

String _fnTex(String name) => '\\$name';

String _invTex(String name) {
  return switch (name) {
    'arcsin' => r'\sin^{-1}',
    'arccos' => r'\cos^{-1}',
    _ => r'\tan^{-1}',
  };
}

String _directName(String inverse) {
  return switch (inverse) {
    'arcsin' => 'sin',
    'arccos' => 'cos',
    _ => 'tan',
  };
}

String _rangeTex(String name) {
  return switch (name) {
    'arcsin' => r'\text{Inverse sine returns an angle in } [-\pi/2, \pi/2].',
    'arccos' => r'\text{Inverse cosine returns an angle in } [0, \pi].',
    _ => r'\text{Inverse tangent returns an angle in } (-\pi/2, \pi/2).',
  };
}

String _ratioTex(int n, int d) {
  if (d < 0) {
    n = -n;
    d = -d;
  }
  if (d == 0) return r'\text{undefined}';
  final g = _gcd(n.abs(), d);
  n ~/= g;
  d ~/= g;
  if (d == 1) return '$n';
  final sign = n < 0 ? '-' : '';
  return '$sign\\frac{${n.abs()}}{$d}';
}

String _numTex(double v) {
  if ((v - v.roundToDouble()).abs() < 1e-9) return v.round().toString();
  final ex = _Ex.fromDouble(v);
  return ex?.tex ?? v.toString();
}

int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

int _intPow(int b, int e) {
  var r = 1;
  for (var i = 0; i < e; i++) {
    r *= b;
  }
  return r;
}

(int, int) _pullSquare(int n) {
  var c = 1;
  var r = 1;
  var x = n.abs();
  for (var p = 2; p * p <= x; p++) {
    var count = 0;
    while (x % p == 0) {
      x ~/= p;
      count++;
    }
    c *= _intPow(p, count ~/ 2);
    if (count.isOdd) r *= p;
  }
  if (x > 1) r *= x;
  return (n < 0 ? -c : c, r);
}

class _F {
  final int n;
  final int d;
  const _F(int n, int d)
      : n = d < 0 ? -n : n,
        d = d < 0 ? -d : d;

  _F reduced() {
    if (d == 0) return const _F(0, 1);
    final g = _gcd(n.abs(), d == 0 ? 1 : d);
    return _F(n ~/ g, d ~/ g);
  }

  _F operator +(_F o) => _F(n * o.d + o.n * d, d * o.d).reduced();
  _F operator -(_F o) => _F(n * o.d - o.n * d, d * o.d).reduced();
  _F operator *(_F o) => _F(n * o.n, d * o.d).reduced();
  _F operator /(_F o) => _F(n * o.d, d * o.n).reduced();
  _F negate() => _F(-n, d);
  bool get isZero => n == 0;
  bool get isOne => reduced().n == 1 && reduced().d == 1;
  double toDouble() => n / d;
}

class _Ex {
  final Map<int, _F> terms;
  const _Ex(this.terms);

  static const zero = _Ex({1: _F(0, 1)});
  static const one = _Ex({1: _F(1, 1)});

  factory _Ex.int(int n) => _Ex({1: _F(n, 1)});
  factory _Ex.frac(int n, int d) => _Ex({1: _F(n, d).reduced()});
  factory _Ex.sqrt(int rad, int den) {
    final pulled = _pullSquare(rad);
    return _Ex({pulled.$2: _F(pulled.$1, den).reduced()});
  }

  static _Ex? fromDouble(double v) {
    if (!v.isFinite) return null;
    const candidates = [1, 2, 3, 5, 6, 7, 10];
    for (final rad in candidates) {
      final scale = v / math.sqrt(rad);
      if ((scale - scale.roundToDouble()).abs() < 1e-8 && scale.abs() < 1000) {
        return _Ex({rad: _F(scale.round(), 1)});
      }
      for (var den = 1; den <= 24; den++) {
        final num = scale * den;
        if ((num - num.roundToDouble()).abs() < 1e-8 && num.abs() < 1000) {
          return _Ex({rad: _F(num.round(), den).reduced()});
        }
      }
    }
    return null;
  }

  bool get isZero => terms.values.every((c) => c.isZero);
  bool get isOne => (this - _Ex.one).isZero;
  bool get isRational =>
      terms.keys.every((rad) => rad == 1 || terms[rad]!.isZero);

  (int, int)? get rational {
    if (!isRational) return null;
    final c = (terms[1] ?? const _F(0, 1)).reduced();
    return (c.n, c.d);
  }

  _Ex operator +(_Ex o) {
    final next = Map<int, _F>.from(terms);
    for (final e in o.terms.entries) {
      next[e.key] = (next[e.key] ?? const _F(0, 1)) + e.value;
    }
    return _Ex(next);
  }

  _Ex operator -(_Ex o) => this + o.negate();

  _Ex operator *(_Ex o) {
    final next = <int, _F>{};
    for (final a in terms.entries) {
      for (final b in o.terms.entries) {
        final pulled = _pullSquare(a.key * b.key);
        final coeff = (a.value * b.value) * _F(pulled.$1, 1);
        next[pulled.$2] = (next[pulled.$2] ?? const _F(0, 1)) + coeff;
      }
    }
    return _Ex(next);
  }

  _Ex operator /(_Ex o) {
    final alive = o.terms.entries.where((e) => !e.value.isZero).toList();
    if (alive.length == 1) {
      final rad = alive.single.key;
      final c = alive.single.value;
      final next = <int, _F>{};
      for (final e in terms.entries) {
        if (e.value.isZero) continue;
        final pulled = _pullSquare(e.key * rad);
        // (p√m) / (q√r) = (p/q) √(m*r) / r
        final coeff = (e.value / c) * _F(pulled.$1, rad);
        next[pulled.$2] = (next[pulled.$2] ?? const _F(0, 1)) + coeff;
      }
      return _Ex(next);
    }
    throw const FormatException('division');
  }

  _Ex negate() => _Ex({for (final e in terms.entries) e.key: e.value.negate()});

  _Ex abs() => isNegative ? negate() : this;

  bool get isNegative {
    final first = terms.entries.where((e) => !e.value.isZero).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (first.isEmpty) return false;
    return first.first.value.n < 0;
  }

  _Ex? sqrtRational() {
    if (!isRational) return null;
    final c = (terms[1] ?? const _F(0, 1)).reduced();
    if (c.n < 0 || c.d == 0) return null;
    final pulled = _pullSquare(c.n * c.d);
    return _Ex({pulled.$2: _F(pulled.$1, c.d).reduced()});
  }

  double? toDouble() {
    var sum = 0.0;
    for (final e in terms.entries) {
      if (e.key < 0) return null;
      sum += e.value.toDouble() * math.sqrt(e.key);
    }
    return sum;
  }

  String get tex {
    final alive = terms.entries.where((e) => !e.value.isZero).toList();
    if (alive.isEmpty) return '0';
    alive.sort((a, b) {
      final sa = a.value.n < 0 ? 0 : 1;
      final sb = b.value.n < 0 ? 0 : 1;
      if (sa != sb) return sa.compareTo(sb);
      return a.key.compareTo(b.key);
    });
    final dens = alive.map((e) => e.value.reduced().d).toList();
    var den = 1;
    for (final d in dens) {
      den = den * d ~/ _gcd(den, d);
    }
    final parts = <String>[];
    for (final e in alive) {
      final f = e.value.reduced();
      final num = f.n * (den ~/ f.d);
      final piece = _radicalPiece(num.abs(), e.key);
      if (parts.isEmpty) {
        parts.add(num < 0 ? '-$piece' : piece);
      } else {
        parts.add(num < 0 ? '-$piece' : '+$piece');
      }
    }
    final body = parts.join();
    if (den == 1) return body;
    return '\\frac{$body}{$den}';
  }
}

String _radicalPiece(int coeff, int rad) {
  if (rad == 1) return '$coeff';
  final root = '\\sqrt{$rad}';
  if (coeff == 1) return root;
  return '$coeff$root';
}

class _Poly {
  final List<_Ex> c;
  const _Poly(this.c);

  static const one = _Poly([_Ex.one]);
  factory _Poly.constTerm(_Ex v) => _Poly([v]);

  int get degree {
    var d = c.length - 1;
    while (d > 0 && c[d].isZero) {
      d--;
    }
    return d;
  }

  _Ex coeff(int i) => i < c.length ? c[i] : _Ex.zero;

  List<_Ex> trimmed() {
    final d = degree;
    return [for (var i = 0; i <= d; i++) coeff(i)];
  }

  _Poly scale(_Ex k) => _Poly([for (final v in c) v * k]);

  _Poly add(_Poly o) {
    final n = math.max(c.length, o.c.length);
    return _Poly([for (var i = 0; i < n; i++) coeff(i) + o.coeff(i)]);
  }

  _Poly mul(_Poly o) {
    final next = List<_Ex>.filled(c.length + o.c.length - 1, _Ex.zero);
    for (var i = 0; i < c.length; i++) {
      for (var j = 0; j < o.c.length; j++) {
        next[i + j] = next[i + j] + c[i] * o.c[j];
      }
    }
    return _Poly(next);
  }

  _Poly pow(int n) {
    var r = _Poly.one;
    for (var i = 0; i < n; i++) {
      r = r.mul(this);
    }
    return r;
  }
}

class _TPoly {
  final Map<(int, int), _Ex> terms;
  const _TPoly(this.terms);

  static const one = _TPoly({(0, 0): _Ex.one});
  factory _TPoly.constTerm(_Ex v) => _TPoly({(0, 0): v});
  factory _TPoly.monomial(int s, int c, _Ex k) => _TPoly({(s, c): k});

  bool get isConstantValue =>
      terms.keys.every((k) => (k.$1 == 0 && k.$2 == 0) || terms[k]!.isZero);

  bool isConstant(int n) => isConstantValue && (constant - _Ex.int(n)).isZero;

  _Ex get constant => terms[(0, 0)] ?? _Ex.zero;

  _TPoly clean() {
    final next = <(int, int), _Ex>{};
    for (final e in terms.entries) {
      if (!e.value.isZero) next[e.key] = e.value;
    }
    return _TPoly(next);
  }

  _TPoly scale(_Ex k) =>
      _TPoly({for (final e in terms.entries) e.key: e.value * k});

  _TPoly add(_TPoly o) {
    final next = Map<(int, int), _Ex>.from(terms);
    for (final e in o.terms.entries) {
      next[e.key] = (next[e.key] ?? _Ex.zero) + e.value;
    }
    return _TPoly(next);
  }

  _TPoly mul(_TPoly o) {
    final next = <(int, int), _Ex>{};
    for (final a in terms.entries) {
      for (final b in o.terms.entries) {
        final key = (a.key.$1 + b.key.$1, a.key.$2 + b.key.$2);
        next[key] = (next[key] ?? _Ex.zero) + (a.value * b.value);
      }
    }
    return _TPoly(next);
  }

  _TPoly elimS2() {
    var cur = this;
    while (cur.terms.keys.any((k) => k.$1 >= 2)) {
      final next = <(int, int), _Ex>{};
      for (final e in cur.terms.entries) {
        if (e.value.isZero) continue;
        if (e.key.$1 < 2) {
          final key = e.key;
          next[key] = (next[key] ?? _Ex.zero) + e.value;
        } else {
          final low = (e.key.$1 - 2, e.key.$2);
          final high = (e.key.$1 - 2, e.key.$2 + 2);
          next[low] = (next[low] ?? _Ex.zero) + e.value;
          next[high] = (next[high] ?? _Ex.zero) + e.value.negate();
        }
      }
      cur = _TPoly(next);
    }
    return cur.clean();
  }

  String? get tex {
    final alive = clean().terms.entries.toList()
      ..sort((a, b) {
        final ap = a.key.$1 + a.key.$2;
        final bp = b.key.$1 + b.key.$2;
        if (ap != bp) return ap.compareTo(bp);
        return a.key.$1.compareTo(b.key.$1);
      });
    if (alive.isEmpty) return '0';
    final parts = <String>[];
    for (final e in alive) {
      final piece = _mono(e.value, e.key.$1, e.key.$2);
      if (piece == null) return null;
      if (parts.isEmpty) {
        parts.add(piece);
      } else if (piece.startsWith('-')) {
        parts.add(piece);
      } else {
        parts.add('+$piece');
      }
    }
    return parts.join();
  }
}

String? _mono(_Ex coeff, int s, int c) {
  if (coeff.isZero) return null;
  final body = StringBuffer();
  if (s > 0) body.write(s == 1 ? r'\sin x' : '\\sin^{$s} x');
  if (c > 0) {
    if (body.isNotEmpty) body.write(' ');
    body.write(c == 1 ? r'\cos x' : '\\cos^{$c} x');
  }
  if (body.isEmpty) return coeff.tex;
  if (coeff.isOne) return body.toString();
  if ((coeff + _Ex.one).isZero) return '-${body.toString()}';
  return '${coeff.tex}${body.toString()}';
}

class _Rat {
  final _TPoly n;
  final _TPoly d;
  const _Rat(this.n, this.d);

  _Rat add(_Rat o) => _Rat(
        n.mul(o.d).add(o.n.mul(d)),
        d.mul(o.d),
      );

  _Rat mul(_Rat o) => _Rat(n.mul(o.n), d.mul(o.d));

  _Rat div(_Rat o) => _Rat(n.mul(o.d), d.mul(o.n));

  _Rat pow(int exp) {
    var r = const _Rat(_TPoly.one, _TPoly.one);
    for (var i = 0; i < exp; i++) {
      r = r.mul(this);
    }
    return r;
  }

  _Rat reduced() => _Rat(n.elimS2(), d.elimS2());

  String? get tex {
    final num = n.clean();
    final den = d.clean();
    if (den.isConstant(1)) return num.tex;
    if (den.isConstant(-1)) return num.scale(_Ex.int(-1)).tex;
    final nt = num.tex;
    final dt = den.tex;
    if (nt == null || dt == null) return null;
    return '\\frac{$nt}{$dt}';
  }
}

sealed class _E {}

class _Num extends _E {
  final _Ex v;
  _Num(this.v);
}

class _Pi extends _E {}

class _Var extends _E {}

class _Neg extends _E {
  final _E a;
  _Neg(this.a);
}

class _Call extends _E {
  final String name;
  final _E arg;
  _Call(this.name, this.arg);
}

class _Bin extends _E {
  final String op;
  final _E a;
  final _E b;
  _Bin(this.op, this.a, this.b);
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  bool get end => i >= s.length;
  String get ch => s[i];

  _E parse() {
    final e = _expr();
    if (!end) throw const FormatException('trailing');
    return e;
  }

  _E _expr() {
    var left = _term();
    while (!end && (ch == '+' || ch == '-')) {
      final op = ch;
      i++;
      left = _Bin(op, left, _term());
    }
    return left;
  }

  _E _term() {
    var left = _unary();
    while (!end) {
      if (ch == '*' || ch == '/') {
        final op = ch;
        i++;
        left = _Bin(op, left, _unary());
      } else if (_startsAtom()) {
        left = _Bin('*', left, _unary());
      } else {
        break;
      }
    }
    return left;
  }

  _E _unary() {
    if (!end && ch == '+') {
      i++;
      return _unary();
    }
    if (!end && ch == '-') {
      i++;
      return _Neg(_unary());
    }
    return _pow();
  }

  _E _pow() {
    final base = _atom();
    if (!end && ch == '^') {
      i++;
      return _Bin('^', base, _unary());
    }
    return base;
  }

  _E _atom() {
    if (end) throw const FormatException('end');
    if (ch == '(') {
      i++;
      final e = _expr();
      if (end || ch != ')') throw const FormatException('paren');
      i++;
      return e;
    }
    if (_isDigit(ch)) return _Num(_Ex.int(_number()));
    if (_isLetter(ch)) {
      final name = _ident();
      if (!end && ch == '(') {
        i++;
        final arg = _expr();
        if (end || ch != ')') throw const FormatException('call');
        i++;
        return _Call(name, arg);
      }
      if (name == 'pi') return _Pi();
      if (name == 'x') return _Var();
      throw const FormatException('name');
    }
    throw const FormatException('atom');
  }

  int _number() {
    final start = i;
    while (!end && _isDigit(ch)) {
      i++;
    }
    return int.parse(s.substring(start, i));
  }

  String _ident() {
    final start = i;
    while (!end && _isLetter(ch)) {
      i++;
    }
    return s.substring(start, i);
  }

  bool _startsAtom() => !end && (_isDigit(ch) || _isLetter(ch) || ch == '(');
  bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
  bool _isLetter(String c) {
    final u = c.codeUnitAt(0);
    return u >= 97 && u <= 122;
  }
}

double? _tryNum(_E e) => _tryExact(e)?.toDouble() ?? _tryPi(e);

double? _tryPi(_E e) {
  switch (e) {
    case _Pi():
      return math.pi;
    case _Num(:final v):
      return v.toDouble();
    case _Neg(:final a):
      final v = _tryPi(a);
      return v == null ? null : -v;
    case _Bin(:final op, :final a, :final b):
      final x = _tryPi(a);
      final y = _tryPi(b);
      if (x == null || y == null) return null;
      return switch (op) {
        '+' => x + y,
        '-' => x - y,
        '*' => x * y,
        '/' => y == 0 ? null : x / y,
        '^' => math.pow(x, y).toDouble(),
        _ => null,
      };
    case _Call(:final name, :final arg):
      final v = _tryPi(arg);
      if (v == null) return null;
      return switch (name) {
        'sqrt' => v < 0 ? null : math.sqrt(v),
        'sin' => math.sin(v),
        'cos' => math.cos(v),
        'tan' => math.tan(v),
        _ => null,
      };
    case _Var():
      return null;
  }
}

_Ex? _tryExact(_E e) {
  switch (e) {
    case _Num(:final v):
      return v;
    case _Neg(:final a):
      return _tryExact(a)?.negate();
    case _Bin(:final op, :final a, :final b):
      final x = _tryExact(a);
      final y = _tryExact(b);
      if (x == null || y == null) return null;
      try {
        return switch (op) {
          '+' => x + y,
          '-' => x - y,
          '*' => x * y,
          '/' => x / y,
          '^' => y.isRational && y.rational!.$2 == 1 && y.rational!.$1 >= 0
              ? _exactPow(x, y.rational!.$1)
              : null,
          _ => null,
        };
      } on FormatException {
        return null;
      }
    case _Call(:final name, :final arg):
      if (name != 'sqrt') return null;
      final v = _tryExact(arg);
      return v?.sqrtRational();
    case _Pi() || _Var():
      return null;
  }
}

_Ex _exactPow(_Ex base, int exp) {
  var r = _Ex.one;
  for (var i = 0; i < exp; i++) {
    r = r * base;
  }
  return r;
}
