import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/main.dart';
import 'package:math_o_pedia/screens/inflation_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('inflation is listed under Professional Tools', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HomeTree()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Professional Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Inflation Model'), findsOneWidget);

    await tester.tap(find.text('Inflation Model'));
    await tester.pumpAndSettle();
    expect(find.byType(InflationScreen), findsOneWidget);
  });

  testWidgets('2.5 percent for 100 years renders', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: InflationScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle();

    final formula = tester.widget<Math>(find.byType(Math));
    expect(find.text(formula.tex), findsNothing, reason: formula.tex);
    expect(formula.tex, contains(r'i = \frac{5}{2}\%'));
    expect(formula.tex, contains(r'\frac{5576145}{472006}'));
    expect(formula.tex, contains(r'\frac{328358497}{303650}\%'));
    expect(formula.tex, contains(r'\$0.08'));
    expect(formula.tex, contains(r'\$11.81'));
    expect(formula.tex, contains(r'\$'));

    expect(find.textContaining('Worthless at year 186'), findsOneWidget);
    expect(find.text('Real value'), findsOneWidget);
    expect(find.text('Value lost'), findsOneWidget);
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    final worthless = math.log(100) / math.log(1.025);
    expect(chart.data.maxX, closeTo(worthless, 0.01));
    final real = chart.data.lineBarsData[1].spots;
    final delta = chart.data.lineBarsData[2].spots;
    expect(real.first.y, closeTo(1, 1e-9));
    expect(real.last.y, closeTo(0.01, 1e-4));
    expect(delta.first.y, closeTo(0, 1e-9));
    expect(delta.last.y, closeTo(0.99, 1e-4));
    expect(chart.data.extraLinesData.verticalLines.single.x, 100);
  });

  testWidgets('a zero rate does not invent a worthless year', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: InflationScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '0');
    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle();

    expect(find.textContaining('does not make the amount worthless'),
        findsOneWidget);
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.data.maxX, 100);
    expect(chart.data.lineBarsData[1].spots.last.y, closeTo(1, 1e-9));
    expect(chart.data.lineBarsData[2].spots.last.y, closeTo(0, 1e-9));
  });
}
