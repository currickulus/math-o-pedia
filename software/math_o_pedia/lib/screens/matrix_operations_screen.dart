import 'package:flutter/material.dart';
import 'package:katex/katex.dart';
import '../utils/rational.dart';
import 'determinant_screen.dart';

class MatrixOperationsScreen extends StatefulWidget {
  const MatrixOperationsScreen({super.key});
  @override
  State<MatrixOperationsScreen> createState() => _MatrixOperationsScreenState();
}

class _MatrixOperationsScreenState extends State<MatrixOperationsScreen> {
  int _rowsA = 2;
  int _colsA = 3;
  int _rowsB = 2;
  int _colsB = 3;

  final TextEditingController _scalarACtrl = TextEditingController(text: '1');
  final TextEditingController _scalarBCtrl = TextEditingController(text: '1');

  late List<List<TextEditingController>> _ctrlsA;
  late List<List<TextEditingController>> _ctrlsB;

  String _output = 'Enter matrix entries above and choose an operation below.';

  int _section = 0;

  @override
  void initState() {
    super.initState();
    _ctrlsA = _buildGrid(4, 4);
    _ctrlsB = _buildGrid(4, 4);
  }

  List<List<TextEditingController>> _buildGrid(int r, int c) {
    return List.generate(
      r,
      (_) => List.generate(c, (_) => TextEditingController(text: '0')),
    );
  }

