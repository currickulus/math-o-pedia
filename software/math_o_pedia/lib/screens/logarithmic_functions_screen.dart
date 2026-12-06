import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

import '../utils/math_input.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import '../widgets/graph_pinch_zoom.dart';

class LogarithmicFunctionsScreen extends StatefulWidget {
  const LogarithmicFunctionsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<LogarithmicFunctionsScreen> createState() =>
      _LogarithmicFunctionsScreenState();
}

class _LogarithmicFunctionsScreenState
    extends State<LogarithmicFunctionsScreen> {
  int _mode =
      0; // 0=Convert, 1=Evaluate, 2=Graph Props, 3=Transforms, 4=Properties

  // Convert ln y = c
  final _lnYCtrl = seedMath('-7');

  // Evaluate
  final _evalBaseCtrl = seedMath('e');
  final _evalArgCtrl = seedMath('1/sqrt(e^2)');

  // Graph Props
  final _graphBaseCtrl = seedMath('1/4');

  // Transforms: f(x) = log_b(x), g(x) = a*log_b(x-h)+k
  final _tBaseCtrl = seedMath('1/3');
  final _tACtrl = seedMath('-1/2');
  final _tHCtrl = seedMath('3');
  final _tKCtrl = seedMath('-4');

  // Properties (condense example)
  final _propExprCtrl = seedMath('8log_7(x) + log_7(13) - 6log_7(y+4)');

  List<FlSpot> _spots = [];
  double _minX = 0.1, _maxX = 16, _yMin = -4, _yMax = 4;
  String _output = 'Choose a mode and enter values.';

  double? _parseNum(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty) return null;
    if (s == 'e') return math.e;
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

  String _fmt(double v, {int decimals = 4}) {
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

  bool _badBase(double b) => b <= 0 || (b - 1).abs() < 1e-9;

  bool _isE(String raw, double b) =>
      raw.trim().toLowerCase() == 'e' || (b - math.e).abs() < 1e-8;

  String _logOf(String baseRaw, double base, String arg) {
    if (_isE(baseRaw, base)) return r'\ln\left(' + arg + r'\right)';
    final shown = _fmt(base);
    if (RegExp(r'^[0-9]+$').hasMatch(shown)) {
      return r'\log_' + shown + r'\left(' + arg + r'\right)';
    }
    return r'\log_{' + shown + r'}\left(' + arg + r'\right)';
  }

  List<String> _convert() {
    final c = _parseNum(_lnYCtrl.text);
    if (c == null)
      return [r'\text{Enter the constant } c \text{ in } \ln y = c.'];
    final exp = 'e^{' + _fmt(c) + '}';
    return [
      r'\ln y = ' + _fmt(c),
      'y = ' + exp,
      r'\textbf{Exponential form: } y = ' + exp,
    ];
  }

  List<String> _evaluate() {
    final baseRaw = _evalBaseCtrl.text.trim();
    final base = _parseNum(baseRaw);
    if (base == null || _badBase(base)) {
      return [r'\text{The base must be positive and not equal to } 1.'];
    }
    final _Node ast;
    try {
      ast = _Parser(_evalArgCtrl.text).parse();
    } on FormatException {
      return [
        r'\text{Could not read the argument. Example: } 1/\mathrm{sqrt}(e^{2})'
      ];
    }
    final sym = ast.eval();
    final head = _logOf(baseRaw, base, ast.tex());
    if (!sym.numeric.isFinite || sym.numeric <= 0) {
      return [
        head,
        r'\text{Undefined. A real logarithm needs a positive argument.}',
      ];
    }

    final lines = <String>[head];
    if (sym.exact && sym.coeff! > 0) {
      final simple = _symTex(sym);
      if (simple != ast.tex()) {
        lines.add('= ' + _logOf(baseRaw, base, simple));
      }
      final value = _isE(baseRaw, base)
          ? _lnOfExact(sym)
          : math.log(sym.numeric) / math.log(base);
      if (!_isE(baseRaw, base)) {
        lines.add(
          r'= \frac{\ln\left(' +
              simple +
              r'\right)}{\ln\left(' +
              (_isE(baseRaw, base) ? 'e' : _fmt(base)) +
              r'\right)}',
        );
      } else if ((sym.coeff! - 1).abs() >= 1e-9) {
        lines.add(r'= \ln ' + _fmt(sym.coeff!) + ' + ' + _fmt(sym.exp!));
      }
      lines.add(r'\textbf{Answer: } ' + _fmt(value));
      return lines;
    }

    final value = math.log(sym.numeric) / math.log(base);
    lines.add(
      r'= \frac{\ln ' +
          _fmt(sym.numeric) +
          r'}{\ln ' +
          _fmt(base) +
          '} = ' +
          _fmt(value),
    );
    lines.add(r'\textbf{Answer: } ' + _fmt(value));
    return lines;
  }

  double _lnOfExact(_Sym sym) {
    if ((sym.coeff! - 1).abs() < 1e-9) return sym.exp!;
    return math.log(sym.coeff!) + sym.exp!;
  }

  String _symTex(_Sym sym) {
    final c = sym.coeff!;
    final k = sym.exp!;
    if (k.abs() < 1e-9) return _fmt(c);
    final ePart = (k - 1).abs() < 1e-9 ? 'e' : 'e^{' + _fmt(k) + '}';
    if ((c - 1).abs() < 1e-9) return ePart;
    if ((c + 1).abs() < 1e-9) return '-' + ePart;
    return _fmt(c) + ePart;
  }

  ({List<String> lines, List<FlSpot> spots, double yMin, double yMax})
      _graph() {
    final b = _parseNum(_graphBaseCtrl.text);
    if (b == null || _badBase(b)) {
      return (
        lines: [r'\text{The base must be positive and not equal to } 1.'],
        spots: <FlSpot>[],
        yMin: _yMin,
        yMax: _yMax,
      );
    }
    final increasing = b > 1;
    final lines = <String>[
      'f(x) = ' + _logOf(_graphBaseCtrl.text, b, 'x'),
      r'\text{Increasing: } \text{' +
          (increasing ? 'yes' : 'no (decreasing)') +
          '}',
      r'\text{Domain: } (0, \infty)',
      r'\text{Range: } (-\infty, \infty)',
      r'\text{Vertical asymptote: } x = 0',
      r'\text{x-intercept: } (1, 0)',
    ];
    final spots = <FlSpot>[];
    for (double x = 0.1; x <= 16.01; x += 0.2) {
      final y = math.log(x) / math.log(b);
      if (y.isFinite && y.abs() < 10) spots.add(FlSpot(x, y));
    }
    return (lines: lines, spots: spots, yMin: -4, yMax: 4);
  }

  List<String> _transforms() {
    final b = _parseNum(_tBaseCtrl.text);
    final a = _parseNum(_tACtrl.text);
    final h = _parseNum(_tHCtrl.text);
    final k = _parseNum(_tKCtrl.text);
    if (b == null || a == null || h == null || k == null) {
      return [
        r'\text{Enter a number for the base and each shift. Fractions such as } 1/3 \text{ are allowed.}'
      ];
    }
    if (_badBase(b)) {
      return [r'\text{The base must be positive and not equal to } 1.'];
    }

    final inside = h.abs() < 1e-9
        ? 'x'
        : (h > 0 ? 'x - ' + _fmt(h) : 'x + ' + _fmt(h.abs()));
    final buf = StringBuffer(_fmt(a) + _logOf(_tBaseCtrl.text, b, inside));
    if (k > 1e-9) {
      buf.write(' + ' + _fmt(k));
    } else if (k < -1e-9) {
      buf.write(' - ' + _fmt(k.abs()));
    }

    final lines = <String>[
      'f(x) = ' + _logOf(_tBaseCtrl.text, b, 'x'),
      'g(x) = ' + buf.toString(),
      r'\text{Transformations:}',
    ];
    if (a < 0) lines.add(r'\bullet \text{ Reflection over the x-axis}');
    if ((a.abs() - 1).abs() > 1e-9) {
      lines.add(
          r'\bullet \text{ Vertical stretch/compression by } ' + _fmt(a.abs()));
    }
    if (h.abs() > 1e-9) {
      lines.add(
        r'\bullet \text{ Horizontal shift } ' +
            _fmt(h.abs()) +
            r' \text{ units } ' +
            (h > 0 ? r'\text{right}' : r'\text{left}'),
      );
    }
    if (k.abs() > 1e-9) {
      lines.add(
        r'\bullet \text{ Vertical shift } ' +
            _fmt(k.abs()) +
            r' \text{ units } ' +
            (k > 0 ? r'\text{up}' : r'\text{down}'),
      );
    }
    if (lines.length == 3) {
      lines.add(r'\bullet \text{ None. } g \text{ is the same graph as } f.');
    }
    return lines;
  }

  List<String> _properties() {
    try {
      final terms = _LogScanner(_propExprCtrl.text).parse();
      return _condense(terms);
    } on FormatException {
      return [
        r'\text{Could not read that expression. Use terms such as }',
        r'8\log_{7}(x) + \log_{7}(13) - 6\log_{7}(y+4)',
      ];
    }
  }

  List<String> _condense(List<_LogTerm> terms) {
    final byBase = <String, List<_LogTerm>>{};
    for (final term in terms) {
      byBase.putIfAbsent(term.base, () => []).add(term);
    }

    String powered(String arg, double mag) {
      final body = _argNeedsParens(arg) ? '(' + arg + ')' : arg;
      if ((mag - 1).abs() < 1e-9) return body;
      final exp = _fmt(mag);
      if (RegExp(r'^[0-9]$').hasMatch(exp)) return body + '^' + exp;
      return body + '^{' + exp + '}';
    }

    String joinFactors(List<String> factors) {
      if (factors.isEmpty) return '1';
      final consts = factors.where((f) => RegExp(r'^[0-9]').hasMatch(f));
      final rest = factors.where((f) => !RegExp(r'^[0-9]').hasMatch(f));
      return [...consts, ...rest].join();
    }

    String condensedArg(List<_LogTerm> group) {
      final numerator = <String>[];
      final denominator = <String>[];
      for (final term in group) {
        if (term.coef.abs() < 1e-12) continue;
        final piece = powered(term.arg, term.coef.abs());
        if (term.coef > 0) {
          numerator.add(piece);
        } else {
          denominator.add(piece);
        }
      }
      if (denominator.isEmpty) return joinFactors(numerator);
      if (numerator.isEmpty)
        return r'\frac{1}{' + joinFactors(denominator) + '}';
      return r'\frac{' +
          joinFactors(numerator) +
          '}{' +
          joinFactors(denominator) +
          '}';
    }

    final original =
        terms.map((t) => t.tex()).join(' + ').replaceAll('+ -', '- ');
    final poweredLine = terms
        .map((t) {
          final body = _logPiece(t.base, powered(t.arg, t.coef.abs()));
          if (t.coef < 0) return '-' + body;
          return body;
        })
        .join(' + ')
        .replaceAll('+ -', '- ');

    final condensedParts = <String>[];
    byBase.forEach((base, group) {
      final nonzero = group.where((t) => t.coef.abs() >= 1e-12).toList();
      if (nonzero.isEmpty) return;
      condensedParts.add(_logPiece(base, condensedArg(nonzero)));
    });
    final condensed = condensedParts.join(' + ');

    return [
      original,
      r'\text{Using the product, quotient, and power rules:}',
      poweredLine,
      condensed,
      r'\textbf{Condensed form: } ' + condensed,
    ];
  }

  bool _argNeedsParens(String arg) {
    return arg.contains('+') || arg.contains('-') || arg.contains('/');
  }

  String _logPiece(String base, String arg) {
    if (base == 'e') return r'\ln\left(' + arg + r'\right)';
    if (RegExp(r'^[0-9]+$').hasMatch(base)) {
      return r'\log_' + base + r'\left(' + arg + r'\right)';
    }
    final parsed = _parseNum(base);
    final shown = parsed == null ? base : _fmt(parsed);
    if (RegExp(r'^[0-9]+$').hasMatch(shown)) {
      return r'\log_' + shown + r'\left(' + arg + r'\right)';
    }
    return r'\log_{' + shown + r'}\left(' + arg + r'\right)';
  }

  void _solve() {
    final lines = <String>[];
    var spots = <FlSpot>[];
    var yMin = _yMin;
    var yMax = _yMax;
    try {
      switch (_mode) {
        case 0:
          lines.addAll(_convert());
        case 1:
          lines.addAll(_evaluate());
        case 2:
          final graph = _graph();
          lines.addAll(graph.lines);
          spots = graph.spots;
          yMin = graph.yMin;
          yMax = graph.yMax;
        case 3:
          lines.addAll(_transforms());
        default:
          lines.addAll(_properties());
      }
    } on Exception {
      lines
        ..clear()
        ..add(r'\text{Could not evaluate those inputs.}');
      spots = [];
    }

    setState(() {
      _output = 'LATEX:' +
          r'\begin{aligned}' +
          lines.map((line) => '& $line').join(r' \\ ') +
          r'\end{aligned}';
      if (_mode == 2) {
        _spots = spots;
        _yMin = yMin;
        _yMax = yMax;
      }
    });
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
              ButtonSegment(value: 0, label: Text('Convert')),
              ButtonSegment(value: 1, label: Text('Evaluate')),
              ButtonSegment(value: 2, label: Text('Graph Props')),
              ButtonSegment(value: 3, label: Text('Transforms')),
              ButtonSegment(value: 4, label: Text('Properties')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() {
              _mode = s.first;
              _output = 'Enter values and press Solve.';
              _spots = [];
            }),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (_mode == 0) ...[
                _field(_lnYCtrl, 'Constant c in ln y = c', hint: '-7'),
              ] else if (_mode == 1) ...[
                _field(_evalBaseCtrl, 'Base (e or number)', hint: 'e'),
                _field(_evalArgCtrl, 'Argument', hint: '1/sqrt(e^2)'),
              ] else if (_mode == 2) ...[
                _field(_graphBaseCtrl, 'Base b', hint: '1/4'),
              ] else if (_mode == 3) ...[
                _field(_tBaseCtrl, 'Base b', hint: '1/3'),
                _field(_tACtrl, 'Vertical factor a', hint: '-1/2'),
                _field(_tHCtrl, 'Horizontal shift h'),
                _field(_tKCtrl, 'Vertical shift k'),
              ] else ...[
                _field(_propExprCtrl, 'Expression to condense'),
              ],
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _solve,
                child: const Text('Solve / Graph'),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: Colors.grey.shade100,
                child: _output.startsWith('LATEX:')
                    ? Math(
                        _output.substring(6),
                        displayMode: true,
                        fontSize: 15,
                      )
                    : Text(_output),
              ),
              if (_mode == 2 && _spots.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 250,
                  child: GraphPinchZoom(
                    minX: _minX,
                    maxX: _maxX,
                    minY: _yMin,
                    maxY: _yMax,
                    builder: (view) => LineChart(
                      LineChartData(
                        lineTouchData: const LineTouchData(enabled: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: _spots,
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: Colors.teal,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                          ),
                        ],
                        minX: view.minX,
                        maxX: view.maxX,
                        minY: view.minY,
                        maxY: view.maxY,
                        titlesData: const FlTitlesData(show: true),
                        gridData: FlGridData(
                          show: true,
                          horizontalInterval: graphGridStep(view.ySpan),
                          verticalInterval: graphGridStep(view.xSpan),
                        ),
                        borderData: FlBorderData(show: true),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Logarithmic Functions')),
      body: body,
    );
  }

  @override
  void dispose() {
    for (final c in [
      _lnYCtrl,
      _evalBaseCtrl,
      _evalArgCtrl,
      _graphBaseCtrl,
      _tBaseCtrl,
      _tACtrl,
      _tHCtrl,
      _tKCtrl,
      _propExprCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }
}

class _Sym {
  const _Sym(this.numeric, {this.coeff, this.exp});

  final double numeric;
  final double? coeff;
  final double? exp;

  bool get exact => coeff != null && exp != null;
}

abstract class _Node {
  _Sym eval();
  String tex();
}

class _Num extends _Node {
  _Num(this.v);
  final double v;

  @override
  _Sym eval() => _Sym(v, coeff: v, exp: 0);

  @override
  String tex() => _fmtNum(v);
}

class _E extends _Node {
  @override
  _Sym eval() => _Sym(math.e, coeff: 1, exp: 1);

  @override
  String tex() => 'e';
}

class _Neg extends _Node {
  _Neg(this.x);
  final _Node x;

  @override
  _Sym eval() {
    final v = x.eval();
    if (v.exact) return _Sym(-v.numeric, coeff: -v.coeff!, exp: v.exp);
    return _Sym(-v.numeric);
  }

  @override
  String tex() => '-' + _atomTex(x);
}

class _Add extends _Node {
  _Add(this.a, this.b);
  final _Node a;
  final _Node b;

  @override
  _Sym eval() => _combine(a.eval(), b.eval(), 1);

  @override
  String tex() => a.tex() + ' + ' + b.tex();
}

class _Sub extends _Node {
  _Sub(this.a, this.b);
  final _Node a;
  final _Node b;

  @override
  _Sym eval() => _combine(a.eval(), b.eval(), -1);

  @override
  String tex() => a.tex() + ' - ' + _atomTex(b);
}

class _Mul extends _Node {
  _Mul(this.a, this.b);
  final _Node a;
  final _Node b;

  @override
  _Sym eval() {
    final left = a.eval();
    final right = b.eval();
    final numeric = left.numeric * right.numeric;
    if (left.exact && right.exact) {
      return _Sym(numeric,
          coeff: left.coeff! * right.coeff!, exp: left.exp! + right.exp!);
    }
    return _Sym(numeric);
  }

  @override
  String tex() => _atomTex(a) + r' \cdot ' + _atomTex(b);
}

class _Div extends _Node {
  _Div(this.a, this.b);
  final _Node a;
  final _Node b;

  @override
  _Sym eval() {
    final left = a.eval();
    final right = b.eval();
    if (right.numeric.abs() < 1e-15) return const _Sym(double.nan);
    final numeric = left.numeric / right.numeric;
    if (left.exact && right.exact && right.coeff!.abs() > 1e-15) {
      return _Sym(
        numeric,
        coeff: left.coeff! / right.coeff!,
        exp: left.exp! - right.exp!,
      );
    }
    return _Sym(numeric);
  }

  @override
  String tex() => r'\frac{' + a.tex() + '}{' + b.tex() + '}';
}

class _Pow extends _Node {
  _Pow(this.base, this.exponent);
  final _Node base;
  final _Node exponent;

  @override
  _Sym eval() {
    final b = base.eval();
    final e = exponent.eval();
    final numeric = math.pow(b.numeric, e.numeric).toDouble();
    if (b.exact && e.exact && e.exp!.abs() < 1e-12) {
      final n = e.coeff!;
      final c = b.coeff!;
      if (c < 0 && (n - n.roundToDouble()).abs() > 1e-9) return _Sym(numeric);
      final raised = math.pow(c.abs(), n).toDouble();
      final sign = c < 0 && n.round().isOdd ? -1.0 : 1.0;
      return _Sym(numeric, coeff: sign * raised, exp: b.exp! * n);
    }
    return _Sym(numeric);
  }

  @override
  String tex() => _atomTex(base) + '^{' + exponent.tex() + '}';
}

class _Sqrt extends _Node {
  _Sqrt(this.x);
  final _Node x;

  @override
  _Sym eval() {
    final v = x.eval();
    if (v.numeric < 0) return const _Sym(double.nan);
    final numeric = math.sqrt(v.numeric);
    if (v.exact && v.coeff! >= 0) {
      return _Sym(numeric, coeff: math.sqrt(v.coeff!), exp: v.exp! / 2);
    }
    return _Sym(numeric);
  }

  @override
  String tex() => r'\sqrt{' + x.tex() + '}';
}

_Sym _combine(_Sym left, _Sym right, double rightSign) {
  final numeric = left.numeric + rightSign * right.numeric;
  if (left.exact && right.exact && (left.exp! - right.exp!).abs() < 1e-9) {
    return _Sym(numeric,
        coeff: left.coeff! + rightSign * right.coeff!, exp: left.exp);
  }
  return _Sym(numeric);
}

String _atomTex(_Node node) {
  if (node is _Add || node is _Sub || node is _Neg || node is _Mul) {
    return '(' + node.tex() + ')';
  }
  return node.tex();
}

String _fmtNum(double v) {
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

class _Parser {
  _Parser(String raw) : s = raw.trim();

  final String s;
  int i = 0;

  _Node parse() {
    if (s.isEmpty) throw const FormatException('Empty argument.');
    final node = _expr();
    _skip();
    if (i != s.length)
      throw const FormatException('Could not read the whole argument.');
    return node;
  }

  void _skip() {
    while (i < s.length && s[i] == ' ') {
      i++;
    }
  }

  _Node _expr() {
    var left = _term();
    while (true) {
      _skip();
      if (i >= s.length || (s[i] != '+' && s[i] != '-')) break;
      final op = s[i++];
      final right = _term();
      left = op == '+' ? _Add(left, right) : _Sub(left, right);
    }
    return left;
  }

  _Node _term() {
    var left = _power();
    while (true) {
      _skip();
      if (i >= s.length || (s[i] != '*' && s[i] != '/')) break;
      final op = s[i++];
      final right = _power();
      left = op == '*' ? _Mul(left, right) : _Div(left, right);
    }
    return left;
  }

  _Node _power() {
    final base = _unary();
    _skip();
    if (i < s.length && s[i] == '^') {
      i++;
      return _Pow(base, _power());
    }
    return base;
  }

  _Node _unary() {
    _skip();
    if (i < s.length && s[i] == '+') {
      i++;
      return _unary();
    }
    if (i < s.length && s[i] == '-') {
      i++;
      return _Neg(_unary());
    }
    return _primary();
  }

  _Node _primary() {
    _skip();
    if (i >= s.length) throw const FormatException('Incomplete argument.');
    final ch = s[i];
    if (ch == '(' || ch == '{') {
      final close = ch == '(' ? ')' : '}';
      i++;
      final inner = _expr();
      _skip();
      if (i >= s.length || s[i] != close) {
        throw const FormatException('Missing closing group.');
      }
      i++;
      return inner;
    }
    if (_isLetter(ch)) {
      final ident = _readIdent();
      if (ident == 'e') return _E();
      if (ident == 'sqrt') {
        _skip();
        if (i >= s.length || (s[i] != '(' && s[i] != '{')) {
          throw const FormatException('sqrt needs parentheses.');
        }
        return _Sqrt(_primary());
      }
      throw const FormatException('Unknown name in the argument.');
    }
    return _Num(_readNumber());
  }

  String _readIdent() {
    final start = i;
    while (i < s.length && _isLetter(s[i])) {
      i++;
    }
    return s.substring(start, i).toLowerCase();
  }

  double _readNumber() {
    final start = i;
    if (i < s.length && (s[i] == '+' || s[i] == '-')) i++;
    var sawDigit = false;
    while (i < s.length && _isDigit(s[i])) {
      sawDigit = true;
      i++;
    }
    if (i < s.length && s[i] == '.') {
      i++;
      while (i < s.length && _isDigit(s[i])) {
        sawDigit = true;
        i++;
      }
    }
    if (!sawDigit) throw const FormatException('Expected a number.');
    return double.parse(s.substring(start, i));
  }
}

class _LogTerm {
  _LogTerm(this.coef, this.base, this.arg);

  final double coef;
  final String base;
  final String arg;

  String tex() {
    final body = _logBody(base, arg);
    if ((coef - 1).abs() < 1e-9) return body;
    if ((coef + 1).abs() < 1e-9) return '-' + body;
    return _fmtNum(coef) + body;
  }
}

String _logBody(String base, String arg) {
  if (base == 'e') return r'\ln\left(' + arg + r'\right)';
  if (RegExp(r'^[0-9]+$').hasMatch(base)) {
    return r'\log_' + base + r'\left(' + arg + r'\right)';
  }
  return r'\log_{' + base + r'}\left(' + arg + r'\right)';
}

class _LogScanner {
  _LogScanner(String raw) : s = raw.trim();

  final String s;
  int i = 0;

  static final _safe = RegExp(r'^[A-Za-z0-9+\-*/^()., ]+$');

  List<_LogTerm> parse() {
    if (s.isEmpty) throw const FormatException('Empty expression.');
    final terms = <_LogTerm>[];
    while (true) {
      _skip();
      if (i >= s.length) break;
      var sign = 1.0;
      if (s[i] == '+' || s[i] == '-') {
        sign = s[i] == '-' ? -1.0 : 1.0;
        i++;
        _skip();
      } else if (terms.isNotEmpty) {
        throw const FormatException('Expected + or -.');
      }
      var coef = 1.0;
      if (i < s.length && (_isDigit(s[i]) || s[i] == '.')) {
        coef = _readNumber();
        _skip();
        if (i < s.length && s[i] == '/') {
          i++;
          _skip();
          final den = _readNumber();
          if (den.abs() < 1e-12)
            throw const FormatException('Zero denominator.');
          coef = coef / den;
        }
        _skip();
        if (i < s.length && s[i] == '*') {
          i++;
          _skip();
        }
      }
      final ident = _readIdent();
      final String base;
      if (ident == 'ln') {
        base = 'e';
      } else if (ident == 'log') {
        _skip();
        if (i >= s.length || s[i] != '_')
          throw const FormatException('log needs a base.');
        i++;
        _skip();
        if (i < s.length && s[i] == '{') {
          i++;
          final start = i;
          while (i < s.length && s[i] != '}') {
            i++;
          }
          if (i >= s.length)
            throw const FormatException('Missing } after the base.');
          base = s.substring(start, i).trim();
          i++;
        } else {
          final start = i;
          while (i < s.length && s[i] != '(' && s[i] != ' ') {
            i++;
          }
          base = s.substring(start, i).trim();
        }
        if (base.isEmpty || !_safe.hasMatch(base)) {
          throw const FormatException('Invalid base.');
        }
      } else {
        throw const FormatException('Expected log or ln.');
      }
      _skip();
      if (i >= s.length || s[i] != '(')
        throw const FormatException('Missing ( after log.');
      i++;
      final arg = _readArg();
      if (arg.isEmpty || !_safe.hasMatch(arg))
        throw const FormatException('Invalid argument.');
      terms.add(_LogTerm(sign * coef, base, arg));
    }
    if (terms.isEmpty) throw const FormatException('Empty expression.');
    return terms;
  }

  String _readArg() {
    final buf = StringBuffer();
    var depth = 1;
    while (i < s.length && depth > 0) {
      final ch = s[i];
      if (ch == '(') {
        depth++;
        if (depth > 1) buf.write(ch);
      } else if (ch == ')') {
        depth--;
        if (depth > 0) buf.write(ch);
      } else {
        buf.write(ch);
      }
      i++;
    }
    if (depth != 0) throw const FormatException('Missing ).');
    return buf.toString().trim();
  }

  void _skip() {
    while (i < s.length && s[i] == ' ') {
      i++;
    }
  }

  String _readIdent() {
    _skip();
    if (i >= s.length || !_isLetter(s[i])) {
      throw const FormatException('Expected log or ln.');
    }
    final start = i;
    while (i < s.length && _isLetter(s[i])) {
      i++;
    }
    return s.substring(start, i).toLowerCase();
  }

  double _readNumber() {
    final start = i;
    var sawDigit = false;
    while (i < s.length && _isDigit(s[i])) {
      sawDigit = true;
      i++;
    }
    if (i < s.length && s[i] == '.') {
      i++;
      while (i < s.length && _isDigit(s[i])) {
        sawDigit = true;
        i++;
      }
    }
    if (!sawDigit) throw const FormatException('Expected a coefficient.');
    return double.parse(s.substring(start, i));
  }
}

bool _isLetter(String ch) {
  final code = ch.codeUnitAt(0);
  return (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
}

bool _isDigit(String ch) {
  final code = ch.codeUnitAt(0);
  return code >= 48 && code <= 57;
}
