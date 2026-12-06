import 'package:flutter/material.dart';

/// Common Core arithmetic: area-model squares for multiplication,
/// place-value squares for addition and subtraction, and partial-quotient
/// squares for division.
class CommonCoreArithmeticScreen extends StatefulWidget {
  const CommonCoreArithmeticScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<CommonCoreArithmeticScreen> createState() =>
      _CommonCoreArithmeticScreenState();
}

class _CommonCoreArithmeticScreenState
    extends State<CommonCoreArithmeticScreen> {
  final TextEditingController _a = TextEditingController(text: '23.5');
  final TextEditingController _b = TextEditingController(text: '4.2');
  String _op = '×';

  String _message = 'Enter two numbers and choose an operation.';
  _Work? _work;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _calculate() {
    final a = _parse(_a.text);
    final b = _parse(_b.text);
    if (a == null || b == null) {
      setState(() {
        _work = null;
        _message = 'Enter valid numbers, such as 23.5 or 4.2.';
      });
      return;
    }
    if (a.digitCount > 8 || b.digitCount > 8) {
      setState(() {
        _work = null;
        _message = 'Use a shorter number so the squares fit on the page.';
      });
      return;
    }

    final work = switch (_op) {
      '+' => _addWork(a, b),
      '−' => _subtractWork(a, b),
      '÷' => _divideWork(a, b),
      _ => _multiplyWork(a, b),
    };
    setState(() {
      _work = work;
      _message = '';
    });
  }

  _Work _multiplyWork(_Parsed a, _Parsed b) {
    final across = a.parts();
    final down = b.parts();
    final cells = <List<_Term>>[];
    final addends = <_Term>[];
    for (final row in down) {
      final line = <_Term>[];
      for (final col in across) {
        final term = _Term(row.sig * col.sig, row.power + col.power);
        line.add(term);
        addends.add(term);
      }
      cells.add(line);
    }
    return _AreaWork(
      problem: '${_plain(a)} × ${_plain(b)}',
      across: across.map(_partLabel).toList(),
      down: down.map(_partLabel).toList(),
      cells: [
        for (final row in cells) [for (final cell in row) _termLabel(cell)],
      ],
      addends: addends.map(_termLabel).toList(),
      total: _termLabel(_sum(addends)),
    );
  }

  _PlaceWork _addWork(_Parsed a, _Parsed b) {
    if (a.negative == b.negative) {
      final columns = _addColumns(a, b);
      final sign = a.negative ? '−' : '';
      return _PlaceWork(
        problem: '${_plain(a)} + ${_plain(b)}',
        op: '+',
        columns: columns,
        total: '$sign${_columnsValue(columns)}',
      );
    }
    final left = a.negative ? b : a;
    final right = a.negative ? a : b;
    return _differenceWork(
      '${_plain(a)} + ${_plain(b)}',
      left,
      right,
      negate: _absCompare(right, left) > 0,
    );
  }

  _Work _subtractWork(_Parsed a, _Parsed b) {
    final flipped = _Parsed(
      negative: !b.negative,
      scale: b.scale,
      digits: b.digits,
    );
    return _addWork(a, flipped).relabel('${_plain(a)} − ${_plain(b)}');
  }

  _PlaceWork _differenceWork(
    String problem,
    _Parsed largerSide,
    _Parsed smallerSide, {
    required bool negate,
  }) {
    final cmp = _absCompare(largerSide, smallerSide);
    final top = cmp >= 0 ? largerSide : smallerSide;
    final bottom = cmp >= 0 ? smallerSide : largerSide;
    final columns = _subtractColumns(top.absolute(), bottom.absolute());
    final magnitude = _columnsValue(columns);
    final sign = negate ? '−' : '';
    if (cmp < 0) {
      return _PlaceWork(
        problem: problem,
        note: '${_plain(top.absolute())} is larger, so the result is negative.',
        op: '−',
        columns: columns,
        total: '$sign$magnitude',
      );
    }
    return _PlaceWork(
      problem: problem,
      op: '−',
      columns: columns,
      total: '$sign$magnitude',
    );
  }

  _Work? _divideWork(_Parsed a, _Parsed b) {
    if (b.unscaledAbs == 0) {
      return _MessageWork('Division by zero is undefined.');
    }
    final scale = _max(a.scale, b.scale);
    var rem = a.unscaledAbs * _pow10(scale - a.scale);
    final divisor = b.unscaledAbs * _pow10(scale - b.scale);
    final divisorLabel = _plain(b.absolute());
    final steps = <_QuotientStep>[];
    var quotient = 0;
    var guard = 0;
    while (rem >= divisor && guard < 20) {
      guard++;
      var place = 1;
      while (place <= rem ~/ divisor ~/ 10 && place <= 100000000) {
        place *= 10;
      }
      var digit = rem ~/ (place * divisor);
      if (digit <= 0) break;
      if (digit > 9) digit = 9;
      final chunk = digit * place;
      final amount = chunk * divisor;
      rem -= amount;
      quotient += chunk;
      steps.add(_QuotientStep(
        piece: '$chunk',
        divisor: divisorLabel,
        amount: _formatScaled(amount, -scale),
        left: _formatScaled(rem, -scale),
      ));
    }
    final negative = a.negative != b.negative;
    final sign = negative ? '−' : '';
    return _DivideWork(
      problem: '${_plain(a)} ÷ ${_plain(b)}',
      dividend: _plain(a.absolute()),
      divisor: divisorLabel,
      steps: steps,
      quotient: '$sign${_formatScaled(quotient, 0)}',
      remainder: rem == 0 ? null : _formatScaled(rem, -scale),
    );
  }

  List<_PlaceColumn> _addColumns(_Parsed a, _Parsed b) {
    final top = a.absolute();
    final bottom = b.absolute();
    final minPower = -_max(top.scale, bottom.scale);
    var maxPower = _max(top.maxPower, bottom.maxPower);
    final result = <int, int>{};
    final carryIn = <int, int>{};
    var carry = 0;
    for (var power = minPower; power <= maxPower; power++) {
      final sum = top.digitAt(power) + bottom.digitAt(power) + carry;
      if (carry != 0) carryIn[power] = carry;
      result[power] = sum % 10;
      carry = sum ~/ 10;
    }
    if (carry > 0) {
      maxPower += 1;
      carryIn[maxPower] = carry;
      result[maxPower] = carry;
    }
    return [
      for (var power = maxPower; power >= minPower; power--)
        _PlaceColumn(
          place: _placeName(power),
          carry: carryIn[power]?.toString(),
          top: '${top.digitAt(power)}',
          bottom: '${bottom.digitAt(power)}',
          result: '${result[power] ?? 0}',
        ),
    ];
  }

  List<_PlaceColumn> _subtractColumns(_Parsed top, _Parsed bottom) {
    final minPower = -_max(top.scale, bottom.scale);
    final maxPower = _max(top.maxPower, bottom.maxPower);
    final result = <int, int>{};
    final shown = <int, String>{};
    final struck = <int, String>{};
    var borrow = 0;
    for (var power = minPower; power <= maxPower; power++) {
      final original = top.digitAt(power);
      var working = original - borrow;
      borrow = 0;
      if (working < bottom.digitAt(power)) {
        working += 10;
        borrow = 1;
      }
      if (working != original) struck[power] = '$original';
      shown[power] = '$working';
      result[power] = working - bottom.digitAt(power);
    }
    return [
      for (var power = maxPower; power >= minPower; power--)
        _PlaceColumn(
          place: _placeName(power),
          struck: struck[power],
          top: shown[power] ?? '0',
          bottom: '${bottom.digitAt(power)}',
          result: '${result[power] ?? 0}',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'Common Core Arithmetic',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _a,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: const InputDecoration(
                labelText: 'First number',
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          DropdownButton<String>(
            value: _op,
            items: const [
              DropdownMenuItem(value: '+', child: Text('+')),
              DropdownMenuItem(value: '−', child: Text('−')),
              DropdownMenuItem(value: '×', child: Text('×')),
              DropdownMenuItem(value: '÷', child: Text('÷')),
            ],
            onChanged: (v) => setState(() => _op = v ?? '×'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _b,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: const InputDecoration(
                labelText: 'Second number',
                isDense: true,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(8),
          color: Colors.amber.shade50,
          child: const Text(
            'Show the squares draws the work. Multiplication is an area model. Addition and subtraction line the digits up by place value, including carries and borrows. Division uses partial-quotient squares.',
            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _calculate,
          child: const Text('Show the squares'),
        ),
        const SizedBox(height: 12),
        if (_work == null) Text(_message) else _WorkView(work: _work!),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Common Core Arithmetic')),
      body: body,
    );
  }
}

class _WorkView extends StatelessWidget {
  const _WorkView({required this.work});

  final _Work work;

  @override
  Widget build(BuildContext context) {
    final shown = work;
    return switch (shown) {
      _MessageWork(:final text) => Text(text),
      final _AreaWork area => _AreaDiagram(work: area),
      final _PlaceWork place => _PlaceDiagram(work: place),
      final _DivideWork divide => _DivideDiagram(work: divide),
    };
  }
}

class _AreaDiagram extends StatelessWidget {
  const _AreaDiagram({required this.work});

  final _AreaWork work;

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: work.problem,
      caption:
          'Break each number into place values. Each square is one partial product.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    const _Square('×', header: true),
                    for (final label in work.down) _Square(label, header: true),
                  ],
                ),
                for (var col = 0; col < work.across.length; col++)
                  Column(
                    children: [
                      _Square(work.across[col], header: true),
                      for (var row = 0; row < work.down.length; row++)
                        _Square(work.cells[row][col]),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Add the squares',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          _SumRow(addends: work.addends, total: work.total),
        ],
      ),
    );
  }
}

class _PlaceDiagram extends StatelessWidget {
  const _PlaceDiagram({required this.work});

  final _PlaceWork work;

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: work.problem,
      caption: work.op == '+'
          ? 'Line the digits up. A small red number is the carry into that square.'
          : 'A crossed-out digit was regrouped. The number under it is what you subtract from.',
      note: work.note,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6, bottom: 52),
                  child: Text(
                    work.op,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                ),
                for (var i = 0; i < work.columns.length; i++) ...[
                  if (work.columns[i].place.startsWith('.') &&
                      (i == 0 || !work.columns[i - 1].place.startsWith('.')))
                    const Padding(
                      padding: EdgeInsets.only(left: 2, right: 2, bottom: 48),
                      child: Text(
                        '.',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        Text(
                          work.columns[i].place,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(
                          height: 18,
                          child: Text(
                            work.columns[i].carry ?? '',
                            style: const TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        _Square(
                          work.columns[i].top,
                          struck: work.columns[i].struck,
                        ),
                        _Square(work.columns[i].bottom),
                        Container(
                          width: 52,
                          height: 2,
                          color: Colors.indigo.shade700,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                        ),
                        _Square(
                          work.columns[i].result,
                          color: Colors.green.shade50,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Answer',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              _Square(work.total, color: Colors.green.shade50),
            ],
          ),
        ],
      ),
    );
  }
}

class _DivideDiagram extends StatelessWidget {
  const _DivideDiagram({required this.work});

  final _DivideWork work;

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: work.problem,
      caption:
          'Each row is one partial quotient: that many groups of the divisor fit into what is left.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const _Square('divisor', header: true),
                _Square(work.divisor, header: true),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('into'),
                ),
                const _Square('dividend', header: true),
                _Square(work.dividend),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final step in work.steps) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _Square(step.piece),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('×'),
                  ),
                  _Square(step.divisor),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('='),
                  ),
                  _Square(step.amount),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text('left'),
                  ),
                  _Square(step.left),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 8),
          const Text('Add the quotient squares',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _SumRow(
            addends: [for (final step in work.steps) step.piece],
            total: work.quotient,
          ),
          if (work.remainder != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Remainder',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                _Square(work.remainder!, color: Colors.orange.shade50),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SumRow extends StatelessWidget {
  const _SumRow({required this.addends, required this.total});

  final List<String> addends;
  final String total;

  @override
  Widget build(BuildContext context) {
    final pieces = addends.isEmpty ? const ['0'] : addends;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < pieces.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('+'),
              ),
            _Square(pieces[i]),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text('=', style: TextStyle(fontSize: 20)),
          ),
          _Square(total, color: Colors.green.shade50),
        ],
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.caption,
    required this.child,
    this.note,
  });

  final String title;
  final String caption;
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.indigo.shade100),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(caption,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade800)),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note!,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Square extends StatelessWidget {
  const _Square(this.text, {this.header = false, this.color, this.struck});

  final String text;
  final bool header;
  final Color? color;
  final String? struck;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 52, minHeight: 44),
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color:
            color ?? (header ? const Color(0xFFE8EAF6) : Colors.amber.shade50),
        border: Border.all(color: const Color(0xFF3949AB), width: 1.5),
      ),
      child: struck == null
          ? Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: header ? 14 : 16,
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  struck!,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.red.shade700,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: Colors.red.shade700,
                  ),
                ),
                Text(
                  text,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ],
            ),
    );
  }
}

