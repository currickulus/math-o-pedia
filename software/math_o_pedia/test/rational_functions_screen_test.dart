import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:flutter/services.dart';
import 'package:math_o_pedia/main.dart';
import 'package:math_o_pedia/screens/rational_functions_screen.dart';
import 'package:math_o_pedia/utils/math_input.dart';
import 'package:math_o_pedia/widgets/global_calculus_keyboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> solve(WidgetTester tester) async {
    await tester.tap(find.text('Solve / Analyze'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openMode(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  void expectMath(WidgetTester tester, String snippet) {
    final math = tester.widget<Math>(find.byType(Math));
    expect(math.tex, contains(snippet), reason: math.tex);
    expect(find.text(math.tex), findsNothing, reason: math.tex);
  }

  Future<void> setMath(WidgetTester tester, int index, String value) async {
    final field = tester.widget<CalculusMathField>(
      find.byType(CalculusMathField).at(index),
    );
    field.controller.clear();
    if (value.isNotEmpty) field.controller.addLeaf(value);
    await tester.pump();
  }

  Future<void> setFunction(WidgetTester tester, String expr) async {
    await setMath(tester, 0, expr);
  }

  testWidgets('Precalculus opens Rational Functions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HomeTree()));
    await tester.tap(find.text('Precalculus'));
    await tester.pumpAndSettle();

    expect(find.text('Rational Functions'), findsOneWidget);
    await tester.tap(find.text('Rational Functions'));
    await tester.pumpAndSettle();
    expect(find.byType(RationalFunctionsScreen), findsOneWidget);
    expect(find.text('Domain'), findsOneWidget);
    expect(find.text('Solve / Analyze'), findsOneWidget);
  });

  testWidgets('hint fraction, hole, and write-equation defaults',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: RationalFunctionsScreen()));
    await tester.pumpAndSettle();

    await setFunction(tester, r'\frac{5x^2+3x-6}{25x^2-4}');
    await solve(tester);
    expectMath(tester, r'(-\infty, -\frac{2}{5})');
    expectMath(tester, r'(-\frac{2}{5}, \frac{2}{5})');
    expectMath(tester, r'(\frac{2}{5}, \infty)');
    expectMath(tester, r'-\frac{2}{5},\; \frac{2}{5}');

    await openMode(tester, 'Asymptotes');
    await solve(tester);
    expectMath(tester,
        r'\text{Vertical asymptotes: } x = -\frac{2}{5},\; \frac{2}{5}');
    expectMath(tester, r'\text{No holes.}');
    expectMath(tester, r'\text{Horizontal asymptote: } y = \frac{1}{5}');
    expectMath(tester, r'\text{y-intercept: } (0, \frac{3}{2})');

    await openMode(tester, 'Analyze/Graph');
    await solve(tester);
    expectMath(tester, r'\text{Vertical asymptotes: } x = -\frac{2}{5}');
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.data.lineBarsData.length, greaterThan(1));

    await openMode(tester, 'Write Eq');
    await solve(tester);
    expectMath(tester, r'a = -4');
    expectMath(
      tester,
      r'\textbf{Equation: } f(x) = -4\frac{(x - 3)}{(x - 2)^{2}}',
    );

    await setMath(tester, 3, '1');
    await solve(tester);
    expectMath(tester, r'a = -4');
    expectMath(tester, r'\text{Hole factors } (x - 1)');
    expectMath(
      tester,
      r'\textbf{Equation: } f(x) = -4\frac{(x - 3)(x - 1)}{(x - 2)^{2}(x - 1)}',
    );
  });

  testWidgets('each vertical asymptote can have its own power', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: RationalFunctionsScreen()));
    await tester.pumpAndSettle();

    await openMode(tester, 'Write Eq');
    await setMath(tester, 0, '-1, 1');
    await setMath(tester, 1, '1, 2');
    await setMath(tester, 2, '-6');
    await setMath(tester, 3, '');
    await setMath(tester, 5, '0');
    await setMath(tester, 6, '6');
    await solve(tester);
    expectMath(
      tester,
      r'\frac{(x + 6)}{(x + 1)(x - 1)^{2}}',
    );
  });

  testWidgets('a canceled factor is a hole', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: RationalFunctionsScreen()));
    await tester.pumpAndSettle();

    await setFunction(tester, r'(x^2-1)/(x-1)');
    await openMode(tester, 'Asymptotes');
    await solve(tester);
    expectMath(tester, r'\text{No vertical asymptotes.}');
    expectMath(tester, r'\text{Holes: } (1, 2)');
    expectMath(tester, r'(-1, 0)');
  });

  testWidgets('keyboard keys type a fraction into the function field',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => GlobalCalculusKeyboardHost(
        child: child ?? const SizedBox.shrink(),
      ),
      home: const RationalFunctionsScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(r'\frac{5x^2+3x-6}{25x^2-4}'), findsNothing);
    expect(find.text('(5x^2+3x-6)/(25x^2-4)'), findsOneWidget);

    await tester.tap(find.byType(CalculusMathField));
    await tester.pump();

    final handled =
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5, character: '5');
    expect(handled, isTrue);
    await tester.pump();

    final field =
        tester.widget<CalculusMathField>(find.byType(CalculusMathField));
    expect(mathFieldRaw(field.controller), '5');

    await tester.tap(find.text('5'));
    await tester.pump();
    expect(mathFieldRaw(field.controller), '55');

    await tester.tap(find.text('a/b'));
    await tester.pump();
    expect(mathFieldRaw(field.controller), r'\frac{55}{\Box}');

    await tester.tap(find.text('x'));
    await tester.pump();
    expect(mathFieldRaw(field.controller), r'\frac{55}{x}');

    await tester.tap(find.byIcon(Icons.clear_all));
    await tester.pump();
    expect(mathFieldRaw(field.controller), isEmpty);

    await tester.tap(find.text('a/b'));
    await tester.pump();
    await tester.tap(find.text('5'));
    await tester.pump();
    expect(mathFieldRaw(field.controller), r'\frac{5}{\Box}');

    await tester.tap(find.byIcon(Icons.arrow_forward));
    await tester.pump();
    await tester.tap(find.text('x'));
    await tester.pump();
    expect(mathFieldRaw(field.controller), r'\frac{5}{x}');
  });
}
