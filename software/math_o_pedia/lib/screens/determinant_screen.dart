import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

class DeterminantScreen extends StatefulWidget {
  const DeterminantScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DeterminantScreen> createState() => _DeterminantScreenState();
}

class _DeterminantScreenState extends State<DeterminantScreen> {
  int _size = 3;
  List<List<TextEditingController>>? _controllers;
  String _result = '';

  @override
  void initState() {
    super.initState();
    _rebuildControllers();
  }

  void _rebuildControllers() {
    if (_controllers != null) {
      for (final row in _controllers!) {
        for (final controller in row) {
          controller.dispose();
        }
      }
    }
    _controllers = List.generate(
      _size,
      (_) => List.generate(_size, (_) => TextEditingController(text: '0')),
    );
  }

  @override
  void dispose() {
    final controllers = _controllers;
    if (controllers != null) {
      for (final row in controllers) {
        for (final controller in row) {
          controller.dispose();
        }
      }
    }
    super.dispose();
  }

  double _det2(List<List<double>> m) => m[0][0] * m[1][1] - m[0][1] * m[1][0];

  double _det3(List<List<double>> m) {
    return m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) -
        m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
        m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
  }

  void _compute() {
    final controllers = _controllers;
    if (controllers == null) return;
    try {
      final m = List.generate(
          _size,
          (i) => List.generate(
              _size, (j) => double.parse(controllers[i][j].text.trim())));
      final det = _size == 2 ? _det2(m) : _det3(m);
      final shown =
          det == det.roundToDouble() ? det.toInt().toString() : det.toString();
      setState(() => _result = r'\det = ' + shown);
    } on Exception {
      setState(() => _result = 'Enter valid numbers in every cell');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controllers = _controllers;
    if (controllers == null) {
      return const SizedBox.shrink();
    }
    final body = Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Row(children: [
            const Text('Matrix size: '),
            DropdownButton<int>(
              value: _size,
              items: const [
                DropdownMenuItem(value: 2, child: Text('2×2')),
                DropdownMenuItem(value: 3, child: Text('3×3')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _size = v;
                  _rebuildControllers();
                  _result = '';
                });
              },
            ),
          ]),
          const SizedBox(height: 16),
          for (int i = 0; i < _size; i++)
            Row(children: [
              for (int j = 0; j < _size; j++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: TextField(
                      controller: controllers[i][j],
                      keyboardType: const TextInputType.numberWithOptions(
                          signed: true, decimal: true),
                      textAlign: TextAlign.center,
                      decoration:
                          const InputDecoration(border: OutlineInputBorder()),
                    ),
                  ),
                ),
            ]),
          const SizedBox(height: 16),
          ElevatedButton(
              onPressed: _compute, child: const Text('Compute Determinant')),
          const SizedBox(height: 24),
          _result.startsWith(r'\det')
              ? Math(_result, displayMode: true, fontSize: 22)
              : Text(_result,
                  style:
                      const TextStyle(fontFamily: 'monospace', fontSize: 22)),
        ],
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Determinant')),
      body: body,
    );
  }
}