sealed class _Work {}

class _MessageWork extends _Work {
  _MessageWork(this.text);
  final String text;
}

class _AreaWork extends _Work {
  _AreaWork({
    required this.problem,
    required this.across,
    required this.down,
    required this.cells,
    required this.addends,
    required this.total,
  });

  final String problem;
  final List<String> across;
  final List<String> down;
  final List<List<String>> cells;
  final List<String> addends;
  final String total;
}

class _PlaceWork extends _Work {
  _PlaceWork({
    required this.problem,
    required this.op,
    required this.columns,
    required this.total,
    this.note,
  });

  final String problem;
  final String op;
  final String? note;
  final List<_PlaceColumn> columns;
  final String total;

  _PlaceWork relabel(String problem) {
    return _PlaceWork(
      problem: problem,
      op: op,
      columns: columns,
      total: total,
      note: note,
    );
  }
}

class _PlaceColumn {
  const _PlaceColumn({
    required this.place,
    required this.top,
    required this.bottom,
    required this.result,
    this.carry,
    this.struck,
  });

  final String place;
  final String? carry;
  final String? struck;
  final String top;
  final String bottom;
  final String result;
}

class _DivideWork extends _Work {
  _DivideWork({
    required this.problem,
    required this.dividend,
    required this.divisor,
    required this.steps,
    required this.quotient,
    required this.remainder,
  });

