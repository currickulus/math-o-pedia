import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

import '../utils/rational.dart';

/// Drill-string weight and trip failure risk (oilfield units).
///
/// Inputs: pipe sections (length, weight/ft, OD, grade tensile strength),
/// mud weight, measured depth, optional friction factor.
/// Outputs: air weight, buoyant weight, estimated hook load,
/// tensile margin, and a simple buckling-risk indicator for trip-in.
class DrillStringScreen extends StatefulWidget {
  const DrillStringScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DrillStringScreen> createState() => _DrillStringScreenState();
}

class _PipeSection {
  final TextEditingController length = TextEditingController(text: '5000');
  final TextEditingController weightPerFt = TextEditingController(text: '19.5');
  final TextEditingController od = TextEditingController(text: '5');
  final TextEditingController id = TextEditingController(text: '4.276');
  final TextEditingController tensile =
      TextEditingController(text: '436000'); // lb
  final TextEditingController name = TextEditingController(text: '5" DP');

  void dispose() {
    length.dispose();
    weightPerFt.dispose();
    od.dispose();
    id.dispose();
    tensile.dispose();
    name.dispose();
  }
}

class _DrillStringScreenState extends State<DrillStringScreen> {
  final List<_PipeSection> _sections = [_PipeSection()];
  final TextEditingController _mud = TextEditingController(text: '12');
  final TextEditingController _depth = TextEditingController(text: '10000');
  final TextEditingController _friction = TextEditingController(text: '0.25');
  final TextEditingController _safety = TextEditingController(text: '1.25');
  final TextEditingController _surfTemp = TextEditingController(text: '70');
  final TextEditingController _grad =
      TextEditingController(text: '1.2'); // °F/100 ft
  final TextEditingController _obGrad =
      TextEditingController(text: '1.0'); // psi/ft
  final TextEditingController _rockStrength =
      TextEditingController(text: '5000'); // psi UCS
  final TextEditingController _annVel =
      TextEditingController(text: '120'); // ft/min
  final TextEditingController _holeSize =
      TextEditingController(text: '8.5'); // in

  String _output = 'Enter sections and press Calculate.';

  static const double _steelPpg = 65.5; // approx. steel density

  @override
  void dispose() {
    for (final s in _sections) {
      s.dispose();
    }
    _mud.dispose();
    _depth.dispose();
    _friction.dispose();
    _safety.dispose();
    _surfTemp.dispose();
    _grad.dispose();
    _obGrad.dispose();
    _rockStrength.dispose();
    _annVel.dispose();
    _holeSize.dispose();
    super.dispose();
  }

  void _addSection() => setState(() => _sections.add(_PipeSection()));
  void _removeSection(int i) {
    if (_sections.length <= 1) return;
    setState(() {
      _sections[i].dispose();
      _sections.removeAt(i);
    });
  }

  String _fmt(double v) {
    if (!v.isFinite) return '—';
    return rationalTex(v);
  }

