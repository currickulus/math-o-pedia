import 'package:flutter/material.dart';
import 'package:katex/katex.dart';

import '../utils/mortar_ballistics.dart';

/// 80 mm mortar fire direction with a computed firing table.
///
/// The table includes quadratic drag, rightward drift, and unit corrections
/// for wind, air temperature, and air density.
class MortarScreen extends StatefulWidget {
  const MortarScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<MortarScreen> createState() => _MortarScreenState();
}

class _MortarScreenState extends State<MortarScreen> {
  int _charge = 3;
  final TextEditingController _range = TextEditingController(text: '2500');
  final TextEditingController _elevDiff = TextEditingController(text: '0');
  final TextEditingController _azimuth = TextEditingController(text: '3200');
  final TextEditingController _lat = TextEditingController(text: '36.2');
  final TextEditingController _firingElev = TextEditingController(text: '1200');
  late final TextEditingController _temp;
  late final TextEditingController _pressure;
  final TextEditingController _rangeWind = TextEditingController(text: '0');
  final TextEditingController _crosswind = TextEditingController(text: '0');

  String _output = 'Select charge and enter data, then Calculate.';
  MortarSolution? _solution;

  @override
  void initState() {
    super.initState();
    final air = standardAtmosphere(1200);
    _temp = TextEditingController(text: air.temperatureC.toStringAsFixed(1));
    _pressure = TextEditingController(text: air.pressureHpa.toStringAsFixed(1));
  }

  @override
  void dispose() {
    _range.dispose();
    _elevDiff.dispose();
    _azimuth.dispose();
    _lat.dispose();
    _firingElev.dispose();
    _temp.dispose();
    _pressure.dispose();
    _rangeWind.dispose();
    _crosswind.dispose();
    super.dispose();
  }

  String _fmt(double v, {int dec = 1}) {
    if (!v.isFinite) return '—';
    return v.toStringAsFixed(dec);
  }

  double? _read(TextEditingController controller) {
    return double.tryParse(controller.text.trim());
  }

  void _calculate() {
    final range = _read(_range);
    final dH = _read(_elevDiff);
    final azimuth = _read(_azimuth);
    final latitude = _read(_lat);
    final altitude = _read(_firingElev);
    final temperature = _read(_temp);
    final pressure = _read(_pressure);
    final rangeWind = _read(_rangeWind);
    final crosswind = _read(_crosswind);
    if (range == null ||
        dH == null ||
        azimuth == null ||
        latitude == null ||
        altitude == null ||
        temperature == null ||
        pressure == null ||
        rangeWind == null ||
        crosswind == null) {
      setState(() {
        _solution = null;
        _output = 'Enter valid numbers in every field.';
      });
      return;
    }

    final result = solveMortar(
      charge: _charge,
      rangeM: range,
      altitudeM: altitude,
      verticalIntervalM: dH,
      azimuthMils: azimuth,
      latitudeDeg: latitude,
      temperatureC: temperature,
      pressureHpa: pressure,
      rangeWindMps: rangeWind,
      crosswindMps: crosswind,
    );
    setState(() {
      switch (result) {
        case MortarFailure(:final message):
          _solution = null;
          _output = message;
        case MortarSuccess(:final solution):
          _solution = solution;
          _output = _latex(solution);
      }
    });
  }