  final String problem;
  final String dividend;
  final String divisor;
  final List<_QuotientStep> steps;
  final String quotient;
  final String? remainder;
}

class _QuotientStep {
  const _QuotientStep({
    required this.piece,
    required this.divisor,
    required this.amount,
    required this.left,
  });

  final String piece;
  final String divisor;
  final String amount;
  final String left;
}

class _Part {
  const _Part(this.sig, this.power);
  final int sig;
  final int power;
}

class _Term {
  const _Term(this.sig, this.power);
  final int sig;
  final int power;
}

class _Parsed {
  const _Parsed({
    required this.negative,
    required this.scale,
    required this.digits,
  });

  final bool negative;
  final int scale;
  final List<int> digits;

  int get digitCount => digits.length;

  int get maxPower =>
      digits.length == 1 && digits.first == 0 ? 0 : digits.length - scale - 1;

  int get unscaledAbs {
    var value = 0;
    for (final digit in digits) {
      value = value * 10 + digit;
    }
    return value;
  }

  int digitAt(int power) {
    final index = digits.length - scale - 1 - power;
    if (index < 0 || index >= digits.length) return 0;
    return digits[index];
  }

  _Parsed absolute() => _Parsed(negative: false, scale: scale, digits: digits);

  List<_Part> parts() {
    final out = <_Part>[];
    for (var i = 0; i < digits.length; i++) {
      if (digits[i] == 0) continue;
      final power = digits.length - scale - 1 - i;
      out.add(_Part(negative ? -digits[i] : digits[i], power));
    }
    if (out.isEmpty) out.add(const _Part(0, 0));
    return out;
  }
}