  double _parseEntry(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return 0.0;
    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length == 2) {
        final numVal = double.tryParse(parts[0].trim());
        final denVal = double.tryParse(parts[1].trim());
        if (numVal != null && denVal != null && denVal.abs() > 1e-12) {
          return numVal / denVal;
        }
      }
    }
    return double.tryParse(s) ?? 0.0;
  }

  List<List<double>> _readMatrix(
      List<List<TextEditingController>> grid, int r, int c) {
    return List.generate(
      r,
      (i) => List.generate(c, (j) => _parseEntry(grid[i][j].text)),
    );
  }

  String _fmtExact(double v) {
    if (v.abs() < 1e-9) return '0';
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

  String _matrixToLatex(List<List<double>> M) {
    final rows =
        M.map((row) => row.map((v) => _fmtExact(v)).join(' & ')).join(r' \\ ');
    return '\\begin{bmatrix} $rows \\end{bmatrix}';
  }

  String _factor(double c) {
    if ((c.abs() - 1).abs() < 1e-9) return '';
    return _fmtExact(c.abs());
  }

  String _leadingTerm(double c, String name) {
    final factor = _factor(c);
    if (c < 0) return '-$factor$name';
    return '$factor$name';
  }

  /// Writes c1*left ± c2*right without a doubled sign such as A - -2B.
  String _comboLabel({
    required double leftCoef,
    required String leftName,
    required double rightCoef,
    required String rightName,
    required bool minus,
  }) {
    final right = minus ? -rightCoef : rightCoef;
    final left = _leadingTerm(leftCoef, leftName);
    if (right.abs() < 1e-12) return left;
    final factor = _factor(right);
    if (right < 0) return '$left - $factor$rightName';
    return '$left + $factor$rightName';
  }

  void _linearCombo({required bool bMinusA, required bool subtract}) {
    if (_rowsA != _rowsB || _colsA != _colsB) {
      setState(() => _output =
          'Dimension mismatch: A is ${_rowsA}×$_colsA and B is ${_rowsB}×$_colsB.');
      return;
    }
    final cA = _parseEntry(_scalarACtrl.text);
    final cB = _parseEntry(_scalarBCtrl.text);
    final A = _readMatrix(_ctrlsA, _rowsA, _colsA);
    final B = _readMatrix(_ctrlsB, _rowsB, _colsB);

    final res = List.generate(_rowsA, (i) {
      return List.generate(_colsA, (j) {
        if (bMinusA) {
          return cB * B[i][j] - cA * A[i][j];
        } else if (subtract) {
          return cA * A[i][j] - cB * B[i][j];
        } else {
          return cA * A[i][j] + cB * B[i][j];
        }
      });
    });

    final label = _comboLabel(
      leftCoef: bMinusA ? cB : cA,
      leftName: bMinusA ? 'B' : 'A',
      rightCoef: bMinusA ? cA : cB,
      rightName: bMinusA ? 'A' : 'B',
      minus: bMinusA || subtract,
    );

    setState(() {
      _output = 'LATEX:$label = ${_matrixToLatex(res)}';
    });
  }

  void _multiplyAB({bool reverse = false}) {
    final left = reverse
        ? _readMatrix(_ctrlsB, _rowsB, _colsB)
        : _readMatrix(_ctrlsA, _rowsA, _colsA);
    final right = reverse
        ? _readMatrix(_ctrlsA, _rowsA, _colsA)
        : _readMatrix(_ctrlsB, _rowsB, _colsB);
    final rL = left.length;
    final cL = left[0].length;
    final rR = right.length;
    final cR = right[0].length;

    if (cL != rR) {
      setState(() => _output =
          'Cannot multiply: inner dimensions ($cL vs $rR) do not match.');
      return;
    }

    final res = List.generate(rL, (i) {
      return List.generate(cR, (j) {
        double sum = 0;
        for (int k = 0; k < cL; k++) {
          sum += left[i][k] * right[k][j];
        }
        return sum;
      });
    });

    final name = reverse ? 'B \\cdot A' : 'A \\cdot B';
    setState(() {
      _output = 'LATEX:$name = ${_matrixToLatex(res)}';
    });
  }

  void _transposeA() {
    final A = _readMatrix(_ctrlsA, _rowsA, _colsA);
    final T = List.generate(
      _colsA,
      (j) => List.generate(_rowsA, (i) => A[i][j]),
    );
    setState(() {
      _output = 'LATEX:A^T = ${_matrixToLatex(T)}';
    });
  }

  List<List<double>> _rrefMatrix(List<List<double>> src) {
    final m = src.length;
    final n = src[0].length;
    final M = List.generate(m, (i) => List<double>.from(src[i]));
    int lead = 0;
    for (int r = 0; r < m; r++) {
      if (lead >= n) break;
      int i = r;
      while (M[i][lead].abs() < 1e-9) {
        i++;
        if (i == m) {
          i = r;
          lead++;
          if (lead == n) return M;
        }
      }
      final tmp = M[i];
      M[i] = M[r];
      M[r] = tmp;

      final lv = M[r][lead];
      for (int j = 0; j < n; j++) {
        M[r][j] /= lv;
      }
      for (int k = 0; k < m; k++) {
        if (k == r) continue;
        final fac = M[k][lead];
        for (int j = 0; j < n; j++) {
          M[k][j] -= fac * M[r][j];
        }
      }
      lead++;
    }
    return M;
  }

  void _computeRrefA() {
    final A = _readMatrix(_ctrlsA, _rowsA, _colsA);
    final R = _rrefMatrix(A);
    setState(() {
      _output = 'LATEX:\\text{RREF}(A) = ${_matrixToLatex(R)}';
    });
  }

  void _detAndInverseA() {
    if (_rowsA != _colsA) {
      setState(
          () => _output = 'Determinant & Inverse require a square matrix A.');
      return;
    }
    final n = _rowsA;
    final A = _readMatrix(_ctrlsA, n, n);

    // Augment [A | I] for Gauss-Jordan inverse & determinant
    final aug = List.generate(n, (i) {
      return [
        ...A[i],
        ...List.generate(n, (j) => i == j ? 1.0 : 0.0),
      ];
    });

    double det = 1.0;
    for (int col = 0; col < n; col++) {
      int piv = col;
      for (int r = col + 1; r < n; r++) {
        if (aug[r][col].abs() > aug[piv][col].abs()) piv = r;
      }
      if (aug[piv][col].abs() < 1e-9) {
        setState(() => _output =
            'LATEX:\\det(A) = 0 \\quad (\\text{Singular — } A^{-1} \\text{ does not exist})');
        return;
      }
      if (piv != col) {
        final tmp = aug[col];
        aug[col] = aug[piv];
        aug[piv] = tmp;
        det = -det;
      }
      final div = aug[col][col];
      det *= div;
      for (int j = 0; j < 2 * n; j++) {
        aug[col][j] /= div;
      }
      for (int r = 0; r < n; r++) {
        if (r == col) continue;
        final fac = aug[r][col];
        for (int j = 0; j < 2 * n; j++) {
          aug[r][j] -= fac * aug[col][j];
        }
      }
    }

    final inv = List.generate(n, (i) => aug[i].sublist(n, 2 * n));
    setState(() {
      _output =
          'LATEX:\\det(A) = ${_fmtExact(det)} \\\\ A^{-1} = ${_matrixToLatex(inv)}';
    });
  }

  void _clearAll() {
    setState(() {
      _scalarACtrl.text = '1';
      _scalarBCtrl.text = '1';
      for (final row in _ctrlsA) {
        for (final c in row) {
          c.text = '0';
        }
      }
      for (final row in _ctrlsB) {
        for (final c in row) {
          c.text = '0';
        }
      }
      _output = 'Matrices reset to 0.';
    });
  }

  Widget _buildMatrixCard({
    required String title,
    required int rows,
    required int cols,
    required ValueChanged<int> onRowsChanged,
    required ValueChanged<int> onColsChanged,
    required List<List<TextEditingController>> grid,
    required TextEditingController scalarCtrl,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: rows,
                  isDense: true,
                  items: [1, 2, 3, 4]
                      .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onRowsChanged(v);
                  },
                ),
                const Text(' × '),
                DropdownButton<int>(
                  value: cols,
                  isDense: true,
                  items: [1, 2, 3, 4]
                      .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onColsChanged(v);
                  },
                ),
                const Spacer(),
                const Text('Scalar: '),
                SizedBox(
                  width: 48,
                  child: TextField(
                    controller: scalarCtrl,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                        signed: true, decimal: true),
                    decoration: const InputDecoration(
                        isDense: true, border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (int i = 0; i < rows; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    for (int j = 0; j < cols; j++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: TextField(
                            controller: grid[i][j],
                            textAlign: TextAlign.center,
                            keyboardType: const TextInputType.numberWithOptions(
                                signed: true, decimal: true),
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                  vertical: 8, horizontal: 4),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Matrix Operations'),
        actions: [
          if (_section == 0)
            TextButton(
              onPressed: _clearAll,
              child: const Text('Clear', style: TextStyle(color: Colors.red)),
            ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Operations')),
                ButtonSegment(value: 1, label: Text('Determinant')),
              ],
              selected: {_section},
              onSelectionChanged: (s) => setState(() => _section = s.first),
            ),
          ),
          Expanded(
            child: _section == 0
                ? Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            vertical: 10, horizontal: 12),
                        color: Colors.grey.shade100,
                        child: _output.startsWith('LATEX:')
                            ? Center(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Math(
                                    _output.substring(6),
                                    displayMode: false,
                                    fontSize: 17,
                                  ),
                                ),
                              )
                            : Text(
                                _output,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 15),
                              ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        child: Row(
                          children: [
                            ElevatedButton(
                              onPressed: () =>
                                  _linearCombo(bMinusA: false, subtract: false),
                              child: const Text('c₁A + c₂B'),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton(
                              onPressed: () =>
                                  _linearCombo(bMinusA: false, subtract: true),
                              child: const Text('c₁A − c₂B'),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton(
                              onPressed: () =>
                                  _linearCombo(bMinusA: true, subtract: true),
                              child: const Text('c₂B − c₁A'),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: () => _multiplyAB(reverse: false),
                              child: const Text('A · B'),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: () => _multiplyAB(reverse: true),
                              child: const Text('B · A'),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: _transposeA,
                              child: const Text('Aᵀ'),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: _computeRrefA,
                              child: const Text('RREF(A)'),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: _detAndInverseA,
                              child: const Text('det(A) & A⁻¹'),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          children: [
                            _buildMatrixCard(
                              title: 'Matrix A',
                              rows: _rowsA,
                              cols: _colsA,
                              onRowsChanged: (r) => setState(() => _rowsA = r),
                              onColsChanged: (c) => setState(() => _colsA = c),
                              grid: _ctrlsA,
                              scalarCtrl: _scalarACtrl,
                            ),
                            _buildMatrixCard(
                              title: 'Matrix B',
                              rows: _rowsB,
                              cols: _colsB,
                              onRowsChanged: (r) => setState(() => _rowsB = r),
                              onColsChanged: (c) => setState(() => _colsB = c),
                              grid: _ctrlsB,
                              scalarCtrl: _scalarBCtrl,
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : const DeterminantScreen(embedded: true),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scalarACtrl.dispose();
    _scalarBCtrl.dispose();
    for (final row in _ctrlsA) {
      for (final c in row) {
        c.dispose();
      }
    }
    for (final row in _ctrlsB) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }
}
