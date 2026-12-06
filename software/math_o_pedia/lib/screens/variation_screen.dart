import 'package:flutter/material.dart';
import 'package:katex/katex.dart';
import '../utils/math_input.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';
import 'dart:math' as math;

class VariationScreen extends StatefulWidget {
  const VariationScreen({super.key});
  @override
  State<VariationScreen> createState() => _VariationScreenState();
}

class _VariationScreenState extends State<VariationScreen> {
  int _type = 0; // 0=direct, 1=inverse, 2=joint, 3=combined

  // Direct / Inverse
  final _powerCtrl = seedMath('2');
  final _scaleCtrl = seedMath('3');

  // Joint / Combined – simple two-variable form for the common problems
  final _knownY = seedMath('790');
  final _knownX1 = seedMath('18');
  final _knownX2 = seedMath('540');
  final _newX1 = seedMath('20');
  final _newX2 = seedMath('350');
  final _p1 = seedMath('2');
  final _p2 = seedMath('1');

  // Combined extra inverse power
  final _invPower = seedMath('2');
  final _scale1 = seedMath('4');
  final _scale2 = seedMath('2');
  final _scale3 = seedMath('3');

  String _output = 'Choose a variation type and enter the values.';

  double? _num(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final frac = RegExp(r'^([-+]?\d*\.?\d+)/([-+]?\d*\.?\d+)$').firstMatch(s);
    if (frac != null) {
      final n = double.tryParse(frac[1]!);
      final d = double.tryParse(frac[2]!);
      if (n != null && d != null && d != 0) return n / d;
    }
    return double.tryParse(s);
  }

  Widget _box(MathFieldEditingController ctrl, String label) {
    return CalculusMathField(
        controller: ctrl, label: label, onSubmitted: _solve);
  }

  String _fmt(double v) {
    if (v.abs() < 1e-9) return '0';
    final r = Rational.fromDouble(v.abs(), maxDen: 10000);
    final s = v < 0 ? '-' : '';
    return r.den == 1 ? '$s${r.num}' : '$s\\frac{${r.num}}{${r.den}}';
  }

  void _solve() {
    final lines = <String>[];
    try {
      if (_type == 0) {
        // Direct: y = k * x^n  → factor = m^n
        final n = _num(_powerCtrl.text) ?? 1;
        final m = _num(_scaleCtrl.text) ?? 1;
        final factor = math.pow(m, n).toDouble();
        lines.add(r'y = k x^{' + _fmt(n) + r'}');
        lines
            .add(r'\text{When } x \text{ is multiplied by } ' + _fmt(m) + r',');
        lines.add(r'y \text{ is multiplied by } ' +
            _fmt(m) +
            r'^{' +
            _fmt(n) +
            r'} = ' +
            _fmt(factor));
      } else if (_type == 1) {
        // Inverse: y = k / x^n  → factor = 1 / m^n
        final n = _num(_powerCtrl.text) ?? 1;
        final m = _num(_scaleCtrl.text) ?? 1;
        final factor = 1.0 / math.pow(m, n);
        lines.add(r'y = \frac{k}{x^{' + _fmt(n) + r'}}');
        lines
            .add(r'\text{When } x \text{ is multiplied by } ' + _fmt(m) + r',');
        lines.add(r'y \text{ is multiplied by } \frac{1}{' +
            _fmt(m) +
            r'^{' +
            _fmt(n) +
            r'}} = ' +
            _fmt(factor));
        lines.add(r'\text{(decreases by a factor of } ' +
            _fmt(math.pow(m, n).toDouble()) +
            r')');
      } else if (_type == 2) {
        // Joint: y = k * x1^p1 * x2^p2
        final y = _num(_knownY.text) ?? 0;
        final x1 = _num(_knownX1.text) ?? 1;
        final x2 = _num(_knownX2.text) ?? 1;
        final p1 = _num(_p1.text) ?? 1;
        final p2 = _num(_p2.text) ?? 1;
        final nx1 = _num(_newX1.text) ?? x1;
        final nx2 = _num(_newX2.text) ?? x2;

        final denom = math.pow(x1, p1) * math.pow(x2, p2);
        final k = denom.abs() < 1e-12 ? 0.0 : y / denom;
        final newY = k * math.pow(nx1, p1) * math.pow(nx2, p2);

        lines.add(r'y = k \cdot x_1^{' +
            _fmt(p1) +
            r'} \cdot x_2^{' +
            _fmt(p2) +
            r'}');
        lines.add(r'k = \frac{' +
            _fmt(y) +
            r'}{' +
            _fmt(x1) +
            r'^{' +
            _fmt(p1) +
            r'} \cdot ' +
            _fmt(x2) +
            r'^{' +
            _fmt(p2) +
            r'}} = ' +
            _fmt(k));
        lines.add(r'\text{New value: } ' + _fmt(newY));
      } else {
        // Combined: y = k * x1^p1 * x2^p2 / z^p3
        final s1 = _num(_scale1.text) ?? 1;
        final s2 = _num(_scale2.text) ?? 1;
        final s3 = _num(_scale3.text) ?? 1;
        final p3 = _num(_invPower.text) ?? 1;
        final factor = (math.pow(s1, 1) * math.pow(s2, 1)) / math.pow(s3, p3);
        lines.add(r'y = k \frac{x_1 \cdot x_2}{z^{' + _fmt(p3) + r'}}');
        lines.add(r'\text{Scale factors: } ' +
            _fmt(s1) +
            r' \cdot ' +
            _fmt(s2) +
            r' / ' +
            _fmt(s3) +
            r'^{' +
            _fmt(p3) +
            r'}');
        lines.add(r'\text{Overall factor: } ' + _fmt(factor.toDouble()));
      }
    } on Exception catch (e) {
      lines
        ..clear()
        ..add(r'\text{Error: } ' + e.toString());
    }

    setState(() => _output = 'LATEX:${lines.join(r' \\ ')}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Variation Problems')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Direct')),
              ButtonSegment(value: 1, label: Text('Inverse')),
              ButtonSegment(value: 2, label: Text('Joint')),
              ButtonSegment(value: 3, label: Text('Combined')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 16),
          if (_type <= 1) ...[
            _box(_powerCtrl, 'Power n (e.g. 2 for square)'),
            _box(_scaleCtrl, 'Scale factor m'),
          ] else if (_type == 2) ...[
            _box(_knownY, 'Known y'),
            _box(_knownX1, 'Known x₁'),
            _box(_knownX2, 'Known x₂'),
            _box(_p1, 'Power of x₁'),
            _box(_p2, 'Power of x₂'),
            _box(_newX1, 'New x₁'),
            _box(_newX2, 'New x₂'),
          ] else ...[
            _box(_scale1, 'Scale of first mass / var'),
            _box(_scale2, 'Scale of second mass / var'),
            _box(_scale3, 'Scale of distance / denominator'),
            _box(_invPower, 'Inverse power (usually 2)'),
          ],
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _solve, child: const Text('Solve')),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.grey.shade100,
            child: _output.startsWith('LATEX:')
                ? Math(_output.substring(6), displayMode: true, fontSize: 16)
                : Text(_output),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _powerCtrl.dispose();
    _scaleCtrl.dispose();
    _knownY.dispose();
    _knownX1.dispose();
    _knownX2.dispose();
    _newX1.dispose();
    _newX2.dispose();
    _p1.dispose();
    _p2.dispose();
    _invPower.dispose();
    _scale1.dispose();
    _scale2.dispose();
    _scale3.dispose();
    super.dispose();
  }
}