  void _calculate() {
    final mud = double.tryParse(_mud.text.trim()) ?? 12.0;
    final md = double.tryParse(_depth.text.trim()) ?? 0.0;
    final ff = double.tryParse(_friction.text.trim()) ?? 0.25;
    final sf = double.tryParse(_safety.text.trim()) ?? 1.25;
    final tSurf = double.tryParse(_surfTemp.text.trim()) ?? 70.0;
    final grad = double.tryParse(_grad.text.trim()) ?? 1.2;
    final obGrad = double.tryParse(_obGrad.text.trim()) ?? 1.0;
    final ucs = double.tryParse(_rockStrength.text.trim()) ?? 5000.0;
    final annVel = double.tryParse(_annVel.text.trim()) ?? 120.0;
    final hole = double.tryParse(_holeSize.text.trim()) ?? 8.5;

    double airWeight = 0;
    double totalLength = 0;
    double minTensile = double.infinity;
    String weakest = '';

    for (final s in _sections) {
      final L = double.tryParse(s.length.text.trim()) ?? 0;
      final w = double.tryParse(s.weightPerFt.text.trim()) ?? 0;
      final t = double.tryParse(s.tensile.text.trim()) ?? 0;
      if (L <= 0 || w <= 0) continue;
      airWeight += L * w;
      totalLength += L;
      if (t > 0 && t < minTensile) {
        minTensile = t;
        weakest = s.name.text.trim().isEmpty ? 'section' : s.name.text.trim();
      }
    }

    if (airWeight <= 0) {
      setState(() => _output = 'Enter at least one valid pipe section.');
      return;
    }

    final bf = 1.0 - (mud / _steelPpg);
    final buoyant = airWeight * bf;

    // Simple drag estimate: friction factor × buoyant weight × (contact fraction)
    // Contact fraction rises with measured depth relative to total pipe.
    final contact =
        md > 0 && totalLength > 0 ? math.min(1.0, md / totalLength) : 0.5;
    final drag = ff * buoyant * contact;
    final hookOut = buoyant + drag;
    final hookIn = buoyant - drag; // slack-off on trip in

    // Tensile margin (trip out)
    final allowable = minTensile.isFinite ? minTensile / sf : double.nan;
    final margin = allowable.isFinite ? (allowable - hookOut) : double.nan;
    final marginPct = allowable.isFinite && allowable > 0
        ? (margin / allowable) * 100
        : double.nan;

    // Buckling risk indicator (trip in): compressive load vs a rough critical load
    // Using a simplified Euler-style check on the lowest section.
    double bucklingRisk = 0; // 0–1
    if (_sections.isNotEmpty) {
      final s = _sections.last;
      final od = double.tryParse(s.od.text.trim()) ?? 5.0;
      final id = double.tryParse(s.id.text.trim()) ?? 4.0;
      final L = double.tryParse(s.length.text.trim()) ?? 1000;
      // Moment of inertia (in^4) for annular section
      final I = (math.pi / 64.0) * (math.pow(od, 4) - math.pow(id, 4));
      // Approximate critical load (lb) — very simplified, ignores curvature
      final E = 30e6; // psi
      final Fcrit = (2 * math.pi * math.pi * E * I) / (L * L) * 12; // rough
      final compressive = math.max(0.0, -hookIn);
      if (Fcrit > 0) bucklingRisk = (compressive / Fcrit).clamp(0.0, 2.0);
    }

    final riskLabel = bucklingRisk > 0.8
        ? r'\textcolor{red}{\text{High buckling risk on trip-in}}'
        : bucklingRisk > 0.4
            ? r'\textcolor{orange}{\text{Moderate buckling risk}}'
            : r'\textcolor{green}{\text{Low buckling risk}}';

    // Temperature and pressures at depth
    final temp = tSurf + (grad / 100.0) * md;
    final hydro = 0.052 * mud * md; // psi
    final overburden = obGrad * md; // psi
    final effective = overburden - hydro; // approx. effective stress

    // Simple plasticity / yield reduction with depth (temperature + confining)
    // Yield strength drops roughly with temperature; confining pressure increases ductility.
    final tempFactor = math.max(0.3, 1.0 - (temp - tSurf) / 800.0);
    final confFactor = math.max(0.4, 1.0 - effective / 20000.0);
    final yieldEst = ucs * tempFactor * confFactor;

    // Annular pressure / cuttings transport (simplified)
    // Pressure drop in annulus ≈ friction × density × velocity² term, scaled.
    // ECD increase from annular losses.
    final pipeOd = _sections.isNotEmpty
        ? (double.tryParse(_sections.first.od.text.trim()) ?? 5.0)
        : 5.0;
    final annArea =
        (math.pi / 4.0) * (hole * hole - pipeOd * pipeOd) / 144.0; // ft²
    final flow = annVel *
        annArea *
        7.48; // approx gal/min scale factor omitted; relative
    // Simplified annular pressure loss (psi) — order-of-magnitude
    final annLoss = 0.00008 * mud * annVel * annVel * (md / 1000.0);
    final ecd = mud + (annLoss / (0.052 * math.max(md, 1)));
    final circPressure = hydro + annLoss;

    final lines = <String>[
      r'\textbf{Air weight:} ' + _fmt(airWeight) + r'\,\text{lb}',
      r'\textbf{Buoyancy factor:} ' + rationalTex(bf),
      r'\textbf{Buoyant weight:} ' + _fmt(buoyant) + r'\,\text{lb}',
      r'\textbf{Estimated drag:} ' + _fmt(drag) + r'\,\text{lb}',
      r'\textbf{Hook load (trip out):} ' + _fmt(hookOut) + r'\,\text{lb}',
      r'\textbf{Slack-off (trip in):} ' + _fmt(hookIn) + r'\,\text{lb}',
      '',
      r'\textbf{Weakest tensile rating:} ' +
          (minTensile.isFinite
              ? _fmt(minTensile) + r'\,\text{lb} (' + weakest + ')'
              : r'\text{not entered}'),
      r'\textbf{Allowable (÷ SF):} ' +
          (allowable.isFinite ? _fmt(allowable) + r'\,\text{lb}' : '—'),
      r'\textbf{Tensile margin:} ' +
          (margin.isFinite
              ? _fmt(margin) + r'\,\text{lb} (' + _fmt(marginPct) + r'\%)'
              : '—'),
      '',
      riskLabel,
      '',
      r'\textbf{Temperature at depth:} ' + _fmt(temp) + r'\,^\circ\text{F}',
      r'\textbf{Hydrostatic (mud):} ' + _fmt(hydro) + r'\,\text{psi}',
      r'\textbf{Overburden:} ' + _fmt(overburden) + r'\,\text{psi}',
      r'\textbf{Effective stress:} ' + _fmt(effective) + r'\,\text{psi}',
      r'\textbf{Est. rock yield (depth):} ' + _fmt(yieldEst) + r'\,\text{psi}',
      '',
      r'\textbf{Annular pressure loss:} ' + _fmt(annLoss) + r'\,\text{psi}',
      r'\textbf{Circulating pressure:} ' + _fmt(circPressure) + r'\,\text{psi}',
      r'\textbf{ECD:} ' + rationalTex(ecd) + r'\,\text{ppg}',
    ];

    final body =
        lines.where((l) => l.isNotEmpty).map((l) => '& $l').join(r' \\ ');
    setState(() {
      _output = 'LATEX:\\begin{aligned}$body\\end{aligned}';
    });
  }