  String _latex(MortarSolution s) {
    final lines = <String>[
      r'\textbf{Charge ' + s.charge.toString() + r' firing table}',
      r'\text{Muzzle velocity } v_0 = ' +
          _fmt(s.muzzleVelocity, dec: 0) +
          r'\,\text{m/s}',
      r'\text{Drag-limited max range } ' +
          _fmt(s.modelMaxRange, dec: 0) +
          r'\,\text{m}',
      r'\text{Representative published max } ' +
          _fmt(s.publishedMaxRange, dec: 0) +
          r'\,\text{m}',
      r'\text{Standard air at } ' +
          _fmt(s.altitudeM, dec: 0) +
          r'\,\text{m: } T = ' +
          _fmt(s.standardAir.temperatureC, dec: 1) +
          r'^\circ\text{C},\ P = ' +
          _fmt(s.standardAir.pressureHpa, dec: 1) +
          r'\,\text{hPa},\ \rho = ' +
          _fmt(s.standardAir.density, dec: 3) +
          r'\,\text{kg/m}^3',
      '',
      r'\textbf{Chart range } ' + _fmt(s.chartRange, dec: 0) + r'\,\text{m}',
      r'\text{Elevation } ' +
          _fmt(s.chart.elevationMils, dec: 0) +
          r'\,\text{mils} = ' +
          _fmt(s.chart.elevationDeg, dec: 1) +
          r'^\circ',
      r'\text{Time of flight } ' +
          _fmt(s.chart.timeOfFlight, dec: 1) +
          r'\,\text{s}',
      r'\text{Drift } ' +
          _fmt(s.chart.driftMils, dec: 1) +
          r'\,\text{mils right}',
      '',
      r'\textbf{Unit corrections from the chart-range row}',
      r'+1\,\text{m/s muzzle velocity: } ' +
          _fmt(s.chart.rangePerMps, dec: 1) +
          r'\,\text{m}',
      r'+1\,\text{knot tail wind: } ' +
          _fmt(s.chart.rangePerKnotTail, dec: 1) +
          r'\,\text{m}',
      r'+1\,\text{knot head wind: } ' +
          _fmt(s.chart.rangePerKnotHead, dec: 1) +
          r'\,\text{m}',
      r'+1\,\text{knot crosswind: } ' +
          _fmt(s.chart.milsPerKnotCross, dec: 1) +
          r'\,\text{mils}',
      r'+1\%\ \text{temperature, same density: } ' +
          _fmt(s.chart.rangePerPercentTemp, dec: 1) +
          r'\,\text{m}',
      r'+1\%\ \text{density: } ' +
          _fmt(s.chart.rangePerPercentDensity, dec: 1) +
          r'\,\text{m}',
      '',
      r'\textbf{Entered meteorology}',
      r'\Delta T = ' +
          _fmt(s.temperaturePercent, dec: 2) +
          r'\%,\ \Delta\rho = ' +
          _fmt(s.densityPercent, dec: 2) +
          r'\%',
      r'\text{Range wind } ' +
          _fmt(s.rangeWindMps, dec: 1) +
          r'\,\text{m/s, positive with the bomb}',
      r'\text{Crosswind } ' +
          _fmt(s.crosswindMps, dec: 1) +
          r'\,\text{m/s, positive toward the right}',
      r'\text{Range change } = ' +
          _fmt(s.rangeIncreaseM, dec: 1) +
          r'\,\text{m}',
      r'\text{Command range } = ' +
          _fmt(s.chartRange, dec: 0) +
          r' - (' +
          _fmt(s.rangeIncreaseM, dec: 1) +
          r') = ' +
          _fmt(s.commandRange, dec: 1) +
          r'\,\text{m}',
      r'\text{Command elevation } ' +
          _fmt(s.commandElevationMils, dec: 0) +
          r'\,\text{mils}',
      r'\text{Angle of site } ' + _fmt(s.siteMils, dec: 1) + r'\,\text{mils}',
      r'\text{Quadrant elevation } ' +
          _fmt(s.quadrantElevationMils, dec: 0) +
          r'\,\text{mils}',
      '',
      r'\textbf{Deflection}',
      r'\text{Drift } ' + _fmt(s.driftMils, dec: 1) + r'\,\text{mils right}',
      r'\text{Crosswind } ' +
          _fmt(s.crosswindMils, dec: 1) +
          r'\,\text{mils right}',
      r'\text{Coriolis } ' +
          _fmt(s.coriolisMils, dec: 1) +
          r'\,\text{mils right}',
      r'\text{Aim left } ' +
          _fmt(s.deflectionLeftMils, dec: 1) +
          r'\,\text{mils}',
      r'\text{Command azimuth } ' +
          _fmt(s.commandAzimuthMils, dec: 0) +
          r'\,\text{mils}',
      '',
      r'\textbf{Firing altitude } ' + _fmt(s.altitudeM, dec: 0) + r'\,\text{m}',
      r'\textbf{Target altitude } ' +
          _fmt(s.altitudeM + s.verticalIntervalM, dec: 0) +
          r'\,\text{m}',
    ];
    final body = lines
        .where((line) => line.isNotEmpty)
        .map((line) => '& $line')
        .join(r' \\ ');
    return 'LATEX:\\begin{aligned}$body\\end{aligned}';
  }