_Parsed? _parse(String raw) {
  var text = raw.trim().replaceAll(' ', '').replaceAll(',', '');
  if (text.isEmpty) return null;
  var negative = false;
  if (text.startsWith('-') || text.startsWith('−')) {
    negative = true;
    text = text.substring(1);
  } else if (text.startsWith('+')) {
    text = text.substring(1);
  }
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(text)) return null;
  final pieces = text.split('.');
  final frac = pieces.length == 1 ? '' : pieces[1];
  var digits = (pieces[0] + frac).split('').map(int.parse).toList();
  while (digits.length > frac.length + 1 && digits.first == 0) {
    digits.removeAt(0);
  }
  if (digits.every((digit) => digit == 0)) {
    return const _Parsed(negative: false, scale: 0, digits: [0]);
  }
  return _Parsed(negative: negative, scale: frac.length, digits: digits);
}

String _plain(_Parsed number) {
  final body = _formatScaled(number.unscaledAbs, -number.scale);
  return number.negative ? '−$body' : body;
}

String _partLabel(_Part part) => _formatScaled(part.sig, part.power);

String _termLabel(_Term term) => _formatScaled(term.sig, term.power);

_Term _sum(List<_Term> terms) {
  if (terms.isEmpty) return const _Term(0, 0);
  var minPower = terms.first.power;
  for (final term in terms) {
    if (term.power < minPower) minPower = term.power;
  }
  var total = 0;
  for (final term in terms) {
    total += term.sig * _pow10(term.power - minPower);
  }
  return _Term(total, minPower);
}