  Widget _sectionCard(int i) {
    final s = _sections[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: s.name,
                    decoration: const InputDecoration(
                      labelText: 'Section name',
                      isDense: true,
                    ),
                  ),
                ),
                if (_sections.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _removeSection(i),
                  ),
              ],
            ),
            Row(children: [
              Expanded(child: _num(s.length, 'Length (ft)')),
              const SizedBox(width: 6),
              Expanded(child: _num(s.weightPerFt, 'lb/ft')),
            ]),
            Row(children: [
              Expanded(child: _num(s.od, 'OD (in)')),
              const SizedBox(width: 6),
              Expanded(child: _num(s.id, 'ID (in)')),
            ]),
            _num(s.tensile, 'Tensile rating (lb)'),
          ],
        ),
      ),
    );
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
        const Text('Pipe sections',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        ...List.generate(_sections.length, _sectionCard),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addSection,
            icon: const Icon(Icons.add),
            label: const Text('Add section'),
          ),
        ),
        const Divider(),
        Row(children: [
          Expanded(child: _num(_mud, 'Mud weight (ppg)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_depth, 'Measured depth (ft)')),
        ]),
        Row(children: [
          Expanded(child: _num(_friction, 'Friction factor')),
          const SizedBox(width: 8),
          Expanded(child: _num(_safety, 'Safety factor')),
        ]),
        const SizedBox(height: 8),
        const Text('Depth environment',
            style: TextStyle(fontWeight: FontWeight.bold)),
        Row(children: [
          Expanded(child: _num(_surfTemp, 'Surface temp (°F)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_grad, 'Gradient (°F/100 ft)')),
        ]),
        Row(children: [
          Expanded(child: _num(_obGrad, 'Overburden (psi/ft)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_rockStrength, 'Rock UCS (psi)')),
        ]),
        Row(children: [
          Expanded(child: _num(_holeSize, 'Hole size (in)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_annVel, 'Annular vel (ft/min)')),
        ]),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _calculate,
          child: const Text('Calculate'),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          color: Colors.grey.shade100,
          child: _output.startsWith('LATEX:')
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Math(
                    _output.substring(6),
                    displayMode: true,
                    fontSize: 15,
                  ),
                )
              : Text(_output),
        ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Drill String Weight & Trip Risk')),
      body: body,
    );
  }
}
