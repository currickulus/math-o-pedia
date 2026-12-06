import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

class UnemploymentScreen extends StatefulWidget {
  const UnemploymentScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<UnemploymentScreen> createState() => _UnemploymentScreenState();
}

class _UnemploymentScreenState extends State<UnemploymentScreen> {
  final TextEditingController _employed =
      TextEditingController(text: '160000000');
  final TextEditingController _unemployed =
      TextEditingController(text: '7000000');
  final TextEditingController _marginallyAttached =
      TextEditingController(text: '1500000');
  final TextEditingController _partTimeEconomic =
      TextEditingController(text: '4000000');
  final TextEditingController _population =
      TextEditingController(text: '270000000');

  String _output = 'Enter values and press Calculate.';

  @override
  void dispose() {
    _employed.dispose();
    _unemployed.dispose();
    _marginallyAttached.dispose();
    _partTimeEconomic.dispose();
    _population.dispose();
    super.dispose();
  }

  String _fmtRate(double v) {
    if (!v.isFinite) return '—';
    return v.toStringAsFixed(1) + r'\%';
  }

  String _fmtInt(double v) {
    if (!v.isFinite) return '—';
    return v.round().toString();
  }

  double? _read(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  void _calculate() {
    final employed = _read(_employed.text);
    final unemployed = _read(_unemployed.text);
    final marginal = _read(_marginallyAttached.text);
    final partTime = _read(_partTimeEconomic.text);
    final pop = _read(_population.text);

    if (employed == null ||
        unemployed == null ||
        marginal == null ||
        partTime == null ||
        pop == null) {
      setState(() => _output = 'Enter a number in every field.');
      return;
    }

    final errors = <String>[];
    if (employed < 0 || unemployed < 0 || marginal < 0 || partTime < 0) {
      errors.add(
          'Employment, unemployment, and the supplemental counts must be non-negative.');
    }
    if (pop <= 0) {
      errors.add('Population must be greater than zero.');
    }
    final laborForce = employed + unemployed;
    if (laborForce > pop + 1e-6) {
      errors.add(
          'Labor force ($laborForce) cannot exceed the civilian population ($pop).');
    }
    final u6Num = unemployed + marginal + partTime;
    final u6Den = laborForce + marginal;
    if (u6Num > u6Den + 1e-6) {
      errors.add('U-6 numerator exceeds its denominator.');
    }
    if (errors.isNotEmpty) {
      setState(() => _output = errors.join('\n'));
      return;
    }

    final u3 = laborForce > 0 ? (unemployed / laborForce) * 100 : double.nan;
    final u6 = u6Den > 0 ? (u6Num / u6Den) * 100 : double.nan;
    final lfpr = (laborForce / pop) * 100;

    final lines = <String>[
      r'\textbf{Labor force}',
      r'\text{Labor force} = \text{Employed} + \text{Unemployed} = ' +
          _fmtInt(laborForce),
      '',
      r'\textbf{U-3 (official unemployment rate)}',
      r'U_3 = \dfrac{\text{Unemployed}}{\text{Labor force}} \times 100 = ' +
          _fmtRate(u3),
      '',
      r'\textbf{U-6 (broader / underemployment rate)}',
      r'U_6 = \dfrac{\text{Unemployed} + \text{Marginally attached} + \text{Part-time for economic reasons}}{\text{Labor force} + \text{Marginally attached}} \times 100',
      r'U_6 = ' + _fmtRate(u6),
      '',
      r'\textbf{Labor force participation rate}',
      r'\text{LFPR} = \dfrac{\text{Labor force}}{\text{Civilian non-institutional population}} \times 100 = ' +
          _fmtRate(lfpr),
    ];

    final body =
        lines.where((l) => l.isNotEmpty).map((l) => '& $l').join(r' \\ ');
    setState(() {
      _output = 'LATEX:\\begin{aligned}$body\\end{aligned}';
    });
  }

  Widget _num(TextEditingController c, String label) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Unemployment Rates (U-3 / U-6)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        _num(_employed, 'Employed'),
        _num(_unemployed, 'Unemployed (actively looking)'),
        _num(_marginallyAttached, 'Marginally attached (incl. discouraged)'),
        _num(_partTimeEconomic, 'Part-time for economic reasons'),
        _num(_population, 'Civilian non-institutional population'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(8),
          color: Colors.amber.shade50,
          child: const Text(
            'U-3 is the official rate (unemployed ÷ labor force). U-6 adds marginally attached workers and people working part-time who want full-time work. LFPR uses the civilian non-institutional population as the denominator.',
            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton(onPressed: _calculate, child: const Text('Calculate')),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          color: Colors.grey.shade100,
          child: _output.startsWith('LATEX:')
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Math(_output.substring(6),
                      displayMode: true, fontSize: 14),
                )
              : Text(_output),
        ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Unemployment Rates')),
      body: body,
    );
  }
}
