import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

import '../utils/math_input.dart';
import '../utils/rational.dart';
import '../utils/trig_solver.dart';
import '../widgets/global_calculus_keyboard.dart';

class TrigApplicationsScreen extends StatefulWidget {
  const TrigApplicationsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<TrigApplicationsScreen> createState() => _TrigApplicationsScreenState();
}

class _TrigApplicationsScreenState extends State<TrigApplicationsScreen> {
  int _mode =
      0; // 0 eval, 1 graph, 2 identities, 3 equations, 4 applications, 5 solver

  final _angleCtrl = seedMath('-5pi/4');
  final _ampCtrl = seedMath('-5');
  final _periodCtrl = seedMath('4pi');
  final _phaseCtrl = seedMath('2pi/3');
  final _vertCtrl = seedMath('6');
  final _exprCtrl = seedMath('sin^4 x');
  final _eqCtrl = seedMath('tan^3 x = tan x');
  final _aCtrl = seedMath('13.8');
  final _bCtrl = seedMath('5.55');
  final _betaCtrl = seedMath('22.6');
  final _areaSide1Ctrl = seedMath('');
  final _areaSide2Ctrl = seedMath('');
  final _areaAngleCtrl = seedMath('');
  final _rightCtrl = TextEditingController();
  final _toolCtrl = seedMath('');

  String _output = 'Choose a mode and enter values.';

  double? _parseNum(String raw) {
    var s = raw.trim().toLowerCase().replaceAll(' ', '').replaceAll('*', '');
    if (s.isEmpty) return null;
    var sign = 1.0;
    if (s.startsWith('+')) {
      s = s.substring(1);
    } else if (s.startsWith('-')) {
      sign = -1;
      s = s.substring(1);
    }
    if (s.contains('pi')) {
      final parts = s.split('pi');
      if (parts.length != 2) return null;
      final coef = parts[0].isEmpty ? 1.0 : _plain(parts[0]);
      if (coef == null) return null;
      final tail = parts[1];
      if (tail.isEmpty) return sign * coef * math.pi;
      if (!tail.startsWith('/')) return null;
      final den = _plain(tail.substring(1));
      if (den == null || den.abs() < 1e-12) return null;
      return sign * coef * math.pi / den;
    }
    final n = _plain(s);
    if (n == null) return null;
    return sign * n;
  }

