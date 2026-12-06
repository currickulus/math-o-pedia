import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/screens/mortar_screen.dart';
import 'package:math_o_pedia/utils/mortar_ballistics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MortarResult solve({
    double range = 2500,
    double rangeWind = 0,
    double pressureScale = 1,
  }) {
    final air = standardAtmosphere(1200);
    return solveMortar(
      charge: 3,
      rangeM: range,
      altitudeM: 1200,
      verticalIntervalM: 0,
      azimuthMils: 3200,
      latitudeDeg: 36.2,
      temperatureC: double.parse(air.temperatureC.toStringAsFixed(1)),
      pressureHpa:
          double.parse(air.pressureHpa.toStringAsFixed(1)) * pressureScale,
      rangeWindMps: rangeWind,
      crosswindMps: 0,
    );
  }

  MortarSolution success(MortarResult result) {
    expect(result, isA<MortarSuccess>());
    return (result as MortarSuccess).solution;
  }

  test('standard air uses the firing table without a range correction', () {
    final solution = success(solve());
    expect(solution.modelMaxRange, greaterThan(4700));
    expect(solution.chart.elevationMils, inInclusiveRange(1280, 1380));
    expect(solution.chart.driftMils, inInclusiveRange(15, 30));
    expect(solution.chart.timeOfFlight, inInclusiveRange(40, 50));
    expect(solution.chart.rangePerMps, greaterThan(0));
    expect(solution.chart.rangePerKnotTail, greaterThan(0));
    expect(solution.chart.rangePerKnotHead, lessThan(0));
    expect(solution.chart.milsPerKnotCross, greaterThan(0));
    expect(solution.chart.rangePerPercentDensity, lessThan(0));
    expect(solution.rangeIncreaseM.abs(), lessThan(2));
    expect(solution.commandRange, closeTo(2500, 2));
    expect(solution.rows.any((row) => (row.range - 2500).abs() < 1), isTrue);
    expect(solution.commandAzimuthMils, lessThan(3200));
  });

  test('tail wind and denser air move the command range', () {
    final calm = success(solve());
    final tail = success(solve(rangeWind: 5));
    expect(tail.rangeIncreaseM, greaterThan(20));
    expect(tail.commandRange, lessThan(calm.commandRange - 20));
    expect(tail.commandElevationMils, greaterThan(calm.commandElevationMils));

    final dense = success(solve(pressureScale: 1.08));
    expect(dense.densityPercent, greaterThan(5));
    expect(dense.commandRange, greaterThan(calm.commandRange + 20));
    expect(dense.commandElevationMils, lessThan(calm.commandElevationMils));
  });

  test('a range past the drag limit is rejected', () {
    final result = solve(range: 9000);
    expect(result, isA<MortarFailure>());
    expect((result as MortarFailure).message, contains('charge 3'));
  });

  testWidgets('calculate renders the firing table', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: MortarScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle();

    final math = tester.widget<Math>(find.byType(Math));
    expect(find.text(math.tex), findsNothing, reason: math.tex);
    expect(math.tex, contains(r'v_0 = 260'));
    expect(math.tex, contains(r'\text{Drift }'));
    expect(math.tex, contains(r'+1\%\ \text{density'));
    expect(math.tex, isNot(contains(r'$')));
    expect(find.text('Firing table, charge 3'), findsOneWidget);
    expect(find.text('Drift mils'), findsOneWidget);
    expect(find.text('Tail 1 kt'), findsOneWidget);
    expect(find.text('+1% ρ'), findsOneWidget);
    expect(find.text('Cross 1 kt'), findsOneWidget);
  });
}