String _columnsValue(List<_PlaceColumn> columns) {
  final digits = columns.map((column) => column.result).join();
  final dot = columns.indexWhere((column) => column.place.startsWith('.'));
  if (dot < 0) return digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final whole = digits.substring(0, dot).replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final frac = digits.substring(dot).replaceFirst(RegExp(r'0+$'), '');
  if (frac.isEmpty) return whole.isEmpty ? '0' : whole;
  return '${whole.isEmpty ? '0' : whole}.$frac';
}

String _placeName(int power) {
  if (power >= 0) {
    if (power == 0) return '1s';
    return '${_pow10(power)}s';
  }
  return '.${'0' * (-power - 1)}1';
}

String _formatScaled(int sig, int power) {
  if (sig == 0) return '0';
  final negative = sig < 0;
  var digits = sig.abs().toString();
  String body;
  if (power >= 0) {
    body = '$digits${'0' * power}';
  } else {
    final places = -power;
    if (digits.length <= places) {
      digits = digits.padLeft(places, '0');
      body = '0.$digits'.replaceFirst(RegExp(r'0+$'), '');
      if (body.endsWith('.')) body = body.substring(0, body.length - 1);
    } else {
      final cut = digits.length - places;
      final whole = digits.substring(0, cut);
      final frac = digits.substring(cut).replaceFirst(RegExp(r'0+$'), '');
      body = frac.isEmpty ? whole : '$whole.$frac';
    }
  }
  return negative ? '−$body' : body;
}

int _absCompare(_Parsed a, _Parsed b) {
  final scale = _max(a.scale, b.scale);
  final left = a.unscaledAbs * _pow10(scale - a.scale);
  final right = b.unscaledAbs * _pow10(scale - b.scale);
  return left.compareTo(right);
}

int _max(int a, int b) => a > b ? a : b;

int _pow10(int n) {
  var value = 1;
  for (var i = 0; i < n; i++) {
    value *= 10;
  }
  return value;
}