  double? _plain(String s) {
    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length != 2) return null;
      final n = double.tryParse(parts[0]);
      final d = double.tryParse(parts[1]);
      if (n == null || d == null || d.abs() < 1e-12) return null;
      return n / d;
    }
    return double.tryParse(s);
  }

  String _fmt(double v) {
    if (!v.isFinite) return r'\text{undefined}';
    if (v.abs() < 1e-10) return '0';
    if ((v - v.roundToDouble()).abs() < 1e-6) return v.round().toString();
    final r = Rational.fromDouble(v.abs(), maxDen: 1000);
    final sign = v < 0 ? '-' : '';
    if (r.den != 1 && ((r.num / r.den) - v.abs()).abs() < 1e-6) {
      return '$sign\\frac{${r.num}}{${r.den}}';
    }
    return rationalTex(v);
  }

  String _fmtRad(double rad) => _asPiTex(rad) ?? _fmt(rad);

  /// A value that is a simple multiple of π, such as `4\pi` or `\frac{2\pi}{7}`.
  /// A plain measure such as 7 minutes is not a multiple of π and returns null.
  String? _asPiTex(double value) {
    if (!value.isFinite) return null;
    if (value.abs() < 1e-10) return '0';
    final ratio = value / math.pi;
    if ((ratio - ratio.roundToDouble()).abs() < 1e-8) {
      final n = ratio.round();
      if (n == 1) return r'\pi';
      if (n == -1) return r'-\pi';
      return '$n\\pi';
    }
    final r = Rational.fromDouble(ratio.abs(), maxDen: 48);
    if (((r.num / r.den) - ratio.abs()).abs() > 1e-9) return null;
    final sign = ratio < 0 ? '-' : '';
    if (r.den == 1) return r.num == 1 ? '$sign\\pi' : '$sign${r.num}\\pi';
    return '$sign\\frac{${r.num}\\pi}{${r.den}}';
  }

  int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  String _aligned(List<String> lines) {
    final body = lines.map((line) => '& $line').join(r' \\ ');
    return 'LATEX:\\begin{aligned}$body\\end{aligned}';
  }

  List<String> _evaluate() {
    final angle = _parseNum(_angleCtrl.text);
    if (angle == null) {
      return [r'\text{Enter an angle such as } -5\pi/4 \text{ or } \pi/6.'];
    }
    final shown = _fmtRad(angle);
    final reduced = _reduce(angle);
    final sinExact = _exactTrig(reduced, 'sin');
    final cosExact = _exactTrig(reduced, 'cos');
    final tanExact = _exactTrig(reduced, 'tan');
    final lines = <String>[
      r'\text{Angle: } ' + shown,
    ];
    if ((_fmtRad(reduced) != shown) && (reduced - angle).abs() > 1e-6) {
      lines.add(r'\text{Coterminal angle in } [0, 2\pi): ' + _fmtRad(reduced));
    }
    final sinShown = sinExact ?? rationalTex(math.sin(angle));
    final cosShown = cosExact ?? rationalTex(math.cos(angle));
    final tanShown = tanExact ?? _numericTan(angle);
    lines.add(r'\sin\left(' + shown + r'\right) = ' + sinShown);
    lines.add(r'\cos\left(' + shown + r'\right) = ' + cosShown);
    lines.add(r'\tan\left(' + shown + r'\right) = ' + tanShown);
    lines.add(r'\textbf{Answer: } ' + sinShown);
    return lines;
  }

  String _numericTan(double angle) {
    final value = math.tan(angle);
    if (!value.isFinite || value.abs() > 1e6) return r'\text{undefined}';
    return rationalTex(value);
  }

  double _reduce(double rad) {
    final turn = 2 * math.pi;
    var x = rad % turn;
    if (x < 0) x += turn;
    if ((x - turn).abs() < 1e-8) return 0;
    return x;
  }

  String _signedBody(String body, bool negative) {
    if (!negative || body == '0') return body;
    return '-$body';
  }

  /// Exact sin, cos, or tan at multiples of π/12. Cosine is sine shifted by
  /// π/2. Tangent is exact on the usual π/6 and π/4 grid, and undefined at
  /// odd multiples of π/2.
  String? _exactTrig(double reduced, String func) {
    const names = <String>[
      '0',
      r'\frac{\sqrt{6}-\sqrt{2}}{4}',
      r'\frac{1}{2}',
      r'\frac{\sqrt{2}}{2}',
      r'\frac{\sqrt{3}}{2}',
      r'\frac{\sqrt{6}+\sqrt{2}}{4}',
      '1',
    ];
    const ref = <int>[
      0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1, //
      0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1,
    ];
    const neg = <bool>[
      false, false, false, false, false, false, false, false, //
      false, false, false, false, false, true, true, true, //
      true, true, true, true, true, true, true, true,
    ];
    for (var k = 0; k < 24; k++) {
      final target = k * math.pi / 12;
      if ((reduced - target).abs() > 1e-6) continue;
      if (func == 'sin') {
        return _signedBody(names[ref[k]], neg[k]);
      }
      if (func == 'cos') {
        final cosK = (k + 6) % 24;
        return _signedBody(names[ref[cosK]], neg[cosK]);
      }
      if (func == 'tan') {
        if (k % 12 == 6) return r'\text{undefined}';
        return _exactTan(reduced);
      }
    }
    return null;
  }

  String? _exactTan(double reduced) {
    final exact = math.tan(reduced);
    if (!exact.isFinite || exact.abs() > 1e6) return r'\text{undefined}';
    if (exact.abs() < 1e-8) return '0';
    if ((exact - 1).abs() < 1e-8) return '1';
    if ((exact + 1).abs() < 1e-8) return '-1';
    if ((exact - math.sqrt(3)).abs() < 1e-8) return r'\sqrt{3}';
    if ((exact + math.sqrt(3)).abs() < 1e-8) return r'-\sqrt{3}';
    final third = 1 / math.sqrt(3);
    if ((exact - third).abs() < 1e-8) return r'\frac{\sqrt{3}}{3}';
    if ((exact + third).abs() < 1e-8) return r'-\frac{\sqrt{3}}{3}';
    return null;
  }

  List<String> _graph() {
    final amp = _parseNum(_ampCtrl.text);
    final period = _parseNum(_periodCtrl.text);
    final phase = _parseNum(_phaseCtrl.text);
    final vert = _parseNum(_vertCtrl.text);
    if (amp == null || period == null || phase == null || vert == null) {
      return [
        r'\text{Enter the amplitude, period, phase, and vertical shift. } \pi \text{ forms such as } 4\pi \text{ are allowed.}'
      ];
    }
    if (period.abs() < 1e-12) {
      return [r'\text{The period cannot be } 0.'];
    }
    final b = (2 * math.pi) / period;
    final shift = -phase / b;
    final ampSign = amp < 0 ? ' - ' : (vert.abs() < 1e-12 ? '' : ' + ');
    final phaseSign = phase < 0 ? ' - ' : ' + ';
    final inside = (_asPiTex(b) ?? _fmt(b)) +
        'x' +
        (phase.abs() < 1e-10 ? '' : phaseSign + _fmtRad(phase.abs()));
    final head = vert.abs() < 1e-12 ? '' : _fmt(vert);
    final lines = <String>[
      'y = ' +
          head +
          ampSign +
          _fmt(amp.abs()) +
          r'\cos\left(' +
          inside +
          r'\right)',
      r'\text{Amplitude: } ' + _fmt(amp.abs()),
      r'\text{Period: } ' + _fmtRad(period),
      r'\text{Phase shift: } ' +
          _fmtRad(shift.abs()) +
          r' \text{ ' +
          (shift < 0 ? 'left' : 'right') +
          '}',
      r'\text{Vertical shift: } ' +
          _fmt(vert.abs()) +
          r' \text{ ' +
          (vert >= 0 ? 'up' : 'down') +
          '}',
      r'\text{Midline: } y = ' + _fmt(vert),
    ];
    return lines;
  }

  List<String> _identities() {
    final expr = _exprCtrl.text
        .toLowerCase()
        .replaceAll(' ', '')
        .replaceAllMapped(RegExp(r'\^\(([^()]*)\)'), (m) => '^${m[1]}');
    if (!expr.contains('sin^4') && !expr.contains('sin4')) {
      return [
        r'\text{This mode rewrites } \sin^{4} x \text{ with double-angle identities.}'
      ];
    }
    return [
      r'\sin^{4} x = (\sin^{2} x)^{2}',
      r'\sin^{2} x = \frac{1 - \cos 2x}{2}',
      r'\sin^{4} x = \left(\frac{1 - \cos 2x}{2}\right)^{2}',
      r'= \frac{1 - 2\cos 2x + \cos^{2} 2x}{4}',
      r'= \frac{1}{4} - \frac{1}{2}\cos 2x + \frac{1}{4}\left(\frac{1 + \cos 4x}{2}\right)',
      r'\textbf{Answer: } \frac{3}{8} - \frac{1}{2}\cos 2x + \frac{1}{8}\cos 4x',
    ];
  }

  List<String> _equations() {
    // Parentheses and stars disappear so tan(x)^3 and tan^3*x both match.
    final eq = _eqCtrl.text
        .toLowerCase()
        .replaceAll(' ', '')
        .replaceAll('(', '')
        .replaceAll(')', '')
        .replaceAll('*', '');
    final tanCube = eq.contains('tanx^3') ||
        eq.contains('tan^3x') ||
        (eq.contains('tan^3') && eq.contains('tanx'));
    if (tanCube) {
      return [
        r'\tan^{3} x = \tan x',
        r'\tan^{3} x - \tan x = 0',
        r'\tan x(\tan^{2} x - 1) = 0',
        r'\tan x = 0 \quad \text{or} \quad \tan x = \pm 1',
        r'\text{On } [0, 2\pi), \text{ excluding where tangent is undefined:}',
        r'\textbf{Answer: } x = 0, \frac{\pi}{4}, \frac{3\pi}{4}, \pi, \frac{5\pi}{4}, \frac{7\pi}{4}',
      ];
    }
    final sinSquare = eq.contains('sinx^2') ||
        eq.contains('sin^2x') ||
        (eq.contains('sin^2') && eq.contains('sinx'));
    if (sinSquare) {
      return [
        r'\sin^{2} x = \sin x',
        r'\sin x(\sin x - 1) = 0',
        r'\sin x = 0 \quad \text{or} \quad \sin x = 1',
        r'\text{On } [0, 2\pi):',
        r'\textbf{Answer: } x = 0, \frac{\pi}{2}, \pi',
      ];
    }
    return [
      r'\text{Supported equations: } \tan^{3} x = \tan x \text{ and } \sin^{2} x = \sin x.'
    ];
  }

  String _ratio(int n, int d) {
    if (d == 0) return r'\text{undefined}';
    if (d < 0) {
      n = -n;
      d = -d;
    }
    final g = n == 0 ? 1 : _gcd(n.abs(), d);
    n ~/= g;
    d ~/= g;
    if (d == 1) return '$n';
    final sign = n < 0 ? '-' : '';
    return '$sign\\frac{${n.abs()}}{$d}';
  }

  int? _whole(double v) {
    if ((v - v.roundToDouble()).abs() > 1e-8) return null;
    return v.round();
  }

  /// School rounding to [places] decimals. Trailing zeros are dropped.
  String _decimals(double v, int places) {
    if (!v.isFinite) return r'\text{undefined}';
    var factor = 1.0;
    for (var i = 0; i < places; i++) {
      factor *= 10;
    }
    final n = (v * factor).round();
    final neg = n < 0;
    final abs = n.abs();
    final scale = factor.round();
    final whole = abs ~/ scale;
    var frac = (abs % scale).toString().padLeft(places, '0');
    while (frac.endsWith('0')) {
      frac = frac.substring(0, frac.length - 1);
    }
    final sign = neg ? '-' : '';
    if (frac.isEmpty) return '$sign$whole';
    return '$sign$whole.$frac';
  }

  String _numTex(double v) {
    if (!v.isFinite) return r'\text{undefined}';
    if ((v - v.roundToDouble()).abs() < 1e-9) return v.round().toString();
    final s = v.toString();
    if (s.contains('e') || s.length > 12) return _decimals(v, 4);
    return s;
  }

  double _sideFromAngle(double knownSide, double knownDeg, double targetDeg) {
    final sinKnown = math.sin(knownDeg * math.pi / 180);
    if (sinKnown.abs() < 1e-12) return double.nan;
    return knownSide * math.sin(targetDeg * math.pi / 180) / sinKnown;
  }

  int? _otherLeg(int hyp, int known) {
    final diff = hyp * hyp - known * known;
    if (diff <= 0) return null;
    final root = math.sqrt(diff).round();
    if (root * root != diff) return null;
    return root;
  }

  List<String> _sixFunctions(String who, int opposite, int adjacent, int hyp) {
    return [
      r'\text{' + who + '}',
      r'\sin = ' +
          _ratio(opposite, hyp) +
          r'\quad \csc = ' +
          _ratio(hyp, opposite),
      r'\cos = ' +
          _ratio(adjacent, hyp) +
          r'\quad \sec = ' +
          _ratio(hyp, adjacent),
      r'\tan = ' +
          _ratio(opposite, adjacent) +
          r'\quad \cot = ' +
          _ratio(adjacent, opposite),
    ];
  }

  List<String>? _rightTriangle(int? opposite, int? adjacent, int? hypotenuse) {
    if (hypotenuse == null) {
      if (opposite == null || adjacent == null) return null;
      final sum = opposite * opposite + adjacent * adjacent;
      final root = math.sqrt(sum).round();
      if (root * root != sum) return null;
      hypotenuse = root;
    } else if (opposite == null) {
      if (adjacent == null) return null;
      opposite = _otherLeg(hypotenuse, adjacent);
      if (opposite == null) return null;
    } else if (adjacent == null) {
      adjacent = _otherLeg(hypotenuse, opposite);
      if (adjacent == null) return null;
    }
    return [
      r'\text{Right triangle. Opposite } ' +
          '$opposite' +
          r'\text{, adjacent } ' +
          '$adjacent' +
          r'\text{, hypotenuse } ' +
          '$hypotenuse' +
          '.',
      ..._sixFunctions(
        'Six functions of the labeled angle:',
        opposite,
        adjacent,
        hypotenuse,
      ),
    ];
  }

  List<String>? _rightFromWords(String raw) {
    final text = raw.trim().toLowerCase();
    if (text.isEmpty) return null;
    final matches = RegExp(
      r'(adjacent|adj|opposite|opp|hypotenuse|hyp)\s*[:=]?\s*(\d+)',
    ).allMatches(text);
    int? opposite, adjacent, hypotenuse;
    for (final match in matches) {
      final name = match.group(1)!;
      final value = int.parse(match.group(2)!);
      if (name.startsWith('adj')) {
        adjacent = value;
      } else if (name.startsWith('opp')) {
        opposite = value;
      } else {
        hypotenuse = value;
      }
    }
    if (opposite == null && adjacent == null && hypotenuse == null) {
      return [
        r'\text{Name the sides, for example: adjacent 15, hypotenuse 17.}'
      ];
    }
    final solved = _rightTriangle(opposite, adjacent, hypotenuse);
    if (solved == null) {
      return [
        r'\text{Those sides do not make a right triangle with a whole-number third side.}'
      ];
    }
    return solved;
  }

  List<String>? _sasArea() {
    final raw1 = _areaSide1Ctrl.text.trim();
    final raw2 = _areaSide2Ctrl.text.trim();
    final rawAngle = _areaAngleCtrl.text.trim();
    if (raw1.isEmpty && raw2.isEmpty && rawAngle.isEmpty) return null;
    final side1 = _parseNum(raw1);
    final side2 = _parseNum(raw2);
    final included = _parseNum(rawAngle);
    if (side1 == null || side2 == null || included == null) {
      return [
        r'\text{For the area, enter both enclosing sides and the included angle in degrees.}'
      ];
    }
    if (side1 <= 0 || side2 <= 0) {
      return [r'\text{Area sides must be positive.}'];
    }
    if (included <= 0 || included >= 180) {
      return [
        r'\text{The included angle must be strictly between 0 and 180 degrees.}'
      ];
    }
    final area = 0.5 * side1 * side2 * math.sin(included * math.pi / 180);
    return [
      r'A = \frac{1}{2}(' +
          _numTex(side1) +
          ')(' +
          _numTex(side2) +
          r')\sin ' +
          _numTex(included) +
          r'^\circ',
      r'A \approx ' + _decimals(area, 2),
      r'\textbf{Answer: } ' + area.round().toString(),
    ];
  }

  List<String> _lawOfSines() {
    final a = _parseNum(_aCtrl.text);
    final b = _parseNum(_bCtrl.text);
    final beta = _parseNum(_betaCtrl.text);
    if (a == null || b == null || beta == null) {
      return [
        r'\text{Enter side } a, \text{ side } b, \text{ and angle } \beta \text{ in degrees.}'
      ];
    }
    if (a <= 0 || b <= 0) return [r'\text{Sides must be positive.}'];
    if ((beta - 90).abs() < 1e-6) {
      final ai = _whole(a);
      final bi = _whole(b);
      if (ai != null && bi != null) {
        final right = _rightTriangle(ai, null, bi);
        if (right != null) {
          return [
            r'\text{Angle } \beta = 90^\circ\text{, so side } b \text{ is the hypotenuse and side } a \text{ is opposite } \alpha.',
            ...right,
          ];
        }
      }
    }
    final betaRad = beta * math.pi / 180;
    if (math.sin(betaRad).abs() < 1e-12) {
      return [
        r'\text{Angle } \beta \text{ cannot be 0 or 180 degrees for the law of sines.}'
      ];
    }
    final sinAlpha = (a * math.sin(betaRad)) / b;
    final lines = <String>[
      r'a = ' +
          _numTex(a) +
          r', \quad b = ' +
          _numTex(b) +
          r', \quad \beta = ' +
          _numTex(beta) +
          r'^\circ',
      r'\frac{a}{\sin \alpha} = \frac{b}{\sin \beta} = \frac{c}{\sin \gamma}',
      r'\sin \alpha = ' + _decimals(sinAlpha, 4),
    ];
    if (sinAlpha > 1 + 1e-8) {
      lines.add(
          r'\textbf{No solution. The sine of } \alpha \text{ would be greater than } 1.');
      return lines;
    }
    if (sinAlpha < -1e-8) {
      lines.add(
          r'\textbf{No solution. The sine of } \alpha \text{ would be negative for these sides.}');
      return lines;
    }
    final alpha1 = math.asin(sinAlpha.clamp(0, 1)) * 180 / math.pi;
    final alpha2 = 180 - alpha1;
    final gamma1 = 180 - beta - alpha1;
    final gamma2 = 180 - beta - alpha2;
    if (gamma1 <= 0.05) {
      lines.add(
          r'\textbf{No triangle. The angles would not add to } 180^\circ.');
      return lines;
    }
    final c1 = _sideFromAngle(b, beta, gamma1);
    lines.add(
      r'\alpha_1 = ' +
          _decimals(alpha1, 1) +
          r'^\circ, \quad \gamma_1 = ' +
          _decimals(gamma1, 1) +
          r'^\circ, \quad c_1 = ' +
          _decimals(c1, 1),
    );
    if (gamma2 > 0.05 && (alpha2 - alpha1).abs() > 0.05) {
      final c2 = _sideFromAngle(b, beta, gamma2);
      lines.add(
        r'\alpha_2 = ' +
            _decimals(alpha2, 1) +
            r'^\circ, \quad \gamma_2 = ' +
            _decimals(gamma2, 1) +
            r'^\circ, \quad c_2 = ' +
            _decimals(c2, 1),
      );
      lines.add(r'\textbf{Ambiguous case: two possible triangles}');
    } else {
      lines.add(r'\textbf{One triangle}');
    }
    return lines;
  }

  List<String> _applications() {
    final typed = _rightFromWords(_rightCtrl.text);
    if (typed != null) return typed;
    final area = _sasArea();
    if (area != null) return area;
    return _lawOfSines();
  }

  void _solve() {
    late List<String> lines;
    try {
      lines = switch (_mode) {
        0 => _evaluate(),
        1 => _graph(),
        2 => _identities(),
        3 => _equations(),
        4 => _applications(),
        _ => solveTrigProblem(_toolCtrl.text),
      };
    } on Exception catch (e) {
      lines = [r'\text{Error: } ' + e.toString()];
    }
    setState(() => _output = _aligned(lines));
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

  Widget _words(TextEditingController ctrl, String label, {String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: ctrl,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _solve(),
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
              ButtonSegment(value: 0, label: Text('Evaluating')),
              ButtonSegment(value: 1, label: Text('Graphing')),
              ButtonSegment(value: 2, label: Text('Identities')),
              ButtonSegment(value: 3, label: Text('Equations')),
              ButtonSegment(value: 4, label: Text('Applications')),
              ButtonSegment(value: 5, label: Text('Solver')),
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
              if (_mode == 0) ...[
                _field(_angleCtrl, 'Angle (e.g., -5pi/4)'),
              ] else if (_mode == 1) ...[
                _field(_ampCtrl, 'Amplitude coefficient'),
                _field(_periodCtrl, 'Period (e.g., 4pi)'),
                _field(_phaseCtrl, 'Phase shift (e.g., 2pi/3)'),
                _field(_vertCtrl, 'Vertical shift'),
              ] else if (_mode == 2) ...[
                _field(_exprCtrl, 'Expression to simplify'),
              ] else if (_mode == 3) ...[
                _field(_eqCtrl, 'Equation to solve'),
              ] else if (_mode == 5) ...[
                _field(
                  _toolCtrl,
                  'Problem',
                  hint: 'sin^-1(-sqrt(2)/2)',
                ),
                const Text(
                  'Inverse values, compositions, equations on [0, 2π), '
                  'identities, tan=12/5, Q3, cos(3pi/4-pi/3), '
                  'and (-7i-4j) dot (3i-5j). '
                  'Also 15(cos(7pi/6)+i sin(7pi/6))/10(cos(pi/3)+i sin(pi/3)), '
                  'r=1+2cos x, and r=-10sec x.',
                ),
              ] else ...[
                _words(
                  _rightCtrl,
                  'Right triangle, as written',
                  hint: 'adjacent 15, hypotenuse 17',
                ),
                _field(_aCtrl, 'Side a (opposite α)'),
                _field(_bCtrl, 'Side b (opposite β)'),
                _field(_betaCtrl, 'Angle β (degrees)'),
                const Text(
                  'Leave the area boxes empty for the law of sines. '
                  'Side c is printed for each triangle. '
                  'For A = (1/2)·side·side·sin(included angle), '
                  'fill all three area boxes, for example 32, 25, and 127.',
                ),
                _field(_areaSide1Ctrl, 'Area side'),
                _field(_areaSide2Ctrl, 'Other area side'),
                _field(_areaAngleCtrl, 'Included angle (degrees)'),
              ],
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _solve, child: const Text('Solve')),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: Colors.grey.shade100,
                child: _output.startsWith('LATEX:')
                    ? Math(_output.substring(6),
                        displayMode: true, fontSize: 15)
                    : Text(_output,
                        style: const TextStyle(fontSize: 15, height: 1.5)),
              ),
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Trig Applications & Identities')),
      body: body,
    );
  }

  @override
  void dispose() {
    for (final c in [
      _angleCtrl,
      _ampCtrl,
      _periodCtrl,
      _phaseCtrl,
      _vertCtrl,
      _exprCtrl,
      _eqCtrl,
      _aCtrl,
      _bCtrl,
      _betaCtrl,
      _areaSide1Ctrl,
      _areaSide2Ctrl,
      _areaAngleCtrl,
      _rightCtrl,
      _toolCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }
}
