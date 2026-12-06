import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/screens/logarithmic_functions_screen.dart';
import 'package:math_o_pedia/widgets/global_calculus_keyboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> solve(WidgetTester tester) async {
    await tester.tap(find.text('Solve / Graph'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openMode(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> setMath(WidgetTester tester, int index, String value) async {
    final field = tester.widget<CalculusMathField>(
      find.byType(CalculusMathField).at(index),
    );
    field.controller.clear();
    if (value.isNotEmpty) field.controller.addLeaf(value);
    await tester.pump();
  }

  void expectMath(WidgetTester tester, String snippet) {
    final math = tester.widget<Math>(find.byType(Math));
    expect(math.tex, contains(snippet), reason: math.tex);
    // A failed KaTeX parse is rendered as the raw source in red text.
    expect(find.text(math.tex), findsNothing);
  }

  testWidgets('Logarithmic Functions opens on Convert', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(home: LogarithmicFunctionsScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LogarithmicFunctionsScreen), findsOneWidget);
    expect(find.text('Convert'), findsOneWidget);
    expect(find.text('Solve / Graph'), findsOneWidget);
  });

  testWidgets('sample problems solve and render', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester
        .pumpWidget(const MaterialApp(home: LogarithmicFunctionsScreen()));
    await tester.pumpAndSettle();

    await solve(tester);
    expectMath(tester, r'e^{-7}');

    await openMode(tester, 'Evaluate');
    await solve(tester);
    expectMath(tester, r'e^{-1}');
    expectMath(tester, r'\textbf{Answer: } -1');

    await setMath(tester, 1, 'e^3');
    await solve(tester);
    expectMath(tester, r'\textbf{Answer: } 3');

    await openMode(tester, 'Graph Props');
    await solve(tester);
    expectMath(tester, 'no (decreasing)');
    expectMath(tester, r'\text{Domain: } (0, \infty)');
    expectMath(tester, r'\text{x-intercept: } (1, 0)');
    expect(find.byType(LineChart), findsOneWidget);

    await openMode(tester, 'Transforms');
    await solve(tester);
    expectMath(tester, 'Reflection over the x-axis');
    expectMath(tester, r'\text{right}');
    expectMath(tester, r'\text{down}');
    expectMath(tester, r'x - 3');

    await openMode(tester, 'Properties');
    await solve(tester);
    expectMath(tester, r'\log_7\left(\frac{13x^8}{(y+4)^6}\right)');
  });

  testWidgets('rejects a non-positive argument and a bad base', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester
        .pumpWidget(const MaterialApp(home: LogarithmicFunctionsScreen()));
    await tester.pumpAndSettle();
    await openMode(tester, 'Evaluate');

    await setMath(tester, 1, '-2');
    await solve(tester);
    expectMath(tester, 'positive argument');

    await setMath(tester, 0, '1');
    await setMath(tester, 1, '8');
    await solve(tester);
    expectMath(tester, 'not equal to');
  });

  testWidgets('condenses a different logarithm sum', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester
        .pumpWidget(const MaterialApp(home: LogarithmicFunctionsScreen()));
    await tester.pumpAndSettle();
    await openMode(tester, 'Properties');
    await setMath(tester, 0, '2log_3(x) - log_3(y)');
    await solve(tester);
    expectMath(tester, r'\log_3\left(\frac{x^2}{y}\right)');
  });
}
