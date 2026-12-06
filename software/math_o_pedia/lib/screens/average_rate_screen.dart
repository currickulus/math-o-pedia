import 'package:flutter/material.dart';
import 'package:math_expressions/math_expressions.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:katex/katex.dart';
import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';

class AverageRateScreen extends StatefulWidget {
  const AverageRateScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AverageRateScreen> createState() => _AverageRateScreenState();
}

class _AverageRateScreenState extends State<AverageRateScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  final TextEditingController _aCtrl = TextEditingController(text: '0');
  final TextEditingController _bCtrl = TextEditingController(text: '4');
  String _result = 'Enter a function and interval, then Compute.';

  double? _evalAt(String solver, double t) {
    try {
      var exprStr = solver;
      if (exprStr.contains('=')) exprStr = exprStr.split('=').last;
      exprStr = exprStr.replaceAll(RegExp(r'\bt\b'), 'x');
      final expr = GrammarParser().parse(exprStr);
      final cm = ContextModel()..bindVariableName('x', Number(t));
      return expr.evaluate(EvaluationType.REAL, cm).toDouble();
    } on Exception {
      return null;
    }
  }

  String _escape(String raw) => raw.replaceAll('&', r'\&');

  void _compute() {
    final raw = _math.currentEditingValue().trim();
    if (raw.isEmpty) {
      setState(() => _result = 'Enter a function first.');
      return;
    }
    final a = double.tryParse(_aCtrl.text);
    final b = double.tryParse(_bCtrl.text);
    if (a == null || b == null) {
      setState(() => _result = 'Enter valid numbers for the interval.');
      return;
    }
    if ((b - a).abs() < 1e-12) {
      setState(() => _result = 'Interval length cannot be zero.');
      return;
    }
    final solver = latexToSolver(raw);
    final fa = _evalAt(solver, a);
    final fb = _evalAt(solver, b);
    if (fa == null || fb == null) {
      setState(() =>
          _result = 'Could not evaluate the function.\nSolver string: $solver');
      return;
    }
    final rate = (fb - fa) / (b - a);
    final latex = r'\begin{aligned}'
            r'f(x) &= ' +
        _escape(raw) +
        r' \\'
            r'\frac{f(b)-f(a)}{b-a} &= \frac{' +
        rationalTex(fb) +
        r'-' +
        rationalTex(fa) +
        r'}{' +
        rationalTex(b - a) +
        r'} \\'
            r'&= ' +
        rationalTex(rate) +
        r'\end{aligned}';
    setState(() => _result = 'LATEX:$latex');
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        CalculusMathField(
          controller: _math,
          label: 'Function (use x or t)',
          onSubmitted: _compute,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('from '),
            SizedBox(
                width: 70,
                child: TextField(
                    controller: _aCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                        signed: true, decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'a', isDense: true))),
            const Text(' to '),
            SizedBox(
                width: 70,
                child: TextField(
                    controller: _bCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                        signed: true, decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'b', isDense: true))),
            const SizedBox(width: 12),
            ElevatedButton(onPressed: _compute, child: const Text('Compute')),
          ],
        ),
        const SizedBox(height: 20),
        _result.startsWith('LATEX:')
            ? Center(
                child:
                    Math(_result.substring(6), displayMode: true, fontSize: 18))
            : Text(_result, style: const TextStyle(fontSize: 16)),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Average Rate of Change')),
      body: body,
    );
  }

  @override
  void dispose() {
    _math.dispose();
    _aCtrl.dispose();
    _bCtrl.dispose();
    super.dispose();
  }
}