  Widget _num(TextEditingController c, String label) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(labelText: label, isDense: true),
    );
  }

  Widget _table(MortarSolution solution) {
    String cell(double value, int decimals) => value.toStringAsFixed(decimals);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 40,
        dataRowMinHeight: 28,
        dataRowMaxHeight: 36,
        horizontalMargin: 10,
        columnSpacing: 16,
        columns: const [
          DataColumn(label: Text('Range m')),
          DataColumn(label: Text('Elev mils')),
          DataColumn(label: Text('TOF s')),
          DataColumn(label: Text('Drift mils')),
          DataColumn(label: Text('+1 m/s')),
          DataColumn(label: Text('Tail 1 kt')),
          DataColumn(label: Text('Head 1 kt')),
          DataColumn(label: Text('Cross 1 kt')),
          DataColumn(label: Text('+1% T')),
          DataColumn(label: Text('+1% ρ')),
        ],
        rows: [
          for (final row in solution.rows)
            DataRow(
              color: (row.range - solution.chartRange).abs() < 1
                  ? const WidgetStatePropertyAll(Color(0xFFFFF8E1))
                  : null,
              cells: [
                DataCell(Text(cell(row.range, 0))),
                DataCell(Text(cell(row.elevationMils, 0))),
                DataCell(Text(cell(row.timeOfFlight, 1))),
                DataCell(Text(cell(row.driftMils, 1))),
                DataCell(Text(cell(row.rangePerMps, 1))),
                DataCell(Text(cell(row.rangePerKnotTail, 1))),
                DataCell(Text(cell(row.rangePerKnotHead, 1))),
                DataCell(Text(cell(row.milsPerKnotCross, 1))),
                DataCell(Text(cell(row.rangePerPercentTemp, 1))),
                DataCell(Text(cell(row.rangePerPercentDensity, 1))),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final solution = _solution;
    final body = ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('80 mm Mortar — Fire Direction',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        Row(children: [
          const Text('Charge (increments): '),
          ...[1, 2, 3].map((c) => Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  label: Text('$c'),
                  selected: _charge == c,
                  onSelected: (_) => setState(() => _charge = c),
                ),
              )),
        ]),
        const SizedBox(height: 8),
        _num(_range, 'Target range (m)'),
        Row(children: [
          Expanded(child: _num(_elevDiff, 'Elev. difference (m)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_azimuth, 'Azimuth (mils)')),
        ]),
        Row(children: [
          Expanded(child: _num(_lat, 'Latitude (°)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_firingElev, 'Firing elevation (m)')),
        ]),
        Row(children: [
          Expanded(child: _num(_temp, 'Air temperature (°C)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_pressure, 'Pressure (hPa)')),
        ]),
        Row(children: [
          Expanded(child: _num(_rangeWind, 'Range wind (m/s, + tail)')),
          const SizedBox(width: 8),
          Expanded(child: _num(_crosswind, 'Crosswind (m/s, + right)')),
        ]),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(8),
          color: Colors.amber.shade50,
          child: const Text(
            'Computed firing table for a representative 80 mm bomb. Drag shortens the trajectory, drift is to the right, and each row has unit corrections for a 1-knot wind, a 1% temperature change at the same density, and a 1% density change. Standard air is the atmosphere at the firing altitude. The highlighted row is the chart range. This is not a measured service firing table.',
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
                  child: Math(
                    _output.substring(6),
                    displayMode: true,
                    fontSize: 14,
                  ),
                )
              : Text(_output),
        ),
        if (solution != null) ...[
          const SizedBox(height: 12),
          Text(
            'Firing table, charge ${solution.charge}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          _table(solution),
        ],
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('80 mm Mortar Calculations')),
      body: body,
    );
  }
}
